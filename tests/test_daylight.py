"""Material, settings and radiometric invariants shared across the passes."""
from pathlib import Path
import re
import unittest


def read(name):
    return (Path(__file__).resolve().parents[1] / "shaders" / name).read_text("utf8")


class DaylightTests(unittest.TestCase):
    def test_flames_are_transparent_emitters(self):
        groups = dict(re.findall(r"^block[.]100(\d+) = (.*)$", read("block.properties"), re.M))
        self.assertEqual(set(groups["14"].split()), {"fire", "soul_fire"})
        self.assertTrue({"furnace:lit=true", "blast_furnace:lit=true", "smoker:lit=true"}
                        <= set(groups["11"].split()))
        write = read("lib/vox/write.glsl")
        self.assertIn("colour.b > colour.r", write)
        self.assertIn("id == 14 || (id == 16", write)
        self.assertIn("shape << 29u", write)
        self.assertIn("ltId==14", read("passes/shadow_fsh.glsl"))
        self.assertIn("if (ltFlameCell(word)) continue", read("lib/vox/trace.glsl"))
        self.assertIn("ltFlameCell(word)", read("passes/radiance_csh.glsl"))
        light = read("passes/light_fsh.glsl").split("void main()", 1)[1]
        branch = light.split("if(id==14)", 1)[1].split("}", 1)[0]
        self.assertIn("return;", branch)
        self.assertNotIn("direct", branch)

    def test_leaf_and_ground_controls(self):
        props = read("shaders.properties")
        for setting in ("LT_LEAF_WIND", "LT_GROUND_FILTER"):
            for group in ("screen.SURFACES", "sliders"):
                line = next(row for row in props.splitlines() if row.startswith(group + " ="))
                self.assertIn(setting, line.split())
            for locale in ("zh_cn", "en_us"):
                labels = read("lang/" + locale + ".lang")
                self.assertIn("option." + setting + "=", labels)
                self.assertIn("option." + setting + ".comment=", labels)
            choices = re.search(setting + r" (\S+) // \[([^]]+)\]", read("lib/config.glsl"))
            self.assertEqual(float(choices[1]), 1.0)
            self.assertIn("0.0", choices[2].split())
            if setting == "LT_GROUND_FILTER":
                slope = float(re.search(r"weight=([.\d]+)\*ground", read("passes/surface_fsh.glsl"))[1])
                self.assertLess(slope * max(map(float, choices[2].split())), 1.0)

    def test_shoulder_keeps_detail_and_black_point(self):
        code = read("passes/light_fsh.glsl")
        shoulder = float(re.search(r"high=max.*?-([\d.]+)\);", code)[1])
        gain = float(re.search(r"([\d.]+)\*day\*sunlight\*high", code)[1])
        self.assertLess(gain * shoulder, 1.0)
        for direct in (0.0, 0.5, 1.0):
            xs = [i / 128 for i in range(513)]
            ys = [x / (1.0 + gain * direct * max(0.0, x - shoulder)) for x in xs]
            self.assertEqual(ys[0], 0.0)
            self.assertTrue(all(a < b for a, b in zip(ys, ys[1:])))
            self.assertTrue(all(y == x for x, y in zip(xs, ys) if x <= shoulder))
