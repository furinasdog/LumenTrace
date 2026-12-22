#ifndef LT_PROBES
#define LT_PROBES
uniform sampler2D colortex1;
// One probe per 2x2 tile. Integrate six local horizons, separately from
// long-range voxel rays. Distances come from the radial G-buffer, not view Z.
float ltScreenProbe(ivec2 pixel, vec3 p, vec3 n, float range, float day,
                    out vec3 nearby) {
    nearby=vec3(0);
    if(range>18.0 || (LT_CONTACT<=0.0 && LT_INDIRECT<=0.0))return 0.0;
    ivec2 size=textureSize(colortex3,0);
    vec3 view=mat3(gbufferModelView)*(p-ltEye());
    vec2 texel=2.0/vec2(size)/vec2(gbufferProjection[0].x,gbufferProjection[1].y);
    float z=max(0.02,-view.z);
    vec3 viewN=mat3(gbufferModelView)*n;
    float px=min(1.0/(z*texel.y),400.0);
    float bias=0.0016+0.00085*range;
    // Use the same directions on adjacent tiles. Orbit around the probe
    // over eight frames instead of baking a checkerboard into flat walls.
#ifdef LT_TEMPORAL
    int index=((frameCounter>>1)+3*(frameCounter&1))&7;
#else
    const int index=0;
#endif
    float angle=float(index)*0.1308997;
    vec2 dir=vec2(cos(angle),sin(angle));
    float occ=0.0;
    for(int i=0;i<6;i++){
        float horizon=0.0;
        float scale=0.83+0.12*float((i+index)%4);
        for(int j=0;j<3;j++){
            float span=j==0?0.059:(j==1?0.215:0.63);
            ivec2 delta=ivec2(round(dir*max(2.0,scale*span*px)));
            ivec2 tap=pixel+delta;
            if(any(greaterThanEqual(uvec2(tap),uvec2(size))))continue;
            float d=texelFetch(colortex3,tap,0).r;
            if(d<=0.0 || abs(d-range)>1.18)continue;
            vec3 ray=normalize(view+vec3(texel*vec2(delta)*z,0.0));
            vec3 v=ray*d-view;
            float d2=dot(v,v);
            float inv=inversesqrt(max(1e-7,d2));
            float signal=clamp((dot(v,viewN)-bias)*inv-0.042,0.0,1.0);
            float visibility=signal*(1.0-smoothstep(0.04,1.29,d2));
            if(visibility<=horizon)continue;
            // Replace part of the missed near field with actual visible
            // material colour. Only newly covered solid angle contributes.
            if(visibility>0.065 && LT_INDIRECT>0.0){
                vec4 lm=texelFetch(colortex2,tap,0);
                vec3 worldNormal=ltNormal(lm.xy);
                vec3 other=mat3(gbufferModelView)*worldNormal;
                float facing=max(dot(-v*inv,other),0.0);
                vec3 texelColor=texelFetch(colortex1,tap,0).rgb;
                // Gather diffuse illumination alone. The voxel cache
                // already traces the directional term at its hit point.
                vec3 source=ltAmbientField(worldNormal.y,lm.w,day,ltRain());
                source+=ltLampField(lm.z,0.0);
                nearby+=texelColor*texelColor*source*facing*(visibility-horizon);
            }
            horizon=visibility;
        }
        occ+=horizon;
        dir=mat2(0.5,0.8660254,-0.8660254,0.5)*dir;
    }
    float fade=ltProbeSupport(range);
    nearby*=fade/6.0;
    return clamp(occ*(fade/6.0),0.0,1.0);
}
#endif
