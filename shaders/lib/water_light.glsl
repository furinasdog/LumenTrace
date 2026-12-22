#ifndef LT_WATER_LIGHT
#define LT_WATER_LIGHT

// Smooth the slope vectors in texel space. Integer transforms allow the
// camera to wrap at 1024 blocks without a seam, including the domain warp.
vec2 ltWaveField(vec2 uv) {
    vec2 x = uv * 256.0 - 0.5;
    vec2 a = fract(x);
    vec2 p = floor(x) + a * a * (3.0 - 2.0 * a) + 0.5;
    return 2.0 * textureLod(noisetex, p * (1.0 / 256.0), 0.0).rg - 1.0;
}

vec3 ltWaterTransmission(float path) {
    return exp(-path * vec3(0.156, 0.067, 0.046));
}

// The moving caustic pattern belongs to the illuminated surface. Both
// air and submerged views sample it in the same world coordinates.
float ltFocus(vec2 surfaceXZ) {
    vec2 p = (surfaceXZ + mod(cameraPosition.xz, 1024.0)) * (1.0 / 1024.0);
    float t = frameTimeCounter * (1.0 / 3600.0);
    // Distorted zero contours concentrate light into irregular filaments.
    vec2 warp = ltWaveField(mat2(3.0, -1.0, 2.0, 2.0) * p
                  + t * vec2(-10.0, 2.0));
    vec2 field = ltWaveField(mat2(7.0, 5.0, -4.0, 8.0) * p
                   - t * vec2(7.0, 10.0) + 0.004 * warp);
    float focal = min(abs(field.x), abs(field.y));
    return 1.0 - smoothstep(0.01, 0.14, focal);
}
#endif
