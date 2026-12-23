#include "/lib/common.glsl"
uniform sampler2D gtexture;
uniform sampler2D specular;
uniform vec4 entityColor;
uniform float alphaTestRef;
in vec2 ltTex,ltLevel;
in vec3 ltPos,ltN;
in vec4 ltColor;
flat in int ltId;
/* RENDERTARGETS: 1,2,3 */
layout(location=0) out vec4 pigment;
layout(location=1) out vec4 frameData;
layout(location=2) out vec4 materialData;
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_TERRAIN_SOLID
#define LT_MAPPED_TERRAIN
#include "/lib/relief.glsl"
#endif
void main(){
    vec3 n=dot(ltN,ltN)>0.1?normalize(ltN):normalize(cross(dFdx(ltPos),dFdy(ltPos))+vec3(0.0,1e-7,0.0));
    if(!gl_FrontFacing)n=-n;
    vec2 spec=vec2(0.0);
#ifdef LT_GBUFFERS_BASIC
    vec4 texel=ltColor;
#else
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_TERRAIN_SOLID
    // The sprite atlas has independent mips. Blend towards a wider
    // footprint in texture space without crossing depth edges or altering
    // cutout coverage. Keep vertical faces, foliage and hardware crisp.
    float ground=(ltId==1||ltId==4||ltId==5) ? smoothstep(0.55,0.95,ltN.y)*LT_GROUND_FILTER:0.0;
    vec4 texel=texture(gtexture,ltTex,ltId==3 ? 0.48:0.36*ground);
    float lod=textureQueryLod(gtexture,ltTex).x;
    vec2 du=dFdx(ltTex),dv=dFdy(ltTex);
    // Preserve quad derivatives before rejecting cutouts. Displacement
    // changes RGB only, so the original alpha decides coverage.
    vec3 dx=dFdx(ltPos),dy=dFdy(ltPos);
    float coverage=texel.a*ltColor.a;
#ifndef LT_GBUFFERS_TERRAIN_SOLID
    coverage/=max(ltColor.a,0.01);
#endif
    if(coverage<max(alphaTestRef,0.08))discard;
    float distanceToEye=length(ltPos-ltEye());
    float relief=1.0-smoothstep(10.0,36.0,distanceToEye);
    if(ltId==2 || ltId==3 || ltId==14 || texel.a<0.99)relief=0.0;
    mat3 basis=mat3(0.0);
    if(relief>0.0){
        basis=ltSurfaceBasis(n,dx,dy,du,dv);
        if(dot(basis[1],basis[1])<0.5)relief=0.0;
    }
    vec2 uv=ltTex;
    vec4 map=vec4(0.5,0.5,1.0,1.0);
    if(relief>0.0){
        map=textureGrad(normals,uv,du,dv);
        if(LT_PARALLAX>0.0 && distanceToEye<12.0 && lod<1.5 && map.a>0.0 && map.a<0.999){
            vec3 view=transpose(basis)*(ltEye()-ltPos)/max(0.001,distanceToEye);
            float heightWeight=(1.0-smoothstep(4.0,12.0,distanceToEye))*(1.0-smoothstep(0.0,1.5,lod));
            uv=ltHeightUV(ltTex,view,map,heightWeight*LT_PARALLAX,lod,du,dv);
            if(any(notEqual(uv,ltTex))){
                vec4 shifted=textureGrad(gtexture,uv,du,dv);
                if(shifted.a>=0.99 && ltSamePigment(texel.rgb,shifted.rgb)){
                    texel.rgb=shifted.rgb;
                    map=textureGrad(normals,uv,du,dv);
                }else uv=ltTex;
            }
        }
    }
    vec4 surface=textureGrad(specular,uv,du,dv);
    spec=surface.rg;
    // Magnified atlas pixels need no extra low-pass tap. Retain the
    // full distant filter where the footprint covers multiple texels.
    ground*=smoothstep(0.0,1.0,lod);
    if(ground>0.0){
        vec4 coarse=textureLod(gtexture,uv,max(1.0,lod+0.78));
        float weight=0.43*ground*smoothstep(0.85,1.0,coarse.a);
        texel.rgb=mix(texel.rgb,coarse.rgb,weight);
    }
    texel*=ltColor;
#else
    vec4 texel=texture(gtexture,ltTex)*ltColor;
#endif
#endif
#ifndef LT_MAPPED_TERRAIN
    if(texel.a<max(alphaTestRef,0.08))discard;
    float distanceToEye=length(ltPos-ltEye());
#endif
    vec2 light=ltLevel;
    float ao=1.0;
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_TERRAIN_SOLID
    ao=mix(0.55,1.0,ltColor.a);
    if(relief>0.0)ltReliefNormal(basis,map,spec.r,relief,n,ao);
    // LabPBR emitter mask occupies the unused gloss slot on luminous
    // texels only. Leave unlit trim and absent maps on the usual path.
    if((ltId==11 || ltId==12 || ltId==13 || ltId==15)
        && surface.a>0.0 && surface.a<254.5/255.0)
        spec=vec2(-surface.a*(255.0/254.0),0.0);
#elif defined LT_GBUFFERS_ENTITIES || defined LT_GBUFFERS_ENTITIES_GLOWING
    texel.rgb=mix(texel.rgb,entityColor.rgb,entityColor.a);
#elif defined LT_GBUFFERS_HAND
    light.y=max(light.y,float(eyeBrightnessSmooth.y)/240.0);
#endif
#if !defined LT_MAPPED_TERRAIN && !defined LT_GBUFFERS_BASIC && !defined LT_GBUFFERS_TEXTURED
    spec=texture(specular,ltTex).rg;
#endif
    pigment=vec4(texel.rgb,float(ltId)/255.0);
    frameData=vec4(ltPackNormal(n),light);
    materialData=vec4(distanceToEye,ao,spec);
}
