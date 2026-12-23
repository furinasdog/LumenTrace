#ifndef LT_SKY_GLSL
#define LT_SKY_GLSL

// All sky radiances use the same linear RGB scale as the terrain. The fast
// path is for reflected rays that can be evaluated several times per pixel.
#ifdef LT_OVERWORLD

// Shared limiting radiance for horizontal night paths. The effective
// column thins on rising rays and grows in precipitation.
const vec3 ltNightAir = vec3(0.0165, 0.0180, 0.0260);
float ltNightExtinction(float range, float vertical, float day, float rain) {
    float path = max(0.0, range - 4.0);
    float column = path / (1.0 + 0.032 * path * max(0.0, vertical));
    // Scale the clear-air coefficient, not the final fog opacity. Long
    // paths still converge to the horizon, and full rain keeps its visibility.
    float density = mix(0.0105 * LT_NIGHT_FOG, 0.019, rain);
    return (1.0 - day) * (1.0 - exp(-density * column));
}

const vec3 ltDayAir = vec3(0.30, 0.375, 0.49);
float ltDryExtinction(float range, float day, float rain) {
    float path = max(0.0, range - 12.0);
    return 0.32 * day * (1.0 - rain) * (1.0 - exp(-0.00125 * LT_DAY_FOG * path));
}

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

// Angular terms adapted from atmosphere/functions.glsl (Eric Bruneton,
// 2017 and INRIA, 2008). Both BSD-3-Clause notices are in LICENSE.Bruneton.
// Relative to isotropic scattering (4 pi times the normalized phase),
// the integral mean is one.
vec2 ltSkyPhase(float mu) {
    const float g = 0.78;
    float rayleigh = 0.75 * (1.0 + mu * mu);
    float d = 1.0 + g * g - 2.0 * g * mu;
    float mie = rayleigh * (2.0 * (1.0 - g * g) / (2.0 + g * g)) * inversesqrt(d) / d;
    return vec2(rayleigh, mie);
}

vec3 ltSkyAir(vec3 dir, vec3 sun, float day, float rain) {
    float up = max(dir.y, 0.0);
    float mu = clamp(dot(dir, sun), -1.0, 1.0);
    float twilight = 1.0 - smoothstep(0.0, 0.37, abs(sun.y));
    float lit = max(day, 0.70 * twilight * smoothstep(-0.23, 0.06, sun.y));
    vec3 moon = vec3(0.048, 0.068, 0.14) * (0.010 / (1.010 + mu));
    vec3 night = mix(ltNightAir, vec3(0.011, 0.012, 0.018),
                     smoothstep(0.00, 0.82, up) * (1.0 - 0.5 * rain));
    float lower = 0.45 + 0.55 * smoothstep(-0.43, 0.0, dir.y);
    night += moon * (1.0 - rain);
    if (lit <= 0.0) return night * lower;
    vec2 phase = ltSkyPhase(mu);
    // Finite slant column through the lower atmosphere. Account for the
    // solar path separately so low sun warms the haze before the zenith.
    float mass = inversesqrt(0.016 + 0.984 * up * up);
    float solarMass = inversesqrt(0.024 + 0.976 * pow(max(0.0, sun.y), 2.0));
    float haze = 1.0 - exp(-0.093 * (mass - 1.0));
    vec3 optical = vec3(0.053, 0.119, 0.303);
    vec3 single = 1.0 - exp(-mass * optical);
    vec3 solar = exp(-(solarMass - 1.0) * vec3(0.054, 0.145, 0.330));
    vec3 air = single * mix(0.74, 1.0, phase.x) * vec3(0.67, 0.82, 1.11);
    air *= mix(vec3(1.0), solar, 0.56 + 0.39 * haze);
    air += vec3(0.34, 0.33, 0.27) * haze * mix(vec3(1.0), solar, 0.87);
    // The relatively broad aerosol lobe and the narrow disc have separate
    // angular support. The sun may be hidden while its surroundings glow.
    air += solar * vec3(1.0, 0.941, 0.84) * (0.024 + 0.030 * haze) * phase.y;
    // Retain a bright, long horizon path without whitening the upper sky.
    air *= mix(vec3(0.27, 0.33, 0.47), vec3(0.89), smoothstep(0.12, 0.50, haze));
    float toward = max(0.0, mu);
    vec3 sunset = vec3(0.084, 0.103, 0.177) + vec3(0.65, 0.353, 0.151) * haze;
    sunset += vec3(1.40, 0.564, 0.107) * haze * toward * toward;
    sunset += vec3(1.0, 0.65, 0.29) * 0.058 * phase.y;
    air = mix(air, sunset, twilight);
    vec3 storm = vec3(0.129, 0.179, 0.273) + vec3(0.37, 0.41, 0.48) * haze;
    return mix(night, mix(air, storm, rain), lit) * lower;
}

// A wrapped wind path closes when the Iris animation counter resets.
vec2 ltSkyWind() {
    return vec2(256.0, 0.0) * (frameTimeCounter / 3600.0);
}

vec3 ltSkyFast(vec3 dir, vec3 sun, float day, float rain) {
    vec3 air = ltSkyAir(dir, sun, day, rain);
    if (dir.y <= 0.01 || LT_CLOUD_COVER <= 0.0) return air;
    float base = mix(222.0, 164.0, rain) + (LT_CLOUD_HEIGHT - 222.0) - cameraPosition.y;
    float top = base + mix(48.0, 85.0, rain);
    if (top <= 0.0) return air;
    float h = mix(max(0.0, base), top, 1.0 / 2.24);
    float curvature = 0.00039 * smoothstep(0.0, 64.0, base);
    float distanceToCloud = 2.0 * h / (dir.y + sqrt(dir.y * dir.y + 2.0 * curvature * h));
    vec2 p = (cameraPosition.xz + dir.xz * distanceToCloud) / 74.0 + ltSkyWind();
    float weather = ltSkyNoise(p) + 0.32 * (LT_CLOUD_COVER - 1.0);
    float clearDay = smoothstep(0.0, 0.41, sun.y) * (1.0 - smoothstep(0.0, 0.92, rain));
    vec3 diffuseSky = air;
    if (clearDay < 1.0) {
        float bank = 0.72 * weather + 0.28 * ltSkyNoise(3.0 * p);
        float cover = smoothstep(0.57, 0.84, bank + 0.47 * rain);
        vec3 scatter = mix(vec3(0.011, 0.013, 0.021), vec3(0.99, 1.015, 1.095), day);
        scatter *= 1.0 - 0.60 * rain;
        diffuseSky = mix(air, scatter, cover * smoothstep(0.01, 0.18, dir.y) * smoothstep(0.0, 12.0, top));
    }
    if (clearDay <= 0.0) return diffuseSky;

    // At h = 1 / 2.24 the main cloud volume lands on one noise slice.
    // Reuse that slice for the reflection without marching the bank again.
    vec2 broad = mat2(3.0, 2.0, -2.0, 3.0) * p;
    float eddy = ltSkyNoise(broad + vec2(0.55, -0.36) / 2.24 + vec2(57.0, 31.0)) - 0.50;
    float elevation = smoothstep(0.01, 0.21, dir.y) * smoothstep(0.0, 12.0, top);
    float mass = weather + mix(0.20, 0.43, elevation) * eddy;
    float cover = smoothstep(0.575, 0.79, mass);
    // Thin edges transmit sunlight. Thick columns reveal a cooler base,
    // with less underside visible along shallow rays near the horizon.
    float core = smoothstep(0.64, 1.02, mass);
    float light = clamp(0.87 - 0.60 * core - 0.12 * elevation + 0.22 * eddy, 0.0, 1.0);
    vec3 cloud = mix(vec3(0.092, 0.108, 0.169), vec3(1.50, 1.46, 1.43), light);
    return mix(diffuseSky, mix(air, cloud, cover * elevation), clearDay);
}

float ltSkyStars(vec3 d) {
    // Map each hemisphere to a disk and filter stars at subpixel scale.
    vec2 p = d.xz * (111.0 / max(1.0 + d.y, 1.0));
    vec3 seed = texelFetch(noisetex, ivec2(floor(p)) & 255, 0).rgb;
    vec2 radial = fract(p) - mix(vec2(0.24), vec2(0.76), seed.xy);
    return smoothstep(0.814, 1.0, seed.z) * exp2(-260.0 * dot(radial, radial));
}

// A band-limited erosion field belongs to the edge of the volume.
// Its vertical coordinate is continuous across successive march steps.
float ltCloudErosion(vec3 p, float detail) {
    vec2 fine = mat2(2.0, 1.0, -1.0, 2.0) * p.xz;
    float fold = ltSkyVolume(vec3(fine.x, p.y * 1.67, fine.y)) - 0.5;
    if (detail > 0.01) {
        vec2 fringe = mat2(2.0, -2.0, 2.0, 2.0) * fine + 0.58 * fold;
        fold += detail * 0.47 * (ltSkyNoise(fringe + p.y * vec2(0.38, -0.55)) - 0.5);
        fold += detail * 0.165 * (ltSkyNoise(3.0 * fringe + fold * 0.62) - 0.5);
    }
    return fold;
}

// A shallow volumetric cloud bank. Low frequencies determine coverage,
// wind shears the finer curls at the tops and the sun samples a displaced
// weather column. No stochastic jitter, history or secondary ray march.
vec4 ltSkyClouds(vec3 d, vec3 sun, float day, float rain, float maxDistance) {
    if (LT_CLOUD_COVER <= 0.0) return vec4(0.0);
    float base = mix(222.0, 164.0, rain) + (LT_CLOUD_HEIGHT - 222.0);
    float thickness = mix(48.0, 85.0, rain);
    // Give distant cloud banks a finite skyline. Curvature compresses the
    // path across a shallow ray so individual samples never form long strips.
    float bottomHeight = base - cameraPosition.y;
    float topHeight = bottomHeight + thickness;
    float curvature = 0.00039 * smoothstep(0.0, 64.0, bottomHeight);
    float vertical = abs(d.y);
    if (d.y <= 0.0 && bottomHeight > 0.0) return vec4(0.0);
    if (d.y >= 0.0 && topHeight < 0.0) return vec4(0.0);
    float travel = max(vertical, 0.00001) * (d.y < 0.0 ? -1.0 : 1.0);
    float bottom = bottomHeight / travel;
    float top = topHeight / travel;
    if (curvature > 0.0) {
        bottom = 2.0 * bottomHeight / (d.y + sqrt(d.y * d.y + 2.0 * curvature * bottomHeight));
        top = 2.0 * topHeight / (d.y + sqrt(d.y * d.y + 2.0 * curvature * topHeight));
    }
    float enter = max(0.0, min(bottom, top));
    // Inside the cloud deck a grazing ray has no useful far plane.
    // Limit its integration interval to the local weather field. Clip
    // the segment to the visible surface when it crosses terrain.
    float localDeck = 1.0 - smoothstep(0.0, 80.0, max(bottomHeight, -topHeight));
    float spanLimit = mix(3000.0, 156.0, localDeck);
    float exitDist = min(min(max(bottom, top), maxDistance), enter + spanLimit);
    if (exitDist <= enter) return vec4(0.0);

    float span = (exitDist - enter) / float(LT_CLOUD_STEPS);
    // Filter by the horizontal distance between march samples. Grazing
    // rays must see the cloud mass rather than isolated slices of detail.
    float strideXZ = span * length(d.xz);
    float curl = 1.0 - 0.39 * smoothstep(14.0, 47.0, strideXZ);
    float detail = 1.0 - smoothstep(8.0, 36.0, strideXZ);
    float fineDetail = 1.0 - smoothstep(4.0, 18.0, strideXZ);
    float opticalStep = min(exitDist - enter, 155.0) / float(LT_CLOUD_STEPS);
    // Upper bound of the remaining density perturbation. A centred
    // noise lookup is in [-.5,.5], including the interpolated slices.
    // Only skip samples that cannot reach the shell density threshold.
    float erosionBound = 0.1275 * detail * (1.0 + 0.635 * fineDetail);
    float minBody = -0.0401 - erosionBound;
    vec2 sunShift = sun.xz * (0.215 / max(0.45, sun.y));
    vec2 wind = ltSkyWind();
    float dawn = 1.0 - smoothstep(0.0, 0.41, abs(sun.y));
    float rim = max(0.0, dot(d, sun));
    vec3 topLight = mix(vec3(1.50, 1.46, 1.43), vec3(1.94, 1.18, 0.64), dawn);
    topLight = mix(topLight, vec3(0.50, 0.56, 0.68), rain);
    vec3 baseLight = mix(vec3(0.092, 0.108, 0.169), vec3(0.104, 0.135, 0.225), rain);
    topLight = mix(vec3(0.023, 0.034, 0.064), topLight, day);
    baseLight = mix(vec3(0.006, 0.012, 0.026), baseLight, day);
    vec3 radiance = vec3(0.0);
    float through = 1.0;
    float rim2 = rim * rim;
    float forward = rim2 * rim2 * rim2 * rim2 * (1.0 - rain);
    for (int i = 0; i < LT_CLOUD_STEPS; ++i) {
        float distanceAlongRay = enter + (float(i) + 0.5) * span;
        vec3 pos = cameraPosition + d * distanceAlongRay;
        pos.y += 0.5 * curvature * distanceAlongRay * distanceAlongRay;
        float h = clamp((pos.y - base) / thickness, 0.0, 1.0);
        if (h <= 0.0 || h >= 1.0) continue; // Zero shell density.
        vec2 p = pos.xz / 74.0 + wind;
        float weather = ltSkyNoise(p) + 0.32 * (LT_CLOUD_COVER - 1.0);
        // Tall, rounded towers grow from wet columns. A single sloped base
        // connects neighbouring lobes without flattening the cloud tops.
        float tower = smoothstep(0.42, 0.94, weather + 0.42 * rain);
        float shape = smoothstep(0.0, 0.24 - 0.13 * tower, h)
                    * (1.0 - smoothstep(0.20 + 0.24 * tower, 0.68 + 0.32 * tower, h));
        float body = weather + 0.76 * rain + 0.68 * shape - 1.316;
        if (body < minBody - 0.255 * curl) continue;
        vec2 broad = mat2(3.0, 2.0, -2.0, 3.0) * p;
        vec3 v = vec3(broad.x + h * 0.55, h * 2.24, broad.y - h * 0.36);
        float eddy = ltSkyVolume(v) - 0.50;
        // Adjacent billows retain a dense core rather than breaking up
        // into high-frequency streaks across the entire silhouette.
        body += 0.51 * curl * eddy;
        if (body < minBody) continue;
        if (detail > 0.0 && body < 0.42) {
            float edge = 1.0 - smoothstep(0.04, 0.42, body);
            vec3 warped = v + vec3(0.42, -0.25, 0.52) * eddy;
            body += 0.255 * detail * edge * ltCloudErosion(warped, fineDetail);
        }
        float shell = smoothstep(0.0, 0.15, h) * (1.0 - smoothstep(0.77, 1.0, h));
        float density = shell * smoothstep(-0.040, 0.223, body);
        if (density <= 0.0) continue;

        // Approximate the light column toward the sun using one more
        // displaced sample at the scale of the middle cloud billows.
        float dh = min(0.27, 1.0 - h);
        vec2 stepToSun = sunShift * (dh / 0.27);
        vec2 delta = mat2(3.0, 2.0, -2.0, 3.0) * stepToSun;
        float overcast = ltSkyNoise(p + stepToSun);
        float sunEddy = ltSkyVolume(v + vec3(delta.x + 0.55 * dh, 2.24 * dh, delta.y - 0.36 * dh));
        float above = smoothstep(0.44, 0.96, overcast + 0.46 * (sunEddy - 0.5) + 0.48 * rain);
        float depth = (0.40 * density + 2.18 * above) * (1.0 - h) / max(0.56, sun.y);
        float direct = exp(-depth) * (0.74 + 0.26 * h);
        direct += (1.0 - density) * (0.115 + 0.44 * rim2 * rim2) * (1.0 - rain);
        // Diffuse skylight still reaches the sides of the cloud when
        // the low sun is obscured by a long horizontal column.
        direct += 0.21 * (1.0 - direct) * dawn * (0.35 + 0.65 * rim);
        direct = min(direct, 1.0);
        direct = mix(direct, 0.10 + 0.42 * (1.0 - weather) + 0.54 * direct, rain);
        vec3 light = mix(baseLight, topLight, direct);
        // Low optical depths scatter sunlight around the edge of a
        // backlit cloud. Thick bases stay in the cool sky light.
        light += topLight * (forward * (1.0 - density) * 0.48);
        float clear = exp2(-density * opticalStep * 0.184);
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
        float sunDisk = smoothstep(0.99978, 0.99986, beam);
        float moonDisk = smoothstep(0.99925, 0.99938, -beam);
        vec3 bodies = vec3(14.0, 12.5, 9.25) * sunDisk;
        bodies += vec3(0.62, 0.798, 1.09) * moonDisk;
        if (day < 0.68 && rain < 0.97) {
            bodies += vec3(0.22, 0.25, 0.32) * (1.0 - smoothstep(0.015, 0.68, day)) * ltSkyStars(dir) * smoothstep(0.0, 0.35, dir.y);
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
        float high = min(LT_CLOUD_COVER, 1.0) * smoothstep(0.57, 0.88, streak) * smoothstep(0.05, 0.23, dir.y);
        color = mix(color, vec3(1.1, 1.16, 1.26), high * 0.125 * day * (1.0 - rain) * smoothstep(0.0, 35.0, height));
    }
    vec4 cloud = ltSkyClouds(dir, sun, day, rain, 3000.0);
    // Forward scatter from the long, humid path below the cloud base.
    float path=rain*day*exp2(-4.8*max(0.0,dir.y));
    vec3 sky = color*(1.0-cloud.a)+cloud.rgb+vec3(0.072,0.097,0.151)*path;
    float night = (1.0-day) * (1.0-smoothstep(0.0,0.73,dir.y));
    float haze = mix(0.72 * LT_NIGHT_FOG, 0.89, rain);
    return mix(sky, ltNightAir, night * haze * (1.0 - smoothstep(-0.32, 0.0, sun.y)));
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
