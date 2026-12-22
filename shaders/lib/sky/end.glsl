// Curved rays and ring optical depth adapted from LumenTrace 0.2.17.
#include "/lib/sky/orbits.glsl"

vec3 lt_end_foreground_dust(vec3 direction) {
    vec2 uv = vec2(atan(direction.z, direction.x) * 0.15915494 + 0.5,
                   asin(clamp(direction.y, -1.0, 1.0)) * 0.31830989 + 0.5);
    float dust = 0.0;
    for (int layer = 0; layer < 2; ++layer) {
        float scale = 72.0 + 23.0 * float(layer);
        vec2 coordinate = uv * scale
            + vec2(float(layer) * 13.7, frameTimeCounter * (0.06 + 0.025 * float(layer)));
        ivec2 cell = ivec2(floor(coordinate));
        vec2 random_value = lt_space_hash(cell, 17881u + uint(layer) * 911u);
        if (random_value.x < 0.945) continue;
        vec2 center = vec2(0.2 + 0.6 * random_value.y,
                           0.25 + 0.5 * fract(random_value.y * 13.17));
        vec2 offset = fract(coordinate) - center;
        float angle = random_value.y * 1.2 - 0.6;
        offset = mat2(cos(angle), -sin(angle), sin(angle), cos(angle)) * offset;
        vec2 radius = vec2(0.019, 0.028 + 0.026 * random_value.y);
        vec2 shape = offset / radius;
        dust += exp(-2.3 * dot(shape, shape)) * (0.15 + 0.8 * random_value.y);
    }
    return vec3(0.94, 0.97, 1.0) * dust * 0.20;
}

// Stars as points. A grid covers each half of the sky and a cell holds at most
// one star, placed in its middle so that the star never reaches a neighbouring
// cell and one cell is all a pixel has to look at. A star is a Gaussian of
// `sigma` radians, a little under a pixel: sharp at any resolution, and wide
// enough not to flicker. Counts follow N(>S) ~ S^-3/2, as for stars spread
// evenly through space: many faint ones for each bright one.
vec3 lt_end_star_layer(vec3 direction, float sigma, float cells, float fraction, float faintest, uint salt) {
    float side = direction.z < 0.0 ? -1.0 : 1.0;
    if (side < 0.0) salt += 7919u;
    vec2 coordinate = direction.xy / (abs(direction.z) + length(direction.xy)) * cells;
    ivec2 cell = ivec2(floor(coordinate));
    vec2 chance = lt_space_hash(cell, salt);
    if (chance.x >= fraction) return vec3(0.0);
    vec2 place = lt_space_hash(cell, salt + 104729u);
    vec2 centre = (vec2(cell) + 0.3 + 0.4 * place) / cells;
    // Back from the plane to the sphere: tan(angle from the pole) = r / (1 - r).
    float r = length(centre);
    vec2 sin_cos = vec2(r, 1.0 - r) * inversesqrt(r * r + (1.0 - r) * (1.0 - r));
    vec3 offset = direction - vec3(centre * (sin_cos.x / max(r, 1e-6)), side * sin_cos.y);
    // A wider star than its cell allows would be cut off at the cell's edge.
    float radius = min(sigma, 0.11 / cells);
    float point = exp(-0.5 * dot(offset, offset) / (radius * radius)) * ltOrbitSquare(radius / sigma);
    float flux = faintest * pow(max(chance.x / fraction, 0.004), -0.6667);
    // Orange, white and blue-white, by temperature.
    vec3 tint = chance.y < 0.5 ? mix(vec3(1.0, 0.66, 0.42), vec3(1.0, 0.96, 0.91), 2.0 * chance.y)
                               : mix(vec3(1.0, 0.96, 0.91), vec3(0.72, 0.83, 1.0), 2.0 * chance.y - 1.0);
    return tint * (flux * point);
}

// The faint band of a galaxy seen edge-on from inside: unresolved stars, more
// of the resolved ones, and dust lanes along its middle. It passes 40 degrees
// from the black hole, above and to its right as seen from the island: behind
// the hole its glow would be bent into rings.
const vec3 lt_end_galaxy_pole = vec3(0.9006, -0.4344, -0.0145);
const vec3 lt_end_galaxy_x = normalize(cross(lt_end_galaxy_pole, vec3(0.0, 1.0, 0.0)));
const vec3 lt_end_galaxy_y = cross(lt_end_galaxy_pole, lt_end_galaxy_x);

// `sigma` is the radius of a star in radians and `star_gain` scales the stars.
vec3 lt_end_background(vec3 direction, vec3 ambient, float sigma, float star_gain) {
    vec3 color = vec3(dot(ambient, vec3(0.2126, 0.7152, 0.0722)))
               * (0.16 + 0.02 * max(direction.y, 0.0));

    float height = dot(direction, lt_end_galaxy_pole);
    float along = atan(dot(direction, lt_end_galaxy_y), dot(direction, lt_end_galaxy_x)) * 0.15915494;
    vec2 cloud = textureLod(noisetex, vec2(3.0 * along, 1.1 * height + 0.27), 0.0).rg;
    vec2 wisp = textureLod(noisetex, vec2(11.0 * along + 0.03 * cloud.g, 4.3 * height + 0.71), 0.0).rg;
    float lift = height + 0.05 * (cloud.r - 0.5);
    float band = exp2(-ltOrbitSquare(lift / 0.20));
    float lanes = 1.0 - 0.75 * exp2(-ltOrbitSquare((lift + 0.035 * (wisp.r - 0.5)) / 0.045)) * smoothstep(0.30, 0.62, cloud.g);
    color += 0.155 * (vec3(0.050, 0.047, 0.060) * band * band * (0.45 + 1.10 * wisp.g * cloud.r) * lanes
                              + vec3(0.016, 0.019, 0.030) * band);
    // Group the unresolved population into the diffuse galaxy above.
    // Resolve only the brighter members and suppress fine arcs at the lens.
    float crowd = 0.33 + 0.63 * band * lanes;
    vec3 stars = lt_end_star_layer(direction, sigma, 37.0, 0.16 * crowd, 0.13, 40009u)
               + lt_end_star_layer(direction, sigma, 71.0, 0.21 * crowd, 0.055, 50021u);
    color += stars * (0.50 * star_gain);

    return color;
}

// Gas on one orbit moves as a body, so the disk is drawn as nested annuli. Each
// has its own brightness, its own brighter arcs and its own angular speed, and
// slides past its neighbours: no pattern winds up as the game clock runs on.
// `lanes` is the radial coordinate in annulus widths and `blur` the footprint
// of a pixel in the same unit. Edges are at least that soft, and annuli thinner
// than a pixel fade to their mean, 0.5.
float lt_bh_annuli(float lanes, float blur, float azimuth, float lanes_per_log_radius, uint salt) {
    float position = lanes - 0.5;
    float index = floor(position);
    float edge = clamp(blur, 0.07, 0.5);
    float blend = smoothstep(0.5 - edge, 0.5 + edge, position - index);
    float result = 0.0;
    for (int side = 0; side < 2; ++side) {
        float lane = index + float(side);
        vec2 level = lt_space_hash(ivec2(int(lane), 7), salt);
        vec2 phase = lt_space_hash(ivec2(int(lane), 19), salt);
        // Kepler: the angular speed falls as radius^-3/2. Radius of the lane
        // centre in units of the inner edge, which is 3 Schwarzschild radii.
        float lane_radius = exp((lane + 0.5) / lanes_per_log_radius);
        float turn = azimuth - 0.11 * frameTimeCounter / (lane_radius * sqrt(lane_radius));
        // Whole numbers of arcs close an annulus without a seam.
        float arcs = 1.0 + floor(3.0 * level.y);
        float knots = 5.0 + floor(9.0 * phase.y);
        float pattern = 1.0 + 0.50 * sin(arcs * turn + 6.28318531 * phase.x)
                      + 0.28 * sin(knots * turn + 6.28318531 * fract(7.0 * level.x));
        float value = (0.10 + 0.72 * level.x * level.x + 0.18 * level.x) * pattern;
        result += (side == 0 ? 1.0 - blend : blend) * value;
    }
    return mix(result, 0.5, smoothstep(0.7, 1.7, blur));
}

// `footprint` is the radial extent of a pixel on the disk, in Schwarzschild radii.
vec3 lt_bh_disk_emission(vec3 position, float radius, vec3 towards_eye, vec3 disk_u, vec3 disk_v,
                         float footprint) {
    // The same gas patch may be visible on a direct ray and on a strongly bent ray.
    // Evaluate its orbit in a fixed disk frame and use the local ray for Doppler shift.
    vec2 orbit = normalize(vec2(dot(position, disk_u), dot(position, disk_v)));
    vec3 tangent = disk_v * orbit.x - disk_u * orbit.y;
    float beta_squared = 0.5 / (radius - 1.0);
    float frequency_ratio = sqrt((1.0 - 1.0 / radius) * (1.0 - beta_squared))
                          / (1.0 - sqrt(beta_squared) * dot(tangent, towards_eye));

    float radius_ratio = 3.0 / radius;
    float azimuth = atan(orbit.y, orbit.x);
    float log_radius = log(radius / 3.0);
    float blur = footprint / radius;
    // Broad zones, bands and fine streaks: 10, 37 and 126 annuli across the disk.
    float zones = lt_bh_annuli(log_radius * 9.5, blur * 9.5, azimuth, 9.5, 4099u);
    float bands = lt_bh_annuli(log_radius * 36.0, blur * 36.0, azimuth, 36.0, 10007u);
    float streaks = lt_bh_annuli(log_radius * 121.0, blur * 121.0, azimuth, 121.0, 20011u);
    float structure = (0.42 + 1.16 * zones) * (0.44 + 1.12 * bands) * (0.58 + 0.84 * streaks);

    // Thin-disk flux with a zero-torque inner edge, normalized at 49/36 of the inner radius.
    float flux = 17.65 * radius_ratio * radius_ratio * radius_ratio * (1.0 - sqrt(radius_ratio));
    float temperature = sqrt(sqrt(max(flux, 0.0))) * frequency_ratio;
    vec3 tint = mix(vec3(1.0, 0.57, 0.36), vec3(0.98, 0.94, 1.0), smoothstep(0.40, 0.86, temperature));
    tint = mix(tint, vec3(0.66, 0.78, 1.0), smoothstep(0.86, 1.22, temperature));
    float shift_squared = frequency_ratio * frequency_ratio;
    float radiance = flux * shift_squared * shift_squared;
    // The approaching side is tens of times brighter than the receding one. A
    // shoulder on the smooth part keeps it within reach of the display and
    // leaves the dim side as it is; the annuli then keep their full contrast
    // on the bright side too.
    radiance /= 1.0 + radiance / 1.75;
    return tint * (10.0 * radiance * structure);
}

vec3 lt_bh_weak_direction(vec3 direction, mat3 frame, float angular_radius) {
    float forward = dot(direction, frame[2]);
    if (forward <= 0.0) return direction;
    vec2 projected = vec2(dot(direction, frame[0]), dot(direction, frame[1])) / max(forward, 0.00001);
    float coefficient = 2.0 * angular_radius / 2.59807621;
    vec2 source = projected * (1.0 - coefficient / max(dot(projected, projected), 0.00001));
    return normalize(frame[2] + source.x * frame[0] + source.y * frame[1]);
}

// `pixel_angle` is the angle between neighbouring pixels in radians.
vec3 lt_end_black_hole_radiance(vec3 direction, vec3 world_ray, vec3 ambient, mat3 frame, float angular_radius,
                                float pixel_angle) {
    float forward = dot(direction, frame[2]);
    vec2 projected = vec2(dot(direction, frame[0]), dot(direction, frame[1]))
                   / max(forward, 0.00001);
    float impact = length(projected);
    vec3 weak_direction = lt_bh_weak_direction(direction, frame, angular_radius);
    // Near the Einstein ring, where a ray comes from straight behind the hole,
    // a star is drawn out into a long arc of its full brightness. Dim the stars
    // there, so that arcs read as stars and not as scratches.
    float einstein = 2.0 * angular_radius / 2.59807621;
    float arc = abs(1.0 - einstein / max(impact * impact, 0.00001));
    float star_gain = 0.014 + 0.986 * smoothstep(0.08, 0.89, arc);
    if (forward < 0.65 || impact > angular_radius * 4.5)
        return lt_end_background(normalize(world_ray + weak_direction - direction), ambient, 0.85 * pixel_angle, star_gain);

    // Apparent critical impact parameter is about 3*sqrt(3)/2 times rs.
    const float observer_distance = 6.0;
    float rs = observer_distance * angular_radius / 2.59807621;
    // One pixel on the image plane through the hole, in Schwarzschild radii.
    float pixel_rs = pixel_angle * 2.59807621 / angular_radius;
    LTBHState state;
    state.position = vec3(0.0, 0.0, -observer_distance);
    state.velocity = normalize(vec3(projected, 1.0));
    float radial_velocity = dot(state.position, state.velocity);
    float angular_momentum_squared = max(dot(state.position, state.position)
        - radial_velocity * radial_velocity, 0.0);
    vec3 acceleration = lt_bh_acceleration(state.position, rs, angular_momentum_squared);
    // Keep the disk plane fixed in the End, including away from the main island.
    vec3 disk_u = transpose(frame) * normalize(lt_bh_right - 0.16 * lt_bh_up);
    vec3 disk_v = transpose(frame) * normalize(lt_bh_axis + 0.085 * (lt_bh_up + 0.16 * lt_bh_right));
    vec3 disk_normal = cross(disk_v, disk_u);
    vec3 emission = vec3(0.0);
    float transmission = 1.0;
    bool resolved = false;

    int crossings = 0;

    for (int step = 0; step < 64; ++step) {
        vec3 previous = state.position;
        vec3 previous_velocity = state.velocity;
        float previous_plane = dot(previous, disk_normal);
        float step_length = lt_bh_step_length(state, rs);
        LTBHStep next = lt_bh_advance(state, acceleration, rs, angular_momentum_squared);
        state = next.ray;
        acceleration = next.acceleration;
        float current_plane = dot(state.position, disk_normal);
        // The gas lies in a sheet of half thickness 0.17 rs with a Gaussian profile.
        // Where a ray passes through the middle of it, find that point on the
        // curved path: a cubic through both ends of the step and their
        // velocities, and two Newton steps from the chord's crossing. Neighbouring
        // pixels then agree on the radius they see, whichever step they cross in.
        if (previous_plane * current_plane < 0.0) {
            float t = previous_plane / (previous_plane - current_plane);
            float slope_0 = dot(previous_velocity, disk_normal) * step_length;
            float slope_1 = dot(state.velocity, disk_normal) * step_length;
            for (int refine = 0; refine < 2; ++refine) {
                float t2 = t * t;
                float t3 = t2 * t;
                float value = (2.0 * t3 - 3.0 * t2 + 1.0) * previous_plane + (t3 - 2.0 * t2 + t) * slope_0
                            + (3.0 * t2 - 2.0 * t3) * current_plane + (t3 - t2) * slope_1;
                float derivative = (6.0 * t2 - 6.0 * t) * (previous_plane - current_plane)
                                 + (3.0 * t2 - 4.0 * t + 1.0) * slope_0 + (3.0 * t2 - 2.0 * t) * slope_1;
                t = clamp(t - value / (abs(derivative) > 1e-6 ? derivative : 1e-6), 0.0, 1.0);
            }
            float t2 = t * t;
            float t3 = t2 * t;
            vec3 hit = (2.0 * t3 - 3.0 * t2 + 1.0) * previous + (t3 - 2.0 * t2 + t) * (previous_velocity * step_length)
                     + (3.0 * t2 - 2.0 * t3) * state.position + (t3 - t2) * (state.velocity * step_length);
            float radius = length(hit) / rs;
            if (radius > 3.0 && radius < 8.5) {
                vec3 travel = normalize(mix(previous_velocity, state.velocity, t));
                float cosine = abs(dot(travel, disk_normal));
                // A pixel covers more of the disk where the ray grazes it, and
                // each further image of the disk is several times narrower.
                float footprint = pixel_rs * (1.0 + 3.0 * float(crossings)) / max(cosine, 0.06);
                vec3 disk_light = lt_bh_disk_emission(hit, radius, -travel, disk_u, disk_v, footprint);
                float taper = smoothstep(3.0, 3.5, radius) * (1.0 - smoothstep(5.3, 8.5, radius));
                // Column through the Gaussian sheet: 0.17 rs * sqrt(pi / (2.2 ln 2)) / cosine.
                float tau = 0.244 * taper / max(cosine, 0.03);
                float opacity = 1.0 - exp(-3.8 * tau);
                emission += transmission * opacity * disk_light;
                transmission *= 1.0 - opacity;
                if (transmission < 0.012) {
                    resolved = true;
                    break;
                }
            }
            ++crossings;
        }
        float radius_squared = dot(state.position, state.position);
        if (radius_squared < rs * rs) {
            transmission = 0.0;
            resolved = true;
            break;
        }
        if (radius_squared > 64.0 && dot(state.position, state.velocity) > 0.0) {
            resolved = true;
            break;
        }
    }
    if (!resolved && length(state.position) < 3.0 * rs) transmission = 0.0;
    vec3 bent_direction = normalize(frame[0] * state.velocity.x
                                 + frame[1] * state.velocity.y
                                 + frame[2] * state.velocity.z);
    float strong_field = 1.0 - smoothstep(angular_radius * 3.0, angular_radius * 4.5, impact);
    bent_direction = normalize(mix(weak_direction, bent_direction, strong_field));
    // Bent rays stretch what lies behind the hole: stars near it are drawn wider.
    vec3 background = lt_end_background(normalize(world_ray + bent_direction - direction), ambient,
                                        (0.85 + 0.85 * strong_field) * pixel_angle, star_gain) * transmission;
    // Unresolved higher-order images form a thin critical line. The wider
    // light around the disk is supplied by emission, dust and the HDR bloom pass.
    float line_width = angular_radius * 0.010;
    float filtered = max(line_width, 0.68 * pixel_angle);
    float critical_ring = exp(-abs(impact - angular_radius) / filtered) * (line_width / filtered);
    vec3 ring_light = vec3(0.69, 0.78, 1.00) * (1.43 * critical_ring);
    return background + emission + ring_light;
}

// A rectilinear game camera stretches solid angles near the borders. Project the
// world-space center normally, then measure offsets in a locally undistorted
// image plane. The trace still integrates curved rays in the lens frame.
vec3 lt_bh_image_ray(vec3 direction, mat3 frame) {

    mat3 view = mat3(gbufferModelView);
    vec3 center = view * frame[2];
    vec3 ray = view * direction;
    if (center.z < -0.08 && ray.z < -0.02) {
        vec2 delta = ray.xy / -ray.z - center.xy / -center.z;
        float weight = smoothstep(0.08, 0.22, -center.z);
        if (weight > 0.0) {
            vec3 right = view * frame[0];
            vec2 screen_right = normalize(right.xy + center.xy * right.z / (1.0 - center.z));
            vec2 screen_up = vec2(-screen_right.y, screen_right.x);
            vec2 offset = vec2(dot(delta, screen_right), dot(delta, screen_up));
            return normalize(mix(direction, normalize(frame * vec3(offset, 1.0)), weight));
        }
    }

    return direction;
}

vec3 lt_end_black_hole_sky(vec3 direction, vec3 ambient) {
    // Fixed positions in End block coordinates, relative to (0, 80, 0).
    vec3 observer = cameraPosition - lt_end_origin;
    vec3 to_lens = lt_bh_axis * lt_lens_distance - observer;
    float distance_to_lens = max(length(to_lens), 0.001);
    vec3 axis = ltEndAxis();
    vec3 horizontal = cross(axis, vec3(0.0, 1.0, 0.0));
    vec3 right = dot(horizontal, horizontal) > 0.000001 ? normalize(horizontal) : lt_bh_right;
    mat3 frame = mat3(right, cross(right, axis), axis);
    float angular_radius = clamp(0.107 * lt_lens_distance / distance_to_lens, 0.00001, 0.8);
    vec3 image_ray = lt_bh_image_ray(direction, frame);
    // Derivatives are taken here, before any branch. In the sky map and in
    // reflections neighbouring rays are far apart, which blurs fine detail.
    float pixel_angle = clamp(length(fwidth(direction)) * 0.70710678, 1e-5, 0.05);

    vec3 scene_ray = lt_end_scene_direction(direction);
    vec3 origin = lt_end_scene_direction(observer) / lt_scene_scale - lt_planet_center;
    vec2 sphere = ltOrbitSphere(origin, scene_ray, lt_planet_radius);
    float surface_distance = sphere.x > 0.0 ? sphere.x : (sphere.y > 0.0 ? sphere.y : 1e10);
    bool lens_visible = surface_distance == 1e10;
    vec3 color = vec3(0.0);
    if (lens_visible) {
        color = lt_end_black_hole_radiance(image_ray, direction, ambient, frame, angular_radius, pixel_angle);
        float cosine = max(dot(image_ray, axis), 0.0);
        float q = (1.0 - cosine * cosine) / max(cosine * cosine * ltOrbitSquare(angular_radius), 1e-10);
        // Diffuse forward scatter broadens the hot rim but leaves the
        // interior translucent. Evaluate before the foreground planet
        // and rings so the veil cannot shine through their silhouettes.
        float fringe = exp2(-2.65 * ltOrbitSquare(q - 1.25));
        float veil = 0.16 * exp2(-0.077 * q) + 0.43 * fringe;
        float vertical = dot(image_ray, frame[1]) / angular_radius;
        float wings = 0.058 * exp2(-0.14 * q - 1.3 * vertical * vertical)
            * smoothstep(1.1, 4.2, q);
        color += vec3(0.68, 0.75, 1.0) * veil + vec3(1.0, 0.76, 0.56) * wings;
    }

    color = lt_end_planet_and_rings(direction, color, origin, scene_ray, surface_distance, axis, pixel_angle);

    // Motes drift between the island and the sky. Against the night side of
    // the planet they would read as stars shining through it.
    if (lens_visible) color += lt_end_foreground_dust(direction);

    return color;
}

vec3 ltSkyFast(vec3 dir, vec3 sun, float day, float rain) {
    vec3 axis = ltEndAxis();
    float q = max(1.0 - dot(dir, axis), 0.0);
    return vec3(0.002, 0.003, 0.006) + vec3(0.61, 0.66, 0.85) * exp2(-29.0 * q);
}

vec3 ltSky(vec3 dir, vec3 sun, float day, float rain) {
    return lt_end_black_hole_sky(dir, vec3(0.009, 0.010, 0.014));
}
