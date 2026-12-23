# LumenTrace source and licensing

The renderer introduced in 0.3.0 is a standalone Iris implementation. Its passes, block map, Voxy callbacks, voxel transport, water and post-processing do not apply patches to an upstream pack. Builds read files from the current checkout only. No third-party shader archives, reference captures, instance data or texture assets are distributed.

The End sky adapts the LumenTrace project's own 0.2.17 orbital and black-hole math. The MIT notice for earlier contributions accompanies the source and the shader archive. The standalone distribution from 0.3.0 onward uses [GPL-3.0-only](LICENSE). The [early MIT notice](LICENSE.MIT) and third-party terms below remain applicable to their respective portions.

The 0.2.17 history describes a separate overlay targeting Photon. The licensing of that historical version and its upstream dependencies is unchanged. IterationRP is used solely as a visual and benchmark reference outside this repository.

Iris and Voxy names identify interfaces provided by the user's runtime. The rendering code uses a fitted filmic curve, a regular-grid DDA traversal, geometric optics approximations and procedural noise.

The [Lumen performance guide](https://dev.epicgames.com/documentation/unreal-engine/lumen-performance-guide-for-unreal-engine?lang=en-US) informed the separation of cached surface lighting and screen probes. LumenTrace uses its own bounded voxel grids, per-face feedback and short depth gathers in GLSL. No Unreal Engine source or assets are included.

## Atmospheric scattering

The relative Rayleigh and Cornette–Shanks angular terms in ltSkyPhase in
shaders/lib/sky.glsl adapt Eric Bruneton's [phase functions](https://ebruneton.github.io/precomputed_atmospheric_scattering/atmosphere/functions.glsl.html)
from [precomputed_atmospheric_scattering](https://github.com/ebruneton/precomputed_atmospheric_scattering/blob/master/atmosphere/functions.glsl)
([Git blob ba8a2fc55afa0f47c31153a8481b221195ac8f90](https://api.github.com/repos/ebruneton/precomputed_atmospheric_scattering/git/blobs/ba8a2fc55afa0f47c31153a8481b221195ac8f90)).
[LICENSE.Bruneton](LICENSE.Bruneton) reproduces the source header, including
both BSD-3-Clause notices (2017 Eric Bruneton and 2008 INRIA). The adaptation
first shipped in 0.3.5. These notices supplement the incomplete notice in
0.3.5 through 0.4.3 and accompany the shader archive starting with 0.4.4.
We normalize against isotropic scattering, use a fixed anisotropy and calculate a
short analytic air column in the shader. No upstream precomputed tables are used.

## Diffuse illumination

The hemisphere integration in [three.js](https://github.com/mrdoob/three.js/blob/dev/src/renderers/shaders/ShaderChunk/lights_pars_begin.glsl.js)
(MIT, blob cc8d78cc6aea58a118af86e6642a2bebca0924bf) and the treatment of overlapping
occlusion in [Filament](https://github.com/google/filament/blob/main/shaders/src/surface_light_indirect.fs)
(Apache-2.0, blob 55fd67a7035f408e23928b8333a3aa2600a9a45f) informed the lighting model.
LumenTrace implements the math directly in its own scene, voxel and screen-probe passes.
No three.js or Filament source files are bundled.

## Tone mapping

Since 0.3.0, ltTone in shaders/passes/display_fsh.glsl has used the fitted
curve from Krzysztof Narkowicz, [ACES Filmic Tone Mapping Curve](https://knarkowicz.wordpress.com/2016/01/06/aces-filmic-tone-mapping-curve/)
(6 January 2016). The author offers the ACESFilm snippet under CC0 or MIT.
We use [CC0-1.0](https://creativecommons.org/publicdomain/zero/1.0/) for
the fit, expressed here as GLSL vector operations. This applies only to the
fit. No ACES reference implementation or images are packaged.

## Water-exit droplets

Two earlier functions in shaders/lib/wet_lens.glsl resemble David Hoskins'
[Hash without Sine](https://www.shadertoy.com/view/4djSRW). They were
ltDropRandom in 0.3.4 and ltWetHash in 0.3.5 through 0.4.3. The introducing
commits 3148d10 and 979a1ad do not establish their direct origin.
[LICENSE.Hoskins](LICENSE.Hoskins) preserves the 2014 MIT notice for that
function family as a precaution for these earlier versions. The notice was
checked against the [archived attribution](https://github.com/sixthsurge/photon/blob/2a3d502c17d2e310412c717be47241f014cba7fc/shaders/include/utility/random.glsl#L96-L113)
(blob ffbbb75cacc96e8719404ce362678e4dbb849359). It does not cover other
parts of that repository.

Starting with 0.4.4, ltWetSite independently maps fixed-point lens coordinates
to one integer and extracts three ten-bit values for droplet placement.
The existing drainage, motion and refraction stages use those values.
No previous third-party terms are changed by this replacement.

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
