# LumenTrace 0.3 source and licensing

The 0.3 renderer is a standalone Iris implementation. Its passes, block map, Voxy callbacks, voxel transport, water and post-processing do not apply patches to an upstream pack. Builds read files from the current checkout only. No third-party shader archives, reference captures, instance data or texture assets are distributed.

The End sky adapts the LumenTrace project's own 0.2.17 orbital and black-hole math. The MIT notice for earlier contributions accompanies the source and the shader archive. The 0.3 distribution is licensed under GPL-3.0-only.

The 0.2.17 history describes a separate overlay targeting Photon. The licensing of that historical version and its upstream dependencies is unchanged. IterationRP is used solely as a visual and benchmark reference outside this repository.

Iris and Voxy names identify interfaces provided by the user's runtime. The rendering code uses a fitted filmic curve, a regular-grid DDA traversal, geometric optics approximations and procedural noise.

The [Lumen performance guide](https://dev.epicgames.com/documentation/unreal-engine/lumen-performance-guide-for-unreal-engine?lang=en-US) informed the separation of cached surface lighting and screen probes. LumenTrace uses its own bounded voxel grids, per-face feedback and short depth gathers in GLSL. No Unreal Engine source or assets are included.

## Atmospheric scattering

The relative Rayleigh and Cornette–Shanks angular terms in ltSkyPhase in
shaders/lib/sky.glsl adapt Eric Bruneton's [phase functions](https://ebruneton.github.io/precomputed_atmospheric_scattering/atmosphere/functions.glsl.html)
from [precomputed_atmospheric_scattering](https://github.com/ebruneton/precomputed_atmospheric_scattering/blob/master/atmosphere/functions.glsl)
(Git blob ba8a2fc55afa0f47c31153a8481b221195ac8f90, copyright 2017 Eric Bruneton).
The [BSD-3-Clause notice](LICENSE.Bruneton) is included with the source and packaged shader.
We normalize against isotropic scattering, use a fixed anisotropy and calculate a
short analytic air column in the shader. No upstream precomputed tables are used.

## Diffuse illumination

The hemisphere integration in [three.js](https://github.com/mrdoob/three.js/blob/dev/src/renderers/shaders/ShaderChunk/lights_pars_begin.glsl.js)
(MIT, blob cc8d78cc6aea58a118af86e6642a2bebca0924bf) and the treatment of overlapping
occlusion in [Filament](https://github.com/google/filament/blob/main/shaders/src/surface_light_indirect.fs)
(Apache-2.0, blob 55fd67a7035f408e23928b8333a3aa2600a9a45f) informed the lighting model.
LumenTrace implements the math directly in its own scene, voxel and screen-probe passes.
No three.js or Filament source files are bundled.

## Camera

The signed circle of confusion and foreground/background separation use concepts
described in [AMD FidelityFX Depth of Field](https://gpuopen.com/manuals/fidelityfx_sdk/techniques/depth-of-field/).
Different rates for increasing and decreasing exposure follow the discussion of
[eye adaptation in Unreal Engine](https://dev.epicgames.com/documentation/en-us/unreal-engine/auto-exposure-in-unreal-engine).
The meter, focus estimator and disc filter are independent GLSL implementations.
IterationRP was used for visual comparisons only. No external camera code or
reference captures are included in the shader pack.

## Material maps

The [LabPBR specification](https://shaderlabs.org/wiki/LabPBR_Material_Standard)
informed the terrain channel layout. The bounded height offset, surface basis
and reflection weighting are independent implementations. No resource pack
textures, models or shaders are distributed here.
