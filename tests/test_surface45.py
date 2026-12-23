"""Surface map co-registration at pigment and sprite boundaries."""
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1] / "shaders"
SURFACE = (ROOT / "passes/surface_fsh.glsl").read_text("utf8")
RELIEF = (ROOT / "lib/relief.glsl").read_text("utf8")


class SurfaceTests(unittest.TestCase):
    def test_displacement_keeps_overlay_aligned(self):
        limit, floor = map(float, re.search(
            r"<=([.0-9]+)\*max\(a\*b,([.0-9]+)\)", RELIEF
        ).groups())

        def compatible(base, shifted):
            a, b = max(base), max(shifted)
            return max(abs(x*b-y*a) for x, y in zip(base, shifted)) <= limit*max(a*b, floor)

        for scale in (0.15, 0.5, 1.0):
            grass = tuple(scale*c for c in (0.29, 0.76, 0.14))
            dirt = tuple(scale*c for c in (0.54, 0.35, 0.21))
            self.assertFalse(compatible(grass, dirt))
            self.assertFalse(compatible(dirt, grass))
            self.assertTrue(compatible(dirt, (0.81, 0.53, 0.33)))
        self.assertIn("shifted.a>=0.99 && ltSamePigment(texel.rgb,shifted.rgb)", SURFACE)
        self.assertLess(SURFACE.index("else uv=ltTex"), SURFACE.index("textureGrad(specular,uv"))

    def test_near_detail_and_mip_guard(self):
        self.assertIn("0.5*exp2(ceil(max(lod,0.0)))", RELIEF)
        self.assertLess(SURFACE.index("ground*=smoothstep(0.0,1.0,lod)"),
                        SURFACE.index("if(ground>0.0)"))

    def test_normal_control_does_not_clear_ao_or_parallax(self):
        self.assertLess(RELIEF.index("ao*=mix"), RELIEF.index("LT_NORMAL_STRENGTH<=0.0"))
        self.assertIn("weight*LT_NORMAL_STRENGTH", RELIEF)
        self.assertIn("heightWeight*LT_PARALLAX,lod", SURFACE)
        self.assertNotIn("LT_NORMAL_STRENGTH", SURFACE)
