#ifndef LT_IRRADIANCE
#define LT_IRRADIANCE

// The direction, colour and angular falloff must agree at primary hits,
// secondary voxel hits and when a cached surface is refreshed.
vec3 ltKeyAxis(vec3 sun) {
#ifdef LT_OVERWORLD
    return sun.y < 0.0 ? -sun : sun;
#else
    return sun;
#endif
}

// Solar visibility is also used when redistributing sky fill. It must
// vanish at the horizon before the projected occluder changes sides.
float ltSolarWeight(vec3 sun) {
    return smoothstep(0.0, 0.21, sun.y);
}

vec3 ltKeySpectrum(vec3 sun) {
#ifdef LT_NETHER
    return vec3(0.0);
#elif defined LT_END
    return vec3(0.87, 0.88, 0.82);
#else
    // Direct irradiance goes to zero before the shadow projection
    // reverses. The sky remains illuminated throughout twilight.
    vec3 solar = mix(vec3(2.12, 1.08, 0.52), vec3(1.97, 1.82, 1.60),
                     smoothstep(0.12, 0.65, sun.y));
    solar *= 0.73 + 0.27 * smoothstep(0.08, 0.54, sun.y);
    vec3 lunar = vec3(0.038, 0.055, 0.091);
    return solar * ltSolarWeight(sun)
         + lunar * smoothstep(0.0, 0.28, -sun.y);
#endif
}

float ltBeamWeather(float rain) {
    return (1.0 - rain) * (1.0 - 0.87 * rain);
}

// Irradiance from two diffuse hemispheres, evaluated in world space.
// A constant source over a hemisphere contributes (1 + cos(theta)) / 2
// after cosine convolution. Keep skylight access local to the receiver.
vec3 ltAmbientField(float y, float sky, float day, float rain) {
#ifdef LT_NETHER
    // Warm light reflected from below, cooler diffuse fill from above.
    vec3 upper = vec3(0.072, 0.058, 0.068);
    vec3 lower = vec3(0.142, 0.069, 0.044);
#elif defined LT_END
    // Cooler sky above, warm reflected island light below.
    vec3 upper = vec3(0.040, 0.049, 0.065);
    vec3 lower = vec3(0.040, 0.039, 0.025);
#else
    // Side-facing receivers see a smaller projected opening as the
    // canopy closes. Keep the unobstructed horizontal dome unchanged.
    float path = sky * sky * mix(0.45 + 0.55 * sky * sky, 1.0, max(y, 0.0));
    vec3 upper = mix(vec3(0.014, 0.019, 0.034), vec3(0.308, 0.387, 0.511), day);
    upper = mix(upper, vec3(0.245, 0.28, 0.34) * day + upper * 0.30, rain);
    upper *= path;
    vec3 lower = mix(vec3(0.009, 0.010, 0.014), vec3(0.092, 0.078, 0.061), day);
    lower *= sky * sky * (1.0 - 0.55 * rain);
#endif
    return 0.5 * ((upper + lower) + y * (upper - lower));
}

// A scalar light level has no direction or occluder information.
// Limit its long tail, then hand energy to the traced light near a
// visible emitter. The screen probe has no point-light sample of its own.
vec3 ltLampField(float level, float share) {
    float pool = level * level;
    pool *= pool;
#ifdef LT_NETHER
    vec3 tint = vec3(0.72, 0.61, 0.53);
    float gain = 0.10 + 0.36 * pool;
#else
    vec3 tint = vec3(1.0, 0.56, 0.27);
#ifdef LT_OVERWORLD
    float gain = 0.027 + 0.174 * pool * level * level;
#else
    float gain = 0.052 + 0.33 * pool * level * level;
#endif
#endif
    return tint * (pool * gain * (1.0 - 0.68 * share));
}

// Contact visibility and vertex AO both estimate the same hemisphere
// near an edge. Choose the stronger occluder instead of multiplying them.
float ltAmbientVisibility(float vertex, float contact) {
    return min(vertex, contact);
}
#endif
