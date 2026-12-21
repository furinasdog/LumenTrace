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
void main(){
#ifdef LT_GBUFFERS_BASIC
    vec4 texel=ltColor;
#else
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_CUTOUT
    // Increase the mip footprint only on fine leaf cutouts.
    vec4 texel=texture(gtexture,ltTex,ltId==3 ? 0.48:0.0)*ltColor;
#else
    vec4 texel=texture(gtexture,ltTex)*ltColor;
#endif
#endif
    float coverage=texel.a;
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_CUTOUT
    coverage/=max(ltColor.a,0.01);
#endif
    if(coverage<max(alphaTestRef,0.08))discard;
    vec3 n=dot(ltN,ltN)>0.1?normalize(ltN):normalize(cross(dFdx(ltPos),dFdy(ltPos))+vec3(0.0,1e-7,0.0));
    if(!gl_FrontFacing)n=-n;
    vec2 light=ltLevel;
    float ao=1.0;
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_TERRAIN_SOLID
    ao=mix(0.55,1.0,ltColor.a);
#elif defined LT_GBUFFERS_ENTITIES || defined LT_GBUFFERS_ENTITIES_GLOWING
    texel.rgb=mix(texel.rgb,entityColor.rgb,entityColor.a);
#elif defined LT_GBUFFERS_HAND
    light.y=max(light.y,float(eyeBrightnessSmooth.y)/240.0);
#endif
    vec2 spec=vec2(0.0);
#if !defined LT_GBUFFERS_BASIC && !defined LT_GBUFFERS_TEXTURED
    spec=texture(specular,ltTex).rg;
#endif
    pigment=vec4(texel.rgb,float(ltId)/255.0);
    frameData=vec4(ltPackNormal(n),light);
    materialData=vec4(length(ltPos-ltEye()),ao,spec);
}
