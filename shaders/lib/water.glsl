#ifndef LT_WATER_GLSL
#define LT_WATER_GLSL

#include "/lib/water_light.glsl"

vec2 ltWaterSlope(vec2 p, float footprint, float rain, out vec2 capillary) {
    capillary = vec2(0.0);
    if (footprint >= 1.18) return vec2(0.0);
    vec2 q = (p + mod(cameraPosition.xz, 1024.0)) * (1.0 / 1024.0);
    float t = frameTimeCounter * (1.0 / 3600.0);
    vec2 wind = ltWaveField(mat2(1.0, -1.0, 1.0, 1.0) * q
                          + t * vec2(-3.0, 1.0));
    // Independently advected, oblique wave packets. Longer scales steer
    // the short crests, so no coherent train spans the whole lake.
    vec2 swell = ltWaveField(mat2(3.0, -1.0, 2.0, 2.0) * q
                           + t * vec2(-10.0, 2.0) + 0.0024 * wind);
    vec2 slope = mat2(0.034, 0.018, -0.013, 0.024) * swell
               * (1.0 - smoothstep(0.21, 1.18, footprint));
    if (footprint < 0.46) {
        vec2 chop = ltWaveField(mat2(5.0, 4.0, -7.0, 3.0) * q
                              - t * vec2(7.0, 10.0) + 0.0033 * wind + 0.0017 * swell);
        slope += mat2(0.017, -0.023, 0.016, 0.012) * chop
               * (1.0 + 0.36 * wind.x) * (1.0 - smoothstep(0.061, 0.46, footprint));
        if (footprint < 0.17) {
            capillary = ltWaveField(mat2(19.0, -11.0, 11.0, 15.0) * q
                                  + t * vec2(-32.0, 7.0) + 0.0028 * chop + 0.003 * swell)
                      * (1.0 - smoothstep(0.018, 0.17, footprint));
        }
    }
    // A cross-swell with a longer correlation length keeps small facets
    // grouped on moving crests. All three bases are periodic in world space.
    vec2 longWave = ltWaveField(mat2(2.0,1.0,-1.0,1.0) * q
                              + t * vec2(-5.0,3.0) + 0.0028 * swell);
    float windGain = 0.85 + 0.37 * wind.x + 0.18 * longWave.y;
    slope = slope * (1.34 * windGain) + vec2(0.034,0.026) * longWave
          * (1.0 - smoothstep(0.46,1.18,footprint));
    capillary *= windGain;
    return slope + (0.008 + 0.045 * rain) * capillary;
}

vec3 ltWaterView(vec2 uv, float z) {
    vec4 h = gbufferProjectionInverse * vec4(vec3(uv, z) * 2.0 - 1.0, 1.0);
    return h.xyz / max(h.w, 1e-7);
}

float ltWaterBorder(vec2 uv) {
    vec2 a = min(uv, 1.0 - uv);
    return smoothstep(0.002, 0.041, min(a.x, a.y));
}

#ifndef LT_COMPOSITE
uniform sampler2D colortex3;
#endif
#if LT_WATER_STEPS > 0

// Compare homogeneous clip w. Distant terrain may have no native depth;
// the Voxy opaque pass records its own view depth in the material buffer.
// Never interpolate these samples across the silhouette of a nearby bank.
float ltReflectionZ(vec2 uv, float d) {
    if (d < 1.0) {
        vec4 h = gbufferProjectionInverse * vec4(vec3(uv, d) * 2.0 - 1.0, 1.0);
        return 1.0 / max(h.w, 1e-7);
    }
    vec4 farData = texelFetch(colortex3, ivec2(uv * vec2(viewWidth, viewHeight)), 0);
    return farData.w < 0.0 ? farData.x : 1e8;
}

float ltNativeZ(vec2 uv) {
    return texelFetch(depthtex1, ivec2(uv * vec2(viewWidth, viewHeight)), 0).r;
}

float ltReflectionZ(vec2 uv) {
    return ltReflectionZ(uv, ltNativeZ(uv));
}

// A finite reflection footprint suppresses isolated bright or dark texels.
// Filter the reflection only. Refraction and the solar glints stay sharp.
vec3 ltReflectionSample(vec2 uv, float travel) {
    vec2 spread = vec2(clamp(0.30 + 0.009 * travel, 0.30, 0.93))
                / vec2(viewWidth, viewHeight);
    // A wider footprint underwater softens the transition to the coarser
    // voxel field and the disocclusions along a submerged bank.
    if (isEyeInWater == 1) spread *= 1.65 + smoothstep(2.0, 16.0, travel);
    vec2 a = spread * vec2(0.91, 0.41);
    vec2 b = spread * vec2(-0.41, 0.91);
    return 0.25 * (textureLod(colortex8, uv + a, 0.0).rgb
                 + textureLod(colortex8, uv - a, 0.0).rgb
                 + textureLod(colortex8, uv + b, 0.0).rgb
                 + textureLod(colortex8, uv - b, 0.0).rgb);
}

// At grazing incidence an entire bank can fit between two march steps.
// In projected coordinates the water hit and reflected vanishing point
// delimit a line. A measured opaque depth fixes its position on that line,
// even for Voxy shores beyond the finite trace budget.
// Return UV, travel and confidence. Defer colour until the winning hit.
vec4 ltShoreReturn(vec3 view, vec3 direction, vec3 plane, float seed) {
    vec4 start = gbufferProjection * vec4(view, 1.0);
    vec4 delta = gbufferProjection * vec4(direction, 0.0);
    if (delta.w <= 0.05 || start.w < 0.05) return vec4(0.0);
    vec2 origin = 0.5 + 0.5 * start.xy / start.w;
    vec2 span = 0.5 + 0.5 * delta.xy / delta.w - origin;
    vec2 resolution = vec2(viewWidth, viewHeight);
    // Start near the horizon, then converge on the reflected surface.
    // Reject sky, objects in front of the water, and submerged terrain.
    vec2 uv = origin + seed * span;
    vec4 best = vec4(0.0);
    for (int i = 0; i < 3; ++i) {
        if (any(greaterThanEqual(abs(uv - 0.5), vec2(0.5)))) break;
        float depth = ltReflectionZ(uv);
        if (depth >= 1e7 || depth < start.w * 0.996) break;
        vec2 projected = origin + span * (1.0 - start.w / depth);
        vec2 error = (projected - uv) * resolution;
        float confidence = 1.0 - smoothstep(0.75, 3.2, length(error));
        if (confidence > best.a) {
            ivec2 pixel = ivec2(uv * resolution);
            vec2 center = (vec2(pixel) + 0.5) / resolution;
            // The eye maps to clip w=0, so this homogeneous direction
            // already has clip w=1. No second projection or division.
            vec4 h = gbufferProjectionInverse * vec4(2.0 * center - 1.0, 0.0, 1.0);
            vec3 eye = ltViewOffset();
            vec3 hit = eye + (h.xyz - eye * h.w) * depth;
            float pixelSize = 2.0 * depth / (viewHeight * gbufferProjection[1][1]);
            confidence *= smoothstep(-0.65, 0.20, dot(hit - view, plane) / pixelSize);
            if (confidence > best.a)
                best = vec4(uv, length(hit - view), confidence);
            if (best.a >= 0.999) break;
        }
        uv = projected;
    }
    return best;
}
#endif

// Project the ray once in homogeneous coordinates. Bracket the first
// crossing in increasing view-space intervals and refine only a hit.
vec4 ltScreenReflection(vec3 origin, vec3 direction, vec3 plane, out float travel) {
    travel = 0.0;
#if LT_WATER_STEPS > 0
    vec4 start = gbufferProjection * vec4(origin, 1.0);
    vec4 delta = gbufferProjection * vec4(direction, 0.0);
    float scale = 0.22 + 0.045 * start.w;
    float reach = min(66.0 + 3.0 * start.w, 260.0);
    float ratio = pow(1.0 + reach / scale,
                      1.0 / float(LT_WATER_STEPS));
    float lo = 0.0;
    bool inFront = true;
    // Issue two independent depth reads together. Adjacent intervals
    // cannot both cross from front to back. Keep the exact original
    // progression, including a second crossing after a rejected edge.
    for (int i = 0; i < LT_WATER_STEPS; i += 2) {
        float t1 = (lo + scale) * ratio - scale;
        float t2 = (t1 + scale) * ratio - scale;
        vec4 a = start + t1 * delta;
        vec4 b = start + t2 * delta;
        if (a.w <= 0.05 || any(greaterThanEqual(abs(a.xy), vec2(a.w)))) break;
        bool valid = i + 1 < LT_WATER_STEPS && b.w > 0.05 && all(lessThan(abs(b.xy), vec2(b.w)));
        vec2 uv1 = a.xy * (0.5 / a.w) + 0.5;
        vec2 uv2 = valid ? b.xy * (0.5 / b.w) + 0.5 : uv1;
        float raw1 = ltNativeZ(uv1);
        float raw2 = ltNativeZ(uv2);
        float z1 = ltReflectionZ(uv1, raw1);
        float z2 = ltReflectionZ(uv2, raw2);
        bool first = inFront && z1 < a.w;
        bool second = valid && z1 >= a.w && z2 < b.w;
        if (first || second) {
            if (second) lo = t1;
            float hi = first ? t1 : t2;
            float depth = first ? z1 : z2;
            vec2 uv = first ? uv1 : uv2;
            for (int j = 0; j < 4; ++j) {
                float mid = 0.5 * (lo + hi);
                vec4 c = start + mid * delta;
                vec2 at = c.xy * (0.5 / c.w) + 0.5;
                float candidate = ltReflectionZ(at);
                if (candidate < c.w) {
                    hi = mid;
                    uv = at;
                    depth = candidate;
                } else {
                    lo = mid;
                }
            }
            vec3 probePos = origin + hi * direction;
            float w = start.w + hi * delta.w;
            vec3 eye = ltViewOffset();
            vec3 hit = eye + (probePos - eye) * (depth / w);
            float zError = w - depth;
            float thickness = 0.21 + 0.011 * depth + 1.15 * (hi - lo);
            float trust = (1.0 - smoothstep(thickness, 2.0 * thickness, zError))
                        * smoothstep(-0.045, 0.075, dot(hit - origin, plane))
                        * ltWaterBorder(uv);
            if (isEyeInWater == 1) {
                vec2 edge = min(uv, 1.0 - uv);
                trust *= smoothstep(0.0, 0.16, min(edge.x, edge.y));
                trust *= 1.0 - smoothstep(0.26 * thickness, 1.3 * thickness, zError);
            }
            trust *= 1.0 - smoothstep(0.72 * reach, reach, hi);
#ifdef LT_COMPOSITE
            // A first-person model uses another projection.
            if (trust > 0.001 && int(texelFetch(colortex1, ivec2(uv*vec2(viewWidth,viewHeight)), 0).a*255.0+0.5)==21)
                trust = 0.0;
#endif
            if (trust > 0.001) {
                travel = length(hit - origin);
                return vec4(ltReflectionSample(uv, travel), trust);
            }
        }
        if (!valid) break;
        inFront = z2 >= b.w;
        lo = t2;
    }
#endif
    return vec4(0.0);
}

// A smaller plane offset accounts for missing data behind submerged
// geometry. Fade offsets before they can pull in off-screen colours.
vec3 ltWaterBottom(vec2 uv, float depth, vec3 view, vec3 incident, vec3 plane, vec3 n,
                   out float path, out vec3 floorPos) {
    path = 96.0;
    floorPos = vec3(0.0);
    vec3 back;
    if (depth >= 1.0) {
        vec4 lod = texelFetch(colortex3, ivec2(uv * vec2(viewWidth, viewHeight)), 0);
        if (lod.w >= 0.0) return vec3(0.0);
        float dw = (gbufferProjection * vec4(incident, 0.0)).w;
        back = ltViewOffset() + incident * (lod.x / max(0.05, dw));
    } else {
        back = ltWaterView(uv, depth);
    }
    float gap = max(0.0, dot(back - view, incident));
    vec3 flatRay = refract(incident, plane, 0.75019);
    vec3 ray = refract(incident, n, 0.75019);
    float cosine = max(0.0, -dot(incident, plane));
    // At low elevation the screen bed often belongs to a closer
    // surface. Retain part of the measured chord for absorption.
    float scale = mix(1.0, cosine / max(-dot(ray, plane), 0.50), 0.43 + 0.31 * cosine);
    path = min(96.0, gap * scale);
    if (path < 50.0 && path > 0.025) {
        vec3 bent = incident + 0.19 * (flatRay - incident) + 0.88 * (ray - flatRay);
        // The depth buffer only describes the first visible layer. At
        // oblique angles its shortened path suppresses most of the wave
        // motion on shallow beds. Restore a bounded angular displacement
        // from the long waves, fading it out at the contact line.
        vec3 tilt = n - plane * dot(plane, n);
        float relief = smoothstep(0.015, 0.94, path) * (1.0 - 0.73 * cosine);
        vec3 target = view + bent * path - tilt * (0.39 * relief * length(view - ltViewOffset()));
        vec4 h = gbufferProjection * vec4(target, 1.0);
        vec2 offset = h.xy * (0.5 / max(h.w, 0.001)) + 0.5 - uv;
        offset /= 1.0 + 9.5 * length(offset);
        vec2 candidate = uv + offset * ltWaterBorder(uv + offset);
        float d = textureLod(depthtex1, candidate, 0.0).r;
        vec3 point = ltWaterView(candidate, d);
        // Avoid dragging banks, the player's hand or sky into the floor.
        if (d < 1.0 && dot(point - view, plane) < -0.012 && dot(point - view, incident) > 0.0) {
            uv = candidate;
            back = point;
            path = min(96.0, length(point - view) * scale);
        }
    }
    floorPos = (gbufferModelViewInverse * vec4(back, 1.0)).xyz;
    vec3 bed = textureLod(colortex8, uv, 0.0).rgb;
    // Filter subpixel grain over the refracted footprint only. Collapse
    // to a single tap at the shoreline and on fully absorbed paths.
    float spread = smoothstep(0.13, 2.1, path) * (1.0 - 0.60 * cosine);
    spread *= 1.0 - smoothstep(17.0, 32.0, path);
    if (spread > 0.01) {
        vec2 offset = vec2(0.77, 1.08) * spread / vec2(viewWidth, viewHeight);
        vec3 adjacent = textureLod(colortex8, uv + offset, 0.0).rgb
                      + textureLod(colortex8, uv - offset, 0.0).rgb;
        bed = 0.50 * bed + 0.25 * adjacent;
    }
    return bed;
}

// Both legs of a reflected ray travel in water. Using the same extinction
// and source function on both sides of the bounce keeps the result independent
// of where the interface splits that path.
vec3 ltWaterScatter(float day) {
    float openSky = clamp(float(eyeBrightnessSmooth.y) / 240.0, 0.0, 1.0);
    return vec3(0.0032, 0.046, 0.078) * (0.045 + day * (0.13 + 0.87 * openSky));
}

// Compress the normal component of the exit ray. At normal incidence
// this matches the small-angle water/air ratio at full strength. Keeping
// a positive component towards air avoids a singular horizon at the rim.
vec3 ltAirThroughWater(vec2 uv, float z, vec3 view, vec3 incident, vec3 n, vec3 plane,
                       float bend, vec3 sun, float day, float rain) {
    float mu = clamp(-dot(incident, n), 0.0, 1.0);
    vec3 air = normalize(incident + n * (bend * mu * (0.25 + 0.29 * (1.0 - mu * mu))));
    vec3 delta = ltWaterView(uv, z) - view;
    float distanceInAir = z < 1.0 ? max(dot(delta, incident), 0.0) : 1024.0;
    vec4 clip = gbufferProjection * vec4(view + distanceInAir * air, 1.0);
    vec2 shift = clip.xy * (0.5 / max(clip.w, 0.001)) + 0.5 - uv;
    // Compress the offset against the remaining space in its direction.
    // A fade based on the *destination* folds the image near the border.
    vec2 span = mix(uv, 1.0 - uv, greaterThan(shift, vec2(0.0)));
    vec2 ratio = abs(shift) / max(span, vec2(0.0001));
    vec2 sampleUV = uv + shift / (1.0 + 2.65 * length(shift) + max(ratio.x, ratio.y));
    // Match the bilinear footprint of colortex8. A single depth test
    // can miss a foreground texel and leave a dark, one-pixel outline.
    vec4 depths = textureGather(depthtex1, sampleUV);
    float d = min(min(depths.x, depths.y), min(depths.z, depths.w));
    if (d < 1.0 && dot(ltWaterView(sampleUV, d) - view, plane) >= 0.0) {
        // Native depth is the reliable sky signal in the translucent
        // pass. The material attachment can contain a nonzero value
        // even on clear sky. Keep the displaced direction behind a
        // foreground hand so the sun cannot appear twice.
        if (z >= 1.0) return ltSky(ltViewRay(sampleUV), sun, day, rain);
        sampleUV = uv;
    }
    return textureLod(colortex8, sampleUV, 0.0).rgb;
}

// The eye can skim a horizontal surface while the first visible facet
// is several blocks away. Use normal height, not ray length or clip w.
float ltSurfaceProximity(float height, float up) {
    return (1.0 - smoothstep(0.02, 0.86, height)) * smoothstep(0.82, 0.99, up);
}

// Resolve the incoming and outgoing paths separately. Near the surface
// warm sand and vegetation survive. Longer paths lose red first and reach
// a low radiance floor supplied by light scattered through the upper water.
vec3 ltWaterColumn(vec3 bed, float path, float column, float access, float day,
                   float rain, float direct, float solarY, vec3 biome) {
    float sunPath = inversesqrt(0.438 + 0.562 * solarY * solarY);
    float deep = smoothstep(0.9, 6.8, max(column, 0.69 * path));
    vec3 extinction = mix(vec3(0.197,0.097,0.105),vec3(0.329,0.230,0.179),deep);
    vec3 optical = path * extinction * (1.13 - 0.25 * biome)
                 + column * vec3(0.192,0.093,0.128) * mix(1.0,sunPath,direct);
    vec3 transmitted = exp(-optical);
    vec3 source = mix(vec3(0.004,0.052,0.042),vec3(0.0007,0.015,0.029),deep);
    source *= (0.73 + 0.42 * biome) * (0.016 + access * day * (0.73 - 0.37 * rain) + 0.25 * direct);
    return mix(source,bed,transmitted);
}

vec3 ltWater(vec3 pos, vec3 normal, vec2 uv, vec3 sun, float day, float rain,
             float skylight, float sunVisible, vec3 tint, float opaqueDepth) {
    mat3 toView = mat3(gbufferModelView);
    vec3 view = (gbufferModelView * vec4(pos, 1.0)).xyz;
    vec3 incident = normalize(view - ltViewOffset());
    vec3 rd = mat3(gbufferModelViewInverse) * incident;
    vec3 plane = dot(rd, normal) > 0.0 ? -normal : normal;
    vec3 planeView = toView * plane;
    bool underwater = isEyeInWater == 1;
    float incidence = clamp(-dot(plane, rd), 0.0, 1.0);
    // Approximate the finite viewing aperture as it pierces the interface.
    // Use the perpendicular separation, independent of camera pitch and
    // projection. Only a visible, upward exit can expose the air side.
    float access = clamp(skylight, 0.0, 1.0);
    vec3 biome = clamp(tint,vec3(0.0),vec3(1.0));
    float direct = day * sunVisible * (1.0 - rain) * (1.0 - rain) * max(0.0, plane.y);
    float clearance = pos.y - ltEye().y;
    float airCover = 0.0;
    float bedCover = 0.0;
    vec3 exposed = vec3(0.0);
    float skim = 0.0;
#ifndef LT_COMPOSITE
    if (underwater && plane.y < -0.85 && rd.y > 0.0 && clearance >= 0.0) {
        skim = 1.0 - smoothstep(0.02, 0.56, clearance);
        float cover = 1.0 - smoothstep(0.38 * near, 2.9 * near, clearance);
        if (cover > 0.0) {
            vec2 film = ltWaveField((pos.xz + mod(cameraPosition.xz, 1024.0)) * (13.0 / 1024.0)
                                  + (frameTimeCounter / 3600.0) * vec2(-14.0, 9.0));
            float edge = rd.y + 0.014 * LT_WAVES * film.x;
            airCover = cover * smoothstep(0.003, 0.061, edge);
            // Unshifted opaque colour is already occlusion tested by the
            // depth of this water fragment. Keep the original water depth.
            exposed = textureLod(colortex8, uv, 0.0).rgb;
            if (airCover >= 0.999) return exposed;
        }
    } else if (!underwater && plane.y > 0.85 && rd.y < 0.0 && clearance <= 0.0) {
        // The complementary part of the aperture still sees directly
        // into the volume for the first few centimetres above the water.
        bedCover = (1.0 - smoothstep(0.38 * near, 0.155, -clearance))
                 * smoothstep(0.001, 0.037, -rd.y);
        if (bedCover > 0.0) {
            float lengthInWater = opaqueDepth < 1.0 ? length(ltWaterView(uv, opaqueDepth) - view) : 128.0;
            vec3 bed = textureLod(colortex8, uv, 0.0).rgb;
            float column = min(14.0,-rd.y * lengthInWater) * access;
            vec3 volume = ltWaterColumn(bed,lengthInWater,column,access,day,rain,direct,sun.y,biome);
            vec3 incoming = ltWaterTransmission(column);
            vec3 submerged = mix(ltWaterScatter(day),bed * incoming,ltWaterTransmission(lengthInWater));
            exposed = mix(volume,submerged,bedCover * bedCover);
            if (bedCover >= 0.999) return exposed;
        }
    }
#endif
    float surfaceRange = length(view - ltViewOffset());
    float footprint = 2.0 * surfaceRange /
        max(1.0, viewHeight * gbufferProjection[1][1] * max(0.055, incidence));
    vec2 capillary;
    float wet = rain * smoothstep(0.78, 0.98, access);
    // Projected pixels are elongated along the ray. Integrate wind at
    // the area-equivalent width, retaining the cross-ray detail. Keep
    // the full major axis for refraction, caustic and glint filtering.
    float windWidth = footprint * sqrt(max(0.055, incidence));
    vec2 slope = ltWaterSlope(pos.xz, windWidth, wet, capillary);
    float waveGain = underwater ? mix(0.37, 0.69, smoothstep(0.38, 0.73, incidence)) : 1.12;
    slope *= plane.y * smoothstep(0.0, 0.069, incidence) * waveGain * LT_WAVES;
    capillary *= LT_WAVES;
    if (!underwater) slope *= 1.0 - 0.66 * smoothstep(0.16, 0.74, footprint);
    vec3 n = normalize(plane + vec3(slope.x, 0.0, slope.y));
    // Short ripples broaden the reflected scene. Keep refraction on
    // the lower-frequency normal so the floor stays legible.
    vec3 mirrorN = n;
    if (underwater && skim > 0.0) {
        // Footprints converge as the eye touches the plane. Resolve the
        // short waves separately from the large slopes used at depth.
        vec2 fine = ltWaveField((pos.xz + mod(cameraPosition.xz, 1024.0)) * (63.0 / 1024.0)
                              + (frameTimeCounter / 3600.0) * vec2(-37.0, 18.0));
        float amount = 0.034 * LT_WAVES * skim * smoothstep(0.02, 0.16, incidence);
        mirrorN = normalize(n + vec3(fine.x, 0.0, fine.y) * amount);
    } else if (!underwater) {
        // Retain wind breakup on shallow rays without bending the floor.
        vec2 ripples = 0.042 * capillary;
        if (windWidth < 0.079) {
            vec2 q = (pos.xz + mod(cameraPosition.xz, 1024.0)) * (1.0 / 1024.0);
            vec2 fine = ltWaveField(mat2(39.0, 17.0, -19.0, 46.0) * q
                      + (frameTimeCounter / 3600.0) * vec2(-48.0, -23.0) + 0.0024 * capillary);
            ripples += LT_WAVES * fine * (0.018 * (1.0 - smoothstep(0.008, 0.079, windWidth)));
        }
        ripples *= plane.y * smoothstep(0.0, 0.063, incidence);
        // A projected pixel covers many capillary facets near the
        // horizon. Filter their slopes before reflecting the ray, keeping
        // the full short-wave spectrum for the solar glitter below.
        float resolved = 1.0 - smoothstep(0.035, 0.40, footprint);
        vec2 tilt = slope + ripples * (0.11 + 0.30 * resolved);
        // Visible facets cannot reflect into the body of the water.
        // Compress excessive slopes smoothly instead of clipping a fan
        // of rays onto one horizontal line.
        float width = incidence * mix(0.235, 0.34, smoothstep(0.14, 0.48, incidence));
        tilt *= inversesqrt(1.0 + dot(tilt, tilt) / max(1e-12, width * width));
        mirrorN = normalize(plane + vec3(tilt.x, 0.0, tilt.y));
    }
    vec3 reflection = reflect(rd, mirrorN);
    // Keep the reflected ray on the camera side even at grazing incidence.
    reflection = normalize(reflection + plane * max(0.0, 0.002 - dot(plane, reflection)));
    float mu = clamp(-dot(rd, underwater ? n : mirrorN), 0.0, 1.0);
    float loss = 1.0 - mu;
    float proximity = ltSurfaceProximity(-clearance, plane.y);
    float fresnel = 0.0204 + 0.9796 * loss * loss * loss * loss * loss;
    float airWeight = 0.0;
    if (!underwater) {
        // Average the grazing lobe over subpixel wave facets.
        fresnel += (1.0 - fresnel) * 0.24 * loss * loss;
        // Compress the peak of the reflection lobe as the eye meets
        // the surface. Weak sky returns and overhead highlights pass
        // through with unit slope, preserving the shape of each ripple.
        fresnel *= inversesqrt(1.0 + 7.4 * proximity * fresnel * fresnel);
        fresnel *= 0.62 + 0.38 * smoothstep(0.44, 0.88, loss);
    } else {
        // Blend a broad angular band of transmitting facets into the
        // scattered water colour. The reflected share is independent of
        // the window, so reducing it never turns the horizon into sky.
        airWeight = smoothstep(0.035, 0.84, mu);
        fresnel = LT_UNDER_REFLECT * (1.0 - airWeight) * (1.0 - 0.78 * skim);
    }
    vec4 ssr = vec4(0.0);
    float travel = 0.0;
#if LT_WATER_STEPS > 0
    if (fresnel > 0.014) {
        ssr = ltScreenReflection(view, toView * reflection, planeView, travel);
        ssr.a *= smoothstep(0.014, 0.037, fresnel);
    }
    // Resolve the nearest crossing first. Only gaps in the reflected
    // bank require a second projection. Blend by the uncovered fraction.
    if (!underwater && plane.y > 0.85 && incidence < 0.38 && ssr.a < 0.999) {
        // At steeper angles only a distant return is missing. Start
        // closer to the vanishing point so an intervening lake bed does
        // not swallow the reflected upper part of a distant silhouette.
        float seed = 0.5 + 0.41 * smoothstep(0.065, 0.22, incidence);
        vec4 shore = ltShoreReturn(view, toView * reflection, planeView, seed);
        float span = 1.0 - smoothstep(0.018, 0.10, incidence);
        if (span > shore.a && shore.a < 0.65) {
            vec4 flatHit = ltShoreReturn(view, reflect(incident, planeView), planeView, 0.5);
            flatHit.a *= span;
            if (flatHit.a > shore.a) shore = flatHit;
        }
        float added = (1.0 - ssr.a) * shore.a * (1.0 - smoothstep(0.215, 0.38, incidence));
        if (added > 0.0) {
            vec3 bank = ltReflectionSample(shore.xy, shore.z);
            ssr.a += added;
            ssr.rgb = mix(ssr.rgb, bank, added / ssr.a);
        }
    }
#endif
    vec3 environment = vec3(0.0);
    if (underwater) {
        environment = ltWaterScatter(day);
        ssr.rgb = mix(environment, ssr.rgb, ltWaterTransmission(travel));
    } else if (ssr.a < 0.999) {
        environment = ltSkyFast(reflection, sun, day, rain) * (0.012 + 0.988 * access * access);
#ifdef LT_OVERWORLD
        // Integrate the bright side of the reflected sky over the wave
        // footprint. Direct sunlight has its own, much narrower lobe.
        float skyY = dot(environment, ltLuma);
        float broadening = day * (1.0 - 0.75 * rain);
        // Unresolved facets return diffuse skylight with a blue bias.
        // Do not turn a missed bank into a strip of white horizon.
        float horizon = 1.0 - smoothstep(0.0, 0.34, reflection.y);
        environment = mix(environment, skyY * vec3(0.48, 0.69, 0.98),
                          0.48 * horizon * broadening);
        float elevation = smoothstep(0.02, 0.63, reflection.y);
        environment *= mix(0.77 - 0.15 * proximity, 0.93, elevation) /
                       (1.0 + broadening * (0.07 + 0.68 * elevation * skyY));
        // Forward scattering around the sun survives partial cloud
        // coverage. Evaluate in direction space, independently of glints.
        float towardSun = max(0.0, 1.0 - dot(reflection, sun));
        float aureole = 0.037 / (0.037 + towardSun);
        environment += vec3(0.56, 0.35, 0.16) * direct * aureole * aureole;
#endif
    }
#if defined LT_REFLECT && !defined LT_COMPOSITE && LT_WATER_STEPS > 0
    // Near water only. Recover missing shores beyond the frame from the
    // surface cache. Bound traversal where screen information is reliable.
    float support = (1.0 - smoothstep(10.0, 18.0, surfaceRange))
                  * smoothstep(0.075, 0.21, fresnel);
    if (ssr.a < 0.94 && support > 0.01) {
        vec3 origin = ltVoxOrigin(pos, plane);
        vec3 face;
        float range;
        uint word = ltVoxWalk(origin, reflection, 26, 14.0, face, range);
        if (word != 0u) {
            vec3 hit = origin + reflection * range;
            float confidence = support * ltVoxCoverage(hit) * (1.0 - smoothstep(9.0, 14.0, range));
            vec3 fallback = ltVoxFallback(word, face, sun, day, rain, 0.72);
            vec3 local = ltSurfaceReturn(hit, face, fallback, 0.08 * range);
            if (underwater) {
                // Sky levels stored in the voxel field already darken with
                // water depth. Estimate the broad light entering through the
                // surface separately before attenuating the return path.
                float depth = max(0.0, -range * reflection.y);
                vec3 diffuse = ltVoxAlbedo(word) * vec3(0.49, 0.65, 0.72)
                             * (access * day * (1.0 - 0.56 * rain) * (0.78 + 0.22 * face.y))
                             * ltWaterTransmission(depth);
                local = mix(local * ltWaterTransmission(depth), diffuse, 0.54 * access * day);
                local = mix(environment, local, ltWaterTransmission(range));
            }
            // A grazing ray sees only a sliver of the cached face.
            // Ease out the coarse reconstruction near its silhouette.
            float facing = clamp(-dot(face, reflection), 0.0, 1.0);
            environment = mix(environment, local, confidence * (0.36 + 0.42 * facing));
        }
    }
#endif
    if (underwater) {
        vec3 mirror = mix(environment, ssr.rgb, ssr.a);
        vec3 water = ltWaterScatter(day);
        vec3 submerged = water + fresnel * (mirror - water);
        if (airWeight > 0.0 && airCover == 0.0) {
            float bend = LT_UNDER_REFRACT * (1.0 - skim);
            vec3 air = ltAirThroughWater(uv, opaqueDepth, view, incident, toView * n, planeView,
                                         bend, sun, day, rain);
            submerged += airWeight * (air - water);
        } else {
            // The aperture exposes the same sky without a second image.
            submerged += airWeight * (exposed - water);
        }
        return mix(submerged, exposed, airCover);
    }

    float path;
    vec3 floorPos;
    vec3 bottom = ltWaterBottom(uv, opaqueDepth, view, incident, planeView, toView * n, path, floorPos);
    if (LT_CAUSTICS > 0.0 && direct > 0.002 && path < 14.0 && footprint < 0.18) {
        float caustic = ltFocus(floorPos.xz);
        float strength = LT_CAUSTICS * direct * smoothstep(0.04, 0.70, path)
                       * (1.0 - smoothstep(3.5, 14.0, path))
                       * (1.0 - smoothstep(0.024, 0.18, footprint));
        bottom *= 1.0 + strength * (0.28 * caustic - 0.055);
    }

    float column = clamp(pos.y - floorPos.y, 0.0, path) * access;
    vec3 radiance = ltWaterColumn(bottom,path,column,access,day,rain,direct,sun.y,biome);
    // Keep the measured reflection separate. It already carries the
    // bank's atmospheric path as seen by the main camera.
    float measured = fresnel * ssr.a;
    radiance = radiance * (1.0 - fresnel) + environment * (fresnel - measured);

    // A separate capillary distribution breaks up the solar trail without
    // injecting extra high frequencies into the sampled bottom or horizon.
    if (direct > 0.002 && sun.y > 0.0) {
        vec3 h = normalize(sun - rd);
        vec3 facet = normalize(mirrorN + vec3(capillary.x,0.0,capillary.y) * 0.096);
        float blur = smoothstep(0.012, 0.23, footprint);
        float error = max(0.0,1.0-dot(facet,h));
        float variance = 0.00012 + 0.00116 * blur;
        float spark = exp(-error / variance) * (0.00012 / variance);
        // The clustered, wider shoulder is carried by the longer waves.
        // Filter out subpixel glints without painting a solid solar path.
        float crest = exp(-max(0.0,1.0-dot(mirrorN,h)) * 294.0);
        float gain = (6.2 * spark + 0.136 * crest) * (0.65 + 1.42 * loss);
        vec3 glint = mix(vec3(1.0,0.70,0.39),vec3(1.0,0.92,0.76),smoothstep(0.0,0.55,sun.y));
        radiance += glint * direct * gain;
    }
    float unresolved = 1.0 - measured;
#ifdef LT_OVERWORLD
    // Apply the air column only to the unmeasured fraction, in
    // premultiplied form. Do not attenuate a distant lamp a second time.
    float night = ltNightExtinction(surfaceRange, rd.y, day, rain);
    radiance = mix(radiance, ltNightAir * unresolved, night * access);
    float dry = ltDryExtinction(surfaceRange, day, rain);
    radiance = mix(radiance, ltDayAir * unresolved, dry * access);
#endif
    float rainAir = 0.83*rain*day*(1.0-exp(-0.0044*max(surfaceRange-5.0,0.0)));
    radiance = mix(radiance, vec3(0.31,0.35,0.42) * unresolved, rainAir);
    radiance += measured * ssr.rgb;
    return max(mix(radiance, exposed, bedCover), vec3(0.0));
}

#endif
