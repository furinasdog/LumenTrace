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
    vec4 t=texture(gtexture,ltTex)*ltColor;
    vec3 sun=ltSolar();
    float day=ltDay(sun),rain=ltRain();
    vec2 uv=gl_FragCoord.xy/vec2(viewWidth,viewHeight);
    vec3 n=dot(ltN,ltN)>0.1?normalize(ltN):vec3(0,1,0);
    if (ltId==10){
        float light=isEyeInWater==1 ? 0.0 : ltVisible(ltPos,n,ltLevel.y);
        layer=vec4(ltWater(ltPos,n,uv,sun,day,rain,ltLevel.y,light,ltColor.rgb),1.0);
        return;
    }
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
        float f=0.022+0.48*edge*edge*edge*edge*edge;
        float tint=alpha*(0.18+0.18*alpha);
        alpha=f+(1.0-f)*tint;
        // Only the diffusing portion of the pane carries a surface
        // tint. Do not add a second daylight term to the transmitted view.
        vec3 field=ltAmbientField(n.y,ltLevel.y,day,rain)+ltLampField(ltLevel.x,0.0);
        value=t.rgb*t.rgb*(field+vec3(0.002));
        value=mix(value,vec3(dot(value,ltLuma)),0.18);
        vec3 direction=reflect(ray,n);
        vec3 reflected=ltSkyFast(direction,sun,day,rain)*ltLevel.y*ltLevel.y
            *mix(0.22,1.0,smoothstep(-0.32,0.25,direction.y));
#ifdef LT_REFLECT
        vec3 plane=dot(ray,n)>0.0 ? -n:n;
        mat3 toView=mat3(gbufferModelView);
        float hitTravel;
        vec4 hit=ltScreenReflection((gbufferModelView*vec4(ltPos,1)).xyz,toView*direction,toView*plane,hitTravel);
        if(hit.a<0.99 && dot(ltPos,ltPos)<1600.0){
            vec4 offscreen=ltVoxelReflection(ltPos,plane,direction,sun,day,rain,0.28);
            reflected=mix(reflected,offscreen.rgb,offscreen.a);
        }
        reflected=mix(reflected,hit.rgb,hit.a);
#endif
        value=mix(value,reflected,f/max(alpha,0.001));
    }
#endif
    layer=vec4(value*alpha,alpha);
}
