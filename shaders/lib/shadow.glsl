#ifndef LT_SHADOW
#define LT_SHADOW
uniform sampler2DShadow shadowtex0;
const bool shadowHardwareFiltering = true;
const bool shadowtex0Nearest = false;
float ltVisible(vec3 pos,vec3 n,float access) {
#ifdef LT_NETHER
    return 0.0;
#else
#ifdef LT_END
    float lightDot=clamp(dot(n,ltEndAxis()),0.0,1.0);
#else
    float lightDot=clamp(dot(n,normalize(mat3(gbufferModelViewInverse)*shadowLightPosition)),0.0,1.0);
#endif
    vec3 p=pos+n*(0.024+0.032*(1.0-lightDot)+0.00085*length(pos));
#ifdef LT_END
    vec3 q=ltEndShadow(p);
#else
    vec3 q=(shadowProjection*shadowModelView*vec4(p,1.0)).xyz;
#endif
    float useMap=1.0-smoothstep(0.86,0.992,max(abs(q.z),length(q.xy)));
    float distant=smoothstep(0.79,0.998,access);
    if(useMap<=0.0)return distant;
    vec3 s=ltWarp(q)*0.5+0.5;
    s.z-=0.000043+0.000033*(1.0-lightDot);
    vec2 h=vec2(1.17,0.50)/float(shadowMapResolution);
    float a=texture(shadowtex0,s+vec3(h.xy,0.0));
    a+=texture(shadowtex0,s-vec3(h.xy,0.0));
    a+=texture(shadowtex0,s+vec3(-h.y,h.x,0.0));
    a+=texture(shadowtex0,s+vec3(h.y,-h.x,0.0));
    return mix(distant,a*0.25,useMap);
#endif
}
#endif
