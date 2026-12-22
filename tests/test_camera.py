"""Check shared buffers, optics, preset parsing and response in real seconds."""
import math
import re
import unittest

import build
from scripts import validate


class CameraTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = build.sources()
        cls.meter = cls.files["shaders/passes/meter_fsh.glsl"].decode()
        cls.display = cls.files["shaders/passes/display_fsh.glsl"].decode()
        cls.lens = cls.files["shaders/lib/defocus.glsl"].decode()

    def test_lens_state_and_defaults(self):
        self.assertIn("#define LT_DOF", self.files[validate.CONFIG].decode().splitlines())
        self.assertIn("vec4(adapted,focus,age,seed)", self.meter)
        self.assertIn("ltDefocus(lensUV,center,state.g)", self.display)
        self.assertIn("blur<0.10", self.display)
        self.assertIn("LT_ADAPTATION>0.0", self.meter)
        self.assertIn("age=-1.0", self.meter)
        self.assertIn("LT_FOCUS_DISTANCE==0.0", self.meter)
        self.assertIn("LT_FOCUS_DISTANCE>0.0", self.meter)
        self.assertIn("sampleD[(count-1)/2]+sampleD[count/2]", self.meter)
        self.assertIn("if(hand)continue;", self.meter)
        self.assertIn("if(count==0)return -1.0", self.meter)
        self.assertIn("if(focus<0.0)", self.meter)
        for settings in validate.profile_options(self.files).values():
            self.assertTrue(settings.get("LT_DOF", True))

    def test_surround_is_separate_from_focus_and_immersion(self):
        props = self.files["shaders/shaders.properties"].decode()
        self.assertIn("size.buffer.colortex6 = 2 1", props)
        self.assertIn("gl_FragCoord.x>1.0", self.meter)
        for shader in (self.display, self.meter):
            self.assertIn("texelFetch(colortex6,ivec2(1,0),0).r", shader)
        self.assertIn("day*float(isEyeInWater==0)", self.meter)
        self.assertIn("surround*mix(room,exterior,viewOpen)", self.display)

    def test_log_adaptation_is_time_based(self):
        self.assertIn("exp2(mix(log2(desired),log2(previous),follow))", self.meter)
        self.assertIn("exp(-rate*dt/", self.meter)
        fast, slow = sorted(map(float, re.search(
            r"float rate=desired>previous \? ([\d.]+):([\d.]+)", self.meter
        ).groups()), reverse=True)
        self.assertGreater(fast, slow)
        for initial, target, speed in [(2.0, 0.85, fast), (0.85, 2.0, slow)]:
            for fps in (24, 60, 165, 300):
                ev, goal = math.log2(initial), math.log2(target)
                for frame in range(fps):
                    old = ev
                    ev = goal + (ev - goal) * math.exp(-speed / fps)
                    self.assertLess(abs(ev-goal), abs(old-goal))
                self.assertAlmostEqual(ev, goal + (math.log2(initial)-goal)*math.exp(-speed))

    def test_focus_rejects_single_outliers_and_ignores_held_items(self):
        # Reproduce the five-tap aperture using valid dioptres only.
        def target(depths, previous):
            values = sorted(1 / max(d, 0.72) if d > 0 else 0
                            for d in depths if d is not None)
            n = len(values)
            return (values[(n-1)//2]+values[n//2])/2 if n else previous

        self.assertEqual(target([2, 2, 2, 0, 128], 0), 0.5)
        self.assertEqual(target([None, None, 6, 6, 1], 0), 1/6)
        self.assertEqual(target([None, 2, 2, 4, 4], 0), 0.375)
        self.assertEqual(target([None]*5, 0.25), 0.25)
        self.assertEqual(target([0, 0, 0, 256, 1], 1), 0)

    def test_flat_focal_plane_and_sky(self):
        self.assertIn("range*axial", self.lens)
        self.assertIn("depth-focus", self.lens)
        self.assertIn("sign(signedRadius)*other", self.lens)
        for z in (1.0, 3.0, 12.0):
            for x in (0.0, 1.0, 7.5):
                radial = math.hypot(x, z)
                axial = z / radial
                self.assertAlmostEqual(1/(radial*axial)-1/z, 0.0)
        self.assertIn("range>0.0", self.lens)
        self.assertIn("radius<0.55", self.lens)

    def test_menu_colors_and_translations(self):
        props = self.files["shaders/shaders.properties"].decode()
        pages = re.findall(r"^screen(?:\.\w+)? = (.+)$", props, re.M)
        options = [key for row in pages for key in row.split() if key.startswith("LT_")]
        self.assertIn("LT_DOF", options)
        self.assertEqual(len(options), len(set(options)))
        locales = []
        for lang in ("en_us", "zh_cn"):
            lines = self.files[f"shaders/lang/{lang}.lang"].decode().splitlines()
            labels = dict(row.split("=", 1) for row in lines if "=" in row)
            locales.append(set(labels))
            colors = set()
            for key in options:
                caption = labels["option." + key]
                self.assertRegex(caption, r"^§[0-9a-f].+§r$")
                colors.add(caption[1])
            self.assertGreaterEqual(len(colors), 5)
        self.assertEqual(*locales)
