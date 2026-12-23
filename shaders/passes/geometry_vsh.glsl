#include "/lib/common.glsl"
#include "/lib/wind.glsl"
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_SOLID || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_WATER
in vec4 mc_Entity;
#endif
uniform int blockEntityId;
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_TERRAIN_SOLID
in vec2 mc_midTexCoord;
flat out vec4 ltSprite;
#endif
out vec2 ltTex,ltLevel;
out vec3 ltPos,ltN;
out vec4 ltColor;
flat out int ltId;
#ifdef LT_GBUFFERS_WATER
out float ltNativeClipZ;
#endif
// Unmapped block entities may carry runtime IDs outside the pack range.
// Never saturate them to the last entry, which may be emissive.
int ltBlockMaterial(int raw){
    return raw>=10001 && raw<=10019 ? raw-10000 : 1;
}
void main(){
    gl_Position=ftransform();
    ltPos=(gbufferModelViewInverse*(gl_ModelViewMatrix*gl_Vertex)).xyz;
    ltN=mat3(gbufferModelViewInverse)*(gl_NormalMatrix*gl_Normal);
    ltTex=(gl_TextureMatrix[0]*gl_MultiTexCoord0).xy;
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_TERRAIN_SOLID
    ltSprite=vec4(mc_midTexCoord,abs(ltTex-mc_midTexCoord));
#endif
    ltLevel=clamp(((gl_TextureMatrix[1]*gl_MultiTexCoord1).xy-0.03125)*(16.0/15.0),0.0,1.0);
    ltColor=gl_Color;
    ltId=1;
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_SOLID || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_WATER
    ltId=ltBlockMaterial(int(mc_Entity.x));
#ifdef LT_GBUFFERS_WATER
    // When the eye skims a water plane the normal near clip cuts out a
    // horizontal band. Compress only the clipping interval of the water
    // surface. Keep original clip Z for the actual fragment depth test.
    ltNativeClipZ=gl_Position.z;
    if(ltId==10 && abs(ltPos.y-ltEye().y)<2.0*near)
        gl_Position.z=mix(gl_Position.w,gl_Position.z,0.00390625);
#endif
#ifdef LT_OVERWORLD
    if(ltId==3){
        vec3 shift=ltLeafWind(ltPos);
        ltPos+=shift;
        gl_Position+=gl_ProjectionMatrix*vec4(mat3(gbufferModelView)*shift,0.0);
    }
#endif
#elif defined LT_GBUFFERS_BLOCK || defined LT_GBUFFERS_BLOCK_TRANSLUCENT
    ltId=ltBlockMaterial(blockEntityId);
#elif defined LT_GBUFFERS_ENTITIES || defined LT_GBUFFERS_ENTITIES_GLOWING
    ltId=20;
#elif defined LT_GBUFFERS_HAND || defined LT_GBUFFERS_HAND_WATER
    ltId=21;
#elif defined LT_GBUFFERS_SPIDEREYES
    ltId=22;
#endif
}
