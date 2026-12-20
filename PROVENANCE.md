# LumenTrace 0.3 source and licensing

The 0.3 renderer is a standalone Iris implementation. Its passes, block map, Voxy callbacks, voxel transport, water and post-processing do not apply patches to an upstream pack. Builds read files from the current checkout only. No third-party shader archives, reference captures, instance data or texture assets are distributed.

The End sky adapts the LumenTrace project's own 0.2.17 orbital and black-hole math. The MIT notice for earlier contributions accompanies the source and the shader archive. The 0.3 distribution is licensed under GPL-3.0-only.

The 0.2.17 history describes a separate overlay targeting Photon. The licensing of that historical version and its upstream dependencies is unchanged. IterationRP is used solely as a visual and benchmark reference outside this repository.

Iris and Voxy names identify interfaces provided by the user's runtime. The rendering code uses a fitted filmic curve, a regular-grid DDA traversal, geometric optics approximations and procedural noise.

The [Lumen performance guide](https://dev.epicgames.com/documentation/unreal-engine/lumen-performance-guide-for-unreal-engine?lang=en-US) informed the separation of cached surface lighting and screen probes. LumenTrace uses its own bounded voxel grids, per-face feedback and short depth gathers in GLSL. No Unreal Engine source or assets are included.
