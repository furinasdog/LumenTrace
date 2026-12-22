"""Shared lighting conventions for the primary, probe and voxel passes."""
import re
import unittest

import build


class IrradianceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files = build.sources()
        cls.model = cls.files["shaders/lib/irradiance.glsl"].decode()
        cls.light = cls.files["shaders/passes/light_fsh.glsl"].decode()
        cls.vox = cls.files["shaders/lib/vox/trace.glsl"].decode()

    def test_directional_light_agrees_with_cached_visibility(self):
        compute = self.files["shaders/passes/radiance_csh.glsl"].decode()
        self.assertIn("ltKeyAxis(sun)", compute)
        self.assertNotIn("&& day>0.0", compute)
        for src in (self.light, self.vox):
            for term in ("ltKeyAxis(sun)", "ltKeySpectrum(sun)", "ltBeamWeather(rain)"):
                self.assertIn(term, src)
        self.assertIn("sun.y < 0.0 ? -sun : sun", self.model)
        self.assertIn("solar * ltSolarWeight(sun)", self.model)
        self.assertIn("return smoothstep(0.0, 0.21, sun.y)", self.model)
        self.assertRegex(self.model, r"lunar \* smoothstep\(0\.0, [\d.]+, -sun.y\)")

    def test_surface_normal_and_probe_share_the_dome(self):
        probes = self.files["shaders/lib/probes.glsl"].decode()
        for src, normal in ((self.light, "n"), (self.vox, "face"), (probes, "worldNormal")):
            self.assertIn(f"ltAmbientField({normal}.y,", src)
        self.assertIn("worldNormal=ltNormal(lm.xy)", probes)
        self.assertIn("ambient+=nightVision", self.light)
        self.assertNotIn("ambient=vec3(", self.light)

    def test_hemisphere_endpoints_and_wall_average(self):
        dome = self.model.split("vec3 ltAmbientField(")[1]
        self.assertIn("(upper + lower) + y * (upper - lower)", dome)
        pairs = re.findall(r"vec3 upper = vec3\(([^)]+)\);\s*vec3 lower = vec3\(([^)]+)\);", dome)
        self.assertEqual(len(pairs), 2)
        for index, (top, base) in enumerate(pairs):
            upper = tuple(map(float, top.split(",")))
            lower = tuple(map(float, base.split(",")))
            for a, b in zip(upper, lower):
                self.assertGreater(min(a, b), 0)
                values = [0.5 * ((a + b) + y * (a - b)) for y in (-1, 0, 1)]
                self.assertAlmostEqual(values[0], b)
                self.assertAlmostEqual(values[1], (a + b) / 2)
                self.assertAlmostEqual(values[2], a)
            if index == 0:
                self.assertGreater(lower[0], upper[0])
            else:
                self.assertGreater(upper[2], lower[2])

    def test_scalar_lamp_budget(self):
        probes = self.files["shaders/lib/probes.glsl"].decode()
        self.assertIn("ltLampField(block,share)", self.light)
        self.assertIn("ltLampField(lamp,pointShare)", self.vox)
        self.assertIn("ltLampField(lm.z,0.0)", probes)
        gains = re.findall(r"gain = ([\d.]+) \+ ([\d.]+) \* pool( \* level \* level)?;", self.model)
        self.assertEqual(len(gains), 3)
        for tail, core, narrow in gains:
            energy = [x**4 * (float(tail) + float(core) * x**(6 if narrow else 4))
                      for x in (i / 15 for i in range(16))]
            self.assertEqual(energy[0], 0.0)
            self.assertEqual(energy, sorted(energy))
            self.assertLess(energy[8], 0.05 * energy[15])

    def test_resolved_lamp_cannot_darken_a_wall(self):
        points = self.files["shaders/lib/vox/points.glsl"].decode()
        shoulder = float(re.search(r"share=resolved/\(([\d.]+)\+resolved\)", points)[1])
        replace = float(re.search(r"1.0 - ([\d.]+) \* share", self.model)[1])
        lamp = self.model.split("vec3 ltLampField")[1].split("#ifdef LT_OVERWORLD")[1]
        tail, core = map(float, re.search(r"gain = ([\d.]+) \+ ([\d.]+)", lamp).groups())
        # Maximum unresolved luminance, white surface and full light level.
        diffuse = (tail + core) * (0.2126 + 0.7152 * 0.56 + 0.0722 * 0.27)
        totals = [diffuse * (1 - replace * p / (shoulder + p)) + p
                  for p in (i / 512 for i in range(513))]
        self.assertEqual(totals, sorted(totals))

    def test_pane_colour_uses_only_excess_transmission(self):
        layer = self.files["shaders/passes/layer_fsh.glsl"].decode()
        self.assertIn("trans-vec3(neutral)", layer)
        self.assertIn("1.0-neutral*(1.0-f)", layer)
        def coefficients(pattern):
            return map(float, re.search(pattern, layer).groups())

        base, grazing = coefficients(r"float f=([\d.]+)\+([\d.]+)\*edge")
        normal, slope = coefficients(r"path=texel.a\*\(([\d.]+)\+([\d.]+)\*edge")
        clear, dye = coefficients(r"trans=exp2\(-path\*\(([\d.]+)\+([\d.]+)\*")
        for pigment in ((1, 1, 1), (0.4, 0.6, 0.85), (0.5, 0.02, 0.1)):
            for edge in (0, 0.5, 1):
                f = base + grazing * edge**5
                path = 0.4 * (normal + slope * edge**2)
                trans = [2**(-path * (clear + dye * (1 - x))) for x in pigment]
                alpha = 1 - min(trans) * (1 - f)
                self.assertTrue(0 < alpha < 1)
                for t in trans:
                    transmitted = 1 - alpha + (t - min(trans)) * (1 - f)
                    self.assertAlmostEqual(transmitted, t * (1 - f))
                    self.assertLessEqual(transmitted + f, 1.0)

    def test_twilight_fill_does_not_flip_with_the_key(self):
        self.assertIn("solar=ltSolarWeight(sun)", self.light)
        self.assertIn("sunlight=solar*direct", self.light)
        self.assertIn("solar*visibility*smoothstep", self.light)
        for prefix in ("float softLight=", "float skyReturn=", "rgb*=(1.0+"):
            line = next(line for line in self.light.splitlines() if prefix in line)
            self.assertIn("sunlight", line)
        # Worst case: an east-facing wall flips from full visibility to
        # zero. Within a small step of the horizon the weight should be
        # sub-perceptual in either direction, even before tone mapping.
        widths = re.findall(r"smoothstep\(0\.0, ([\d.]+), -?sun\.y\)", self.model)
        self.assertEqual(len(widths), 2)
        for width in map(float, widths):
            self.assertGreater(width, 0.0)
            t = min(1.0, 0.001 / width)
            self.assertLess(t * t * (3 - 2 * t), 1 / 1024)

    def test_only_uncached_hits_estimate_visibility(self):
        primary, fallback = self.vox.split("vec3 ltVoxFallback(")
        self.assertNotIn("smoothstep(0.53, 0.98, sky)", primary)
        self.assertIn("visibility *= smoothstep(0.53, 0.98, sky)", fallback)
        self.assertIn("ltVoxFallback(", self.files["shaders/lib/water.glsl"].decode())
        layer = self.files["shaders/passes/layer_fsh.glsl"].decode()
        self.assertIn("ltAmbientField(n.y,ltLevel.y,day,rain)", layer)

    def test_independent_occluders(self):
        shadow = self.files["shaders/lib/shadow.glsl"].decode()
        self.assertIn("distant=ltEndFarVisibility", shadow)
        self.assertIn("farLight=ltEndFarVisibility", self.light)
        self.assertIn("return min(vertex, contact)", self.model)
        self.assertIn("ltAmbientVisibility(ao,contact)", self.light)
        self.assertIn("irradiance=diffuse+key*direct;", self.light)
        self.assertNotIn("local*=1.0-0.88*openShade", self.light)
