#ifndef LT_WET_LENS
#define LT_WET_LENS

// Screen coordinates in units of frame height. The lower end of a drop
// advances under gravity while its wet trail stays fixed on the lens.
vec3 ltDropRandom(float key) {
    vec3 q = fract(key * vec3(0.1031,0.11369,0.13787));
    q += dot(q, q.yzx + 19.19);
    return fract((q.xxy + q.yzz) * q.zyx);
}

// xy refractive offset, z absorption at the lip, w reflected light.
vec4 ltDropLane(vec2 p, float age, float pattern, float pitch, float mobility) {
    float lane = p.x / pitch + pattern;
    vec3 rnd = ltDropRandom(floor(lane) + 17.0 * pattern);
    float x = (fract(lane) - 0.5 + 0.43 * (rnd.x - 0.5)) * pitch;
    if (abs(x) > pitch * 0.22) return vec4(0.0);

    vec3 flow = ltDropRandom(floor(lane) - 29.0 * pattern + 5.09);
    float release = (0.06 + 1.08 * flow.y * flow.y) * (1.25 - rnd.z);
    float t = max(0.0, age - release);
    float speed = mobility * (0.085 + 0.35 * rnd.z * rnd.z + 0.105 * flow.x);
    // A hesitant start, then a terminal speed with slight stick and slip.
    float fall = speed * (t + 0.24 * (exp(-4.16667 * t) - 1.0)
                        + 0.031 * sin(9.0 * t) * smoothstep(0.0,0.4,t));
    float y = p.y - (0.06 + 1.06 * rnd.y - fall);
    float radius = pitch * (0.065 + 0.082 * rnd.z);
    float trail = min(fall, speed * (0.23 + 0.32 * flow.z));
    if (y < -1.45 * radius || y > trail + 2.5 * radius) return vec4(0.0);

    float fade = 1.0 - smoothstep(1.25 + 1.94 * flow.z, 3.02 + 1.45 * flow.z, age);
    float sliding = mobility * smoothstep(0.0, 0.24, t);
    radius *= 0.58 + 0.42 * fade;
    x += radius * (0.25 * sin(p.y * 31.0 + 16.0 * rnd.z)
                 + 0.095 * sin(p.y * 79.0 + 21.0 * flow.z));
    vec2 q = vec2(x, y / (1.0 + sliding * (0.18 + 0.40 * smoothstep(-radius, radius, y)))) / radius;
    q.x *= 1.0 + 0.34 * sliding * smoothstep(0.0, 1.0, q.y);
    float d = dot(q,q);
    float aa = min(0.6, 1.6 / (viewHeight * radius));
    float bead = 1.0 - smoothstep(0.82 - aa, 1.04 + aa, d);
    float follow = smoothstep(0.0, radius, y) * (1.0 - smoothstep(trail * 0.28, trail + 0.001, y));
    // Thin rivulets break up along the previous path, rather than moving
    // down with the head. Vary the width along the wet part of the glass.
    float beadlets = sin(164.0 * p.y + 16.0 * flow.y) * sin(231.0 * p.y + 6.0 * rnd.x);
    float width = 0.28 + 0.095 * beadlets;
    float thread = follow * (1.0 - smoothstep(0.06, width + aa, abs(x) / radius));
    float rim = smoothstep(0.31, 1.0, d);
    // The curved bead inverts a small image patch. A streak refracts
    // mainly across its path, tapering gradually back to dry glass.
    vec2 bend = -(1.68 + 0.96 * rim) * q * bead;
    bend.x -= 5.6 * (x / radius) * thread;
    bend.y -= 0.28 * thread * beadlets;
    vec2 h = q - vec2(-0.27,0.56);
    float glint = max(0.0, 1.0 - dot(h,h) * 19.0);
    float light = bead * (0.62 * glint * glint + 0.11 * rim * max(-q.y,0.0))
                + 0.055 * thread * smoothstep(-0.18,0.08,x / radius);
    return fade * vec4(radius * bend, 0.33 * rim * bead + 0.125 * thread, light);
}

vec4 ltLensFilm(vec2 uv, float age, float seed) {
    vec2 p = vec2((uv.x - 0.5) * viewWidth / viewHeight, uv.y);
    vec4 film = ltDropLane(p,age,seed + 1.41,0.159,1.0);
    film += ltDropLane(p,age,seed + 6.58,0.103,0.63);
    film += ltDropLane(p,age,seed + 8.29,0.047,0.14);
    // Drain the last thin sheet first. Its edge refracts the scene
    // without imposing a horizontal colour band.
    if (age < 0.55) {
        float edge = 0.84 - 2.1 * age + 0.046 * sin(18.0 * p.x + seed * 37.0)
                                      + 0.025 * sin(33.0 * p.x + 2.3);
        float v = (p.y - edge) * 13.0;
        float crest = max(0.0, 1.0 - v*v);
        film.y += 0.017 * v * crest * (1.0 - smoothstep(0.21, 0.55, age));
    }
    // Keep the aiming area legible. Fade offsets at the screen boundary.
    float aim = smoothstep(0.034,0.16,length(p - vec2(0.0,0.5)));
    film *= LT_LENS_DROPS * mix(0.17,1.0,aim) * smoothstep(0.0,0.074,age);
    film.x *= viewHeight / viewWidth;
    vec2 span = max(min(uv,1.0-uv),vec2(0.00001));
    film.xy /= 1.0 + abs(film.xy) / span;
    return film;
}

#endif
