#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
#include "/lib/sky.glsl"
#ifdef LT_OVERWORLD
#include "/lib/water_light.glsl"
#endif
#include "/lib/vox/trace.glsl"
uniform sampler2D colortex1,colortex2,colortex3,colortex7,colortex10;
#include "/lib/held.glsl"
uniform sampler2D colortex12;
in vec2 ltUV;
/* RENDERTARGETS: 8 */
layout(location=0) out vec4 color;

// A quadratic B-spline covers three probes on each axis. Weights sum to
// unity on a continuous surface. Remove incompatible normals and depths
// before normalisation to protect silhouettes and thin geometry.
vec4 ltGather(ivec2 pixel,float range,vec3 normal,out float share,out float blocked){
    blocked=0.0;
    share=0.0;
    if(range>=66.0)return vec4(0.0);
    // Pixel centres alternate between probe centres and half-steps.
    // These are the exact quadratic B-spline weights at both phases.
    ivec2 base=(pixel+1)/2;
    vec2 halfStep=vec2(pixel & 1);
    vec2 w[3]=vec2[3](0.125+0.375*halfStep,0.75-0.25*halfStep,0.125*(1.0-halfStep));
    float invDepthWidth=1.0/(0.042+0.009*range);
    vec4 accum=vec4(0);
    float total=0.0;
    // Keep the fetches coherent across each 2x2 group. Columns with
    // a zero weight alternate lanes, so branching serialises the group.
    for(int i=0;i<9;++i){
        ivec2 offset=ivec2(i%3,i/3);
        float spatial=w[offset.x].x*w[offset.y].y;
        ivec2 addr=clamp(base+offset-1,ivec2(0),textureSize(colortex7,0)-1);
        vec4 tap=texelFetch(colortex7,addr,0);
        vec4 guide=texelFetch(colortex10,addr,0);
        float agreement=smoothstep(0.62,0.98,dot(ltNormal(guide.xy),normal));
        float dz=abs(guide.a-range)*invDepthWidth;
        float weight=spatial*agreement*float(guide.a>0.0)/(1.0+dz*dz);
        accum+=vec4(tap.rgb,guide.b)*weight;
        share+=tap.a*weight;
        if(LT_HELD_SHADOW>0.0 && LT_HELD_LIGHT>0.0 && ltHeldIntensity()>0.0 && range<7.5)
            blocked+=texelFetch(colortex12,addr,0).r*weight;
        total+=weight;
    }
    share/=max(0.018,total);
    blocked/=max(0.018,total);
    return accum/max(0.018,total);
}
float ltFixture(int id,vec3 texel,vec2 pbr){
    // LabPBR reserves green codes 230..255 for conductors.
    // Use native material hints only when no specular data is supplied.
    if(pbr.y*255.0>229.5 || (id==8 && pbr==vec2(0.0)))return 1.0;
    if(id!=7 || pbr!=vec2(0.0))return 0.0;
    // The native chest atlas bakes bright hardware and wood in one texture.
    // Only neutral texels above the dark band should behave as conductors.
    float hi=max(texel.r,max(texel.g,texel.b));
    float chroma=hi-min(texel.r,min(texel.g,texel.b));
    return smoothstep(0.16,0.36,hi)*(1.0-smoothstep(0.09,0.22,chroma/max(hi,0.01)));
}
#ifdef LT_OVERWORLD
// Distant meshes do not enter the native shadow pass. March a short segment
// toward the light in clip space. Ignore native depth, out-of-view samples
// and large depth steps, where a foreground silhouette is not a blocker.
float ltLodSun(vec3 p,vec3 n,vec3 light,float range){
    float width=clamp(2.0*range/(viewHeight*abs(gbufferProjection[1].y)),0.08,1.45);
    vec4 start=gbufferProjection*(gbufferModelView*vec4(p+n*(0.17+width),1.0));
    vec4 stepRay=gbufferProjection*vec4(mat3(gbufferModelView)*light,0.0);
    float occlusion=0.0;
    for(int i=0;i<4;++i){
        float t=(0.69+1.2*width)*(1.0+float(i*i));
        vec4 q=start+stepRay*t;
        if(q.w<=0.0 || any(greaterThanEqual(abs(q.xy),vec2(q.w))))break;
        vec2 uv=(q.xy/q.w)*0.5+0.5;
        vec4 sampleData=texelFetch(colortex3,ivec2(uv*vec2(viewWidth,viewHeight)),0);
        if(sampleData.w>=0.0)continue;
        float dz=q.w-sampleData.x;
        float hit=smoothstep(0.11+width,0.50+width,dz)
                 *(1.0-smoothstep(2.0+t,5.0+t,dz));
        occlusion=max(occlusion,hit*(1.0-0.16*float(i)));
    }
    return 1.0-0.78*occlusion;
}
#endif
float ltHandheld(vec3 p,vec3 n,float range,int id,float blocked){
    float held=ltHeldIntensity();
    if(held<=0.0 || LT_HELD_LIGHT<=0.0)return 0.0;
    float power=0.47*LT_HELD_LIGHT*held;
    if(id==21 || range>=9.0)return power/(1.0+0.38*range*range);
    vec3 delta=ltLampPosition(held)-p;
    float r=max(length(delta),0.001);
    vec3 dir=delta/r;
    float cosine=ltSat(dot(n,dir));
    float falloff=power/(1.0+0.38*r*r);
    float diffuse=0.51+0.63*cosine*(1.0-blocked);
    return mix(falloff*diffuse,power/(1.0+0.38*range*range),smoothstep(6.0,9.0,range));
}

void main(){
    vec3 sun=ltSolar(), ray=ltViewRay(ltUV);
    float day=ltDay(sun), rain=ltRain();
    ivec2 pixel=ivec2(gl_FragCoord.xy);
    vec4 m=texelFetch(colortex3,pixel,0);
    if(m.x<=0.0){
        color=vec4(ltSky(ray,sun,day,rain),0.0);
        return;
    }
    vec4 base=texelFetch(colortex1,pixel,0);
    vec4 data=texelFetch(colortex2,pixel,0);
    int id=int(base.a*255.0+0.5);
    bool lod=id>=32;
    if(lod)id-=32;
    float range=lod ? ltDistance(ray,m.x):m.x;
    vec3 p=ltEye()+ray*range;
    vec3 n=ltNormal(data.xy);
    float block=data.z, sky=data.w;
    float up=max(n.y,0.0);
    float env=sky*sky;
    bool plant=id==2||id==3;
    float axisCode=floor(m.y*0.5);
    float ao=m.y-2.0*axisCode;
    vec3 a=pow(max(base.rgb,vec3(0.0)),vec3(2.16));
    // Animated flame quads encode the radiance of the flame itself.
    // Keep their transparent edges independent of the sun and face normal.
    if(id==14){
        float peak=max(a.r,max(a.g,a.b));
        vec3 tint=a.b>a.r ? vec3(0.65,1.01,1.44) : vec3(1.58,0.88,0.48);
        vec3 flame=a*tint*(0.72+0.52*peak);
        float core=smoothstep(0.08,0.95,dot(a,ltLuma));
        color=vec4(flame,0.54*core);
        return;
    }
    vec3 l=ltKeyAxis(sun);
    float nl=max(dot(l,n),0.0);
    if(id==2)nl=mix(nl,0.44+0.42*abs(dot(l,n)),0.84);
    vec3 biasNormal=ltBiasNormal(n,axisCode);
    float throughLeaf=0.0;
    if(id==3){
        // The two sides of a leaf do not have the same BRDF. Keep the
        // thin transmitted lobe directional and offset towards the light.
        float side=dot(n,l);
        float forward=ltSat(dot(ray,l));
        float rim=forward*forward*forward*forward;
        throughLeaf=LT_LEAF_LIGHT*(0.22+0.78*max(-side,0.0))*(0.20+1.10*rim)*smoothstep(0.13,0.91,sky);
        nl=0.105+0.74*nl+throughLeaf;
        if(side<0.0)biasNormal=-n;
    }
    if(id==4||plant){
        a=mix(a,vec3(dot(a,ltLuma)),0.045+0.20*rain);
        a*=vec3(1.03,1.0,0.94);
    }
    // A canopy is a collection of thin surfaces. Blend toward its mean
    // transmittance as texels become smaller than a pixel. Limit only
    // the most chromatic leaves, retaining colour in pastel blossoms.
    if(id==3){
        float peak=max(a.r,max(a.g,a.b));
        float chroma=(peak-min(a.r,min(a.g,a.b)))/max(peak,0.001);
        float dense=smoothstep(0.68,0.99,chroma);
        a=mix(a,vec3(dot(a,ltLuma)),0.12*dense);
        a/=1.0+0.36*dense*peak;
    }
    if(lod){
        a*=mix(0.87,0.60,float(id==3));
        a=mix(a,vec3(dot(a,ltLuma)),0.095);
    }
#ifdef LT_END
    float farLight=ltEndFarVisibility;
#else
    float farLight=smoothstep(0.75,0.985,sky);
#endif
    float visibility=nl>0.0&&rain<0.996&&!lod ? ltVisible(p,biasNormal,sky):farLight;
    // Coarse faces omit gaps, limb shadows and occluded leaf layers.
    // Fade the direct component toward their average visible fraction.
    if(lod){
        visibility*=mix(0.84,0.66,float(plant));
#ifdef LT_OVERWORLD
        if(visibility*nl*day*(1.0-rain)>0.035)
            visibility*=ltLodSun(p,n,l,range);
#endif
    }
    float direct=visibility*nl*ltBeamWeather(rain);
    vec3 key=ltKeySpectrum(sun);
    vec3 ambient=ltAmbientField(n.y,sky,day,rain);
#ifdef LT_OVERWORLD
    ambient+=vec3(0.0022,0.0024,0.0031);
#endif
    ambient+=nightVision*0.24;
    // A sheltered lamp has a continuous pool in either weather. Its energy
    // never returns to night level as the last solar shadows disappear.
    float daylight=day*smoothstep(0.06,0.53,sky);
    float pool=block*block*block*block;
    float nearLamp=pool*pool;
    float share=0.0;
    float blocked=0.0;
    vec4 gathered=lod?vec4(0.0):ltGather(pixel,range,n,share,blocked);
    // Only subtract energy represented by visible local sources. Held light
    // and extended emitters still need their own contribution.
    float carry=ltHandheld(p,n,range,id,blocked);
    vec3 lamp=ltLampField(block,share)*(1.0-0.42*daylight);
    lamp*=1.0-0.44*rain*daylight*(1.0-0.56*nearLamp);
    vec3 local=lamp*(0.84+0.16*n.y);
    vec3 carried=vec3(1.0,0.56,0.27)*carry*(0.84+0.16*n.y);
    vec3 indirect=gathered.rgb;
    bool grassTop=id==4 && n.y>0.5;
    bool receiver=!plant && !grassTop && id!=21 && !lod;
    // Contact occlusion only changes indirect light. Thin foliage scatters
    // across both sides, and a first-person model has its own projection.
    float contact=receiver ? exp2(-4.25*LT_CONTACT*gathered.a):1.0;
    float aperture=rain*day*smoothstep(0.18,0.64,sky)*(1.0-smoothstep(0.75,0.99,sky));
    local*=mix(1.0,LT_RAIN_LIGHT,aperture);
    carried*=mix(1.0,LT_RAIN_LIGHT,aperture);
#ifdef LT_OVERWORLD
    // A lightmap describes potential exposure, not direction. Under a roof
    // the remaining cool hemisphere and a lamp must not replace the sun.
    // Short-path sky scatter survives where the direct beam is blocked.
    // A partial sky signal rolls into an open hemisphere. Lamp-lit rooms
    // already have local energy, and a sealed cave gets no daylight.
    float skyPath=smoothstep(0.015,0.54,sky);
    float fill=day*skyPath*(1.0-0.75*rain)*(1.0-0.88*smoothstep(0.24,0.84,block));
    float occluded=1.0-smoothstep(0.63,1.0,sky);
    float solar=ltSolarWeight(sun);
    float sunlight=solar*direct;
    float softLight=fill*(1.0-0.85*ltSat(sunlight));
    ambient+=vec3(0.104,0.127,0.155)*softLight*occluded*(0.88+0.26*n.y);
    float openShade=day*(1.0-rain)*smoothstep(0.72,0.99,sky)
                    *(1.0-solar*visibility*smoothstep(0.0,0.25,nl))*float(receiver);
    ambient*=mix(vec3(1),vec3(0.33,0.335,0.435)*(0.89+0.70*up),openShade);
    // Open sky also illuminates the back of a wall. Retain local
    // contrast in a crevice without applying its horizon penalty twice.
    float relief=softLight*float(receiver);
    ambient+=vec3(0.048,0.058,0.080)*(relief*openShade*(1.0-up));
    contact=mix(contact,sqrt(contact),0.84*relief);
    // Vertical surfaces in open shade can see the sky and the ground
    // even when the sun is occluded. Keep interiors and horizontal contact
    // shadows separate from this diffuse hemisphere.
    float slope=1.0-abs(n.y);
    float skylit=smoothstep(0.19,0.91,sky);
    // Use only the missing fraction of sky irradiance. A nearby probe
    // can return little or no light even inside its geometric range.
    float bounce=slope*skylit*fill*float(!plant && !grassTop && id!=21);
    // Only the unoccluded part of the hemisphere can contribute to a
    // vertical receiver. The normal controls the ground-facing fraction.
    float skyReturn=0.067*bounce*sky*(1.0-0.86*sunlight);
    float missing=max(0.0,skyReturn-0.76*dot(indirect,ltLuma));
    ambient+=vec3(1.03,1.0,0.91)*missing;
    float horizonLoss=slope*softLight*float(receiver)*(1.0-0.65*env);
    ambient*=1.0-0.31*horizonLoss;
    // Sheltered daylight is a property of the sky path. It must
    // not dim a local emitter after all sources have been combined.
    float partial=day*(1.0-smoothstep(0.67,0.98,sky))*smoothstep(0.07,0.40,sky);
    ambient*=1.0-partial*float(receiver)*(1.0-0.85*fill)*(0.38+0.15*rain);
    if(id==3){
        // Diffuse transmission is attenuated through successive crowns.
        float apertureLeaf=smoothstep(0.08,0.98,sky);
        float leafSun=day*(1.0-rain)*float(!lod);
        ambient*=mix(1.0,0.15+0.36*apertureLeaf,leafSun);
        indirect*=1.0-leafSun*(0.18+0.47*(1.0-apertureLeaf));
        // A shadow map stores only the first blocker. For a thin, backlit
        // surface approximate the rest of the light path with the skylight
        // deficit. A sealed canopy receives no forward scattering.
        float mu=ltSat(dot(ray,l));
        // A low sun traverses more layers. Limit the sky-light
        // approximation to upward rays on the transmitting side.
        float elevation=smoothstep(0.02,0.69,sun.y);
        float path=exp2(-8.2*(1.0-sky)/max(0.28,sun.y));
        float facing=0.24+0.76*max(0.0,-dot(n,l));
        float scatter=LT_LEAF_LIGHT*path*(0.045+1.53*mu*mu*mu*facing)*apertureLeaf*elevation;
        ambient+=key*vec3(1.0,0.81,0.57)*(scatter*leafSun*(1.0-visibility));
        key*=vec3(1.0,0.975,0.88)*(1.0+0.50*throughLeaf);
    }
    // The shadow map covers the sun, not luminaires. Keep the
    // lightmap contribution tied to exterior daylight and allow
    // independently shadow-tested point lights to survive in shade.
    float exterior=day*(1.0-rain)*smoothstep(0.72,0.99,sky);
    local*=1.0-0.63*exterior*(1.0-0.63*nearLamp);
    carried*=1.0-0.63*exterior*(1.0-0.63*nearLamp);
    indirect*=1.0-0.32*openShade*(1.0-share);
#endif
#ifdef LT_OVERWORLD
    // The return path is integrated later. Estimate the incoming water
    // column from the available sky light and relative height, avoiding a
    // fixed sea level. Never tint local emitters or the first-person hand.
    if(isEyeInWater==1 && id!=21){
        float upper=max(0.0,15.0*(1.0-float(eyeBrightnessSmooth.y)/240.0)-(p.y-ltEye().y));
        float column=min(upper,15.0*(1.0-sky)+max(0.0,ltEye().y-p.y));
        vec3 through=ltWaterTransmission(column);
        ambient*=mix(vec3(1.0),through,0.64);
        key*=through;
        if(direct>0.01 && column>0.02 && column<14.0 && range<42.0){
            float strength=smoothstep(0.02,1.0,column)*(1.0-smoothstep(5.0,14.0,column))
                          *(1.0-smoothstep(19.0,42.0,range));
            vec2 focus=p.xz+vec2(0.61,0.35)*(1.0-abs(n.y))*(cameraPosition.y+p.y);
            key*=1.0+LT_CAUSTICS*strength*(0.52*ltFocus(focus)-0.17);
        }
    }
#endif
    float apertureAO=ltAmbientVisibility(ao,contact);
    // Screen probes already account for covered solid angle. Traced
    // point lights also have their own blocker ray. Occlude the
    // unresolved diffuse field, not the directional beam a second time.
    // The directional part of a carried lamp already has visibility.
    // Only its diffuse fill receives screen-space contact occlusion.
    vec3 diffuse=(ambient+local)*apertureAO+carried*mix(ao,apertureAO,0.32)
                +indirect*mix(0.64+0.36*apertureAO,1.0,share);
    vec3 irradiance=diffuse+key*direct;
    vec3 rgb=a*irradiance;
#ifdef LT_OVERWORLD
    // Give dark reflectors a gentler toe in sky light. Compress the
    // direct-light shoulder with a shared gain so hue stays constant.
    float level=dot(rgb,ltLuma);
    float toe=softLight/(1.0+46.0*level);
    toe*=1.0-0.63*slope*skyPath;
    if(id==3)toe*=0.29;
    float high=max(0.0,max(rgb.r,max(rgb.g,rgb.b))-0.48);
    rgb*=(1.0+1.02*toe)/(1.0+0.32*day*sunlight*high);
    // Integrate only air illuminated along this ray. Limit the shadow
    // queries to the forward lobe and near field where occlusion varies.
    float phase=pow(ltSat(dot(ray,sun)),10.0);
    if(isEyeInWater==0 && phase*day*(1.0-rain)>0.02 && range>1.0 && id!=21){
        float path=min(range,54.0);
        vec3 start=(shadowProjection*shadowModelView*vec4(ltEye(),1.0)).xyz;
        vec3 span=(shadowProjection*shadowModelView*vec4(ray*path,0.0)).xyz;
        float beam=0.0;
        for(int i=0;i<4;++i){
            vec3 q=start+span*((float(i)+0.5)*0.25);
            vec3 uv=ltWarp(q)*0.5+0.5;
            float cover=1.0-smoothstep(0.83,0.99,max(abs(q.z),length(q.xy)));
            beam+=mix(sky,textureLod(shadowtex0,uv,0.0),cover);
        }
        vec3 spectrum=mix(vec3(1.0,0.64,0.36),vec3(1.0,0.90,0.74),smoothstep(0.08,0.52,sun.y));
        float amount=(1.0-exp(-0.022*path))*phase*day*(1.0-rain);
        rgb+=spectrum*amount*(0.034*beam);
    }
#endif
    float emitter=0.0;
    if((id>=11&&id<=15) || id==19 || id==22){
        float hot=smoothstep(0.13,0.70,max(a.r,max(a.g,a.b)));
        // Modulate only mapped emitters. The texture still defines colour,
        // the light-source class sets power, and metal trim stays passive.
        if(!lod && m.z<0.0)hot*=mix(0.30,1.08,-m.z);
        else if(m.w*255.0>229.5)hot=0.0;
        vec3 glow=id==11 ? vec3(1.52,0.46,0.13) : (id==13?vec3(3.20,1.80,0.88):vec3(2.45));
        // Broad emitters need a shoulder before the exposure operator or
        // cool texels in a bright panel all converge on the same white.
#ifdef LT_NETHER
        // Warm fixtures already have an amber base texture. Split its
        // local variation from the source spectrum to avoid tinting it
        // twice. A dark texel is still dark, including non-emitting trim.
        if(id==11){
            float peak=max(a.r,max(a.g,a.b));
            vec3 spectrum=ltEmitterTint(uint(id));
            vec3 radiance=mix(a,peak*spectrum,0.16*hot);
            rgb+=radiance*vec3(0.64,0.58,0.56)*hot/(1.0+0.12*peak);
        }else{
            if(id==12)glow*=0.42;
            rgb+=a*glow*hot;
        }
#else
        if(id==12)glow*=0.59;
        rgb+=a*glow*hot;
#endif
        emitter=ltPointEmitter(uint(id)) ? hot:0.0;
    }
    float screenShare=0.0;
    float metal=ltFixture(id,base.rgb,m.zw);
    float rough=m.z>0.0 ? max(0.07,1.0-m.z):mix(0.78,0.43,metal);
    // Smoothness alone also occurs on dry, zero-reflectance surfaces.
    // Rain adds a separate water film, independent of the dry dielectric.
    float wet=rain*smoothstep(0.85,0.994,sky)*up*float(!plant && id!=21 && m.z>=0.0);
    bool mapped=m.w>0.0 && m.z>0.0 && !plant && !lod && id!=21 && emitter==0.0;
    if(metal>0.001 || mapped || wet>0.08){
        rough=mix(rough,min(rough,0.24),wet);
        vec3 r=reflect(ray,n);
        float facing=ltSat(-dot(n,ray));
        float grazing=pow(1.0-facing,5.0);
        float skyView=smoothstep(-0.19,0.48,r.y);
#ifdef LT_OVERWORLD
        float access=env*skyView;
#else
        // These dimensions do not populate the skylight channel.
        float access=(0.18+0.42*skyView)*apertureAO;
#endif
        // The scalar field cannot resolve emitter direction. Restrict
        // its contribution on a polished conductor to the broad lobe.
        float ambientShare=mix(1.0,0.12+0.88*rough,metal);
        vec3 mirror=diffuse*((0.23+0.23*rough)*ambientShare);
        if(access>0.0)mirror+=ltSkyFast(r,sun,day,rain)*access;
#ifdef LT_REFLECT
        if(range<40.0 && (metal>0.05||rough<0.48)){
            vec4 hit=ltVoxelReflection(p,biasNormal,r,sun,day,rain,rough);
            mirror=mix(mirror,hit.rgb,hit.a*(1.0-smoothstep(30.0,40.0,range)));
        }
#endif
        float highlight=pow(ltSat(dot(normalize(l-ray),n)),mix(280.0,13.0,rough))*direct;
        vec3 reflected=mirror*(1.0-0.58*rough)+highlight*key;
        float f0=max(mapped?m.w:0.0,0.032*wet);
        // Compress high dielectric F0 smoothly so tinted minerals retain
        // their body colour in a bright environment. Split a single
        // Fresnel budget across the coarse and visible returns.
        float spec=mix(f0/(1.0+1.28*f0),1.0,grazing)*smoothstep(0.0,0.42,1.0-rough);
        spec*=max(float(mapped),wet);
#if defined LT_REFLECT && LT_WATER_STEPS > 0
        if(mapped && range<36.0){
            float polish=smoothstep(0.40,0.72,m.z)*(1.0-smoothstep(22.0,36.0,range));
            screenShare=mix(0.55*spec,0.84,metal)*polish;
            if(metal==0.0)spec=(spec-screenShare)/(1.0-screenShare);
        }
#endif
        vec3 tint=ltMetalTint(a,grazing);
        // Broad skylight fills in the rough lobe. In a closed space,
        // directional emitters already appear in the reflected ray.
        float skyFill=0.0;
#ifdef LT_OVERWORLD
        skyFill=smoothstep(0.20,0.92,sky)*day;
#endif
        vec3 hardware=(0.016+0.06*skyFill)*rgb+tint*(0.63+0.26*skyView)*reflected;
        float broad=0.014+0.24*rough+0.035*up;
        // A rough reflector also returns light scattered between facets.
        // The weakest channel bounds the broadband part of that energy.
        // Use the local incident field, even where there is no sky.
        float sharedBand=ltBroadbandFraction(a);
        float multiple=sharedBand*sharedBand*(0.28+0.45*rough);
        hardware+=tint*diffuse*(broad+multiple+skyFill*(0.51+0.30*rough));
        rgb=mix(mix(rgb,reflected,spec),LT_HARDWARE*hardware,metal);
    }
#ifdef LT_OVERWORLD
    // The air path to a dark hillside is still wet. Use the viewer and
    // the far terrain as evidence of open air, not just the endpoint.
    float observedSky=smoothstep(0.16,0.80,float(eyeBrightnessSmooth.y)/240.0);
    float openPath=max(observedSky,smoothstep(0.04,0.65,sky));
    float veil=mix(smoothstep(0.43,0.93,sky),openPath,smoothstep(8.0,42.0,range));
    float air=0.83*rain*day*veil*(1.0-exp(-0.0044*max(0.0,range-5.0)));
    float dry=ltDryExtinction(range,day,rain)*veil;
    float mist=ltNightExtinction(range,ray.y,day,rain)*veil;
    if(isEyeInWater==0){
        rgb=mix(rgb,ltNightAir,mist);
        rgb=mix(rgb,ltDayAir,dry);
        rgb=mix(rgb,vec3(0.38,0.44,0.54),air);
    }
#elif defined LT_END
    // Forward scatter along the visible segment only. Preserve nearby
    // silhouettes and the colour difference between key and ambient.
    float cone=exp2(-8.0*max(0.0,1.0-dot(ray,sun)));
    float air=(1.0-exp(-range*0.0055))*cone;
    rgb=mix(rgb,vec3(0.245,0.212,0.172),air);
#elif defined LT_NETHER
    // A short column scatters little airlight. Average the hemispheres
    // near the eye before converging on the distant volcanic haze.
    float transmission=exp(-max(0.0,range-1.25)*0.010);
    vec3 biome=max(fogColor,vec3(0.0));
    vec3 haze=mix(ltSkyFast(ray,sun,day,rain),biome*biome,0.26);
    vec3 diffuseFog=0.18*ltAmbientField(ray.y,sky,day,rain);
    rgb=mix(mix(haze,diffuseFog,transmission),rgb,transmission);
#endif
    // Positive alpha seeds bloom. A negative value reserves reflection
    // energy for the composite pass. These are mutually exclusive.
    color=vec4(max(rgb,vec3(0.0)),emitter-screenShare);
}
