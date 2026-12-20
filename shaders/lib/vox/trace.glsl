#ifndef LT_VOX_TRACE
#define LT_VOX_TRACE

uniform usampler3D ltVoxelSampler;

// All traversal coordinates are in blocks. Camera movement within one block
// shifts the origin continuously. Every integer crossing moves both the origin
// and all cache writes together by exactly one voxel.
vec3 ltVoxOrigin(vec3 pos, vec3 normal) {
    return pos + fract(cameraPosition) + vec3(textureSize(ltVoxelSampler, 0) / 2)
         + normal * 0.027;
}

// Return a single dominant axis at a corner. Traversal itself advances along
// all tied axes to avoid visiting zero-length cells at an edge.
vec3 ltVoxAxis(vec3 nearT) {
    if (nearT.x >= max(nearT.y, nearT.z)) return vec3(1.0, 0.0, 0.0);
    return nearT.y >= nearT.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
}

void ltVoxBox(vec3 start, vec3 invDir, vec3 low, vec3 high,
              inout float closest, inout vec3 face) {
    vec3 a = (low - start) * invDir;
    vec3 b = (high - start) * invDir;
    vec3 lo = min(a, b);
    vec3 hi = max(a, b);
    float front = max(lo.x, max(lo.y, lo.z));
    float back = min(hi.x, min(hi.y, hi.z));
    if (front >= 0.0 && front < min(back, closest)) {
        closest = front;
        face = -sign(invDir) * ltVoxAxis(lo);
    }
}

// Intersect simplified partial blocks only after entering their cell. Fences
// use a post and two narrow rails along each axis, not a solid wall.
bool ltVoxPartial(uint word, uint kind, vec3 start, vec3 invDir,
                  inout float hitT, inout vec3 face) {
    float closest = 1e5;
    if (kind == 16u) {
        float y = 0.5 * float((word >> 29u) & 1u);
        ltVoxBox(start, invDir, vec3(0, y, 0), vec3(1, y + 0.5, 1), closest, face);
    } else {
        ltVoxBox(start, invDir, vec3(0.375, 0, 0.375), vec3(0.625, 1, 0.625), closest, face);
        for (int i = 0; i < 2; ++i) {
            float y = 0.375 + 0.375 * float(i);
            vec3 a = vec3(0, y, 0.4375);
            vec3 b = vec3(1, y + 0.1875, 0.5625);
            ltVoxBox(start, invDir, a, b, closest, face);
            ltVoxBox(start, invDir, a.zyx, b.zyx, closest, face);
        }
    }
    if (closest >= 1e5) return false;
    hitT = closest;
    return true;
}

uint ltVoxWalk(vec3 origin, vec3 ray, int budget, float reach,
               out vec3 face, out float hitT) {
    ivec3 dims = textureSize(ltVoxelSampler, 0);
    ivec3 cell = ivec3(floor(origin));
    vec3 stepDir = mix(vec3(-1.0), vec3(1.0), greaterThanEqual(ray, vec3(0.0)));
    vec3 dt = 1.0 / max(abs(ray), vec3(1e-7));
    vec3 invDir = stepDir * dt;
    vec3 ahead = max(stepDir, vec3(0.0));
    vec3 nextT = (vec3(cell) + ahead - origin) * invDir;
    vec3 limit = (vec3(dims) * ahead - origin) * invDir;
    float stop = min(reach, min(limit.x, min(limit.y, limit.z)));

    face = vec3(0.0);
    hitT = reach;
    // The start is offset from the receiver. Skip its cell, which often
    // contains the remainder of a partial block or a moving block model.
    for (int i = 0; i < budget; ++i) {
        float t = min(nextT.x, min(nextT.y, nextT.z));
        if (t >= stop) break;
        vec3 lanes = vec3(lessThanEqual(nextT, vec3(t)));
        nextT += lanes * dt;
        cell += ivec3(lanes * stepDir);
        // Keep the explicit bound for accumulated rounding at the exit plane.
        if (any(greaterThanEqual(uvec3(cell), uvec3(dims)))) break;
        uint word = texelFetch(ltVoxelSampler, cell, 0).r;
        if (word == 0u) continue;
        uint kind = (word >> 24u) & 31u;
        hitT = t;
        if (kind == 16u || kind == 17u) {
            if (!ltVoxPartial(word, kind, origin - vec3(cell), invDir, hitT, face)) continue;
            if (hitT >= stop) break;
        } else {
            face = -stepDir * ltVoxAxis(lanes);
        }
        return word;
    }
    return 0u;
}

vec3 ltVoxRadiance(uint word, vec3 face, vec3 sun, float day, float rain) {
    vec3 tint = vec3((word >> 11u) & 31u, (word >> 5u) & 63u, word & 31u)
              / vec3(31, 63, 31);
    uint kind = (word >> 24u) & 31u;
    float lamp = float((word >> 16u) & 15u) / 15.0;
    float sky = float((word >> 20u) & 15u) / 15.0;
    float lambert = max(0.0, dot(face, sun));
    vec3 irradiance;
#ifdef LT_NETHER
    irradiance = vec3(0.13, 0.042, 0.024) * (1.0 + 0.23 * face.y);
#elif defined LT_END
    irradiance = vec3(0.15, 0.14, 0.17) + vec3(1.52, 1.42, 1.17) * lambert;
#else
    // Sky light belongs to the hit, not the receiver. An overcast sky
    // removes the direct term without making the lamp field stronger.
    float upper = 0.69 + 0.31 * face.y;
    vec3 dome = mix(vec3(0.018, 0.023, 0.035),
                    mix(vec3(0.43, 0.57, 0.80), vec3(0.30, 0.34, 0.41), rain), day);
    float sunAccess = smoothstep(0.69, 1.0, sky);
    irradiance = dome * (upper * sky * sky)
               + vec3(1.85, 1.61, 1.36) * (sunAccess * lambert * day * (1.0 - rain));
#endif
    irradiance += vec3(0.62, 0.30, 0.117) * (lamp * lamp * lamp * lamp);
    vec3 colour = tint * tint * irradiance;
    if (kind == 11u || kind == 14u) colour += vec3(1.22, 0.55, 0.127);
    if (kind == 12u) colour += vec3(1.01, 0.92, 0.72);
    if (kind == 13u) colour += vec3(1.68, 0.34, 0.038);
    if (kind == 15u) colour += vec3(0.40, 0.065, 0.81);
    return colour;
}

float ltVoxCoverage(vec3 p) {
    vec3 wall = min(p, vec3(textureSize(ltVoxelSampler, 0)) - p);
    return smoothstep(0.0, 5.0, min(wall.x, min(wall.y, wall.z)));
}

vec4 ltVoxelReflection(vec3 pos, vec3 normal, vec3 reflectedDir,
                       vec3 sun, float day, float rain) {
    vec3 origin = ltVoxOrigin(pos, normal);
    float weight = ltVoxCoverage(origin);
    if (weight <= 0.0 || dot(normal, reflectedDir) <= 0.0) return vec4(0.0);
    vec3 face;
    float t;
    uint word = ltVoxWalk(origin, reflectedDir, 42, 24.0, face, t);
    if (word == 0u) return vec4(0.0);
    weight *= ltVoxCoverage(origin + reflectedDir * t) * (1.0 - smoothstep(16.0, 24.0, t));
    return vec4(ltVoxRadiance(word, face, sun, day, rain), weight);
}

vec3 ltVoxelGI(vec3 pos, vec3 normal, vec3 sun, float day, float rain) {
#if LT_GI_RAYS == 0
    return vec3(0.0);
#else
    vec3 origin = ltVoxOrigin(pos, normal);
    float coverage = ltVoxCoverage(origin);
    if (coverage <= 0.0) return vec3(0.0);

    // Stratify cosine-weighted directions over four frames. A smooth rotation
    // anchored in world space breaks axis alignment without a new white-noise
    // pattern at each pixel. The two-ray mode alternates radial strata.
    vec3 axis = abs(normal.y) < 0.81 ? vec3(0, 1, 0) : vec3(1, 0, 0);
    vec3 u = normalize(cross(axis, normal));
    vec3 v = cross(normal, u);
    vec3 anchor = pos + mod(cameraPosition, 256.0);
    vec2 coord = (anchor.xz + anchor.y * vec2(1, -1)) * (1.0 / 256.0);
    float skew = 0.68 * (textureLod(noisetex, coord, 0.0).x - 0.5);
    // Decorrelate adjacent groups of rays without a second noise texture.
    // The half-resolution gather averages the offset across neighbouring cells.
    vec2 seed = floor(anchor.xz * 3.0 + 3.0 * anchor.y * vec2(1.0, -1.0));
    skew += 0.38 * (fract(dot(seed, vec2(0.7548777,0.5698403))) - 0.5);
    vec3 tangent = normalize(u + v * skew);
    vec3 bitangent = cross(normal, tangent);
#ifdef LT_TEMPORAL
    int phase = frameCounter & 3;
#else
    const int phase = 0;
#endif
#if LT_GI_RAYS == 2
    const vec2 rotation[4] = vec2[4](vec2(1,0), vec2(0,1),
                                     vec2(0.707107,0.707107), vec2(-0.707107,0.707107));
#else
    const vec2 rotation[4] = vec2[4](vec2(1,0), vec2(0.707107,0.707107),
                                     vec2(0.923880,0.382683), vec2(0.382683,0.923880));
#endif
    vec2 turn = rotation[phase];
    vec3 bounce = vec3(0.0);
    for (int i = 0; i < LT_GI_RAYS; ++i) {
        vec3 plane = tangent * turn.x + bitangent * turn.y;
        vec2 radial = ((i + phase) & 1) == 0 ? vec2(0.5, 0.866025) : vec2(0.866025, 0.5);
        vec3 ray = plane * radial.x + normal * radial.y;
#if LT_GI_RAYS == 2
        turn = -turn;
#else
        turn = vec2(-turn.y, turn.x);
#endif
        vec3 face;
        float t;
        uint word = ltVoxWalk(origin, ray, 16, 8.0, face, t);
        if (word != 0u) {
            vec3 source = ltVoxRadiance(word, face, sun, day, rain);
            // Bound very bright hits before reconstruction. Preserve hue
            // and fade out the finite range of the short rays.
            float peak = max(source.r, max(source.g, source.b));
            float weight = (1.0 - smoothstep(3.0, 8.0, t)) / (1.0 + 0.78 * peak);
            bounce += source * weight;
        }
    }
    return bounce * (0.46 * coverage / float(LT_GI_RAYS));
#endif
}
#endif
