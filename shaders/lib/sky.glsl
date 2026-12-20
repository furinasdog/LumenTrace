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
    vec3 blue = mix(vec3(0.085, 0.255, 0.745), vec3(0.613, 0.732, 0.942), diffusion);
    vec3 dusk = mix(vec3(0.105, 0.099, 0.241), vec3(0.85, 0.372, 0.191), diffusion);
    dusk += vec3(1.25, 0.407, 0.099) * toward * toward * diffusion;
    vec3 sky = mix(blue, dusk, lowSun);
    float softSun = 0.013 / (1.013 - toward);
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
    float weather = 0.72 * ltSkyNoise(p) + 0.28 * ltSkyNoise(3.0 * p);
    float cover = smoothstep(0.57, 0.84, weather + 0.47 * rain);
    vec3 scatter = mix(vec3(0.012, 0.020, 0.039), vec3(0.99, 1.015, 1.095), day);
    scatter *= 1.0 - 0.60 * rain;
    return mix(air, scatter, cover * smoothstep(0.01, 0.18, dir.y));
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
    float contrast = smoothstep(0.02, 0.18, vertical);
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
        float shape = smoothstep(0.0, 0.20, h) * (1.0 - smoothstep(0.34, 1.0, h));
        vec2 p = pos.xz / 95.0 + wind;
        float weather = ltSkyNoise(p);
        // Reserve gaps in clear weather. Rain restores continuous cloud cover.
        float body = weather + 0.78 * rain + 0.68 * shape - 1.362;
        if (body < -0.41) continue;
        vec3 v = vec3(3.0 * p.x + h * 0.62, h * 1.68, 3.0 * p.y);
        body += 0.52 * (ltSkyVolume(v) - 0.50);
        if (body < -0.14) continue;
        vec2 fine = mat2(2.0, 1.0, -1.0, 2.0) * v.xz;
        body += 0.26 * contrast * (ltSkyNoise(fine * 2.0 + h) - 0.49);
        float density = smoothstep(-0.015, 0.35, body);
        if (density <= 0.0) continue;
        float nearSun = ltSkyNoise(p + 0.245 * sun.xz);
        float shade = clamp(0.018 + 1.46 * h + 0.91 * (weather - nearSun) - 0.363 * density, 0.0, 1.0);
        float fringe = (1.0 - density) * (0.28 + 0.49 * rim * rim) * (1.0 - rain);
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
    if (dir.y > 0.04 && rain < 0.92) {
        vec2 p = ((317.0 - cameraPosition.y) * dir.xz / dir.y + cameraPosition.xz) / 196.0;
        p = mat2(0.72, -0.37, 0.25, 2.28) * p + ltSkyWind();
        float streak = 0.60 * ltSkyNoise(p) + 0.27 * ltSkyNoise(p * 3.0) + 0.13 * ltSkyNoise(p * 9.0);
        float high = smoothstep(0.57, 0.88, streak) * smoothstep(0.05, 0.23, dir.y);
        color = mix(color, vec3(1.1, 1.16, 1.26), high * 0.38 * day * (1.0 - rain));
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
