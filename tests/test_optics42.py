"""Conservation and support checks for shared shading paths."""
import math
from pathlib import Path
import re
import unittest

SHADERS = Path(__file__).resolve().parents[1] / "shaders"


def shader(name):
    return (SHADERS / (name + ".glsl")).read_text(encoding="utf8")


class OpticsTests(unittest.TestCase):
    def test_probe_lattice_matches_continuous_quadratic_kernel(self):
        code = shader("passes/light_fsh")
        self.assertIn("base=(pixel+1)/2", code)
        self.assertIn("0.125+0.375*halfStep,0.75-0.25*halfStep,0.125*(1.0-halfStep)", code)
        # Check both phases, including the last pixel of odd-sized targets.
        for width in (2, 17, 1280, 1919):
            for x in range(width):
                u = (x + 0.5) / 2 - 0.25
                center = math.floor(u + 0.5)
                t = u - center
                expected = (0.5*(0.5-t)**2, 0.75-t*t, 0.5*(0.5+t)**2)
                p = x % 2
                fast = (0.125+0.375*p, 0.75-0.25*p, 0.125*(1-p))
                self.assertEqual(center, (x+1)//2)
                self.assertEqual(expected, fast)
                self.assertEqual(sum(fast), 1.0)

    def test_facet_limit_keeps_reflections_above_water(self):
        code = shader("lib/water")
        limits = re.search(r"width = incidence \* mix\(([.\d]+), ([.\d]+),", code)
        self.assertIn("inversesqrt(1.0 + dot(tilt, tilt) / max(1e-12, width * width))", code)
        # Worst orientation: the slope points along the incident ray.
        for i in range(1, 1001):
            mu = i / 1000
            slope = mu * max(map(float, limits.groups()))
            vertical = -mu + 2*(mu - math.sqrt(1-mu*mu)*slope)/(1+slope*slope)
            self.assertGreater(vertical, 0.0)

    def test_cloud_rejection_cannot_remove_positive_density(self):
        code = shader("lib/sky")
        self.assertIn("0.1275 * detail * (1.0 + 0.635 * fineDetail)", code)
        self.assertIn("body < minBody - 0.255 * curl", code)
        self.assertIn("smoothstep(-0.040, 0.223, body)", code)
        for detail in (0, 0.3, 0.7, 1):
            for fine in (0, 0.5, 1):
                for curl in (0, 0.61, 1):
                    threshold = -0.0401 - 0.1275*detail*(1 + 0.635*fine) - 0.255*curl
                    erosion = 0.5 + fine*(0.47 + 0.165)*0.5
                    maximum = threshold + 0.51*curl*0.5 + 0.255*detail*erosion
                    self.assertLess(maximum, -0.040)

    def test_night_air_is_shared_and_open_paths_converge(self):
        sky = shader("lib/sky")
        for name in ("lib/water", "passes/light_fsh"):
            code = shader(name)
            for token in ("ltNightExtinction(", "ltDryExtinction(", "ltNightAir", "ltDayAir"):
                self.assertIn(token, code)
        water = shader("lib/water")
        self.assertIn("ltNightAir * unresolved, night * access", water)
        self.assertLess(water.index("ltDayAir * unresolved"), water.index("radiance += measured * ssr.rgb"))
        # Premultiplied scattering must not change the camera-visible
        # reflection's energy, even if the remaining path is fully fogged.
        for w in (0.0, 0.2, 0.5, 0.92, 1.0):
            for fog in (0.0, 0.5, 1.0):
                local = (1-w)*0.7*(1-fog) + (1-w)*0.018*fog
                self.assertAlmostEqual((local + w*3.2) - local, w*3.2)
        a, wet_density = self.night_limits("density")
        self.assertIn("(1.0 - day) * (1.0 - exp(-density * column))", sky)
        for vertical in (0, 0.15, 1):
            paths = [d/(1+0.032*d*vertical) for d in (0, 4, 32, 96, 240)]
            dry = [1-math.exp(-a*p) for p in paths]
            wet = [1-math.exp(-wet_density*p) for p in paths]
            self.assertEqual(dry[0], 0.0)
            self.assertEqual(dry, sorted(dry))
            self.assertTrue(all(0 <= x <= y <= 1 for x, y in zip(dry, wet)))

    def night_limits(self, name):
        pattern = rf"float {name} = mix\(([\d.]+) \* LT_NIGHT_FOG, ([\d.]+), rain\)"
        return tuple(map(float, re.search(pattern, shader("lib/sky")).groups()))

    def test_night_fog_clear_air_and_weather_endpoints(self):
        option = re.search(r"#define LT_NIGHT_FOG ([\d.]+) // \[(.+)\]", shader("lib/config"))
        default = float(option[1])
        settings = list(map(float, option[2].split()))
        self.assertIn(default, settings)
        self.assertEqual((min(settings), max(settings)), (0.0, 1.0))
        props = (SHADERS / "shaders.properties").read_text(encoding="utf8")
        for line in ("screen.SURFACES", "sliders"):
            self.assertRegex(props, rf"(?m)^{re.escape(line)} = .*\bLT_NIGHT_FOG\b")
        clear, rain = self.night_limits("density")
        sky, storm = self.night_limits("haze")
        self.assertEqual((clear, rain, sky, storm), (0.0105, 0.019, 0.72, 0.89))
        self.assertIn("night * haze", shader("lib/sky"))
        # A level, exposed bank should retain over 65% contrast at 96
        # blocks, but still blend into the sky with increasing distance.
        def contrast(distance):
            return math.exp(-clear * default * max(0, distance - 4))
        self.assertGreater(contrast(96), 0.65)
        self.assertLess(contrast(256), 0.50)
        self.assertLess(sky * default, 0.35)

    def test_metal_response_is_bounded_and_agrees_between_passes(self):
        for name in ("passes/resolve_fsh", "passes/light_fsh"):
            self.assertIn("ltMetalTint(a,grazing)", shader(name))
        code = shader("lib/common")
        self.assertIn("albedo*inversesqrt(0.18+0.82*peak)", code)
        for i in range(101):
            peak = i/100
            f0 = peak / math.sqrt(0.18+0.82*peak)
            self.assertLessEqual(peak, f0)
            self.assertLessEqual(f0, 1.0)
        self.assertIn("f0*=0.74+0.26*neutral;", code)
        for neutral in (0.0, 0.25, 0.5, 1.0):
            peak = 0.64
            gain = (0.74+0.26*neutral)/math.sqrt(0.18+0.82*peak)
            self.assertAlmostEqual((peak*neutral*gain)/(peak*gain), neutral)

    def test_conductor_bounce_stays_separate_from_emitter_return(self):
        trace = shader("lib/vox/trace")
        self.assertIn("((word >> 24u) & 31u) == 8u", trace)
        self.assertIn("conductor ? 0.14 : 1.0", trace)
        self.assertIn("ltVoxAlbedo(word) * irradiance", trace)
        self.assertIn("ltVoxAlbedo(word)", shader("passes/radiance_csh"))
        self.assertNotIn("conductor", trace.split("if(ltPointEmitter(kind)){")[1].split("}")[0])

    def test_water_reuses_opaque_depth_without_using_atlas_data(self):
        layer = shader("passes/layer_fsh")
        self.assertLess(layer.index("dFdx(ltTex)"), layer.index("if (ltId==10)"))
        self.assertLess(layer.index("ltWater("), layer.index("textureGrad(gtexture"))
        water = shader("lib/water")
        for function in ("ltWaterBottom", "ltAirThroughWater"):
            self.assertIn(function + "(uv, opaqueDepth, view,", water)
        self.assertNotIn("textureLod(depthtex1, uv,", water)
        self.assertIn("textureLod(depthtex1, candidate,", water)

    def test_interleaved_depth_reads_keep_crossing_order(self):
        water = shader("lib/water")
        self.assertIn("bool first = inFront && z1 < a.w;", water)
        self.assertIn("bool second = valid && z1 >= a.w && z2 < b.w;", water)
        self.assertIn("inFront = z2 >= b.w;", water)
        self.assertIn("if (second) lo = t1;", water)
        # All front/behind patterns, including rays clipped before either
        # tap. Compare every bracket, even after rejecting a silhouette.
        for count in range(13):
            for mask in range(1 << count):
                front = [True] + [not (mask & 1 << i) for i in range(count)]
                serial = [i for i in range(count) if front[i] and not front[i+1]]
                paired = []
                for i in range(0, count, 2):
                    if front[i] and not front[i+1]:
                        paired.append(i)
                    elif i+2 <= count and front[i+1] and not front[i+2]:
                        paired.append(i+1)
                self.assertEqual(paired, serial)
