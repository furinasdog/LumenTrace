#ifndef LT_VOX_WRITE
#define LT_VOX_WRITE

// 96 x 64 x 96 R32UI, cleared by Iris before shadow rendering.
// Bit fields (low to high): RGB565, lamp 4, sky 4, material 5, shape flag 1.
// A block can submit several quads. Max chooses one complete sample, favouring
// exposed faces, so changing draw order cannot combine unrelated colours.
layout(r32ui) uniform uimage3D ltVoxelImage;
layout(r32ui) uniform uimage3D ltPointImage;

void ltVoxelWrite(vec3 pos, vec4 midBlock, int id, vec3 tint, vec2 atlasUV,
                  vec2 lm, sampler2D atlas) {
    // Thin plants and transparent interfaces don't close a cubic metre of air.
    if (id == 2 || id == 9 || id == 10) return;
    ivec3 dims = imageSize(ltVoxelImage);
    vec3 center = pos + fract(cameraPosition) + midBlock.xyz * (1.0 / 64.0);
    ivec3 cell = ivec3(floor(center)) + dims / 2;
    if (any(greaterThanEqual(uvec3(cell), uvec3(dims)))) return;

    // Sample a coarse footprint within the atlas sprite. The centre of a
    // quad is stable across all four shadow vertices, even on animated water.
    vec3 colour = textureLod(atlas, atlasUV, 2.0).rgb * tint;
    uvec3 rgb = uvec3(clamp(colour, 0.0, 1.0) * vec3(31, 63, 31) + 0.5);
    uvec2 levels = uvec2(clamp(lm, 0.0, 1.0) * 15.0 + 0.5);
    uint kind = (id > 0 && id <= 31) ? uint(id) : 1u;
    // Fire shares a cutout pass. Keep the cool spectrum of soul fire in
    // the light list. Bit 29 denotes a permeable cell for these emitters.
    if (id == 14 && colour.b > colour.r) kind = 15u;
    // For a top slab only its upper edge is above the block midpoint.
    uint shape = uint(id == 14 || (id == 16 && midBlock.y < -1.0));
    uint word = rgb.b | (rgb.g << 5u) | (rgb.r << 11u)
              | (levels.x << 16u) | (levels.y << 20u)
              | (kind << 24u) | (shape << 29u);
    imageAtomicMax(ltVoxelImage, cell, word);
    if (LT_POINT_LIGHTS>0.0 && ltPointEmitter(kind)) {
        ivec3 offset=cell%3;
        int bit=offset.x+3*offset.y+9*offset.z;
        imageAtomicOr(ltPointImage,cell/3,1u<<uint(bit));
    }
}
#endif
