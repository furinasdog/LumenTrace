"""Cross-pass and wrap invariants for animated leaves."""
from math import dist, sin, tau
import re
import unittest

import build


class WindTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = build.sources()

    def test_terrain_and_shadow_displace_only_leaves_after_voxelization(self):
        ids = self.files["shaders/block.properties"].decode()
        leaves = re.search(r"^block\.10003 = (.+)$", ids, re.M)[1].split()
        self.assertIn("dark_oak_leaves", leaves)
        self.assertTrue(all(name.endswith("_leaves") for name in leaves))
        terrain = self.files["shaders/passes/geometry_vsh.glsl"].decode()
        shadow = self.files["shaders/passes/shadow_vsh.glsl"].decode()
        for source in (terrain, shadow):
            self.assertIn('#include "/lib/wind.glsl"', source)
            self.assertRegex(source, r"if\s*\(ltId\s*==\s*3\)[^;]*ltLeafWind\(")
        self.assertLess(shadow.index("ltVoxelWrite("), shadow.index("ltLeafWind("))
        self.assertLess(shadow.index("ltLeafWind("), shadow.index("ltWarp("))

    def test_wind_cycles_across_camera_and_clock_wrap(self):
        code = self.files["shaders/lib/wind.glsl"].decode()
        spatial = re.findall(r"dot\(p,vec3\(([^)]+)\)\)", code)
        speeds = re.search(r"cycles-vec4\(([^)]+)\)", code)[1]
        modes = [(tuple(map(float, row.split(","))), speed)
                 for row, speed in zip(spatial, map(float, speeds.split(",")))]
        self.assertEqual(len(modes), 4)

        def sample(camera, seconds):
            vertex = (1023.75, 81.0, -1024.5)
            pos = [(x - c + c % 1024) / 1024 for x, c in zip(vertex, camera)]
            return [sin(tau * (sum(x * k for x, k in zip(pos, wave)) - speed * seconds / 3600))
                    for wave, speed in modes]

        a, b = (1023.5, 78, -1024.25), (1024.5, 78, -1023.75)
        self.assertLess(dist(sample(a, 1), sample(b, 1)), 1e-9)
        self.assertLess(dist(sample(a, 0), sample(a, 3600)), 1e-9)
        self.assertGreater(dist(sample(a, 0), sample(a, 1)), 0.1)
