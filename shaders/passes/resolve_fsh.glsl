#include "/lib/common.glsl"
flat in vec3 ltPastOffset;
uniform sampler2D colortex8,colortex3,colortex4,colortex5,colortex6;
uniform sampler2D colortex9,depthtex0,depthtex1,colortex1,colortex2;
#include "/lib/sky.glsl"
#include "/lib/water.glsl"
in vec2 ltUV;
const int R16F = 33325;
const int colortex9Format = R16F;
const vec4 colortex9ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
/* RENDERTARGETS: 5,11 */
layout(location=1) out vec4 lightSeed;
layout(location=0) out vec4 result;
const int RGBA16F = 34842;
const int RGBA8 = 32856;
const int colortex8Format = RGBA16F;
const int colortex1Format = RGBA8;
const int colortex10Format = RGBA16F;
const int colortex11Format = RGBA8;
const int colortex2Format = RGBA8;
const int colortex3Format = RGBA16F;
const int colortex4Format = RGBA16F;
const int colortex5Format = RGBA16F;
// Two persistent texels for lens state and surround metering. Full precision keeps small time steps at high FPS.
const int RGBA32F = 34836;
const int colortex6Format = RGBA32F;
const int colortex7Format = RGBA16F;
const bool colortex5Clear = false;
const bool colortex6Clear = false;
const vec4 colortex3ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex4ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
vec3 ltCombined(ivec2 p){
    vec4 translucent=texelFetch(colortex4,p,0);
    return texelFetch(colortex8,p,0).rgb*(1.0-translucent.a)+translucent.rgb;
}
void main(){
    ivec2 xy=ivec2(gl_FragCoord.xy);
    vec4 lit=texelFetch(colortex8,xy,0);
    vec4 overlay=texelFetch(colortex4,xy,0);
    vec3 rgb=lit.rgb*(1.0-overlay.a)+overlay.rgb;
    // Use actual visible radiance and transmittance. Sky and white surfaces
    // cannot feed this lens term. Normalise bright cores without losing hue.
    float peak=max(lit.r,max(lit.g,lit.b));
    float seed=max(lit.a,0.0)*(1.0-overlay.a)*smoothstep(0.15,0.95,peak);
    vec4 meta=texelFetch(colortex3,xy,0);
    // Store sky visibility separately in unused alpha. Mip averages
    // estimate the solid angle of gaps independently of lamp brightness.
    float skyOpen=float(meta.x<=0.0)*(1.0-overlay.a);
    lightSeed=vec4(lit.rgb*(seed/max(1.0,peak)),skyOpen);
    vec3 view=ltViewRay(ltUV);
    float d=meta.w<0.0 ? ltDistance(view,meta.x):meta.x;
#if defined LT_REFLECT && LT_WATER_STEPS > 0
    // Negative alpha is the weight reserved by opaque shading. Reject
    // rays below the actual plane, even when a bevel tilts the normal.
    if(lit.a<0.0 && overlay.a<0.99){
        vec3 n=ltNormal(texelFetch(colortex2,xy,0).xy);
        vec3 r=reflect(view,n);
        vec3 plane=ltBiasNormal(n,floor(meta.y*0.5));
        if(dot(plane,r)>0.0){
            mat3 toView=mat3(gbufferModelView);
            vec3 origin=ltViewOffset()+toView*(view*d+plane*(0.018+0.0009*d));
            float travel;
            vec4 hit=ltScreenReflection(origin,toView*r,toView*plane,travel);
            float cone=travel*(1.0-meta.z)*(1.0-meta.z);
            float trust=hit.a*smoothstep(0.05,0.24,travel)/(1.0+1.42*cone);
            vec3 target=hit.rgb;
            if(meta.w*255.0>229.5){
                vec3 a=pow(texelFetch(colortex1,xy,0).rgb,vec3(2.16));
                float grazing=pow(1.0-ltSat(-dot(n,view)),5.0);
                target*=LT_HARDWARE*ltMetalTint(a,grazing);
            }
            rgb+=(target-lit.rgb)*trust*(-lit.a)*(1.0-overlay.a);
        }
    }
#endif
    float waterDepth=texelFetch(colortex9,xy,0).r;
    bool distantWater=waterDepth>1.0 && overlay.a<0.995;
    float distanceToLayer=0.0;
    if(distantWater){
        distanceToLayer=ltDistance(view,waterDepth);
        distantWater=(d<=0.0 || distanceToLayer<d);
    }
    if(distantWater){
        lightSeed=vec4(0);
        vec3 s=ltSolar();
        vec3 surface=ltWater(ltEye()+view*distanceToLayer,vec3(0,1,0),ltUV,s,ltDay(s),ltRain(),
                             0.98,0.90,vec3(0.26,0.45,0.89),texelFetch(depthtex1,xy,0).r);
        rgb=overlay.rgb+surface*(1.0-overlay.a);
        d=distanceToLayer;
    }
    // The moving water interface has a different parallax from its bed.
    if(overlay.a>0.995 && !distantWater){
        float front=texelFetch(depthtex0,xy,0).r;
        if(front<1.0)d=length(ltWaterView(ltUV,front)-ltViewOffset());
    }
#ifdef LT_OVERWORLD
    // The sky pass ends at opaque silhouettes. Continue the same bank
    // over visible land and water only when the segment meets the deck.
    // Treat the hand as foreground, even on a flight through the cloud.
    float cloudRain=ltRain();
    float baseHeight=LT_CLOUD_HEIGHT-58.0*cloudRain;
    float topHeight=baseHeight+mix(48.0,85.0,cloudRain);
    float endHeight=cameraPosition.y+view.y*d;
    if(LT_CLOUD_COVER>0.0 && isEyeInWater==0 && d>1.0 &&
       max(cameraPosition.y,endHeight)>baseHeight && min(cameraPosition.y,endHeight)<topHeight &&
       int(texelFetch(colortex1,xy,0).a*255.0+0.5)!=21){
        vec3 sun=ltSolar();
        vec4 cloud=ltSkyClouds(view,sun,ltDay(sun),cloudRain,d);
        rgb=rgb*(1.0-cloud.a)+cloud.rgb;
        lightSeed.rgb*=1.0-cloud.a;
    }
#endif
    // Form the current sample in the same medium as the history. Applying
    // absorption after accumulation would attenuate old frames repeatedly.
    vec3 transmission=vec3(1.0), scatter=vec3(0.0);
    if(isEyeInWater==1){
        float path=d>0.01?min(d,128.0):128.0;
        transmission=ltWaterTransmission(path);
        scatter=(1.0-transmission)*ltWaterScatter(ltDay(ltSolar()));
        rgb=rgb*transmission+scatter;
        lightSeed.rgb*=transmission;
    }
#ifdef LT_TEMPORAL
    vec3 prevPoint=ltEye()+view*d+(cameraPosition-previousCameraPosition);
    vec4 pastView=gbufferPreviousModelView*(d>0.0?vec4(prevPoint,1.0):vec4(view,0.0));
    vec4 clip=gbufferPreviousProjection*pastView;
    vec2 old=clip.xy*0.5/max(clip.w,0.0001)+0.5;
    bool sameMedium=(texelFetch(colortex6,ivec2(1,0),0).b>0.5)==(isEyeInWater==1);
    if(sameMedium&&clip.w>0.0&&!distantWater&&frameCounter>1&&all(lessThan(abs(old-0.5),vec2(0.4999)))){
        vec4 history=textureLod(colortex5,old,0.0);
        float delta=abs(history.w-(d==0.0 ? 0.0:length(pastView.xyz-ltPastOffset)));
        if(delta<0.08+0.012*d && !any(isnan(history.rgb)) && !any(isinf(history.rgb))){
            vec3 lo=rgb, hi=rgb;
            vec3 sum=vec3(0.0);
            for(int axis=0;axis<4;++axis){
                ivec2 tap=ivec2(1-(axis&1),axis&1)*(axis<2?1:-1);
                vec3 c=ltCombined(clamp(xy+tap,ivec2(0),textureSize(colortex8,0)-1))*transmission+scatter;
                sum+=c;
                lo=min(lo,c); hi=max(hi,c);
            }
            float motion=length((old-ltUV)*vec2(viewWidth,viewHeight));
            // Suppress isolated extrema in distant cutouts and repeating
            // subpixel terrain. A coherent contour has neighbours on the
            // same side of the edge, so its curvature response stays small.
            float opacity=overlay.a;
            float farWeight=smoothstep(24.0,80.0,d)*(1.0-opacity);
            vec3 mean=0.25*sum;
            float curvature=abs(dot(rgb-mean,ltLuma))/(0.018+dot(hi-lo,ltLuma));
            rgb=mix(rgb,mean,0.48*farWeight*smoothstep(0.28,0.78,curvature));
            // Reconstruct isolated, undersampled wave reflections from
            // the current cross. Keep a coherent edge and the near field.
            if(opacity>0.995 && isEyeInWater==0){
                float footprint=smoothstep(6.0,28.0,d);
                rgb=mix(rgb,mean,0.56*footprint*smoothstep(0.26,0.75,curvature));
            }
            float weight=mix(0.81,0.36+0.18*farWeight,smoothstep(0.05,6.0,motion))*(1.0-0.65*opacity);
#ifdef LT_OVERWORLD
            // Sky history has rotation but no cloud parallax or wind.
            if (d == 0.0) weight *= 0.46 / (1.0 + 2.0 * length(cameraPosition-previousCameraPosition));
#endif
            // A newly exposed air path has the same clamped front depth
            // as a submerged ray near the lens. Discard that stale colour.
            if(isEyeInWater==1 && opacity>0.995)weight*=smoothstep(near,5.0*near,d);
            vec3 slack=vec3(0.0025)+0.065*rgb;
            rgb=mix(rgb,clamp(history.rgb,lo-slack,hi+slack),weight);
        }
    }
#endif
    result=vec4(clamp(rgb,vec3(0.0),vec3(128.0)),min(64000.0,d));
}
