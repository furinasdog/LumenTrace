#include "/lib/common.glsl"
uniform mat4 shadowModelViewInverse;
out vec2 ltTex;
flat out int ltId;

#ifdef LT_SHADOW_BLOCK
uniform int blockEntityId;
uniform sampler2D gtexture;
in vec4 at_midBlock;
in vec2 mc_midTexCoord;
#include "/lib/vox/write.glsl"
#endif

// Entity, glyph and beam meshes only need the projected silhouette.
// The separate block program also receives light-only submissions when
// full block shadows are disabled. Only mapped emitters can inject light.
void main() {
    vec4 lightSpace = gl_ModelViewMatrix * gl_Vertex;
    ltTex = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    ltId = 1;
#if defined LT_END || defined LT_SHADOW_BLOCK
    vec3 pos = (shadowModelViewInverse * lightSpace).xyz;
#endif
#ifdef LT_SHADOW_BLOCK
    int material = blockEntityId - 10000;
    if (ltPointEmitter(uint(material))) {
        ltId = material;
        vec2 lm = clamp(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 0.03125)
                        * (16.0 / 15.0), 0.0, 1.0);
        ltVoxelWrite(pos, at_midBlock, ltId, gl_Color.rgb, mc_midTexCoord.xy, lm, gtexture);
    }
#endif
#ifdef LT_END
    gl_Position = vec4(ltEndShadow(pos), 1.0);
#else
    gl_Position = gl_ProjectionMatrix * lightSpace;
#endif
    gl_Position.xyz = ltWarp(gl_Position.xyz);
}
