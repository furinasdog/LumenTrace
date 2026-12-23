"""Visibility of orthogonal surfaces closer than the shadow filter bias."""
from pathlib import Path
import math
import re
import unittest


LIB = Path(__file__).resolve().parents[1] / "shaders" / "lib"


class SeamTests(unittest.TestCase):
    def test_end_bias_cannot_skip_the_ceiling_or_side_wall(self):
        common = (LIB / "common.glsl").read_text("utf8")
        src = (LIB / "shadow.glsl").read_text("utf8")
        axis = re.search(r"lt_bh_axis = normalize\(vec3\(([^)]+)", common)[1]
        light = tuple(map(float, axis.split(",")))
        light = tuple(v / math.hypot(*light) for v in light)
        depth = float(re.search(r"-dot\(axis,anchor\)/([\d.]+)", common)[1])
        warp = float(re.search(r"q.z\*([\d.]+)", common)[1])
        base, slope = map(float, re.search(
            r"s.z-=([\d.]+)\+([\d.]+)\*\(1.0-lightDot\)", src
        ).groups())
        width = re.search(r"ltContactReach\s*=\s*([\d.]+)", src)
        reach = float(width[1]) if width else 0.0
        # At an inside corner the first blocker is the inward face.
        # A shadow comparison biased past it returns full sunlight.
        for normal, blocker in ((0, 1), (0, 2), (2, 1), (2, 0)):
            bias = (base + slope * (1.0-light[normal])) * 2 * depth / warp
            distance = 0.01 / light[blocker]
            self.assertLess(distance, bias)
            self.assertGreater(reach, bias)
        self.assertLess(reach, 1)
        self.assertIn("ltVoxWalk(origin,light,3,ltContactReach", src)
        self.assertIn("a*=ltContactVisibility(pos,n,light)", src)

    def test_air_and_non_solid_neighbours_leave_filter_intact(self):
        src = (LIB / "shadow.glsl").read_text("utf8")
        mask = re.search(r"bool solid=(.*);", src)[1]
        casters = set(map(int, re.findall(r"kind==(\d+)u", mask)))
        self.assertIn(5, casters)
        self.assertTrue(casters.isdisjoint((0, 2, 3, 9, 10, 11, 12, 14, 15, 19)))
        self.assertIn("if(!solid)return 1.0;", src)
