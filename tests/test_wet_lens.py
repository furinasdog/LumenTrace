"""Lens state and render-order contracts for a water exit."""
import re
import unittest

import build


class WetLensTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pack = build.sources()

    def source(self, path):
        return self.pack["shaders/" + path].decode("utf8")

    def test_event_uses_persistent_single_pixel_and_real_time(self):
        meter = self.source("passes/meter_fsh.glsl")
        resolve = self.source("passes/resolve_fsh.glsl")
        self.assertIn("size.buffer.colortex6 = 1 1", self.source("shaders.properties"))
        self.assertIn("colortex6Clear = false", resolve)
        self.assertIn("colortex6Format = RGBA32F", resolve)
        self.assertIn("vec4(adapted,scene,age,seed)", meter)
        self.assertRegex(meter, r"isEyeInWater == 1\)\s*\{\s*age=-1.0;")
        self.assertIn("isEyeInWater == 0 && frameCounter > 1", meter)
        self.assertIn("state.b == -1.0", meter)
        self.assertIn("age=state.b+max(0.0,frameTime)", meter)
        self.assertIn("seed=state.a", meter)
        self.assertIn("if (age >= 4.5) age=0.0", meter)

    def test_distortion_only_affects_the_final_view(self):
        final = self.source("passes/display_fsh.glsl")
        self.assertIn("isEyeInWater == 0 && state.b > 0.0", final)
        self.assertIn("ltLensFilm(ltUV,state.b,state.a)", final)
        self.assertIn("lensUV=ltUV+film.xy", final)
        self.assertLess(final.index("ltLensFilm("), final.index("textureLod("))
        for sample in re.findall(r"textureLod\(colortex\d+,([^,]+),", final):
            self.assertEqual(sample, "lensUV")
        for name in ("resolve", "meter", "layer"):
            self.assertNotIn("ltLensFilm", self.source("passes/" + name + "_fsh.glsl"))
        self.assertNotIn("frameTimeCounter", self.source("lib/wet_lens.glsl"))

    def test_drop_slider_has_an_off_setting_and_localized_controls(self):
        config = self.source("lib/config.glsl")
        self.assertRegex(config, r"LT_LENS_DROPS 1\.0 // \[0\.0 ")
        panel = self.source("shaders.properties")
        for key in ("screen.LENS", "sliders"):
            self.assertIn("LT_LENS_DROPS", next(s for s in panel.splitlines() if s.startswith(key)))
        for locale in ("zh_cn", "en_us"):
            self.assertIn("option.LT_LENS_DROPS=", self.source("lang/" + locale + ".lang"))
