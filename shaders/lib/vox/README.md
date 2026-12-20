# Voxel tracing

The shadow vertex stage calls `ltVoxelWrite` on terrain with undeformed camera-relative world positions, Iris `at_midBlock`, the block ID, vertex tint, centre atlas UV, normalized block and sky light, and the terrain sampler. This stage writes a 96 × 64 × 96 R32UI grid. Iris clears the 2.25 MiB volume once per frame. No state survives a chunk unload or teleport.

Each cell packs RGB565, two 4-bit light levels, a 5-bit surface ID and a top-slab flag. A single integer maximum picks a complete face sample, giving skylight precedence over block light within one shape. A zero word represents air. Vegetation sprites, glass and water do not occupy a full cell. Slabs and fence posts use additional intersections. The rails approximate a cross and do not encode the exact connections between blocks.

## Surface lighting

The 32 × 22 × 32 emitter index stores a bit per cell in each 3 × 3 × 3 tile. A receiver visits adjacent tiles, ranks candidate point lights within 2.9 blocks by cosine and attenuated intensity, and traces segments to at most eight. The index is rebuilt in the same pass as the geometry.

Each dimension runs `deferred.csh` before its half-resolution gather. A 48 × 32 × 48 region stores six outgoing diffuse radiances per cell plus the source word. The six faces and the word occupy seven Y slices per cell row. Two Z banks in a 48 × 224 × 96 R32UI image hold consecutive frames. A valid face has a nonzero high byte. The square-root RGB encoding has range 0–4.

The compute pass computes direct illumination for exposed faces. It traces one short ray up to five blocks for diffuse feedback, translating into the previous grid and checking the source words at both ends. Current-frame writes are disjoint from previous-frame reads. Direct lighting is recomputed every frame. Empty cells invalidate every face. Glossy hits interpolate only valid coplanar neighbours and blend towards the single-hit result at the cache boundary.

## Reconstruction

- `ltVoxelGI` integrates two or four hemispherical samples, up to 16 crossings and eight blocks per ray. When temporal filtering is enabled, the directions vary by frame and probe. A zero ray count removes this term.
- `ltScreenProbe` samples six directions at three distances per half-resolution pixel. It gathers local occlusion and a short-range colour return. Historical flux and visibility require matching depth and normal. A depth-aware quadratic filter reconstructs lighting before applying the material.
- `ltVoxelReflection` traverses up to 42 boundaries and 24 blocks. The result fades near the domain boundary. Dynamic entities and surfaces outside the volume are not fully represented.

[Iris image declaration](https://shaders.properties/current/reference/buffers/custom_images/) · [Block offsets](https://shaders.properties/current/reference/attributes/at_midblock/) · [Atlas coordinates](https://shaders.properties/current/reference/attributes/mc_midtexcoord/)
