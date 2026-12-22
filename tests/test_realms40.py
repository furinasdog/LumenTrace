"""Geometric and spectral checks for the End and Nether."""
import math
from pathlib import Path
import re
import unittest


def shader(name):
    return (Path(__file__).resolve().parents[1] / "shaders" / name).read_text("utf8")


def vector(src, label):
    triple = re.search(label + r".*?vec3\(([-\d., ]+)\)", src)[1]
    return tuple(map(float, triple.split(",")))


class RealmsTests(unittest.TestCase):
    def test_orbital_silhouette_and_key_share_the_world_axis(self):
        common = shader("lib/common.glsl")
        orbit = shader("lib/sky/orbits.glsl")
        sky = shader("lib/sky/end.glsl")
        self.assertEqual(sky.count("vec3 axis = ltEndAxis();"), 2)
        self.assertIn("vec3 axis=ltEndAxis()", common)
        # Transform the world-space light into the orbital frame. From
        # the island its central cone clears the planet, but the outer
        # wing crosses the limb. The ring plane is not edge-on.
        x, y, z = vector(common, "const vec3 lt_bh_axis =")
        axis = (0, y, math.hypot(x, z))
        planet = vector(orbit, "const vec3 lt_planet_center =")
        normal = vector(orbit, "const vec3 lt_ring_normal =")
        radius = float(re.search(r"lt_planet_radius = ([\d.]+)", orbit)[1])
        critical = float(re.search(r"angular_radius = clamp\(([\d.]+)", sky)[1])

        def cosine(v):
            return sum(a*b for a, b in zip(axis, v)) / (math.hypot(*axis) * math.hypot(*v))

        clearance = math.acos(cosine(planet)) - math.asin(radius / math.hypot(*planet))
        self.assertLess(math.atan(critical), clearance)
        self.assertLess(clearance, math.atan(critical * 3))
        self.assertGreater(cosine(normal), 0)
        self.assertLess(cosine(normal), critical)

    def test_local_lights_keep_separate_spectra(self):
        src = shader("lib/emitters.glsl")
        lamp = vector(src.split("#ifdef LT_NETHER")[1].split("#endif")[0], "kind==11u")
        lava = vector(src, "kind==13u")
        cool = vector(src, "kind==12u")
        for c in (1, 2):
            self.assertLess(lava[c], lamp[c])
            self.assertLess(lamp[c], cool[c])
        for path in ("passes/light_fsh.glsl", "lib/vox/points.glsl", "lib/vox/trace.glsl"):
            self.assertIn("ltEmitterTint(", shader(path))
