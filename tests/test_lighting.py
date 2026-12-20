"""Verify image layout and pass ordering across the generated pack."""
from itertools import product
import re
import unittest

import build
from scripts import validate


class LightingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = build.sources()
        cls.props = cls.files["shaders/shaders.properties"].decode()
        cls.field = cls.files["shaders/lib/vox/field.glsl"].decode()

    def dimensions(self, name, clears):
        pattern = rf"^image\.{name} = \w+ RED_INTEGER R32UI UNSIGNED_INT {clears} false (\d+) (\d+) (\d+)$"
        return tuple(map(int, re.search(pattern, self.props, re.M).groups()))

    def constant(self, name):
        values = re.search(rf"{name}\s*=\s*ivec3\(([\d, ]+)\)", self.field)[1]
        return tuple(map(int, values.split(",")))

    def test_frame_banks_and_dispatch(self):
        x, y, z = self.constant("ltFieldSize")
        self.assertEqual(self.dimensions("ltFieldImage", "false"), (x, 7*y, 2*z))
        volume = self.dimensions("ltVoxelImage", "true")
        offset = self.constant("ltFieldOffset")
        self.assertTrue(all(k > 0 for k in offset))
        self.assertEqual(tuple(d + 2*k for d, k in zip((x, y, z), offset)), volume)
        for world, define in build.DIMS.items():
            shader = validate.expand(self.files, f"shaders/{world}/deferred.csh")
            self.assertIn("#define LT_" + define, shader)
            group = map(int, re.findall(r"local_size_[xyz]\s*=\s*(\d+)", shader))
            count = map(int, re.search(r"workGroups\s*=\s*ivec3\(([\d, ]+)\)", shader)[1].split(","))
            self.assertEqual(tuple(a*b for a, b in zip(group, count)), (x, y, z))
        for cam, previous in product((-17, -1, 0, 1, 17), repeat=2):
            # Translate a world point into the previous grid on each axis.
            for extent in (x, y, z):
                for cell in (0, extent//2, extent-1):
                    before = cell + cam - previous
                    if 0 <= before < extent:
                        self.assertEqual(cell - extent//2 + cam, before - extent//2 + previous)

    def test_light_tile_covers_odd_boundary(self):
        volume = self.dimensions("ltVoxelImage", "true")
        tiles = self.dimensions("ltPointImage", "true")
        self.assertEqual(tiles, tuple((dim+2)//3 for dim in volume))
        bits = set()
        for x, y, z in product(range(3), repeat=3):
            bit = x + 3*y + 9*z
            self.assertEqual((x, y, z), (bit%3, (bit//3)%3, bit//9))
            bits.add(bit)
        self.assertEqual(bits, set(range(27)))
        self.assertIn("imageAtomicOr(ltPointImage", self.files["shaders/lib/vox/write.glsl"].decode())

    def test_history_is_persistent_and_aligned(self):
        for world in build.DIMS:
            shader = validate.expand(self.files, f"shaders/{world}/deferred.fsh")
            for attachment in ("colortex7", "colortex10"):
                self.assertRegex(self.props, rf"size\.buffer\.{attachment} = 0\.5 0\.5")
                self.assertRegex(shader, rf"const bool {attachment}Clear\s*=\s*false;")
                self.assertIn(f"texelFetch({attachment},addr,0)", shader)

    def test_unmapped_materials_use_neutral_fallback(self):
        materials = self.files["shaders/block.properties"].decode()
        ids = {int(n) for n in re.findall(r"^block\.(\d+) ", materials, re.M)}
        self.assertEqual(ids, set(range(10001, 10020)))
        geometry = self.files["shaders/passes/geometry_vsh.glsl"].decode()
        lod = self.files["shaders/voxy/voxy_opaque.glsl"].decode()
        self.assertIn("ltBlockMaterial(blockEntityId)", geometry)
        self.assertIn("raw<=10019 ? raw-10000 : 1", geometry)
        self.assertIn("p.customId<=10019u ? p.customId-10000u:1u", lod)
        self.assertNotIn("clamp(blockEntityId", geometry)
