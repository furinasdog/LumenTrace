#ifndef LT_COMMON
#define LT_COMMON
#include "/lib/config.glsl"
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
vec3 ltSolar(){
#ifdef LT_END
    return normalize(vec3(0.86,0.28,0.44));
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
vec3 ltViewRay(vec2 uv){
    vec4 p=gbufferProjectionInverse*vec4(2.0*uv-1.0,1.0,1.0);
    return normalize(mat3(gbufferModelViewInverse)*p.xyz);
}
vec2 ltPackNormal(vec3 n){
    n/=max(dot(abs(n),vec3(1.0)),1e-5);
    vec2 v=n.z<0.0 ? (1.0-abs(n.yx))*mix(vec2(-1),vec2(1),greaterThanEqual(n.xy,vec2(0))) : n.xy;
    return v*0.5+0.5;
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
