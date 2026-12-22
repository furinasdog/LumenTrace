"""Optical and depth invariants at the water interface."""
from math import exp
from pathlib import Path
import re
import unittest


def shader(path):
    source = (Path(__file__).resolve().parents[1] / "shaders" / path).read_text("utf-8")
    return re.sub(r"//[^\n]*|/\*.*?\*/|\s+", "", source, flags=re.S)


class WaterTests(unittest.TestCase):
    def test_submerged_reflection_traverses_both_segments_once(self):
        water = shader("lib/water.glsl")
        resolve = shader("passes/resolve_fsh.glsl")
        self.assertIn("travel=length(hit-origin)", water)
        self.assertIn("ltWaterTransmission(travel)", water)
        self.assertIn("ltWaterTransmission(range)", water)
        self.assertLess(resolve.index("ltWaterTransmission(path)"), resolve.index("#ifdefLT_TEMPORAL"))
        self.assertLess(resolve.index("texelFetch(depthtex0"), resolve.index("ltWaterTransmission(path)"))
        coeffs = re.search(r"exp\(-path\*vec3\(([^)]+)\)\)", shader("lib/water_light.glsl"))[1]
        red, green, blue = map(float, coeffs.split(","))
        self.assertGreater(red, green)
        self.assertGreater(green, blue)
        self.assertGreater(blue, 0)
        for coefficient in (red, green, blue):
            def transport(light, path):
                return 0.08 + (light - 0.08) * exp(-coefficient * path)
            for eye in (0.001, 0.2, 4.0):
                mirror = transport(1.2, 21.0 - eye)
                self.assertAlmostEqual(transport(mirror, eye), transport(1.2, 21.0))

    def test_irradiance_path_uses_floor_depth_and_preserves_the_shore(self):
        code = shader("lib/water.glsl")
        self.assertIn("column=clamp(pos.y-floorPos.y,0.0,path)*access", code)
        coeffs = re.search(r"column\*vec3\(([^)]+)\)", code)[1]
        red, green, blue = map(float, coeffs.split(","))
        self.assertLess(exp(-8 * red), exp(-8 * green))
        self.assertGreater(exp(-8 * green), exp(-8 * blue))
        # Light crossing the upper column favours jade. For an extended
        # sight line, the deep water absorbs more green than blue.
        near, far = re.search(r"extinction=mix\(vec3\(([^)]+)\),vec3\(([^)]+)\),deep\)", code).groups()
        shallow = list(map(float, near.split(",")))
        deep = list(map(float, far.split(",")))
        self.assertLess(shallow[1], shallow[2])
        self.assertGreater(deep[1], deep[2])
        for a, b in zip(shallow, deep):
            self.assertTrue(0 < a < b)
            self.assertLess(exp(-12 * b), 0.15)
            self.assertGreater(exp(-0.5 * a), 0.9)
        self.assertGreater(exp(-0.5 * red), 0.90)
        self.assertLess(exp(-8 * blue), 0.65)

    def test_thin_aquatic_plants_do_not_form_mirror_cubes(self):
        groups = (Path(__file__).resolve().parents[1] / "shaders/block.properties").read_text("utf8")
        plants = re.search(r"^block\.10002 = (.+)$", groups, re.M)[1].split()
        self.assertTrue({"kelp", "kelp_plant", "tall_seagrass", "seagrass"} <= set(plants))
        self.assertIn("if(id==2||", shader("lib/vox/write.glsl"))

    def test_dynamic_meshes_cast_shadows_without_filling_voxels(self):
        shadow = shader("passes/shadow_vsh.glsl")
        self.assertIn("blockSample=blockSample&&renderStage!=MC_RENDER_STAGE_ENTITIES;", shadow)
        self.assertIn("if(blockSample)ltVoxelWrite(", shadow)
        self.assertLess(shadow.index("ltVoxelWrite("), shadow.index("gl_Position="))
        self.assertNotIn("return;", shadow)

    def test_aperture_opens_only_at_a_visible_upper_interface(self):
        code = shader("lib/water.glsl")
        self.assertIn("floatclearance=pos.y-ltEye().y", code)
        self.assertIn("if(underwater&&plane.y<-0.85&&rd.y>0.0&&clearance>=0.0)", code)
        self.assertIn("exposed=textureLod(colortex8,uv,0.0).rgb", code)
        self.assertLess(code.index("returnexposed;"), code.index("ssr=ltScreenReflection"))
        self.assertIn("returnmix(submerged,exposed,airCover);", code)
        self.assertIn("!underwater&&plane.y>0.85&&rd.y<0.0&&clearance<=0.0", code)
        self.assertIn("mix(radiance,exposed,bedCover)", code)
        bounds = re.search(r"cover=1.0-smoothstep\(([.\d]+)\*near,([.\d]+)\*near,clearance", code)
        a, b = map(float, bounds.groups())
        self.assertTrue(0 < a < b)
        def coverage(distance):
            u = min(1.0, max(0.0, (distance / 0.05 - a) / (b - a)))
            return 1.0 - u*u*(3.0-2.0*u)
        self.assertEqual(coverage(0.016), 1.0)
        self.assertEqual(coverage(0.15), 0.0)
        values = [coverage(i / 1000) for i in range(151)]
        self.assertTrue(all(0 <= x - y < 0.06 for x, y in zip(values, values[1:])))

    def test_near_water_keeps_transmission_at_grazing_angles(self):
        water = shader("lib/water.glsl")
        # Test the limiting case of a perfectly flat facet at the horizon.
        self.assertIn("ltSurfaceProximity(-clearance,plane.y)", water)
        self.assertIn("smoothstep(0.82,0.99,up)", water)
        a, b = map(float, re.search(r"1.0-smoothstep\(([.\d]+),([.\d]+),height\)", water).groups())
        k = float(re.search(r"fresnel\*=inversesqrt\(1.0\+([.\d]+)\*proximity\*fresnel\*fresnel\)", water)[1])

        def reflection(height, f=1.0):
            u = min(1.0, max(0.0, (height - a) / (b - a)))
            proximity = 1.0 - u*u*(3.0 - 2.0*u)
            return f / (1.0 + k * proximity * f*f)**0.5

        self.assertLess(reflection(0.15), 0.40)
        self.assertAlmostEqual(reflection(1.5), 1.0)
        # Do not erase dim ripples by uniformly scaling all angles.
        self.assertGreater(reflection(0.15, 0.1), 0.09)
        self.assertGreater(reflection(0.15, 0.5), 0.25)
        for values in ([reflection(i / 1000) for i in range(1501)],
                       [reflection(0.15, i / 1000) for i in range(1001)]):
            self.assertTrue(all(0.0 <= y - x < 0.01 for x, y in zip(values, values[1:])))
        self.assertLess(water.index("fresnel*=inversesqrt"), water.index("ssr=ltScreenReflection"))

    def test_close_surface_survives_clip_without_occluding_the_bank(self):
        geometry = shader("passes/geometry_vsh.glsl")
        layer = shader("passes/layer_fsh.glsl")
        shrink = float(re.search(r"mix\(gl_Position.w,gl_Position.z,([\d.]+)\)", geometry)[1])
        self.assertLess(geometry.index("ltNativeClipZ=gl_Position.z"), geometry.index("mix(gl_Position.w"))
        self.assertIn("ltNativeClipZ*gl_FragCoord.w", layer)
        for w in (0.001, 0.019, 0.1, 12.0, 40.0):
            native_z = 1.001 * w - 0.1
            clip_z = w + shrink * (native_z - w)
            self.assertTrue(-w < clip_z < w)
            if w < 0.04:
                self.assertLess(native_z, -w)
            else:
                bank_z = 1.001 * (0.8 * w) - 0.1
                self.assertLess(bank_z / (0.8 * w), native_z / w)

    def test_distant_water_does_not_replace_nearer_geometry(self):
        code = shader("passes/resolve_fsh.glsl")
        self.assertIn("distanceToLayer=ltDistance(view,waterDepth)", code)
        self.assertIn("(d<=0.0||distanceToLayer<d)", code)
