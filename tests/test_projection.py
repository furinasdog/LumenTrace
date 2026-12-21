"""Numerical contracts for the walking camera and depth across shader passes."""
from itertools import product
from math import cos, dist, hypot, sin
from pathlib import Path
import re
import struct
import unittest


def translate(p, offset, scale=1.0):
    return tuple(x + scale * y for x, y in zip(p, offset))


def rotate(pair, angle):
    x, y = pair
    c, s = cos(angle), sin(angle)
    return c * x - s * y, s * x + c * y


class Camera:
    """Analytic perspective with independent rigid transforms in M and P.

    M yaws and translates. P applies walking tilt and displacement before
    an asymmetric frustum. Coordinates are relative to the world anchor.
    """
    def __init__(self, yaw, tilt, shift, bob):
        self.yaw, self.tilt = yaw, tilt
        self.shift, self.bob = shift, bob

    def view(self, p, w=1):
        x, y, z = translate(p, self.shift, -w)
        x, z = rotate((x, z), self.yaw)
        return x, y, z

    def inverse_view(self, v, w=1):
        x, y, z = v
        x, z = rotate((x, z), -self.yaw)
        return translate((x, y, z), self.shift, w)

    def clip(self, p, w=1):
        x, y, z = translate(self.view(p, w), self.bob, -w)
        y, z = rotate((y, z), self.tilt)
        return 0.83*x - 0.02*z, 1.47*y + 0.01*z, -1.001*z - 0.1*w, -z

    def inverse_projection(self, x, y, z, w):
        h = (1.001*w - z) / 0.1
        y, depth = rotate(((y + 0.01*w) / 1.47, -w), -self.tilt)
        return translate(((x - 0.02*w) / 0.83, y, depth), self.bob, h), h

    def eye_ray(self, u, v):
        # Column 2 of inverse(P) is the image of clip vector (0, 0, 1, 0).
        center, hw = self.inverse_projection(0, 0, 1, 0)
        offset = tuple(x / hw for x in center)
        point, w = self.inverse_projection(2*u - 1, 2*v - 1, 0, 1)
        delta = self.inverse_view(translate(point, offset, -w), 0)
        return self.inverse_view(offset), tuple(x / hypot(*delta) for x in delta)


REST = (0, 0, 0)
WALK = Camera(0.43, 0.056, (0.01, -0.07, 0.02), (-0.03, 0.08, -0.012))
UVS = ((0.5, 0.5), (0.013, 0.94), (0.991, 0.006), (0.66, 0.31))


class ProjectionTests(unittest.TestCase):
    def test_native_radial_depth_round_trip(self):
        cameras = (Camera(0, 0, REST, REST), Camera(-0.7, 0, WALK.shift, REST),
                   Camera(0, 0.04, REST, WALK.bob), WALK)
        for cam, uv, radius in product(cameras, UVS, (0.21, 3.5, 85)):
            eye, ray = cam.eye_ray(*uv)
            self.assertLess(dist(cam.view(eye), cam.bob), 1e-12)
            point = translate(eye, ray, radius)
            self.assertAlmostEqual(dist(point, eye), radius)
            x, y, _, w = cam.clip(point)
            self.assertGreater(w, 0)
            self.assertLess(dist((x / w, y / w), tuple(2*t - 1 for t in uv)), 1e-12)

    def test_voxy_clip_w_is_not_radial_depth(self):
        for uv, radius in product(UVS, (68, 180.25, 2048, 7860)):
            eye, ray = WALK.eye_ray(*uv)
            point = translate(eye, ray, radius)
            frag_w = 1.0 / WALK.clip(point)[3]
            # Both distant terrain and water store 1/gl_FragCoord.w in FP16.
            stored, = struct.unpack("e", struct.pack("e", 1.0 / frag_w))
            radial = stored / WALK.clip(ray, 0)[3]
            self.assertAlmostEqual(radial, radius, delta=radius / 2048)
            self.assertLess(dist(translate(eye, ray, radial), point), radius / 2048)

    def test_reprojection_changes_origin_for_geometry_only(self):
        before = Camera(0.49, -0.04, (-0.03, 0.02, 0), (0.04, -0.09, 0.01))
        anchor, old_anchor = (16.04, 9.0, -8.0), (15.91, 9.03, -8.1)
        delta = translate(anchor, old_anchor, -1)
        eye, ray = WALK.eye_ray(0.49, 0.82)
        point = translate(eye, ray, 1.25)
        old = translate(point, delta)
        x, y, _, w = before.clip(old)
        old_eye, old_ray = before.eye_ray(0.5 + 0.5*x/w, 0.5 + 0.5*y/w)
        depth = dist(before.view(old), before.bob)
        restored = translate(old_eye, old_ray, depth)
        self.assertLess(dist(translate(restored, old_anchor), translate(point, anchor)), 1e-12)
        # Ignoring the previous projection offset would reject this probe.
        self.assertGreater(abs(hypot(*before.view(old)) - depth), 0.012 + 0.006*1.25)
        fixed = Camera(before.yaw, before.tilt, REST, REST)
        self.assertEqual(before.clip(ray, 0), fixed.clip(ray, 0))

    def test_depth_conventions_at_shader_boundaries(self):
        def shader(name):
            text = (Path(__file__).resolve().parents[1] / "shaders" / name).read_text("utf-8")
            return re.sub(r"//[^\n]*|/\*.*?\*/|\s+", "", text, flags=re.S)

        common = shader("lib/common.glsl")
        self.assertIn("gbufferProjectionInverse[2]", common)
        self.assertRegex(common, r"gbufferProjection\*vec4\(\w+,0(?:\.0)?\)\)\.w")
        self.assertRegex(shader("passes/surface_fsh.glsl"), r"length\(\w+-ltEye\(\)\)")
        for layer in ("opaque", "translucent"):
            self.assertIn("gl_FragCoord.w", shader(f"voxy/voxy_{layer}.glsl"))
        self.assertIn("ltDistance(", shader("passes/light_fsh.glsl"))
        self.assertGreaterEqual(shader("passes/resolve_fsh.glsl").count("ltDistance("), 2)
        for stage in ("indirect", "resolve"):
            text = shader(f"passes/{stage}_fsh.glsl")
            self.assertIn("cameraPosition-previousCameraPosition", text)
            self.assertIn("gbufferPreviousProjection", text)
            self.assertIn("gbufferPreviousModelView", text)
            self.assertRegex(text, r"length\(\w+\.xyz-ltPastOffset\)")
