"""Lens state and render-order contracts for a water exit."""
import math
import re
import statistics
import unittest

import build


class WetLensTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pack = build.sources()

    def source(self, path):
        return self.pack["shaders/" + path].decode("utf8")

    def test_placement_keeps_fractional_exit_seeds_and_independent_lanes(self):
        source = self.source("lib/wet_lens.glsl")
        placement = source.split("vec3 ltWetSite(vec2 cell) {")[1].split("}")[0]
        self.assertEqual(source.count("ltWetSite("), 4)
        self.assertNotIn("ltWetHash", source)
        self.assertIn("floor(cell * 256.0)", placement)
        self.assertIn("site >> 10u, site >> 20u", placement)
        ax, ay, offset, multiplier = (int(x, 16) for x in re.findall(r"0x([0-9A-F]+)u", placement))
        shifts = [int(x) for x in re.findall(r"site \^= site >> (\d+)u", placement)]

        def site(x, y):
            word = (math.floor(x*256)*ax + math.floor(y*256)*ay + offset) & 0xffffffff
            word = ((word ^ (word >> shifts[0])) * multiplier) & 0xffffffff
            word ^= word >> shifts[1]
            return tuple((((word >> k) & 1023) + 0.5) / 1024 for k in (0, 10, 20))

        points = [site(x, y) for x in range(-16, 70) for y in range(12, 98)]
        self.assertNotEqual(site(-2, 0.25), site(-2, 0.75))
        self.assertEqual(len(set(points)), len(points))
        channels = list(zip(*points))
        for lane, other in zip(channels, channels[1:] + channels[:1]):
            self.assertAlmostEqual(statistics.mean(lane), 0.5, delta=0.025)
            self.assertAlmostEqual(statistics.pstdev(lane), math.sqrt(1/12), delta=0.015)
            self.assertLess(abs(statistics.correlation(lane, other)), 0.06)
            self.assertLess(abs(statistics.correlation(lane[1:], lane[:-1])), 0.06)

    def test_event_uses_persistent_single_pixel_and_real_time(self):
        meter = self.source("passes/meter_fsh.glsl")
        resolve = self.source("passes/resolve_fsh.glsl")
        self.assertIn("size.buffer.colortex6 = 2 1", self.source("shaders.properties"))
        self.assertIn("colortex6Clear = false", resolve)
        self.assertIn("colortex6Format = RGBA32F", resolve)
        self.assertIn("vec4(adapted,focus,age,seed)", meter)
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

    def test_drainage_rejoins_before_taking_derivatives(self):
        film = self.source("lib/wet_lens.glsl")
        # Gradients of the combined film must be taken on complete quads.
        # Differentiating individual drops inside their early-outs is undefined.
        before, combined = film.split("film += drops * split;")
        self.assertNotRegex(before, r"dFd[xy]\(")
        for axis in "xy":
            self.assertIn(f"dFd{axis}(film.x)", combined)
        self.assertIn("shift.x *= viewHeight/viewWidth", combined)
        self.assertIn("shift /= 1.0+abs(shift)/room", combined)

    def test_no_sharp_cut_when_the_lens_resets(self):
        film = self.source("lib/wet_lens.glsl")
        meter = self.source("passes/meter_fsh.glsl")
        reset = float(re.search(r"age >= ([\d.]+)", meter).group(1))
        # Bound the fade intervals for every pair of random variates in [0,1].
        intervals = re.findall(
            r"1\.0-smoothstep\(([\d.]+)\+([\d.]+)\*\w+\.\w,"
            r"([\d.]+)\+([\d.]+)\*\w+\.\w,t\)", film.replace(" ", "")
        )
        self.assertEqual(len(intervals), 2)
        for lo, start, hi, end in intervals:
            self.assertLess(float(lo) + float(start), float(hi))
            self.assertLess(float(hi) + float(end), reset)

    def test_pinned_bead_is_visible_before_merging(self):
        source = self.source("lib/wet_lens.glsl")
        pitches = re.findall(r"ltRivulet\(p,age,phase\.\w,([\d.]+),", source)
        scales = re.search(r"radius = pitch\*\(([\d.]+) \+ ([\d.]+)", source)
        maximum = max(map(float, pitches)) * sum(map(float, scales.groups()))
        radius = float(re.search(r"pinY\)/\(radius\*([\d.]+)", source).group(1))
        bound = float(re.search(r"abs\(pinY\) > ([\d.]+)", source).group(1))
        self.assertGreater(bound, maximum * radius)
        self.assertIn("outsideHead && (merged", source)

    def test_drop_slider_has_an_off_setting_and_localized_controls(self):
        config = self.source("lib/config.glsl")
        self.assertRegex(config, r"LT_LENS_DROPS 1\.0 // \[0\.0 ")
        panel = self.source("shaders.properties")
        for key in ("screen.LENS", "sliders"):
            self.assertIn("LT_LENS_DROPS", next(s for s in panel.splitlines() if s.startswith(key)))
        for locale in ("zh_cn", "en_us"):
            self.assertIn("option.LT_LENS_DROPS=", self.source("lang/" + locale + ".lang"))
