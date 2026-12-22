"""Daylight scattering, reflected sky and viewing geometry."""
import math
import re
import unittest

import build


class SkyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sky = build.sources()["shaders/lib/sky.glsl"].decode().split("#elif defined LT_END")[0]

    def test_sky_phase_mean_is_one(self):
        # Phase is relative to isotropic scattering. Integrate in solid
        # angle to catch the 4*pi convention and a near-singular sun lobe.
        phase = self.sky.split("vec2 ltSkyPhase(")[1].split("}")[0]
        g = float(re.search(r"const float g = ([\d.]+)", phase).group(1))
        scale = float(re.search(r"rayleigh = ([\d.]+)", phase).group(1))
        self.assertTrue(0 < g < 1)
        self.assertIn("inversesqrt(d) / d", phase)
        means = [0.0, 0.0]
        steps = 8192
        for i in range(steps):
            mu = (2 * i + 1) / steps - 1
            r = scale * (1 + mu * mu)
            d = 1 + g * g - 2 * g * mu
            m = r * 2 * (1 - g * g) / (2 + g * g) / (d * math.sqrt(d))
            means[0] += r / steps
            means[1] += m / steps
        for mean in means:
            self.assertAlmostEqual(mean, 1.0, places=5)

    def test_reflection_uses_same_atmosphere_and_cloud_scale(self):
        fast = self.sky.split("vec3 ltSkyFast(")[1].split("float ltSkyStars")[0]
        volume = self.sky.split("vec4 ltSkyClouds(")[1].split("vec3 ltSky(")[0]
        self.assertEqual(self.sky.count("ltSkyAir(dir, sun, day, rain)"), 2)
        for pattern in (r"mix\([\d.]+, [\d.]+, rain\)", r"/ [\d.]+ \+ (?:wind|ltSkyWind)"):
            def values(code):
                return [re.findall(r"[\d.]+", s) for s in re.findall(pattern, code)][:2]
            self.assertTrue(values(fast))
            self.assertEqual(values(fast), values(volume))
        self.assertNotIn("ltSkyClouds(", fast)
