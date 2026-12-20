// Positions in End blocks relative to the island.
const vec3 lt_end_origin = vec3(0.0, 80.0, 0.0);

// Black hole: direction from the origin and distance in blocks.
const float lt_lens_distance = 131072.0;
const vec3 lt_bh_axis = normalize(vec3(0.86, 0.28, 0.44));
const vec3 lt_bh_right = normalize(cross(lt_bh_axis, vec3(0.0, 1.0, 0.0)));
const vec3 lt_bh_up = cross(lt_bh_right, lt_bh_axis);

// Planet and ring in a frame of (right, up, forward). Forward is the horizontal
// direction to the black hole and one unit is lt_scene_scale blocks.
//
// From the island the black hole stands 8 degrees above the ring plane and 21.5
// degrees outside the planet's limb, so its dark core and disk are whole and
// only the lower lensed arc dips into the mist of the dust band. Nearer the
// ring plane the band veils the core; nearer the planet its limb cuts a wing of
// the disk, which reaches 18.7 degrees sideways.
const float lt_scene_scale = 8192.0;
const vec3 lt_planet_center = vec3(-3.34, 1.50, 1.61);
const float lt_planet_radius = 2.52;
const vec3 lt_ring_normal = normalize(vec3(0.406, 0.906, -0.115));
// Horizontal direction in the ring plane; fixes the azimuth of the ring pattern.
const vec3 lt_ring_tangent = normalize(vec3(lt_ring_normal.z, 0.0, -lt_ring_normal.x));
const vec3 lt_ring_bitangent = cross(lt_ring_normal, lt_ring_tangent);

vec3 lt_end_scene_direction(vec3 direction) {
    vec3 forward = normalize(vec3(lt_bh_axis.x, 0.0, lt_bh_axis.z));
    return vec3(dot(direction, lt_bh_right), direction.y, dot(direction, forward));
}


float ltOrbitSquare(float x) { return x * x; }

vec2 ltOrbitSphere(vec3 eye, vec3 ray, float radius) {
    float closest = -dot(eye, ray);
    vec3 p = eye + closest * ray;
    float halfLength2 = radius * radius - dot(p, p);
    if (halfLength2 <= 0.0) return vec2(-1.0);
    float halfLength = sqrt(halfLength2);
    return vec2(closest - halfLength, closest + halfLength);
}

// Schwarzschild spatial null-ray acceleration in affine parameterization:
// r'' = -(3/2) rs L^2 r / |r|^5. Public mathematical model; implementation
// independently authored here. The finite integration budget is a visual
// approximation, not a precision astrophysics solver.
struct LTBHState {
    vec3 position;
    vec3 velocity;
};

vec3 lt_bh_acceleration(vec3 position, float rs, float angular_momentum_squared) {
    float inverse_radius = 1.0 / sqrt(max(dot(position, position), 0.00000001));
    float inverse_radius_fifth = inverse_radius * inverse_radius * inverse_radius
                               * inverse_radius * inverse_radius;
    return position * (-1.5 * rs * angular_momentum_squared * inverse_radius_fifth);
}

struct LTBHStep {
    LTBHState ray;
    vec3 acceleration;
};

// Velocity-Verlet uses the acceleration at each endpoint. Consecutive
// segments share an endpoint and can retain the already evaluated force.
float lt_bh_step_length(LTBHState current, float rs) {
    float radius = sqrt(dot(current.position, current.position));
    float speed = sqrt(dot(current.velocity, current.velocity));
    return clamp(0.12 * radius, 0.10 * rs, 0.85) / max(speed, 1.0);
}

LTBHStep lt_bh_advance(LTBHState current, vec3 acceleration, float rs, float angular_momentum_squared) {
    float step_length = lt_bh_step_length(current, rs);
    vec3 half_velocity = current.velocity + acceleration * (0.5 * step_length);
    LTBHStep result;
    result.ray.position = current.position + half_velocity * step_length;
    result.acceleration = lt_bh_acceleration(result.ray.position, rs, angular_momentum_squared);
    result.ray.velocity = half_velocity + result.acceleration * (0.5 * step_length);
    return result;
}

LTBHState lt_bh_advance(LTBHState current, float rs, float angular_momentum_squared) {
    vec3 acceleration = lt_bh_acceleration(current.position, rs, angular_momentum_squared);
    return lt_bh_advance(current, acceleration, rs, angular_momentum_squared).ray;
}


vec2 lt_space_hash(ivec2 cell, uint salt) {
    uint value = uint(cell.x) * 1103515245u ^ uint(cell.y) * 12345u ^ salt;
    value ^= value >> 16u;
    value *= 2246822519u;
    value ^= value >> 13u;
    return vec2(float(value & 65535u), float(value >> 16u)) / 65535.0;
}

// Dust at one radius of the ring relative to its mean, about 0 to 1: ringlets
// at six scales, each of a random density, and a few nearly empty gaps. Radii
// in planet radii. `width` is the radial footprint of a pixel: edges are at
// least that soft, and ringlets thinner than a pixel fade to their mean.
// `scales` limits the work where only the broad zones can show and `gap_depth`
// is how much of the dust a gap lacks.
float lt_ring_lanes(float radius, float width, int scales, float gap_depth) {
    const float[6] counts = float[6](7.0, 23.0, 71.0, 229.0, 701.0, 2203.0);
    const float[6] weights = float[6](0.25, 0.21, 0.18, 0.15, 0.12, 0.09);
    float dust = 0.0;
    float gaps = 1.0;
    for (int scale = 0; scale < 6; ++scale) {
        float blur = width * counts[scale];
        if (scale >= scales || blur > 1.7) {
            dust += 0.5 * weights[scale];
            continue;
        }
        float position = radius * counts[scale] - 0.5;
        float index = floor(position);
        float edge = clamp(blur, 0.06, 0.5);
        float blend = smoothstep(0.5 - edge, 0.5 + edge, position - index);
        vec2 inner = lt_space_hash(ivec2(int(index), scale), 30011u);
        vec2 outer = lt_space_hash(ivec2(int(index) + 1, scale), 30011u);
        float resolved = 1.0 - smoothstep(0.7, 1.7, blur);
        dust += weights[scale] * mix(0.5, mix(inner.x, outer.x, blend), resolved);
        // One ringlet in eleven of the middle scales is a gap.
        if (scale >= 1 && scale <= 4) {
            float empty = mix(step(inner.y, 0.09), step(outer.y, 0.09), blend);
            gaps *= 1.0 - gap_depth * empty * resolved;
        }
    }
    // Six uniform levels add up to a narrow bell; spread it over the range.
    return smoothstep(0.26, 0.74, dust) * gaps;
}

// Approximate the shadow of the annulus along the direction to the luminous
// disk. Broaden the narrow lanes as the receiver moves away from the ring.
float lt_ring_shadow_on_planet(vec3 surface, vec3 light) {
    float slope = dot(light, lt_ring_normal);
    if (abs(slope) < 0.001) return 1.0;
    float path = -dot(surface, lt_ring_normal) / slope;
    if (path <= 0.0) return 1.0;
    float radius = length(surface + path * light);
    float blur = min(0.30, 0.06 * path / max(abs(slope), 0.1));
    float envelope = smoothstep(1.15 - blur, 1.30 + blur, radius)
                   * (1.0 - smoothstep(2.02 - blur, 3.3 + blur, radius));
    float lanes = 0.30 + 0.52 * lt_ring_lanes(radius, 0.35 * blur, 3, 0.74);
    float depth = 0.46 * envelope * lanes / max(abs(slope), 0.11);
    return exp(-depth);
}

// A gas giant: belts and zones of random width and tone at three scales, their
// edges bent by waves that the zonal flow has drawn out along the latitude
// circles, finer streaks along the same flow and one long-lived oval. `width`
// is the footprint of a pixel in latitude.
vec3 lt_planet_albedo(float latitude, float longitude, float width) {
    // The cloud deck turns twice an hour, so the game clock wraps without a jump.
    float turn = longitude * 0.15915494 + frameTimeCounter * (2.0 / 3600.0);
    // The noise has about 32 features to a period: 32 waves around the planet
    // and one every 0.05 of latitude, then 192 around and one every 0.0045.
    vec2 swirl = textureLod(noisetex, vec2(turn, 0.6 * latitude + 0.31) * 0.125, 0.0).rg - 0.5;
    // The noise has no smaller copies of itself to read from: towards the limb,
    // where a pixel spans a good part of a feature, fade it out.
    swirl *= 1.0 - smoothstep(0.12, 0.45, width * (0.6 * 32.0));
    // Streaks follow the bent flow, as the edges of the belts do.
    float flow = latitude + 0.085 * swirl.r;
    vec2 fine = textureLod(noisetex, vec2(6.0 * turn, 7.0 * flow + 0.11) * 0.125, 0.0).rg - 0.5;
    fine *= 1.0 - smoothstep(0.12, 0.45, width * (7.0 * 32.0));
    float bent = flow + 0.005 * fine.r;
    float zones = lt_ring_lanes(0.5 * bent + 3.7, 0.5 * width, 3, 0.38);
    // An oval storm 14 degrees south of the equator, in a frame that turns with the clouds.
    vec2 oval = vec2(fract(turn) - 0.5, latitude + 0.24) / vec2(0.036, 0.052);
    float storm = exp2(-dot(oval, oval));
    vec3 albedo = mix(vec3(0.074, 0.066, 0.070), vec3(0.205, 0.178, 0.146),
                      clamp(zones * (1.0 + 0.9 * fine.g + 0.7 * swirl.g), 0.0, 1.0));
    albedo = mix(albedo, vec3(0.168, 0.094, 0.066), 0.85 * storm);
    // Towards the poles the bands give way to a grey-blue haze.
    return mix(albedo, vec3(0.098, 0.108, 0.128), smoothstep(0.62, 0.96, abs(latitude)));
}

// `pixel_angle` is the angle between neighbouring pixels in radians.
vec3 lt_end_planet_and_rings(vec3 direction, vec3 background, vec3 origin, vec3 ray,
                             float surface_distance, vec3 lens_axis, float pixel_angle) {
    // Both lighting and shadows refer to the same source at fixed End coordinates.
    vec3 source_in_planet_radii = ((lt_lens_distance / lt_scene_scale) * lt_end_scene_direction(lt_bh_axis) - lt_planet_center) / lt_planet_radius;
    vec3 color = background;
    float closest_t = max(-dot(origin, ray), 0.0);
    vec3 closest = origin + closest_t * ray;
    float limb = length(closest) / lt_planet_radius - 1.0;
    vec3 limb_normal = closest * inversesqrt(max(dot(closest, closest), 1e-8));
    float sunward = smoothstep(-0.23, 0.73, dot(limb_normal, normalize(source_in_planet_radii - limb_normal)));
    if (surface_distance < 1e10) {
        vec3 normal = (origin + surface_distance * ray) / lt_planet_radius;
        vec3 light = normalize(source_in_planet_radii - normal);
        float latitude = dot(normal, lt_ring_normal);
        float longitude = atan(dot(normal, lt_ring_tangent), dot(normal, lt_ring_bitangent));
        float facing = max(-dot(normal, ray), 0.08);
        float width = pixel_angle * surface_distance / (lt_planet_radius * facing);
        vec3 albedo = lt_planet_albedo(latitude, longitude, width);
        float incidence = dot(normal, light);
        float lit = smoothstep(-0.10, 0.10, incidence) * max(incidence + 0.04, 0.0);
        float ring_shadow = lt_ring_shadow_on_planet(normal, light);
        // Ring shine: the lit face of the ring lights the low latitudes of the
        // night side, on its own side of the ring plane most, and not behind
        // the planet where the ring lies in shadow.
        float lit_side = latitude * sign(dot(light, lt_ring_normal));
        float ring_shine = (1.0 - abs(latitude)) * (1.0 - abs(latitude))
                         * (0.30 + 0.70 * smoothstep(-0.12, 0.30, lit_side))
                         * smoothstep(-1.0, -0.10, incidence);
        // Clouds darken towards the limb.
        float limb_darkening = 0.55 + 0.45 * sqrt(facing);
        color = albedo * limb_darkening * (vec3(0.21, 0.22, 0.25) + 1.35 * lit * ring_shadow
                                         + 0.23 * vec3(0.93, 0.84, 0.69) * ring_shine)
              * 0.54;
    }
    // A thin cooler limb and a wider, sunward haze follow the sphere.
    float altitude = abs(limb);
    color += mix(vec3(0.10, 0.14, 0.23), vec3(0.56, 0.57, 0.67), sunward)
           * (0.40 * exp(-altitude / 0.004) + (0.078 + 0.055 * sunward) * exp(-altitude / 0.026));

    // Intersect the finite ring volume and clip its far boundary at the planet.
    // The sphere bounds even nearly edge-on paths through the slab.
    vec2 span = ltOrbitSphere(origin, ray, 3.32 * lt_planet_radius);
    span = vec2(max(span.x, 0.0), min(span.y, surface_distance));
    float height = dot(origin, lt_ring_normal);
    float slope = dot(ray, lt_ring_normal);
    const float half_height = 0.082 * lt_planet_radius;
    if (abs(slope) > 0.0001) {
        vec2 slab = (vec2(-half_height, half_height) - height) / slope;
        span = vec2(max(span.x, min(slab.x, slab.y)), min(span.y, max(slab.x, slab.y)));
    } else if (abs(height) > half_height) {
        return color;
    }
    if (span.y <= span.x) return color;

    const float extinction = 0.38;
    const int dust_samples = 5;
    float step_length = (span.y - span.x) / float(dust_samples);
    // Dense lanes settle near the middle of the diffuse layer. A primitive of
    // (1 + u*u)^(-3/2) integrates this thin component exactly in each segment.
    float mid_distance = abs(slope) > 0.0001 ? clamp(-height / slope, span.x, span.y) : 0.5 * (span.x + span.y);
    vec3 middle = (origin + mid_distance * ray) / lt_planet_radius;
    vec3 light = normalize(source_in_planet_radii - middle);
    // Forward scattering changes the light sent into the eye, not the
    // amount of extinction seen through the same dust column.
    float phase_denominator = max(1.49 - 1.40 * dot(direction, lens_axis), 0.09);
    float forward_lobe = 0.09 / phase_denominator;
    forward_lobe *= sqrt(forward_lobe);
    float direct_light = 1.15 * (0.07 + 1.42 * forward_lobe);
    float lit_face = dot(light, lt_ring_normal);
    vec2 lane_plane = vec2(dot(middle, lt_ring_tangent), dot(middle, lt_ring_bitangent));
    float lane_radius = length(lane_plane);
    // The lanes are not quite circles: a slow change of radius with azimuth.
    float winding = textureLod(noisetex, vec2(lane_radius * 0.048, lane_plane.y * 0.008), 0.0).r;
    float lane_phase = lane_radius + 0.006 * winding;
    float filter_width = max(fwidth(lane_radius), 0.00001);
    float comb = lt_ring_lanes(lane_phase, filter_width, 6, 0.74);
    float lane_envelope = smoothstep(1.16, 1.31, lane_radius) * (1.0 - smoothstep(2.15, 3.16, lane_radius));
    float division = 1.0 - 0.53 * exp2(-ltOrbitSquare((lane_radius - 1.68) / 0.030));
    float lane_column = lane_envelope * division
        * mix(1.12 * comb * comb, 0.10 + 0.31 * comb, forward_lobe);
    const float lane_height = 0.0055 * lt_planet_radius;
    float u = (height + span.x * slope) / lane_height;
    float primitive = u * inversesqrt(1.0 + u*u);
    float transmission = 1.0;
    vec3 scattered = vec3(0.0);
    float sample_width = max(filter_width, 0.5 * step_length / lt_planet_radius);
    for (int i = 0; i < dust_samples; ++i) {
        vec3 p = (origin + ray * (span.x + (float(i) + 0.5) * step_length)) / lt_planet_radius;
        vec2 plane = vec2(dot(p, lt_ring_tangent), dot(p, lt_ring_bitangent));
        float radius = length(plane);
        float envelope = smoothstep(1.16, 1.30, radius) * (1.0 - smoothstep(2.02, 3.30, radius));
        vec2 flow = vec2(radius * 0.057 + plane.x * 0.003, plane.y * 0.018 + radius * 0.013);
        vec2 grain = textureLod(noisetex, flow, 0.0).rg;
        float midplane = 0.017 * (grain.r - 0.5) + 0.007 * plane.y;
        float z = (dot(p, lt_ring_normal) - midplane) / 0.045;
        float breadth = exp2(-2.4 * z * z);
        // The five samples of a ray are far apart: only zones wider than
        // their spacing can show in the diffuse layer.
        float lanes = 0.54 + 0.9 * (0.62 * (lt_ring_lanes(radius, sample_width, 2, 0.74) - 0.5)
                                                 + 0.24 * (grain.r - 0.5));
        lanes *= 1.0 - 0.45 * exp2(-ltOrbitSquare((radius - 1.69) / 0.033));
        float density = envelope * breadth * mix(lanes, 0.55 + 0.08 * (grain.g - 0.5), 0.76 * forward_lobe);
        float next_u = u + step_length * slope / lane_height;
        float next_primitive = next_u * inversesqrt(1.0 + next_u*next_u);
        float lane_path = abs(slope) > 0.0001 ? 0.5 * (next_primitive - primitive) / slope
                        : 0.5 * step_length / lane_height * pow(1.0 + u*u, -1.5);
        primitive = next_primitive;
        u = next_u;
        float optical_depth = 0.78 * density * step_length / (0.062 * lt_planet_radius)
                            + 0.82 * lane_column * max(lane_path, 0.0);
        float t = exp(-extinction * optical_depth);
        // The finite penumbra and the longer path on the shadowed face give the sheet relief.
        float along_light = dot(p, light);
        float miss_distance = length(p - light * along_light);
        float penumbra = min(0.42, 0.08 + 0.075 * max(-along_light, 0.0));
        float lit_fraction = smoothstep(1.0 - penumbra, 1.0 + penumbra, miss_distance);
        float planet_shadow = mix(1.0, lit_fraction, smoothstep(0.0, 0.18, -along_light));
        float overburden = 1.0 - smoothstep(-1.4, 1.4, z * sign(lit_face));
        float self_shadow = exp(-0.34 * envelope * overburden / max(abs(lit_face), 0.18));
        vec3 tint = mix(vec3(0.50, 0.44, 0.37), vec3(0.93, 0.84, 0.69), 0.42 * grain.g + 0.54 * forward_lobe);
        scattered += transmission * (1.0 - t) * tint * (0.22 + direct_light * planet_shadow * self_shadow);
        transmission *= t;
    }
    return transmission * color + scattered * (0.51 * 1.34 / extinction);
}
