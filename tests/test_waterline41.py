"""Grazing reflection must not depend on the finite SSR distance budget."""
from pathlib import Path
import unittest


class ShoreTests(unittest.TestCase):
    def test_far_bank_projection_survives_the_trace_budget(self):
        code = (Path(__file__).resolve().parents[1] / "shaders/lib/water.glsl").read_text("utf8")
        self.assertIn("ltShoreReturn(view,", code)
        self.assertIn("1.0 - start.w / depth", code)
        self.assertIn("depth >= 1e7", code)
        self.assertIn("delta.w <= 0.05", code)
        # Pinhole camera above a level lake. A bank beyond the march
        # budget still projects between the surface and the vanishing point.
        for height in (0.25, 1.5, 6.0):
            for surface in (50.0, 120.0, 200.0):
                for depth in (surface, 2 * surface, surface + 310):
                    slope = height / surface
                    projected = -slope + 2*slope*(1 - surface/depth)
                    world_y = height + projected*depth
                    self.assertAlmostEqual(world_y, (depth-surface)*slope)
                    self.assertGreaterEqual(world_y, -1.e-8)
                    self.assertLess(projected, slope)
