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
    return slope + (0.005 + 0.045 * rain) * capillary;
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
float ltReflectionZ(vec2 uv) {
    ivec2 pixel = ivec2(uv * vec2(viewWidth, viewHeight));
    float d = texelFetch(depthtex1, pixel, 0).r;
    if (d < 1.0) {
        vec4 h = gbufferProjectionInverse * vec4(vec3(uv, d) * 2.0 - 1.0, 1.0);
        return 1.0 / max(h.w, 1e-7);
    }
    vec4 farData = texelFetch(colortex3, pixel, 0);
    return farData.w < 0.0 ? farData.x : 1e8;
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
    for (int i = 0; i < LT_WATER_STEPS; ++i) {
        float hi = (lo + scale) * ratio - scale;
        vec4 probe = start + hi * delta;
        if (probe.w <= 0.05 || any(greaterThanEqual(abs(probe.xy), vec2(probe.w)))) break;
        vec2 uv = probe.xy * (0.5 / probe.w) + 0.5;
        float depth = ltReflectionZ(uv);
        bool behind = depth < probe.w;
        if (behind && inFront) {
            float endStep = hi;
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
            if (trust > 0.001) {
                travel = length(hit - origin);
                return vec4(ltReflectionSample(uv, travel), trust);
            }
            // A foreground silhouette is a gap in the depth field. Resume
            // after it without refining every sample inside that silhouette.
            hi = endStep;
        }
        inFront = !behind;
        lo = hi;
    }
#endif
    return vec4(0.0);
}

// A smaller plane offset accounts for missing data behind submerged
// geometry. Fade offsets before they can pull in off-screen colours.
vec3 ltWaterBottom(vec2 uv, vec3 view, vec3 incident, vec3 plane, vec3 n,
                   out float path, out vec3 floorPos) {
    float depth = textureLod(depthtex1, uv, 0.0).r;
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
    float scale = mix(1.0, cosine / max(-dot(ray, plane), 0.50), 0.74);
    path = min(96.0, gap * scale);
    if (path < 50.0 && path > 0.025) {
        vec3 bent = incident + 0.24 * (flatRay - incident) + 0.72 * (ray - flatRay);
        vec4 h = gbufferProjection * vec4(view + bent * path, 1.0);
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
    return textureLod(colortex8, uv, 0.0).rgb;
}

// Both legs of a reflected ray travel in water. Using the same extinction
// and source function on both sides of the bounce keeps the result independent
// of where the interface splits that path.
vec3 ltWaterScatter(float day) {
    float openSky = clamp(float(eyeBrightnessSmooth.y) / 240.0, 0.0, 1.0);
    return vec3(0.008, 0.079, 0.108) * (0.055 + day * (0.16 + 0.84 * openSky));
}

// Inside Snell's window, reproject the outgoing air ray. The apparent
// displacement shrinks for objects close to the surface and near the edge
// of the capture, where continuing the ray would sample outside the frame.
vec3 ltAirThroughWater(vec2 uv, vec3 view, vec3 incident, vec3 n, vec3 plane) {
    vec3 air = refract(incident, n, 1.333);
    float z = textureLod(depthtex1, uv, 0.0).r;
    vec3 delta = ltWaterView(uv, z) - view;
    float distanceInAir = z < 1.0 ? max(dot(delta, incident), 0.0) : 1024.0;
    vec4 clip = gbufferProjection * vec4(view + distanceInAir * air, 1.0);
    vec2 shift = clip.xy * (0.5 / max(clip.w, 0.001)) + 0.5 - uv;
    // Compress the offset against the remaining space in its direction.
    // A fade based on the *destination* folds the image near the border.
    vec2 span = mix(uv, 1.0 - uv, greaterThan(shift, vec2(0.0)));
    vec2 ratio = abs(shift) / max(span, vec2(0.0001));
    vec2 sampleUV = uv + shift / (1.0 + 3.6 * length(shift) + max(ratio.x, ratio.y));
    float d = textureLod(depthtex1, sampleUV, 0.0).r;
    if (d < 1.0 && dot(ltWaterView(sampleUV, d) - view, plane) >= 0.0) sampleUV = uv;
    return textureLod(colortex8, sampleUV, 0.0).rgb;
}

// The eye can skim a horizontal surface while the first visible facet
// is several blocks away. Use normal height, not ray length or clip w.
float ltSurfaceProximity(float height, float up) {
    return (1.0 - smoothstep(0.04, 1.15, height)) * smoothstep(0.82, 0.99, up);
}

vec3 ltWater(vec3 pos, vec3 normal, vec2 uv, vec3 sun, float day, float rain,
             float skylight, float sunVisible, vec3 tint) {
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
            float edge = rd.y + 0.014 * film.x;
            airCover = cover * smoothstep(0.003, 0.061, edge);
            // Unshifted opaque colour is already occlusion tested by the
            // depth of this water fragment. Keep the original water depth.
            exposed = textureLod(colortex8, uv, 0.0).rgb;
            if (airCover >= 0.999) return exposed;
        }
    } else if (!underwater && plane.y > 0.85 && rd.y < 0.0 && clearance <= 0.0) {
        // The complementary part of the aperture still sees directly
        // into the volume for the first few centimetres above the water.
        bedCover = (1.0 - smoothstep(0.38 * near, 0.24, -clearance))
                 * smoothstep(0.001, 0.037, -rd.y);
        if (bedCover > 0.0) {
            float z = textureLod(depthtex1, uv, 0.0).r;
            float lengthInWater = z < 1.0 ? length(ltWaterView(uv, z) - view) : 128.0;
            vec3 bed = textureLod(colortex8, uv, 0.0).rgb;
            vec3 incoming = ltWaterTransmission(min(14.0, -rd.y * lengthInWater));
            exposed = mix(ltWaterScatter(day), bed * mix(vec3(1.0), incoming, access),
                          ltWaterTransmission(lengthInWater));
            if (bedCover >= 0.999) return exposed;
        }
    }
#endif
    float footprint = 2.0 * length(view - ltViewOffset()) /
        max(1.0, viewHeight * gbufferProjection[1][1] * max(0.055, incidence));
    vec2 capillary;
    float wet = rain * smoothstep(0.78, 0.98, access);
    vec2 slope = ltWaterSlope(pos.xz, footprint, wet, capillary);
    float waveGain = underwater ? mix(0.26, 0.65, smoothstep(0.38, 0.73, incidence)) : 0.91;
    slope *= plane.y * smoothstep(0.0, 0.15, incidence) * waveGain;
    vec3 n = normalize(plane + vec3(slope.x, 0.0, slope.y));
    // Short ripples broaden the reflected scene. Keep refraction on
    // the lower-frequency normal so the floor stays legible.
    vec3 mirrorN = n;
    if (underwater && skim > 0.0) {
        // Footprints converge as the eye touches the plane. Resolve the
        // short waves separately from the large slopes used at depth.
        vec2 fine = ltWaveField((pos.xz + mod(cameraPosition.xz, 1024.0)) * (63.0 / 1024.0)
                              + (frameTimeCounter / 3600.0) * vec2(-37.0, 18.0));
        float amount = 0.034 * skim * smoothstep(0.02, 0.16, incidence);
        mirrorN = normalize(n + vec3(fine.x, 0.0, fine.y) * amount);
    } else if (!underwater) {
        // Retain wind breakup on shallow rays without bending the floor.
        float edge = 0.31 * ltSurfaceProximity(-clearance, plane.y);
        float ripple = 0.022 * mix(edge, 1.0, smoothstep(0.0, 0.20, incidence)) * plane.y;
        mirrorN = normalize(n + vec3(capillary.x, 0.0, capillary.y) * ripple);
    }
    vec3 reflection = reflect(rd, mirrorN);
    // Keep the reflected ray on the camera side even at grazing incidence.
    reflection = normalize(reflection + plane * max(0.0, 0.002 - dot(plane, reflection)));
    float mu = clamp(-dot(rd, underwater ? n : mirrorN), 0.0, 1.0);
    float loss = 1.0 - mu;
    float fresnel = 0.0204 + 0.9796 * loss * loss * loss * loss * loss;
    if (!underwater) {
        // Average the grazing lobe over subpixel wave facets.
        fresnel += (1.0 - fresnel) * 0.12 * loss * loss;
        // An unresolved grazing wave train mixes transmitted light into
        // the reflection. Compress its strong lobe before tracing so both
        // the sky fallback and screen hits leave the bed visible.
        float proximity = ltSurfaceProximity(-clearance, plane.y);
        fresnel /= 1.0 + 8.0 * proximity * fresnel;
    } else {
        // Water to air. The outgoing cosine vanishes at the critical angle.
        float cos2 = 1.0 - 1.777 * (1.0 - mu * mu);
        float q = 1.0 - sqrt(max(cos2, 0.0));
        fresnel = mix(1.0, 0.0204 + 0.9796 * q * q * q * q * q, smoothstep(0.0, 0.024, cos2));
    }
    vec4 ssr = vec4(0.0);
    float travel = 0.0;
    if (fresnel > 0.025) {
        ssr = ltScreenReflection(view, toView * reflection, planeView, travel);
        ssr.a *= smoothstep(0.025, 0.055, fresnel);
    }
    vec3 environment = vec3(0.0);
    if (underwater) {
        environment = ltWaterScatter(day);
        ssr.rgb = mix(environment, ssr.rgb, ltWaterTransmission(travel));
    } else if (ssr.a < 0.999) {
        environment = ltSkyFast(reflection, sun, day, rain) * (0.012 + 0.988 * access * access);
    }
#if defined LT_REFLECT && !defined LT_COMPOSITE && LT_WATER_STEPS > 0
    // Near water only. Recover missing shores beyond the frame from the
    // surface cache. Bound traversal where screen information is reliable.
    float support = (1.0 - smoothstep(10.0, 18.0, length(view - ltViewOffset())))
                  * smoothstep(0.075, 0.21, fresnel);
    if (ssr.a < 0.94 && support > 0.01) {
        vec3 origin = ltVoxOrigin(pos, plane);
        vec3 face;
        float range;
        uint word = ltVoxWalk(origin, reflection, 26, 14.0, face, range);
        if (word != 0u) {
            vec3 hit = origin + reflection * range;
            float confidence = support * ltVoxCoverage(hit) * (1.0 - smoothstep(9.0, 14.0, range));
            vec3 fallback = ltVoxLit(word, face, sun, day, rain, 0.72, 0.0);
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
    vec3 mirror = mix(environment, ssr.rgb, ssr.a);
    if (underwater) {
        // Conserve the reflected energy in a broad scattered lobe near
        // grazing angles. Never refract a ray beyond the critical angle.
        float broad = 0.15 + 0.62 * skim + 0.21 * (1.0 - smoothstep(0.0, 0.24, incidence));
        // Let the blurred rim dominate as the aperture opens so land
        // and its inverted reflection cannot both be sharply visible.
        broad += (1.0 - broad) * smoothstep(0.0, 0.34, airCover);
        mirror = mix(mirror, ltWaterScatter(day), broad);
        vec3 submerged = mirror;
        if (fresnel < 0.9999) {
            vec3 air = ltAirThroughWater(uv, view, incident, toView * n, planeView);
            submerged = mix(air, mirror, fresnel);
        }
        return mix(submerged, exposed, airCover);
    }

    float path;
    vec3 floorPos;
    vec3 bottom = ltWaterBottom(uv, view, incident, planeView, toView * n, path, floorPos);
    float direct = day * sunVisible * (1.0 - rain) * (1.0 - rain) * max(0.0, plane.y);
    if (direct > 0.002 && path < 14.0 && footprint < 0.18) {
        float caustic = ltFocus(floorPos.xz);
        float strength = direct * smoothstep(0.04, 0.70, path)
                       * (1.0 - smoothstep(3.5, 14.0, path))
                       * (1.0 - smoothstep(0.024, 0.18, footprint));
        bottom *= 1.0 + strength * (0.28 * caustic - 0.055);
    }

    // Beer-Lambert extinction, biased gently by the local biome colour.
    // The bottom retains its own lighting. Inscatter is bounded in deep water.
    vec3 biome = clamp(tint, vec3(0.0), vec3(1.0));
    float column = clamp(pos.y - floorPos.y, 0.0, path) * access;
    // The ascending ray travels the refracted length, while incident
    // daylight also crosses the vertical water column. Shallow shelves
    // retain their colour even when the bed behind them is much deeper.
    vec3 optical = path * vec3(0.145, 0.058, 0.031) * (1.13 - 0.25 * biome)
                 + column * vec3(0.156, 0.085, 0.071);
    vec3 transmittance = exp(-optical);
    vec3 waterLight = vec3(0.007, 0.043, 0.080) * (0.68 + 0.54 * biome)
                    * (0.018 + access * day * (0.88 - 0.41 * rain) + 0.13 * direct);
    vec3 radiance = mix(waterLight, bottom, transmittance);
    radiance = mix(radiance, mirror, fresnel);

    // A separate capillary distribution breaks up the solar trail without
    // injecting extra high frequencies into the sampled bottom or horizon.
    if (direct > 0.002 && sun.y > 0.0) {
        vec3 h = normalize(sun - rd);
        vec3 facet = normalize(n + vec3(capillary.x, 0.0, capillary.y) * 0.076);
        float error = max(0.0, 1.0 - dot(facet, h));
        float blur = smoothstep(0.016, 0.19, footprint);
        float variance = 0.00022 + 0.00135 * blur;
        float spark = exp(-error / variance) * (0.00022 / variance);
        float halo = exp(-max(0.0, 1.0 - dot(n, h)) * 154.0);
        float gain = (2.85 * spark + 0.075 * halo) * (1.0 + 0.55 * loss);
        radiance += vec3(1.0, 0.906, 0.758) * direct * gain;
    }
    float rainAir = 0.83*rain*day*(1.0-exp(-0.0044*max(length(pos-ltEye())-5.0,0.0)));
    radiance = mix(radiance, vec3(0.31,0.35,0.42), rainAir);
    return max(mix(radiance, exposed, bedCover), vec3(0.0));
}

#endif
