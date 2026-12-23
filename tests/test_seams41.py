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

    def test_single_contact_allows_ties_but_no_later_cell(self):
        from itertools import product

        src = (LIB / "shadow.glsl").read_text("utf8")
        reach = float(re.search(r"ltContactReach\s*=\s*([\d.]+)", src)[1])
        self.assertIn("mix(nextT,vec3(ltContactReach),lanes)", src)
        self.assertIn("lessThanEqual(nextT,vec3(t))", src)
        self.assertIn("texelFetch(ltVoxelSampler,cell,0)", src)
        # Exhaust the ordering cases, including exact corners and a
        # second crossing at the excluded far endpoint.
        for times in product((0, 0.11, 0.21, reach, 1), repeat=3):
            first = min(times)
            if first >= reach:
                continue
            later = [reach if t <= first else t for t in times]
            crossings = {t for t in times if t < reach}
            self.assertEqual(min(later) < reach, len(crossings) > 1)
