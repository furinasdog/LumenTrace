"""Keep animated silhouettes separate from the terrain voxel field."""
import unittest

import build


class DynamicShadowTests(unittest.TestCase):
    def test_separate_entries_share_the_alpha_test(self):
        files = build.sources()
        for dimension in build.DIMS:
            for name in ("shadow_entities", "shadow_block"):
                key = f"shaders/{dimension}/{name}"
                vertex = files[key + ".vsh"].decode()
                self.assertIn("#define LT_" + name.upper(), vertex)
                self.assertIn("/passes/shadow_dynamic_vsh.glsl", vertex)
                self.assertIn(b"/passes/shadow_fsh.glsl", files[key + ".fsh"])
            self.assertIn(b"/passes/shadow_vsh.glsl", files[f"shaders/{dimension}/shadow.vsh"])

    def test_voxel_writes_require_a_mapped_block_emitter(self):
        source = build.sources()["shaders/passes/shadow_dynamic_vsh.glsl"].decode()
        self.assertEqual(source.count("ltVoxelWrite("), 1)
        block = source.split("#ifdef LT_SHADOW_BLOCK")[-1].split("#endif")[0]
        self.assertLess(block.index("ltPointEmitter(uint(material))"), block.index("ltVoxelWrite("))
        self.assertIn("ltEndShadow(pos)", source)
        self.assertIn("ltWarp(gl_Position.xyz)", source)
