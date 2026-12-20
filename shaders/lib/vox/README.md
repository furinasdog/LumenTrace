# Voxel tracing

The shadow vertex stage calls `ltVoxelWrite` on terrain with undeformed camera-relative world positions, Iris `at_midBlock`, the block ID, vertex tint, centre atlas UV, normalized block and sky light, and the terrain sampler. This stage writes a 96 × 64 × 96 R32UI grid. Iris clears the 2.25 MiB volume once per frame. No state survives a chunk unload or teleport.

Each cell packs RGB565, two 4-bit light levels, a 5-bit surface ID and a top-slab flag. A single integer maximum picks a complete face sample, giving skylight precedence over block light within one shape. A zero word represents air. Vegetation sprites, glass and water do not occupy a full cell. Slabs and fence posts use additional intersections. The rails approximate a cross and do not encode the exact connections between blocks.

Both queries accept camera-relative positions and normalized directions in world axes. Their RGB results are linear.

- `ltVoxelGI(pos, normal, sun, day, rain)` returns the indirect contribution for a white diffuse receiver. Multiply it by the receiver albedo. Each of the two or four rays crosses up to 16 cell boundaries and travels at most eight blocks. With temporal filtering, successive frames rotate the direction pattern through four phases. Setting the ray count to zero disables this term.
- `ltVoxelReflection(pos, normal, reflectedDir, sun, day, rain)` returns radiance and a blend weight. Use the RGB result where a screen ray missed and retain the environment wherever the weight is zero. Traversal stops after 42 boundaries or 24 blocks and fades near the volume limit.

This is a single diffuse bounce with approximate lighting at the hit. The lightmap represents sky exposure and nearby lamps. Radiance is bounded before integration to suppress isolated bright hits. Reflections can see offscreen terrain present in the shadow pass. Dynamic entities and surfaces outside the volume are not cached.

[Iris image declaration](https://shaders.properties/current/reference/buffers/custom_images/) · [Block offsets](https://shaders.properties/current/reference/attributes/at_midblock/) · [Atlas coordinates](https://shaders.properties/current/reference/attributes/mc_midtexcoord/)
