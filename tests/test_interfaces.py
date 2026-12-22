"""Cross-pass contracts that GLSL compilation cannot verify."""
import json
import re
import unittest

import build
from scripts import validate


class InterfaceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = build.sources()

    def test_world_and_lod_attachment_ownership(self):
        # Voxy stores reciprocal clip depth for water separately from glass.
        # Aliasing it to the terrain target leaves a line at the LOD boundary.
        for dim in build.DIMS:
            folder = f"shaders/{dim}/"
            lod = json.loads(self.files[folder + "voxy.json"])

            def targets(name):
                code = validate.expand(self.files, folder + name + ".fsh")
                values = re.search(r"RENDERTARGETS:\s*([\d,]+)", code)[1]
                return [int(index) for index in values.split(",")]

            self.assertEqual(lod["opaqueDrawBuffers"], targets("gbuffers_terrain"))
            layer, depth = lod["translucentDrawBuffers"]
            self.assertEqual([layer], targets("gbuffers_water"))
            writes = [depth, layer] + lod["opaqueDrawBuffers"]
            for name in ("deferred", "deferred1", "composite", "composite1"):
                writes += targets(name)
            self.assertEqual(len(writes), len(set(writes)))
            resolve = validate.expand(self.files, folder + "composite.fsh")
            self.assertRegex(resolve, rf"colortex{depth}Format\s*=\s*R16F\b")
            self.assertRegex(resolve, rf"texelFetch\(colortex{depth},")
            self.assertNotIn(0, writes)

    def test_block_shadow_profiles(self):
        key = "LT_BLOCK_SHADOWS"
        profiles = validate.profile_options(self.files)
        self.assertIn("//#define " + key, self.files[validate.CONFIG].decode().splitlines())
        for name, enabled in (("FAST", False), ("BALANCED", False), ("QUALITY", True)):
            self.assertIs(profiles[name][key], enabled)
        props = self.files["shaders/shaders.properties"].decode()
        self.assertIn("#ifdef LT_BLOCK_SHADOWS\nshadowBlockEntities = true\n#else\n"
                      "shadowBlockEntities = false\nshadowLightBlockEntities = true\n#endif", props)

    def test_menu_has_translations_and_live_options(self):
        props = self.files["shaders/shaders.properties"].decode()
        screens = dict(re.findall(r"^screen\.(\w+)\s*=\s*(.+)$", props, re.M))
        options = {token for line in screens.values() for token in line.split()}
        self.assertTrue({"LT_RAIN_LIGHT", "LT_HARDWARE"} <= options)
        required = {"option." + key for key in options}
        required.update("screen." + key for key in screens)
        required.update("profile." + key for key in validate.profile_options(self.files))
        for language in ("en_us", "zh_cn"):
            text = self.files[f"shaders/lang/{language}.lang"].decode()
            keys = {line.split("=")[0] for line in text.splitlines() if "=" in line}
            self.assertEqual(required - keys, set())
        modules = "\n".join(data.decode() for path, data in self.files.items()
                            if path.endswith(".glsl") and path != validate.CONFIG)
        for name in options:
            self.assertRegex(self.files[validate.CONFIG].decode(), rf"\b{name}\b")
            if name.startswith("LT_"):
                self.assertRegex(modules, rf"\b{name}\b")
