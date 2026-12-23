"""LabPBR atlas sampling and surface-buffer conventions."""
import math
import struct
import unittest

import build


class MaterialMapsTests(unittest.TestCase):
    def test_terrain_uses_registered_maps(self):
        files = build.sources()
        surface = files["shaders/passes/surface_fsh.glsl"].decode()
        self.assertIn('#include "/lib/relief.glsl"', surface)
        self.assertIn("textureGrad(specular,uv", surface)
        self.assertIn("textureGrad(gtexture,uv", surface)
        maps = files["shaders/lib/relief.glsl"].decode()
        self.assertIn("uniform sampler2D normals;", maps)
        self.assertIn("textureGrad(normals", maps)
        self.assertIn("ltSprite", maps)
        self.assertIn("1.0-map.a", maps)
        self.assertIn("map.b", maps)
        self.assertIn("2.0*(1.0+axis)", maps)
        for world in build.DIMS:
            for program in ("terrain", "terrain_cutout", "terrain_solid"):
                wrapper = files[f"shaders/{world}/gbuffers_{program}.fsh"]
                self.assertIn(b"/passes/surface_fsh.glsl", wrapper)

    def test_axis_and_ao_survive_half_storage(self):
        for axis in range(3):
            for i in range(256):
                ao = i / 255
                encoded = ao + 2 * (1 + axis)
                value, = struct.unpack("e", struct.pack("e", encoded))
                index = math.floor(value * 0.5)
                self.assertEqual(index - 1, axis)
                self.assertAlmostEqual(value - index * 2, ao, delta=0.002)

    def test_parallax_never_reaches_adjacent_sprites(self):
        maps = build.sources()["shaders/lib/relief.glsl"].decode()
        self.assertIn("clamp(slope*depth,-margin,margin)", maps)
        self.assertIn("smoothstep(0.4,1.0,max(ratio.x,ratio.y))", maps)
        # In texels from a face centre. Bound both the predictor and
        # corrected sample, including at oblique angles on thin models.
        for width in (2, 4, 16, 128):
            for i in range(101):
                original = width * 0.5 * (i / 50 - 1)
                margin = width * 0.5 - abs(original) - 0.5
                if margin <= 0:
                    continue
                for offset in (-8, -4, -1, 0, 0.25, 0.5, 2, 3.5, 8):
                    t = max(0, min(1, (abs(offset)/margin - 0.4)/0.6))
                    weight = 1 - t*t*(3-2*t)
                    self.assertLessEqual(abs(original + offset*weight), width*0.5-0.5)
