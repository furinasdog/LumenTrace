#ifndef LT_VOX_TRACE
#define LT_VOX_TRACE

#include "/lib/vox/field.glsl"
#include "/lib/irradiance.glsl"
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

bool ltFlameCell(uint word) {
    uint kind = (word >> 24u) & 31u;
    return (word & (1u << 29u)) != 0u && (kind == 14u || kind == 15u);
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
        // Flames inject point light but never act as opaque cubes.
        if (ltFlameCell(word)) continue;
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

vec3 ltVoxAlbedo(uint word) {
    vec3 tint = vec3((word >> 11u) & 31u, (word >> 5u) & 63u, word & 31u)
              / vec3(31, 63, 31);
    // The field stores diffuse exitance. A conductor redirects most
    // incoming flux instead of painting nearby faces with its base
    // colour. Leave a small unresolved rough return for secondary hits.
    bool conductor = ((word >> 24u) & 31u) == 8u;
    return tint*tint * (conductor ? 0.14 : 1.0);
}
vec3 ltVoxLit(uint word, vec3 face, vec3 sun, float day, float rain, float visibility, float pointShare) {
    uint kind = (word >> 24u) & 31u;
    float lamp = float((word >> 16u) & 15u) / 15.0;
    float sky = float((word >> 20u) & 15u) / 15.0;
    vec3 irradiance = ltAmbientField(face.y, sky, day, rain);
#ifndef LT_NETHER
    float angular = max(0.0, dot(face, ltKeyAxis(sun))) * visibility;
    irradiance += ltKeySpectrum(sun) * (angular * ltBeamWeather(rain));
#endif
    irradiance += ltLampField(lamp,pointShare);
    vec3 colour = ltVoxAlbedo(word) * irradiance;
    if (ltPointEmitter(kind) || kind==13u || kind==19u) {
        float power=kind==13u ? 1.68 : (kind==19u ? 0.81 : 1.22);
        colour += ltEmitterTint(kind)*power;
    }
    return colour;
}

// Only uncached hits need a skylight proxy. Cached hits have their
// own shadow test, including partial visibility through small openings.
vec3 ltVoxFallback(uint word, vec3 face, vec3 sun, float day, float rain, float visibility) {
#ifdef LT_OVERWORLD
    float sky = float((word >> 20u) & 15u) / 15.0;
    visibility *= smoothstep(0.53, 0.98, sky);
#endif
    return ltVoxLit(word, face, sun, day, rain, visibility, 0.0);
}

float ltVoxCoverage(vec3 p) {
    vec3 wall = min(p, vec3(textureSize(ltVoxelSampler, 0)) - p);
    return smoothstep(0.0, 5.0, min(wall.x, min(wall.y, wall.z)));
}

vec4 ltVoxelReflection(vec3 pos, vec3 normal, vec3 reflectedDir,
                       vec3 sun, float day, float rain, float rough) {
    vec3 origin = ltVoxOrigin(pos, normal);
    float weight = ltVoxCoverage(origin);
    if (weight <= 0.0 || dot(normal, reflectedDir) <= 0.0) return vec4(0.0);
    vec3 face;
    float t;
    uint word = ltVoxWalk(origin, reflectedDir, 42, 24.0, face, t);
    if (word == 0u) return vec4(0.0);
    weight *= ltVoxCoverage(origin + reflectedDir * t) * (1.0 - smoothstep(16.0, 24.0, t));
    float cone=t*rough*rough;
    vec3 hit=origin+reflectedDir*t;
    uint kind=(word>>24u)&31u;
    if(ltPointEmitter(kind)){
        // Off-screen fallback uses the intersected face and captured
        // albedo. A point-light kernel would draw a dot on every mirror.
        vec3 edge=abs(fract(hit)-0.5)*(1.0-abs(face));
        float rim=max(edge.x,max(edge.y,edge.z));
        float support=1.0-smoothstep(max(0.08,0.45-0.21*cone),0.50,rim);
        vec3 source=mix(ltEmitterTint(kind),ltVoxAlbedo(word),0.55);
        return vec4(source,weight*support/(1.0+cone*cone));
    }
    vec3 skyHit=ltVoxFallback(word,face,sun,day,rain,1.0);
    vec3 rgb=ltSurfaceReturn(hit,face,skyHit,cone*2.0);
    weight/=1.0+cone*0.67;
    return vec4(rgb,weight);
}

vec3 ltVoxelGI(ivec2 probe, vec3 pos, vec3 normal, vec3 sun, float day, float rain) {
#if LT_GI_RAYS == 0
    return vec3(0.0);
#else
    vec3 origin = ltVoxOrigin(pos, normal);
    float coverage = ltVoxCoverage(origin);
    if (coverage <= 0.0) return vec3(0.0);

    // Sample the whole cosine hemisphere, decorrelating adjacent probes.
    // An azimuth shared by an entire wall projects silhouettes of voxel
    // faces onto the receiver even after the final colour is accumulated.
    vec3 axis = abs(normal.y) < 0.81 ? vec3(0,1,0) : vec3(1,0,0);
    vec3 tangent = normalize(cross(axis,normal));
    vec3 bitangent = cross(normal,tangent);
#ifdef LT_TEMPORAL
    vec2 seed = texelFetch(noisetex,probe&ivec2(255),0).xy;
    vec2 xi = fract(seed+vec2(0.7548777,0.5698403)*float(frameCounter&255));
#else
    const vec2 xi = vec2(0.13,0.5);
#endif
    float angle=xi.x*6.2831853;
    vec2 turn=vec2(cos(angle),sin(angle));
    vec3 bounce = vec3(0.0);
    for (int i = 0; i < LT_GI_RAYS; ++i) {
        vec3 plane = tangent * turn.x + bitangent * turn.y;
        float radius2=(float(i)+xi.y)/float(LT_GI_RAYS);
        vec3 ray=plane*sqrt(radius2)+normal*sqrt(1.0-radius2);
#if LT_GI_RAYS == 2
        turn = -turn;
#else
        turn = vec2(-turn.y, turn.x);
#endif
        vec3 face;
        float t;
        uint word = ltVoxWalk(origin, ray, 16, 8.0, face, t);
        if (word != 0u) {
            vec3 raw=ltVoxFallback(word,face,sun,day,rain,1.0);
            vec3 source=ltSurfaceReturn(origin+ray*t,face,raw,smoothstep(0.8,3.0,t));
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
