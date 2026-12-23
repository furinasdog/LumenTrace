#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
#include "/lib/irradiance.glsl"
uniform sampler2D colortex8,depthtex1,gtexture;
#include "/lib/sky.glsl"
#ifdef LT_REFLECT
#include "/lib/vox/trace.glsl"
#endif
#include "/lib/water.glsl"
in vec2 ltTex,ltLevel;
in vec3 ltPos,ltN;
in vec4 ltColor;
flat in int ltId;
#ifdef LT_GBUFFERS_WATER
in float ltNativeClipZ;
#endif
/* RENDERTARGETS: 4 */
layout(location=0) out vec4 layer;
void main(){
#ifdef LT_GBUFFERS_WATER
    // Restore ordinary occlusion against terrain and translucent layers.
    gl_FragDepth=ltId==10 ? clamp(0.5+0.5*ltNativeClipZ*gl_FragCoord.w,0.0,1.0)
                          : gl_FragCoord.z;
#endif
    // Preserve derivatives across the cutout boundary. Water uses
    // biome tint and procedural waves, so it needs no atlas lookup.
    vec2 du=dFdx(ltTex),dv=dFdy(ltTex);
    vec3 sun=ltSolar();
    float day=ltDay(sun),rain=ltRain();
    vec2 uv=gl_FragCoord.xy/vec2(viewWidth,viewHeight);
    vec3 n=dot(ltN,ltN)>0.1?normalize(ltN):vec3(0,1,0);
    if (ltId==10){
        // Reuse the same full-resolution depth for the bed and exit ray.
        float opaqueDepth=texelFetch(depthtex1,ivec2(gl_FragCoord.xy),0).r;
#ifdef LT_GBUFFERS_WATER
        // Restoring gl_FragDepth can disable early depth rejection.
        // Skip occluded water before tracing; keep equal-depth fragments
        // and the existing hardware depth test for translucent layers.
        if(gl_FragDepth>opaqueDepth+0.00000025)discard;
#endif
        // Direct water lighting has zero weight at night or in full rain.
        float light=isEyeInWater==1 || day==0.0 || rain==1.0 ? 0.0 : ltVisible(ltPos,n,ltLevel.y);
        layer=vec4(ltWater(ltPos,n,uv,sun,day,rain,ltLevel.y,light,ltColor.rgb,opaqueDepth),1.0);
        return;
    }
    vec4 texel=textureGrad(gtexture,ltTex,du,dv);
    vec4 t=texel*ltColor;
    if(t.a<0.006)discard;
    float alpha=clamp(t.a,0.0,1.0);
    vec3 value=t.rgb*t.rgb*(vec3(0.055)+vec3(0.9,0.54,0.31)*pow(ltLevel.x,3.0)+day*ltLevel.y*0.66);
#ifdef LT_GBUFFERS_WEATHER
    alpha*=0.16;
    value=vec3(0.39,0.45,0.54)*(0.11+day);
#elif defined LT_GBUFFERS_BEACONBEAM || defined LT_GBUFFERS_ARMOR_GLINT
    value=t.rgb*1.45;
#else
    if(ltId==9){
        vec3 ray=normalize(ltPos-ltEye());
        float edge=1.0-clamp(abs(dot(n,ray)),0.0,1.0);
        float f=0.024+0.56*edge*edge*edge*edge*edge;
        // Optical density follows the unlit pigment. Vertex shading must
        // not become an extra absorbing layer at every corner of the pane.
        float path=texel.a*(2.8+0.92*edge*edge);
        vec3 trans=exp2(-path*(0.48+1.04*(1.0-texel.rgb)));
        float neutral=min(trans.r,min(trans.g,trans.b));
        // Premultiplied blending can transmit one scalar to deeper layers.
        // Reconstruct only the excess colour from the opaque background.
        vec3 transmitted=(trans-vec3(neutral))*texelFetch(colortex8,ivec2(gl_FragCoord.xy),0).rgb;
        vec3 field=ltAmbientField(n.y,ltLevel.y,day,rain)+ltLampField(ltLevel.x,0.0);
        vec3 scatter=t.rgb*t.rgb*field*(1.0-trans)*(0.034+0.14*alpha*alpha);
        vec3 direction=reflect(ray,n);
        vec3 reflected=ltSkyFast(direction,sun,day,rain)*ltLevel.y*ltLevel.y
            *mix(0.22,1.0,smoothstep(-0.32,0.25,direction.y));
#ifdef LT_REFLECT
        // Trace only where the reflection carries visible energy. Fade
        // toward the environment before the voxel footprint runs out.
        float trace=smoothstep(0.026,0.065,f);
        if(trace>0.0){
            vec3 plane=dot(ray,n)>0.0 ? -n:n;
            mat3 toView=mat3(gbufferModelView);
            float hitTravel;
            vec4 hit=ltScreenReflection((gbufferModelView*vec4(ltPos,1)).xyz,toView*direction,toView*plane,hitTravel);
            float support=trace*(1.0-smoothstep(484.0,1600.0,dot(ltPos,ltPos)));
            if(hit.a<0.99 && support>0.0){
                vec4 offscreen=ltVoxelReflection(ltPos,plane,direction,sun,day,rain,0.32);
                reflected=mix(reflected,offscreen.rgb,offscreen.a*support);
            }
            reflected=mix(reflected,hit.rgb,hit.a*trace);
        }
#endif
        // Limit unresolved HDR peaks without clipping individual channels.
        reflected/=1.0+0.38*dot(reflected,ltLuma);
        layer=vec4((transmitted+scatter)*(1.0-f)+f*reflected,1.0-neutral*(1.0-f));
        return;
    }
#endif
    layer=vec4(value*alpha,alpha);
}
