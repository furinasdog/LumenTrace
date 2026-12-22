#ifndef LT_POINTS
#define LT_POINTS
// One bit per emitter in each 3 x 3 x 3 tile. Use the fine grid for
// spectrum and visibility. Never count the light's own cell as a blocker.
uniform usampler3D ltPointSampler;

vec3 ltPointLight(vec3 p, vec3 normal, float block, float day, float sky,
                  out float share) {
    share=0.0;
    vec3 origin=ltVoxOrigin(p,normal);
    float gain=ltVoxCoverage(origin)*smoothstep(0.47,0.72,block);
    if (gain<=0.0) return vec3(0.0);
    ivec3 tile=ivec3(floor(origin/3.0));
    ivec3 dims=textureSize(ltPointSampler,0);
    // Rank before tracing. Grid tiles move when the camera crosses a
    // block boundary, so enumeration order cannot determine the winners.
    const int budget=8;
    vec4 lights[budget];
    float importance[budget];
    int count=0;
    for (int i=0;i<27;++i) {
        ivec3 key=tile+ivec3(i%3,(i/3)%3,i/9)-1;
        if (any(greaterThanEqual(uvec3(key),uvec3(dims)))) continue;
        uint mask=texelFetch(ltPointSampler,key,0).r;
        while(mask!=0u) {
            int b=findLSB(mask);
            mask &= mask-1u;
            ivec3 cell=key*3+ivec3(b%3,(b/3)%3,b/9);
            uint kind=(texelFetch(ltVoxelSampler,cell,0).r>>24u)&31u;
            if(!ltPointEmitter(kind))continue;
            vec3 delta=vec3(cell)+ltPointOffset(kind)-origin;
            float d2=dot(delta,delta);
            float cosine=dot(normal,delta);
            if (d2>=8.41 || cosine<=0.0 || d2<0.002) continue;
            float edge=1.0-d2/8.41;
            float score=cosine*inversesqrt(d2)*edge*edge/(0.24+d2);
            int slot=count;
            if(count==budget){
                slot=0;
                for(int j=1;j<budget;j++)
                    if(importance[j]<importance[slot])slot=j;
                if(score<=importance[slot])continue;
            }else ++count;
            lights[slot]=vec4(delta,float(kind));
            importance[slot]=score;
        }
    }
    vec3 energy=vec3(0.0);
    for(int j=0;j<count;++j){
        vec3 delta=lights[j].xyz;
        uint kind=uint(lights[j].w);
        float r=length(delta);
        vec3 dir=delta/r;
        vec3 extent=vec3(0.5);
        if(kind==11u)extent.y=dir.y>0.0 ? 0.40:0.60;
        vec3 toSide=extent/max(abs(dir),vec3(1e-5));
        float reach=r-min(toSide.x,min(toSide.y,toSide.z))-0.003;
        vec3 face;
        float t;
        if(reach>0.0 && ltVoxWalk(origin,dir,7,reach,face,t)!=0u)continue;
        energy+=ltEmitterTint(kind)*importance[j];
    }
    float adaptation=1.0-0.74*day*smoothstep(0.72,1.0,sky);
#ifdef LT_OVERWORLD
    // A hard handoff from scalar fill to directional light can darken
    // the wall as a lamp enters view. Replace only energy actually traced,
    // leaving a narrow warm pool around an unobstructed source.
    vec3 point=(0.164*LT_POINT_LIGHTS*gain*adaptation)*energy/(1.0+0.22*dot(energy,ltLuma));
    float resolved=dot(point,ltLuma);
    share=resolved/(0.15+resolved);
    return point;
#else
    float peak=max(energy.r,max(energy.g,energy.b));
    share=min(1.0,LT_POINT_LIGHTS)*gain*smoothstep(0.0,0.14,peak);
    return (0.148*LT_POINT_LIGHTS*gain*adaptation)*energy/(1.0+0.12*dot(energy,ltLuma));
#endif
}
#endif
