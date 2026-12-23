"""Material, medium and lighting regression checks."""
from pathlib import Path
import math
import re
import unittest


def source(name):
    return (Path(__file__).parents[1] / "shaders" / name).read_text("utf8")


class OpticalTests(unittest.TestCase):
    def test_medium_transition_is_independent_of_wet_lens(self):
        meter = source("passes/meter_fsh.glsl")
        self.assertIn("float(submerged)", meter)
        self.assertIn("sameMedium&&", source("passes/resolve_fsh.glsl"))
        self.assertLess(meter.index("bool crossed"), meter.index("LT_LENS_DROPS"))
        bound = float(re.search(r"desired\*([\d.]+)\);", meter)[1])
        self.assertLessEqual(bound, 1.08)
        for scene in (0.012, 0.030, 0.065):
            target = min(2.55, (0.135/scene)**0.48)
            self.assertGreater(target, 1.22)

    def test_zero_f0_is_not_a_dry_reflector(self):
        light = source("passes/light_fsh.glsl")
        self.assertNotIn("|| m.z>0.35", light)
        self.assertIn("m.w>0.0", light)
        self.assertIn("m.y-2.0*axisCode", light)
        self.assertIn("229.5", light)
        for axis in range(4):
            for ao in (0.0, 0.12, 0.77, 1.0):
                value = 2*axis + ao
                self.assertAlmostEqual(value - 2*math.floor(value/2), ao)

    def test_emissive_reflection_has_an_area(self):
        trace = source("lib/vox/trace.glsl").split("vec4 ltVoxelReflection")[1]
        self.assertNotIn("float kernel=exp(", trace)
        self.assertIn("ltVoxAlbedo(word)", trace)
        self.assertIn("ltScreenReflection(", source("passes/resolve_fsh.glsl"))

    def test_screen_return_respects_fresnel_budget(self):
        light = source("passes/light_fsh.glsl")
        self.assertIn("spec=(spec-screenShare)/(1.0-screenShare)", light)
        self.assertIn("emitter-screenShare", light)
        self.assertIn("max(lit.a,0.0)", source("passes/resolve_fsh.glsl"))
        for code in (0, 10, 64, 219, 229):
            f0 = code / 255
            for grazing in (0, 0.1, 0.9, 1):
                spec = grazing + (1-grazing)*f0/(1+1.28*f0)
                for polish in (0.0, 0.5, 1.0):
                    screen = 0.55*spec*polish
                    coarse = (spec-screen)/(1-screen)
                    self.assertGreaterEqual(coarse, 0)
                    self.assertAlmostEqual(coarse*(1-screen)+screen, spec)

    def test_emission_mask_is_separate_from_distant_depth(self):
        surface = source("passes/surface_fsh.glsl")
        self.assertIn("surface.a<254.5/255.0", surface)
        self.assertIn("vec2(-surface.a*(255.0/254.0),0.0)", surface)
        self.assertIn("!lod && m.z<0.0", source("passes/light_fsh.glsl"))
