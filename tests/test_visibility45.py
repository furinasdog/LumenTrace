"""Filter continuity, short-range lighting and cloud intersections."""
import math
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1] / "shaders"


def source(name):
    return (ROOT / name).read_text("utf8")


class VisibilityTests(unittest.TestCase):
    def test_ground_cover_is_not_a_full_voxel(self):
        materials = source("block.properties")
        thin = next(line for line in materials.splitlines() if line.startswith("block.10002 = "))
        for block in ("leaf_litter", "wildflowers", "pale_moss_carpet", "lily_pad"):
            self.assertIn(block, thin.split())
        self.assertIn("if (id == 2 ||", source("lib/vox/write.glsl"))
        self.assertIn("texture(gtexture,ltTex).a", source("passes/shadow_fsh.glsl"))

    def test_shadow_kernel_tracks_a_moving_edge(self):
        # Reconstruct the implied weights of both bilinear taps on one axis.
        # Across a texel boundary, the shared taps must be identical.
        shader = source("lib/shadow.glsl")
        gain = float(re.search(r"float side=([\d.]+)\*LT_PENUMBRA", shader)[1])
        options = re.search(r"LT_PENUMBRA [\d.]+ // \[([^]]+)\]", source("lib/config.glsl"))[1]
        self.assertIn("right=side+(1.0-2.0*side)*f", shader)
        self.assertIn("anchor-side*(1.0-f)/(1.0-right)", shader)
        self.assertIn("anchor+1.0+side*f/right", shader)
        for softness in map(float, options.split()):
            side = gain * softness
            previous = 0.0
            for i in range(-300, 301):
                x = i / 100
                anchor = math.floor(x)
                f = x - anchor
                right = side + (1 - 2 * side) * f
                left = 1 - right
                low = anchor - side * (1 - f) / left
                high = anchor + 1 + side * f / right
                self.assertAlmostEqual(low * left + high * right, x)
                self.assertTrue(anchor - 1 <= low <= anchor and anchor + 1 <= high <= anchor + 2)
                edge = sum(w * max(0, min(1, u)) for u, w in ((low, left), (high, right)))
                self.assertTrue(-1e-9 <= edge - previous <= 0.010001)
                previous = edge
            self.assertEqual(previous, 1.0)

    def test_held_occlusion_cannot_reuse_previous_pose(self):
        probes = source("passes/indirect_fsh.glsl")
        self.assertIn("RENDERTARGETS: 7,10,12", probes)
        self.assertIn("size.buffer.colortex12 = 0.5 0.5", source("shaders.properties"))
        self.assertLess(probes.index("lampBlock=0.0"), probes.index("return;"))
        self.assertLess(probes.index("lampBlock=1.0-ltHeldVisibility"), probes.index("#ifdef LT_TEMPORAL"))
        self.assertIn("texelFetch(colortex12,addr,0).r*weight", source("passes/light_fsh.glsl"))
        self.assertIn("==21)continue;", source("lib/probes.glsl"))
        held = source("lib/held.glsl")
        self.assertIn("heldBlockLightValue2", held)
        budget = int(re.search(r"ltVoxWalk\(origin,dir,(\d+)", held)[1])
        reach = float(re.search(r"distanceToLamp>=([\d.]+)", held)[1])
        # The final segment can start arbitrarily close to three grid planes.
        self.assertGreaterEqual(budget, math.floor(reach * math.sqrt(3)) + 2)

    def test_cloud_samples_stay_local_inside_the_deck(self):
        sky = source("lib/sky.glsl")
        span = float(re.search(r"spanLimit = mix\([\d.]+, ([\d.]+), localDeck", sky)[1])
        self.assertIn("min(max(bottom, top), maxDistance)", sky)
        self.assertIn("ltSkyClouds(view,sun,ltDay(sun),cloudRain,d)", source("passes/resolve_fsh.glsl"))
        for vertical in (-1, -0.05, -0.00001, 0, 0.00001, 0.05, 1):
            bound = (253 - 222 if vertical < 0 else 270 - 253) / max(1e-5, abs(vertical))
            for terrain in (4, 40, 900):
                stride = min(bound, terrain, span) / 8
                self.assertLessEqual(stride, 20)
                self.assertLess(stride * 7.5, terrain)
