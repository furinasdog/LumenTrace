#include "/lib/common.glsl"
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_SOLID || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_WATER
in vec4 mc_Entity;
#endif
uniform int blockEntityId;
out vec2 ltTex,ltLevel;
out vec3 ltPos,ltN;
out vec4 ltColor;
flat out int ltId;
void main(){
    gl_Position=ftransform();
    ltPos=(gbufferModelViewInverse*(gl_ModelViewMatrix*gl_Vertex)).xyz;
    ltN=mat3(gbufferModelViewInverse)*(gl_NormalMatrix*gl_Normal);
    ltTex=(gl_TextureMatrix[0]*gl_MultiTexCoord0).xy;
    ltLevel=clamp(((gl_TextureMatrix[1]*gl_MultiTexCoord1).xy-0.03125)*(16.0/15.0),0.0,1.0);
    ltColor=gl_Color;
    ltId=1;
#if defined LT_GBUFFERS_TERRAIN || defined LT_GBUFFERS_TERRAIN_SOLID || defined LT_GBUFFERS_TERRAIN_CUTOUT || defined LT_GBUFFERS_WATER
    ltId=clamp(int(mc_Entity.x)-10000,1,18);
#elif defined LT_GBUFFERS_BLOCK || defined LT_GBUFFERS_BLOCK_TRANSLUCENT
    ltId=clamp(blockEntityId-10000,1,18);
#elif defined LT_GBUFFERS_ENTITIES || defined LT_GBUFFERS_ENTITIES_GLOWING
    ltId=20;
#elif defined LT_GBUFFERS_HAND || defined LT_GBUFFERS_HAND_WATER
    ltId=21;
#elif defined LT_GBUFFERS_SPIDEREYES
    ltId=22;
#endif
}
