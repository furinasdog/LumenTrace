#ifndef LT_SKY_GLSL
#define LT_SKY_GLSL

// All sky radiances use the same linear RGB scale as the terrain. The fast
// path is for reflected rays that can be evaluated several times per pixel.
#ifdef LT_OVERWORLD

float ltSkyNoise(vec2 p) {
    vec2 corner = floor(p);
    vec2 t = p - corner;
    vec2 coord = corner + t * t * (3.0 - 2.0 * t);
    return textureLod(noisetex, (coord + 0.5) / 256.0, 0.0).r;
}

float ltSkyVolume(vec3 p) {
    float layer = floor(p.y);
    float f = p.y - layer;
    const vec2 jump = vec2(57.0, 31.0);
    vec2 uv = p.xz + layer * jump;
    return mix(ltSkyNoise(uv), ltSkyNoise(uv + jump), f * f * (3.0 - 2.0 * f));
}

vec3 ltSkyAir(vec3 dir, vec3 sun, float day, float rain) {
    float up = max(dir.y, 0.0);
    float toward = max(dot(dir, sun), 0.0);
    float lowSun = 1.0 - smoothstep(0.0, 0.40, abs(sun.y));
    float diffusion = exp2(-6.45 * up);
    // Keep the pale aerosol layer low even when the camera faces the sun.
    vec3 blue = mix(vec3(0.056, 0.177, 0.593), vec3(0.562, 0.704, 0.954), exp2(-8.1 * up));
    vec3 dusk = mix(vec3(0.105, 0.099, 0.241), vec3(0.85, 0.372, 0.191), diffusion);
    dusk += vec3(1.25, 0.407, 0.099) * toward * toward * diffusion;
    vec3 sky = mix(blue, dusk, lowSun);
    float sunWidth = mix(0.0045, 0.013, lowSun);
    float softSun = sunWidth / (1.0 + sunWidth - toward);
    sky += vec3(1.14, 1.0, 0.85) * softSun;
    float sunlit = max(day, 0.63 * lowSun * smoothstep(-0.23, 0.06, sun.y));
    vec3 moonHalo = vec3(0.048, 0.068, 0.14) * (0.010 / max(1.010 + dot(dir, sun), 0.01));
    vec3 night = mix(vec3(0.004, 0.009, 0.024), vec3(0.031, 0.046, 0.073), diffusion);
    vec3 storm = mix(vec3(0.207, 0.284, 0.381), vec3(0.67, 0.76, 0.90), diffusion);
    vec3 result = mix(night + moonHalo * (1.0 - rain), mix(sky, storm, rain), sunlit);
    return result * (0.45 + 0.55 * smoothstep(-0.43, 0.0, dir.y));
}

// A wrapped wind path closes when the Iris animation counter resets.
vec2 ltSkyWind() {
    return vec2(256.0, 0.0) * (frameTimeCounter / 3600.0);
}

vec3 ltSkyFast(vec3 dir, vec3 sun, float day, float rain) {
    vec3 air = ltSkyAir(dir, sun, day, rain);
    if (dir.y <= 0.01) return air;
    float h = max(mix(211.0, 188.0, rain) - cameraPosition.y, 0.0);
    float distanceToCloud = 2.0 * h / (dir.y + sqrt(dir.y * dir.y + 0.00078 * h));
    vec2 p = (cameraPosition.xz + dir.xz * distanceToCloud) / 95.0 + ltSkyWind();
    float weather = ltSkyNoise(p);
    float clearDay = smoothstep(0.0, 0.41, sun.y) * (1.0 - smoothstep(0.0, 0.92, rain));
    vec3 diffuseSky = air;
    if (clearDay < 1.0) {
        float bank = 0.72 * weather + 0.28 * ltSkyNoise(3.0 * p);
        float cover = smoothstep(0.57, 0.84, bank + 0.47 * rain);
        vec3 scatter = mix(vec3(0.012, 0.020, 0.039), vec3(0.99, 1.015, 1.095), day);
        scatter *= 1.0 - 0.60 * rain;
        diffuseSky = mix(air, scatter, cover * smoothstep(0.01, 0.18, dir.y));
    }
    if (clearDay <= 0.0) return diffuseSky;

    // At h = 1 / 2.24 the main cloud volume lands on one noise slice.
    // Reuse that slice for the reflection without marching the bank again.
    vec2 broad = mat2(3.0, 2.0, -2.0, 3.0) * p;
    float eddy = ltSkyNoise(broad + vec2(0.55, -0.36) / 2.24 + vec2(57.0, 31.0)) - 0.50;
    float elevation = smoothstep(0.01, 0.21, dir.y);
    float mass = weather + mix(0.20, 0.43, elevation) * eddy;
    float cover = smoothstep(0.54, 0.76, mass);
    // Thin edges transmit sunlight. Thick columns reveal a cooler base,
    // with less underside visible along shallow rays near the horizon.
    float core = smoothstep(0.64, 1.02, mass);
    float light = clamp(0.87 - 0.60 * core - 0.12 * elevation + 0.22 * eddy, 0.0, 1.0);
    vec3 cloud = mix(vec3(0.198, 0.235, 0.341), vec3(1.65, 1.59, 1.55), light);
    return mix(diffuseSky, mix(air, cloud, cover * elevation), clearDay);
}

float ltSkyStars(vec3 d) {
    // Map each hemisphere to a disk and filter stars at subpixel scale.
    vec2 p = d.xz * (111.0 / max(1.0 + d.y, 1.0));
    vec3 seed = texelFetch(noisetex, ivec2(floor(p)) & 255, 0).rgb;
    vec2 radial = fract(p) - mix(vec2(0.24), vec2(0.76), seed.xy);
    return smoothstep(0.814, 1.0, seed.z) * exp2(-260.0 * dot(radial, radial));
}

// A shallow volumetric cloud bank. Low frequencies determine coverage,
// wind shears the finer curls at the tops and the sun samples a displaced
// weather column. No stochastic jitter, history or secondary ray march.
vec4 ltSkyClouds(vec3 d, vec3 sun, float day, float rain) {
    float base = mix(184.0, 148.0, rain);
    float thickness = mix(59.0, 89.0, rain);
    // Give distant cloud banks a finite skyline. Curvature compresses the
    // path across a shallow ray so individual samples never form long strips.
    float bottomHeight = base - cameraPosition.y;
    float topHeight = bottomHeight + thickness;
    float curvature = 0.00039 * smoothstep(0.0, 64.0, bottomHeight);
    float vertical = abs(d.y);
    if (d.y <= 0.0 && bottomHeight > 0.0) return vec4(0.0);
    if (d.y >= 0.0 && topHeight < 0.0) return vec4(0.0);
    float travel = max(vertical, 0.003) * (d.y < 0.0 ? -1.0 : 1.0);
    float bottom = bottomHeight / travel;
    float top = topHeight / travel;
    if (curvature > 0.0) {
        bottom = 2.0 * bottomHeight / (d.y + sqrt(d.y * d.y + 2.0 * curvature * bottomHeight));
        top = 2.0 * topHeight / (d.y + sqrt(d.y * d.y + 2.0 * curvature * topHeight));
    }
    float enter = max(0.0, min(bottom, top));
    float exitDist = min(max(bottom, top), 3000.0);
    if (exitDist <= enter) return vec4(0.0);

    float span = (exitDist - enter) / float(LT_CLOUD_STEPS);
    // Filter by the horizontal distance between march samples. Grazing
    // rays must see the cloud mass rather than isolated slices of detail.
    float strideXZ = span * length(d.xz);
    float curl = 1.0 - 0.39 * smoothstep(14.0, 47.0, strideXZ);
    float detail = 1.0 - smoothstep(9.0, 40.0, strideXZ);
    vec2 wind = ltSkyWind();
    float dawn = 1.0 - smoothstep(0.0, 0.41, abs(sun.y));
    float rim = max(0.0, dot(d, sun));
    vec3 topLight = mix(vec3(1.65, 1.59, 1.55), vec3(1.94, 0.83, 0.38), dawn);
    topLight = mix(topLight, vec3(0.695, 0.727, 0.763), rain);
    vec3 baseLight = mix(vec3(0.198, 0.235, 0.341), vec3(0.264, 0.306, 0.354), rain);
    topLight = mix(vec3(0.040, 0.058, 0.116), topLight, day);
    baseLight = mix(vec3(0.006, 0.012, 0.026), baseLight, day);
    vec3 radiance = vec3(0.0);
    float through = 1.0;
    for (int i = 0; i < LT_CLOUD_STEPS; ++i) {
        float distanceAlongRay = enter + (float(i) + 0.5) * span;
        vec3 pos = cameraPosition + d * distanceAlongRay;
        pos.y += 0.5 * curvature * distanceAlongRay * distanceAlongRay;
        float h = clamp((pos.y - base) / thickness, 0.0, 1.0);
        vec2 p = pos.xz / 95.0 + wind;
        float weather = ltSkyNoise(p);
        // Tall, rounded towers grow from wet columns. A single sloped base
        // connects neighbouring lobes without flattening the cloud tops.
        float tower = smoothstep(0.42, 0.94, weather + 0.42 * rain);
        float shape = smoothstep(0.0, 0.24 - 0.13 * tower, h)
                    * (1.0 - smoothstep(0.20 + 0.24 * tower, 0.68 + 0.32 * tower, h));
        float body = weather + 0.78 * rain + 0.68 * shape - 1.324;
        if (body < -0.32) continue;
        vec2 broad = mat2(3.0, 2.0, -2.0, 3.0) * p;
        vec3 v = vec3(broad.x + h * 0.55, h * 2.24, broad.y - h * 0.36);
        float eddy = ltSkyVolume(v) - 0.50;
        body += 0.51 * curl * eddy;
        if (body < -0.16) continue;
        if (detail > 0.0) {
            vec2 fine = mat2(2.0, 1.0, -1.0, 2.0) * v.xz;
            // Displace the smaller curls with the body of the cloud.
            // Limit erosion to the shell, keeping the core optically thick.
            float edge = 1.0 - smoothstep(0.08, 0.30, body);
            float fold = ltSkyNoise(fine + h + 1.75 * eddy) - 0.50;
            body += 0.245 * detail * edge * fold;
        }
        float density = smoothstep(-0.03, 0.33, body);
        if (density <= 0.0) continue;
        float nearSun = ltSkyNoise(p + 0.245 * sun.xz);
        float shade = clamp(0.066 + 1.28 * h + 1.10 * (weather - nearSun) + 0.32 * curl * eddy - 0.36 * density, 0.0, 1.0);
        float fringe = (1.0 - density) * (0.16 + 0.53 * rim * rim * rim * rim) * (1.0 - rain);
        float direct = clamp(shade + fringe, 0.0, 1.0);
        direct = mix(direct, 0.10 + 0.42 * (1.0 - weather) + 0.54 * direct, rain);
        vec3 light = mix(baseLight, topLight, direct);
        float clear = exp2(-density * min(span, 32.0) * 0.20);
        radiance += through * (1.0 - clear) * light;
        through *= clear;
        if (through < 0.018) break;
    }
    float horizon = smoothstep(0.0, 0.126, vertical + max(0.0, 0.126 - enter * 0.00043));
    return vec4(radiance, 1.0 - through) * horizon;
}

vec3 ltSky(vec3 dir, vec3 sun, float day, float rain) {
    vec3 color = ltSkyAir(dir, sun, day, rain);
    if (dir.y > -0.07) {
        float beam = dot(dir, sun);
        float sunDisk = smoothstep(0.99942, 0.99957, beam);
        float moonDisk = smoothstep(0.99925, 0.99938, -beam);
        vec3 bodies = vec3(14.0, 12.5, 9.25) * sunDisk;
        bodies += vec3(0.62, 0.798, 1.09) * moonDisk;
        if (day < 0.68 && rain < 0.97) {
            bodies += vec3(0.84, 0.9, 1.0) * (1.0 - smoothstep(0.015, 0.68, day)) * ltSkyStars(dir) * smoothstep(0.0, 0.35, dir.y);
        }
        color += bodies * smoothstep(-0.07, 0.02, dir.y) * (1.0 - rain) * (1.0 - rain);
    }
    if (dir.y > 0.04 && rain < 0.92 && day > 0.0 && cameraPosition.y < 317.0) {
        // The upper veil follows the curved bank instead of stretching an
        // infinite plane towards the horizon.
        float height = 317.0 - cameraPosition.y;
        float travel = 2.0 * height / (dir.y + sqrt(dir.y * dir.y + 0.00078 * height));
        vec2 p = (travel * dir.xz + cameraPosition.xz) / 196.0;
        p = mat2(0.96, -0.42, 0.39, 1.53) * p + ltSkyWind();
        float streak = 0.60 * ltSkyNoise(p) + 0.27 * ltSkyNoise(p * 3.0) + 0.13 * ltSkyNoise(p * 9.0);
        float high = smoothstep(0.57, 0.88, streak) * smoothstep(0.05, 0.23, dir.y);
        color = mix(color, vec3(1.1, 1.16, 1.26), high * 0.21 * day * (1.0 - rain) * smoothstep(0.0, 35.0, height));
    }
    vec4 cloud = ltSkyClouds(dir, sun, day, rain);
    // Forward scatter from the long, humid path below the cloud base.
    float path=rain*day*exp2(-4.8*max(0.0,dir.y));
    return color*(1.0-cloud.a)+cloud.rgb+vec3(0.072,0.097,0.151)*path;
}

#elif defined LT_END
#include "/lib/sky/end.glsl"
#else

vec3 ltSkyFast(vec3 dir, vec3 sun, float day, float rain) {
    float low = exp2(-6.2 * abs(dir.y + 0.21));
    return vec3(0.021, 0.005, 0.011) + vec3(0.146, 0.027, 0.006) * low;
}

vec3 ltSky(vec3 dir, vec3 sun, float day, float rain) {
    vec3 view = dir + cameraPosition * 0.0017;
    vec2 haze = textureLod(noisetex, view.xz * 0.025 + vec2(view.y * 0.009, frameTimeCounter / 3600.0), 0.0).rg;
    return ltSkyFast(dir, sun, day, rain) * (0.65 + 0.40 * haze.r + 0.30 * haze.g);
}
#endif
#endif
