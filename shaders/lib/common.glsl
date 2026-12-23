#ifndef LT_COMMON
#define LT_COMMON
#include "/lib/config.glsl"
#include "/lib/emitters.glsl"
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform vec3 sunPosition;
uniform vec3 shadowLightPosition;
uniform vec3 fogColor;
uniform vec3 skyColor;
uniform ivec2 eyeBrightnessSmooth;
uniform mat4 gbufferModelView, gbufferProjection;
uniform mat4 gbufferModelViewInverse, gbufferProjectionInverse;
uniform mat4 gbufferPreviousModelView, gbufferPreviousProjection;
uniform mat4 shadowModelView, shadowProjection;
uniform float frameTimeCounter, frameTime, viewWidth, viewHeight, rainStrength, wetness;
uniform float near,far, blindness, darknessFactor, nightVision;
uniform int frameCounter, isEyeInWater;
uniform sampler2D noisetex;
const vec3 ltLuma=vec3(0.2126,0.7152,0.0722);
float ltSat(float v){return clamp(v,0.0,1.0);}
#ifdef LT_END
const float ltEndFarVisibility = 0.82;
const vec3 lt_end_origin = vec3(0.0, 80.0, 0.0);
const float lt_lens_distance = 131072.0;
const vec3 lt_bh_axis = normalize(vec3(0.86, 0.28, 0.44));
vec3 ltEndAxis(){
    vec3 source=lt_bh_axis*lt_lens_distance+lt_end_origin-cameraPosition;
    return dot(source,source)>0.000001 ? normalize(source):lt_bh_axis;
}
vec3 ltEndShadow(vec3 pos){
    vec3 axis=ltEndAxis();
    vec3 ref=abs(axis.y)<0.99 ? vec3(0,1,0):vec3(1,0,0);
    vec3 right=normalize(cross(ref,axis));
    vec3 up=cross(axis,right);
    vec3 anchor=pos+fract(cameraPosition);
    return vec3(dot(right,anchor)/shadowDistance,dot(up,anchor)/shadowDistance,-dot(axis,anchor)/256.0);
}
#endif
vec3 ltSolar(){
#ifdef LT_END
    return ltEndAxis();
#elif defined LT_NETHER
    return vec3(0.0,1.0,0.0);
#else
    return normalize(mat3(gbufferModelViewInverse)*sunPosition);
#endif
}
float ltDay(vec3 s){
#ifdef LT_OVERWORLD
    return smoothstep(-0.14,0.26,s.y);
#elif defined LT_END
    return 0.8;
#else
    return 0.0;
#endif
}
float ltRain(){
#ifdef LT_OVERWORLD
    return rainStrength;
#else
    return 0.0;
#endif
}
float ltBroadbandFraction(vec3 albedo){
    float peak=max(albedo.r,max(albedo.g,albedo.b));
    return min(albedo.r,min(albedo.g,albedo.b))/max(peak,0.001);
}
// Keep the relative channel strengths of a conductor. Lifting each
// channel separately would bleach gold and copper in dark reflections.
vec3 ltMetalTint(vec3 albedo,float grazing){
    float peak=max(albedo.r,max(albedo.g,albedo.b));
    vec3 f0=albedo*inversesqrt(0.18+0.82*peak);
    // A neutral conductor returns a broader spectrum. Use one
    // attenuation for all channels, keeping the highlight achromatic.
    float neutral=ltBroadbandFraction(albedo);
    f0*=0.74+0.26*neutral;
    return mix(f0,vec3(1.0),0.052+0.62*grazing);
}
// Range shared by the screen probe and the complementary far field.
float ltProbeSupport(float range){
    return 1.0-smoothstep(10.0,18.0,range);
}
// The centre of projection maps to (0,0,z,0) in clip space. Walking
// can move it in either matrix. cameraPosition remains the world anchor.
vec3 ltViewOffset(){
    vec4 h=gbufferProjectionInverse[2];
    return abs(h.w)>1e-7 ? h.xyz/h.w : vec3(0.0);
}
vec3 ltEye(){
    return (gbufferModelViewInverse*vec4(ltViewOffset(),1.0)).xyz;
}
vec3 ltViewRay(vec2 uv){
    vec4 p=gbufferProjectionInverse*vec4(2.0*uv-1.0,0.0,1.0);
    return normalize(mat3(gbufferModelViewInverse)*(p.xyz-ltViewOffset()*p.w));
}
// A Voxy surface carries clip w. Convert to the same radial distance used
// by native pixels before temporal rejection, shading or fog.
float ltDistance(vec3 ray,float clipW){
    vec3 v=mat3(gbufferModelView)*ray;
    return min(8000.0,clipW/max(0.05,(gbufferProjection*vec4(v,0.0)).w));
}
vec2 ltPackNormal(vec3 n){
    n/=max(dot(abs(n),vec3(1.0)),1e-5);
    vec2 v=n.z<0.0 ? (1.0-abs(n.yx))*mix(vec2(-1),vec2(1),greaterThanEqual(n.xy,vec2(0))) : n.xy;
    return v*0.5+0.5;
}
// Bias rays against the geometric axis packed with material AO.
vec3 ltBiasNormal(vec3 n,float axisCode){
    vec3 biasNormal=n;
    if(axisCode>0.5 && axisCode<3.5){
        int k=int(axisCode)-1;
        biasNormal=vec3(0.0);
        biasNormal[k]=sign(n[k]);
    }
    return biasNormal;
}
vec3 ltNormal(vec2 enc){
    vec2 v=2.0*enc-1.0;
    vec3 n=vec3(v,1.0-abs(v.x)-abs(v.y));
    n.xy-=clamp(-n.z,0.0,1.0)*mix(vec2(-1),vec2(1),greaterThanEqual(v,vec2(0)));
    return normalize(n);
}
vec3 ltWarp(vec3 q){
    return vec3(q.xy/(0.23+0.77*length(q.xy)),q.z*0.55);
}
#endif
