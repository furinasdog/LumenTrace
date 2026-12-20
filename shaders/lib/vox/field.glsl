#ifndef LT_FIELD
#define LT_FIELD

// Six outgoing diffuse radiances and the source word for each cell.
// Opposite Z halves always belong to different frames. All clients use the
// same face and camera-relative coordinates, including negative world space.
layout(r32ui) uniform uimage3D ltFieldImage;
const ivec3 ltFieldSize=ivec3(48,32,48);
const ivec3 ltFieldOffset=ivec3(24,16,24);
int ltFaceId(vec3 v){
    vec3 a=abs(v);
    return a.x>max(a.y,a.z)?int(v.x>0.0):
           a.y>a.z ? 2+int(v.y>0.0):4+int(v.z>0.0);
}
vec3 ltFaceNormal(int index){
    vec3 n=vec3(0);
    n[index/2]=(index&1)==0?-1.0:1.0;
    return n;
}
bool ltInField(ivec3 c){
    return all(lessThan(uvec3(c),uvec3(ltFieldSize)));
}
ivec3 ltFieldAddress(ivec3 c,int face,int age){
    return c+ivec3(0,face*ltFieldSize.y,((frameCounter+age)&1)*ltFieldSize.z);
}
uint ltFieldRead(ivec3 c,int face,int age){
    return imageLoad(ltFieldImage,ltFieldAddress(c,face,age)).r;
}
vec3 ltUnpackFlux(uint packedFlux){
    vec3 encoded=unpackUnorm4x8(packedFlux).rgb;
    return encoded*encoded*4.0;
}
uint ltPackFlux(vec3 rgb){
    return packUnorm4x8(vec4(sqrt(clamp(rgb*0.25,0.0,1.0)),1.0));
}
vec3 ltSurfaceReturn(vec3 hit,vec3 face,vec3 fallback,float cone){
    ivec3 c=ivec3(floor(hit-face*0.004))-ltFieldOffset;
    if(!ltInField(c))return fallback;
    int side=ltFaceId(face);
    uint stored=ltFieldRead(c,side,0);
    if(stored==0u)return fallback;
    vec3 rgb=ltUnpackFlux(stored);
    // Approximate a specular footprint on the hit plane. Blend only valid,
    // neighbouring faces. The remaining lobe reflects the surrounding sky.
    if(cone>0.04){
        vec3 local=fract(hit)-0.5;
        int u=(side/2+1)%3, v=(side/2+2)%3;
        vec2 factor=abs(vec2(local[u],local[v]))*min(cone,1.0);
        vec3 sum=vec3(0);
        float weight=0.0;
        for(int i=0;i<4;++i){
            ivec3 other=c;
            other[u]+=int(sign(local[u]))*(i&1);
            other[v]+=int(sign(local[v]))*(i>>1);
            if(!ltInField(other))continue;
            uint tap=ltFieldRead(other,side,0);
            if(tap==0u)continue;
            vec2 w=mix(1.0-factor,factor,vec2(i&1,i>>1));
            sum+=ltUnpackFlux(tap)*(w.x*w.y);
            weight+=w.x*w.y;
        }
        rgb=sum/max(0.01,weight);
    }
    vec3 d=min(vec3(c),vec3(ltFieldSize-1-c));
    return mix(fallback,rgb,smoothstep(0.0,3.0,min(d.x,min(d.y,d.z))));
}
#endif
