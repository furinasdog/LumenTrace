#ifndef LT_RELIEF
#define LT_RELIEF

uniform sampler2D normals;
flat in vec4 ltSprite;

// Basis follows the two directions of increasing sprite coordinates, including
// mirrored or rotated quads. It is independent of the camera's projection.
mat3 ltSurfaceBasis(vec3 n,vec3 dx,vec3 dy,vec2 du,vec2 dv){
    vec3 t=dx*dv.y-dy*du.y;
    t-=dot(t,n)*n;
    float det=du.x*dv.y-du.y*dv.x;
    if(abs(det)<1e-16 || dot(t,t)<1e-30)return mat3(0.0);
    t=normalize(t)*sign(det);
    vec3 b=cross(n,t);
    b*=sign(dot(b,(dy*du.x-dx*dv.x)*sign(det)));
    return mat3(t,b,n);
}

// A cutout overlay keeps the original coverage. Avoid pulling a different
// pigment from underneath it. Compare chromaticity so neutral ridges,
// brushed highlights and dark grooves can still move with the height map.
bool ltSamePigment(vec3 base,vec3 shifted){
    float a=max(base.r,max(base.g,base.b));
    float b=max(shifted.r,max(shifted.g,shifted.b));
    vec3 delta=abs(base*b-shifted*a);
    return max(delta.r,max(delta.g,delta.b))<=0.28*max(a*b,0.004);
}

// Two height evaluations, with an offset limit at grazing angles. Fade
// inside each face before reaching its boundary, including cropped UVs.
// A missing map or an opaque alpha of 1 has zero displacement.
vec2 ltHeightUV(vec2 uv,vec3 view,vec4 map,float weight,float lod,vec2 du,vec2 dv){
    if(weight<=0.0 || map.a>=0.999 || map.a<=0.0 || view.z<=0.05)return uv;
    vec2 size=ltSprite.zw;
    // The coarser of the two trilinear levels determines the safe inset.
    float inset=0.5*exp2(ceil(max(lod,0.0)));
    vec2 margin=size-abs(uv-ltSprite.xy)-inset/vec2(textureSize(gtexture,0));
    if(any(lessThanEqual(margin,vec2(0.0))))return uv;
    vec2 slope=-view.xy/max(view.z,0.42)*size*(0.105*weight);
    float depth=min(1.0-map.a,0.55);
    vec2 predictor=uv+clamp(slope*depth,-margin,margin);
    float other=1.0-textureGrad(normals,predictor,du,dv).a;
    vec2 offset=slope*min(0.55,0.5*(depth+other));
    vec2 ratio=abs(offset)/margin;
    return uv+offset*(1.0-smoothstep(0.4,1.0,max(ratio.x,ratio.y)));
}

// The blue channel is visibility, not normal Z. Keep a conservative
// slope on rough surfaces, leaving grazing details to polished materials.
void ltReliefNormal(mat3 basis,vec4 map,float smoothness,float weight,inout vec3 n,inout float ao){
    vec2 xy=map.rg*2.0-1.0;
    float r2=dot(xy,xy);
    if(weight<=0.0 || r2>1.08)return;
    ao*=mix(1.0,map.b,0.83*weight);
    if(r2<0.00005 || LT_NORMAL_STRENGTH<=0.0)return;
    float gain=mix(0.28,0.78,smoothstep(0.36,0.72,smoothness))*weight*LT_NORMAL_STRENGTH;
    vec3 local=normalize(vec3(xy*gain,max(0.42,sqrt(max(0.0,1.0-r2)))));
    // colortex3 is half float. Integer pairs identify a geometric axis
    // for shadow bias without losing the fractional AO or the specular map.
    vec3 a=abs(n);
    if(max(a.x,max(a.y,a.z))>0.9999){
        float axis=a.x>0.9999 ? 0.0:(a.y>0.9999 ? 1.0:2.0);
        ao+=2.0*(1.0+axis);
    }
    n=normalize(basis*local);
}
#endif
