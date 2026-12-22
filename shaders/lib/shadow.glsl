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
#ifdef LT_END
    // The orbital light does not use the Overworld skylight channel.
    float distant=ltEndFarVisibility;
#else
    float distant=smoothstep(0.79,0.998,access);
#endif
    if(useMap<=0.0)return distant;
    vec3 s=ltWarp(q)*0.5+0.5;
    s.z-=0.000043+0.000033*(1.0-lightDot);
    // Avoid a hard four-sample pattern on oblique leaf shadows. Keep
    // the outer taps separated, then integrate the centre at boundaries.
    vec2 h=vec2(1.36,0.58)/float(shadowMapResolution);
    float a=texture(shadowtex0,s+vec3(h.xy,0.0));
    a+=texture(shadowtex0,s-vec3(h.xy,0.0));
    a+=texture(shadowtex0,s+vec3(-h.y,h.x,0.0));
    a+=texture(shadowtex0,s+vec3(h.y,-h.x,0.0));
    a*=0.25;
    if(a>0.0 && a<1.0){
        vec2 k=vec2(h.x-h.y,h.x+h.y)*0.35;
        float inner=texture(shadowtex0,s+vec3(k,0.0));
        inner+=texture(shadowtex0,s-vec3(k,0.0));
        inner+=texture(shadowtex0,s+vec3(-k.y,k.x,0.0));
        inner+=texture(shadowtex0,s+vec3(k.y,-k.x,0.0));
        a=mix(a,0.25*inner,0.48);
    }
    return mix(distant,a,useMap);
#endif
}
#endif
