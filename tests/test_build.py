"""Portable checks for the standalone Iris distribution. No driver or game required."""
import contextlib
import hashlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import build
import release
from scripts import validate


class PackTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = build.sources()

    def test_pack_uses_only_local_sources(self):
        self.assertTrue({"LICENSE", "LICENSE.MIT", "LICENSE.Bruneton", "VERSION", "README.md",
                         "shaders/shaders.properties", "shaders/block.properties"} <= self.files.keys())
        self.assertEqual(len({n.lower() for n in self.files}), len(self.files))
        for name, data in self.files.items():
            with self.subTest(file=name):
                self.assertFalse(set(name.split("/")) & {"", ".", "..", "changes", "include"})
                self.assertNotIn("\\", name)
                # The standalone archive also ships the changelog and credits.
                self.assertNotRegex(data.decode().lower(), r"\b(?:photon|sixthsurge)\b")
                if "/" in name:
                    self.assertTrue(name.startswith("shaders/"))
                    self.assertNotRegex(data.decode().lower(), r"\biterationrp\b|\.lt\b")
                    self.assertFalse(name.endswith((".zip", ".lt")))
                    if name.endswith(".glsl"):
                        validate.expand(self.files, name)

    def test_packaged_credits_match_pinned_sources(self):
        # Pin the entire notice, including conditions and disclaimers.
        # PROVENANCE.md records the source and scope of these notices.
        expected = {
            "LICENSE.Bruneton": "f5dd0ba32938bbaa761d7915b4314ad730ea6fe9d68c67e9f7e09b01ae536c19",
            "LICENSE.Hoskins": "55905edcfa8d419563983c2b0fe4d8e6d8dcc9fd2da57757a1d5f1a551039476",
        }
        source = self.files["PROVENANCE.md"].decode()
        for name, digest in expected.items():
            self.assertEqual(hashlib.sha256(self.files[name]).hexdigest(), digest, name)
            self.assertIn(name, source)
        for credit in ("2017 Eric Bruneton", "2008 INRIA", "Krzysztof Narkowicz",
                       "CC0-1.0", "David Hoskins", "ltDropRandom", "ltWetHash", "GPL-3.0-only"):
            self.assertIn(credit, source)
        self.assertIn("CC0-1.0", self.files["shaders/passes/display_fsh.glsl"].decode())

    def test_every_program_links_to_both_sources(self):
        self.assertEqual(set(build.DIMS), {"world0", "world-1", "world1"})
        self.assertTrue({"shadow", "gbuffers_terrain", "gbuffers_water", "gbuffers_block",
                         "deferred", "composite", "final"} <= build.PROGRAMS.keys())
        for name in validate.programs(self.files):
            dim = build.DIMS[name.split("/")[1]]
            for stage in (".vsh", ".fsh"):
                with self.subTest(name=name, stage=stage):
                    src = validate.expand(self.files, name + stage)
                    self.assertTrue(src.startswith("#version 430 compatibility"))
                    self.assertIn("#define LT_" + dim, src)
                    self.assertRegex(src, r"\bvoid\s+main\s*\(")

    def test_bad_includes(self):
        files = {"root": b'#include "/lib/a.glsl"\n'}
        with self.assertRaisesRegex(ValueError, "Missing include"):
            validate.expand(files, "root")
        files["shaders/lib/a.glsl"] = files["root"]
        with self.assertRaisesRegex(ValueError, "Cyclic include"):
            validate.expand(files, "root")

    def test_voxy_buffers(self):
        for dim in build.DIMS:
            spec = json.loads(self.files[f"shaders/{dim}/voxy.json"])
            for layer in ("opaque", "translucent"):
                source = validate.voxy_fragment(self.files, dim, layer)
                buffers = spec[layer + "DrawBuffers"]
                self.assertTrue(buffers)
                self.assertEqual(len(set(buffers)), len(buffers))
                self.assertIn("void voxy_emitFragment", source)
                for idx in range(len(buffers)):
                    self.assertRegex(source, rf"layout\s*\(\s*location\s*=\s*{idx}\s*\)\s*out")

    def test_profiles(self):
        profiles = validate.profile_options(self.files)
        self.assertTrue({"FAST", "BALANCED", "QUALITY"} <= profiles.keys())
        for preset, options in profiles.items():
            with self.subTest(preset=preset):
                chosen = validate.configure(self.files, options)
                config = chosen[validate.CONFIG].decode()
                self.assertIn("#define LT_GI_RAYS " + options["LT_GI_RAYS"], config)
                self.assertIn("shadowMapResolution = " + options["shadowMapResolution"], config)
                self.assertEqual("#define LT_REFLECT" in [line.strip() for line in config.splitlines()],
                                 options["LT_REFLECT"])

    def test_reproducible_archive_and_checksum(self):
        # Redirect only the pack destination. Use the real source mapping and
        # never touch dist/ or require a checkout of any other repository.
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent) as folder:
            root = Path(folder)
            (root / "VERSION").write_bytes(self.files["VERSION"])
            with patch.object(build, "ROOT", root), patch.object(build, "sources", return_value=self.files):
                with contextlib.redirect_stdout(io.StringIO()):
                    pack = build.build()
                    first = pack.read_bytes()
                    self.assertEqual(first, build.build().read_bytes())
                checksum = pack.with_suffix(".zip.sha256").read_text(encoding="ascii").split()
                self.assertEqual(checksum, [hashlib.sha256(first).hexdigest(), pack.name])
                notices = release.write_notices(pack).read_bytes()
                with ZipFile(pack) as archive:
                    for name in ("PROVENANCE.md", "LICENSE.Bruneton", "LICENSE.Hoskins", "LICENSE.MIT"):
                        self.assertIn(archive.read(name), notices, name)
                    self.assertIsNone(archive.testzip())
                    self.assertEqual(archive.namelist(), sorted(self.files))
                    for name, data in self.files.items():
                        self.assertEqual(archive.read(name), data, name)


if __name__ == "__main__":
    unittest.main()
