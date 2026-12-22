#include "/lib/common.glsl"
#include "/lib/wind.glsl"
uniform mat4 shadowModelViewInverse;
uniform sampler2D gtexture;
#ifndef LT_BLOCK_SHADOWS
uniform int blockEntityId;
#endif
#ifdef MC_RENDER_STAGE_ENTITIES
uniform int renderStage;
#endif
in vec4 mc_Entity;
in vec4 at_midBlock;
in vec2 mc_midTexCoord;
out vec2 ltTex;
flat out int ltId;
#include "/lib/vox/write.glsl"
void main(){
    vec4 lightSpace=gl_ModelViewMatrix*gl_Vertex;
    vec3 pos=(shadowModelViewInverse*lightSpace).xyz;
    ltId=int(mc_Entity.x)-10000;
#ifndef LT_BLOCK_SHADOWS
    // Iris can still submit luminous block entities in the reduced pass.
    // Their material may be supplied as a uniform instead of a vertex ID.
    int emitterId=blockEntityId-10000;
    if ((ltId<1 || ltId>19) && ltPointEmitter(uint(emitterId))) ltId=emitterId;
#endif
    vec2 lm=clamp(((gl_TextureMatrix[1]*gl_MultiTexCoord1).xy-0.03125)*(16.0/15.0),0.0,1.0);
    ltTex=(gl_TextureMatrix[0]*gl_MultiTexCoord0).xy;
    // Dynamic meshes have no block centre. They still rasterize into
    // the depth map, but must not turn into opaque one-block reflectors.
    bool blockSample = (ltId >= 1 && ltId <= 19) || mc_Entity.x == 0.0 || mc_Entity.x == -1.0;
#ifdef MC_RENDER_STAGE_ENTITIES
    blockSample = blockSample && renderStage != MC_RENDER_STAGE_ENTITIES;
#endif
    if (blockSample)
        ltVoxelWrite(pos, at_midBlock, max(1,ltId), gl_Color.rgb, mc_midTexCoord.xy, lm, gtexture);
#ifdef LT_OVERWORLD
    // Keep voxel occupancy fixed and animate only the shadow silhouette.
    if(ltId==3)lightSpace.xyz+=mat3(shadowModelView)*ltLeafWind(pos);
#endif
#ifdef LT_END
    gl_Position=vec4(ltEndShadow(pos),1.0);
#else
    gl_Position=gl_ProjectionMatrix*lightSpace;
#endif
    gl_Position.xyz=ltWarp(gl_Position.xyz);
}
