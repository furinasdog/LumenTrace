"""Continuity and energy checks for the submerged interface."""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1] / "shaders/lib"
WATER = (ROOT / "water.glsl").read_text("utf-8")
CONFIG = (ROOT / "config.glsl").read_text("utf-8")


class UnderwaterTests(unittest.TestCase):
    def test_angular_transition_is_broad_and_normalized(self):
        low, high = map(float, re.search(
            r"airWeight = smoothstep\(([.0-9]+), ([.0-9]+), mu\)", WATER).groups())
        default = float(re.search(r"#define LT_UNDER_REFLECT ([.0-9]+)", CONFIG)[1])
        self.assertIn("LT_UNDER_REFLECT * (1.0 - airWeight)", WATER)
        previous = 0.0
        for i in range(1001):
            t = min(1.0, max(0.0, (i / 1000 - low) / (high - low)))
            air = t * t * (3 - 2 * t)
            self.assertTrue(0 <= air - previous < 0.003)
            self.assertLessEqual(default * (1 - air), 0.4)
            for gain in (0, default, 1):
                self.assertLessEqual(air + gain * (1 - air), 1.0)
            previous = air
        self.assertEqual(previous, 1.0)

    def test_exit_angle_never_folds_or_collapses(self):
        a, b = map(float, re.search(
            r"bend \* mu \* \(([.0-9]+) \+ ([.0-9]+) \*", WATER).groups())
        for bend in (0, 0.65, 1):
            previous = 0.0
            for i in range(1, 1001):
                mu = i / 1000
                cosine = mu * (1 - bend * (a + b * (1 - mu * mu)))
                outgoing = cosine / (1 - mu * mu + cosine * cosine)**0.5
                self.assertTrue(previous < outgoing <= mu + 1e-10)
                previous = outgoing

    def test_blocked_sky_uses_the_same_displaced_ray(self):
        code = WATER.split("vec3 ltAirThroughWater(")[1].split("float ltSurfaceProximity")[0]
        self.assertIn("textureGather(depthtex1, sampleUV)", code)
        self.assertIn("min(min(depths.x, depths.y), min(depths.z, depths.w))", code)
        self.assertIn("if (z >= 1.0) return ltSky(", code)
        self.assertNotIn("texelFetch(colortex3", code.split("return textureLod(colortex8, sampleUV")[0])
        self.assertLess(code.index("ltSky(ltViewRay(sampleUV)"), code.index("sampleUV = uv;"))
        self.assertIn("LT_UNDER_REFRACT * (1.0 - skim)", WATER)
        self.assertIn("airWeight > 0.0 && airCover == 0.0", WATER)
