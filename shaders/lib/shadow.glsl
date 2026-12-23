#ifndef LT_SHADOW
#define LT_SHADOW
#if defined LT_DEFERRED1 && !defined LT_NETHER
#include "/lib/vox/trace.glsl"
// A shadow-map bias can step through the inward-facing surface of a
// neighbouring block. Test only the contact interval, starting on the
// free side of the receiver, before applying the larger map offset.
const float ltContactReach = 0.36;
float ltContactVisibility(vec3 pos,vec3 n,vec3 light){
    vec3 origin=ltVoxOrigin(pos,n);
    // No texel reads on the interior of a face. At most one grid
    // crossing per axis can occur over this sub-block interval.
    if(all(equal(floor(origin),floor(origin+light*ltContactReach))))return 1.0;
    float coverage=ltVoxCoverage(origin);
    if(coverage<=0.0)return 1.0;
    // Match ltVoxWalk's boundary times, including near-zero components
    // and simultaneous crossings. A unit ray cannot cross an axis twice.
    vec3 dir=mix(vec3(-1.0),vec3(1.0),greaterThanEqual(light,vec3(0.0)));
    vec3 invDir=dir*(1.0/max(abs(light),vec3(1e-7)));
    vec3 nextT=(floor(origin)+max(dir,vec3(0.0))-origin)*invDir;
    float t=min(nextT.x,min(nextT.y,nextT.z));
    if(t>=ltContactReach)return 1.0;
    bvec3 lanes=lessThanEqual(nextT,vec3(t));
    uint word;
    if(any(lessThan(mix(nextT,vec3(ltContactReach),lanes),vec3(ltContactReach)))){
        // A missed partial shape can expose a solid in a later cell.
        vec3 face;
        word=ltVoxWalk(origin,light,3,ltContactReach,face,t);
    }else{
        // In the only cell, a miss and a partial hit both keep the map.
        ivec3 cell=ivec3(floor(origin))+ivec3(vec3(lanes)*dir);
        if(any(greaterThanEqual(uvec3(cell),uvec3(textureSize(ltVoxelSampler,0)))))return 1.0;
        word=texelFetch(ltVoxelSampler,cell,0).r;
    }
    uint kind=(word>>24u)&31u;
    // Avoid treating thin geometry, foliage or luminous cells as a
    // full occluder. Keep their original alpha-tested shadow instead.
    bool solid=kind==1u || kind==4u || kind==5u;
    if(!solid)return 1.0;
    return mix(1.0,smoothstep(0.21,ltContactReach,t),coverage);
}
#endif
uniform sampler2DShadow shadowtex0;
const bool shadowHardwareFiltering = true;
const bool shadowtex0Nearest = false;
float ltVisible(vec3 pos,vec3 n,float access) {
#ifdef LT_NETHER
    return 0.0;
#else
#ifdef LT_END
    vec3 light=ltEndAxis();
#else
    vec3 light=normalize(mat3(gbufferModelViewInverse)*shadowLightPosition);
#endif
    float lightDot=clamp(dot(n,light),0.0,1.0);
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
#ifdef LT_DEFERRED1
    if(a>0.0 && lightDot>0.0)a*=ltContactVisibility(pos,n,light);
#endif
    return mix(distant,a,useMap);
#endif
}
#endif
