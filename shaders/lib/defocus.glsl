#ifndef LT_DEFOCUS
#define LT_DEFOCUS

// The resolve buffer contains radial range in blocks (zero for the sky).
// Convert back to depth along the optical axis. A flat wall must stay in
// focus even at the lateral edges of a wide-angle view.
float ltDioptres(float range, vec2 uv) {
    vec4 p=gbufferProjectionInverse*vec4(uv*2.0-1.0,0.0,1.0);
    vec3 view=p.xyz-ltViewOffset()*p.w;
    float axial=abs(view.z)*inversesqrt(max(dot(view,view),1e-8));
    return range>0.0 ? 1.0/max(range*axial,0.35) : 0.0;
}

vec3 ltDefocus(vec2 uv,vec4 center,float focus) {
    float depth=ltDioptres(center.a,uv);
    float scale=LT_APERTURE*viewHeight*0.0050;
    float signedRadius=(depth-focus)*scale;
    float radius=min(5.5*viewHeight/1080.0,abs(signedRadius));
    // Hand depth comes from a different projection. Never turn a held
    // item into a foreground smear or let it drive the focus plane.
    if(radius<0.55 || (center.a<2.0 && int(textureLod(colortex1,uv,0.0).a*255.0+0.5)==21))
        return center.rgb;
    vec2 px=1.0/vec2(viewWidth,viewHeight);
    // Prefilter only wide discs, using the unfiltered depth for the
    // visibility decision. Discard large depth disagreement within a mip.
    float lod=clamp(log2(radius*0.58),0.0,1.55);
    vec3 sum=center.rgb;
    float total=1.0;
    vec2 axis=vec2(1.0,0.0);
    // Deterministic disc. Reject taps on the other side of an in-focus
    // silhouette before integrating HDR, with no temporal jitter.
    for(int i=0;i<8;i++){
        vec2 delta=axis*sqrt((float(i)+0.5)/8.0);
        vec2 q=clamp(uv+delta*radius*px,0.5*px,1.0-0.5*px);
        vec4 tap=textureLod(colortex5,q,0.0);
        float other=(ltDioptres(tap.a,q)-focus)*scale;
        float w=1.0-smoothstep(0.65,1.8+0.42*radius,abs(other-signedRadius));
        w*=smoothstep(0.05,0.55,sign(signedRadius)*other);
        if(lod>0.0){
            vec4 filtered=textureLod(colortex5,q,lod);
            float relative=abs(filtered.w-tap.w)/max(0.25,tap.w);
            tap.rgb=mix(filtered.rgb,tap.rgb,smoothstep(0.03,0.22,relative));
        }
        sum+=tap.rgb*w;
        total+=w;
        axis=mat2(-0.737369,0.675490,-0.675490,-0.737369)*axis;
    }
    return mix(center.rgb,sum/total,smoothstep(0.55,1.35,radius));
}
#endif
