#ifndef LT_WET_LENS
#define LT_WET_LENS

// Image-plane coordinates in frame heights. Stable random sites live on
// the glass. The only clock is the time since this particular water exit.
// Place beads on the lens grid. One coordinate can carry a fractional
// offset fixed at water exit. Keep eight fractional bits before combining
// the axes, then split the mixed word into three uniform 10-bit bins.
vec3 ltWetSite(vec2 cell) {
    uvec2 grid = uvec2(ivec2(floor(cell * 256.0)));
    uint site = grid.x * 0xA27C419Du + grid.y * 0x6853D2B7u + 0x2FBD680Bu;
    site ^= site >> 15u;
    site *= 0xD357962Du;
    site ^= site >> 12u;
    uvec3 bins = uvec3(site, site >> 10u, site >> 20u) & 1023u;
    return (vec3(bins) + 0.5) * (1.0 / 1024.0);
}

vec2 ltWetNoise(vec2 p) {
    vec2 f = fract(p);
    // Hardware bilinear weights can be quantized. Differentiating those
    // steps at full screen resolution would scatter isolated bright pixels.
    ivec2 a = ivec2(floor(p));
    vec2 s = f*f*(3.0-2.0*f);
    vec2 lo = mix(texelFetch(noisetex,a & 255,0).rg,
                  texelFetch(noisetex,(a+ivec2(1,0)) & 255,0).rg,s.x);
    vec2 hi = mix(texelFetch(noisetex,(a+ivec2(0,1)) & 255,0).rg,
                  texelFetch(noisetex,(a+ivec2(1,1)) & 255,0).rg,s.x);
    return mix(lo,hi,s.y)-0.5;
}

// Dry holes first open in thin regions. Liquid gathers at their rims
// before breaking into separate streams. A moving thickness field keeps
// adjacent pixels optically connected throughout the initial drainage.
vec2 ltDrain(vec2 p, float t, vec2 phase) {
    if (t >= 1.22) return vec2(0.0);
    vec2 rough = ltWetNoise(p * vec2(8.1, 5.5) + phase);
    vec2 flow = p + vec2(0.043, 0.087) * rough;
    float fall = t*t / (0.25+t);
    flow.y += fall * (0.74 + 0.24 * rough.x);
    vec2 sheet = ltWetNoise(flow * vec2(4.6, 3.1) + phase.yx);
    vec2 lace = ltWetNoise(flow * vec2(16.0, 7.0) + sheet * 0.72 + phase);
    float height = 0.48 + 0.36 * (0.55-p.y) + 0.56 * sheet.x + 0.17 * lace.x;
    float edge = height - (0.93*t + 0.060);
    float cover = smoothstep(-0.084, 0.105, edge);
    float rim = 1.0 - smoothstep(0.0, 0.114, abs(edge));
    float thin = 1.0 - smoothstep(0.04, 1.22, t);
    float depth = cover * (0.86 + 0.35*sheet.y + 0.13*lace.y) + 0.36*rim;
    return vec2(depth * 0.0034, cover * 0.70 + 0.22*rim) * thin;
}

// A pinned bead begins to move when the receding film feeds it. The
// leading bulge catches a smaller stationary bead. The deposited trace
// follows the path of the head and narrows where it has already drained.
vec2 ltRivulet(vec2 p, float t, float seed, float pitch, float rate) {
    float u = p.x / pitch + seed;
    vec3 r = ltWetSite(vec2(floor(u), seed+0.34));
    vec3 q = ltWetSite(vec2(seed-7.8, floor(u)));
    float start = 0.22 + 0.82 * r.x;
    float lag = 0.09 + 0.27 * (1.0-start) + 0.64 * q.z*q.z;
    float a = max(0.0,t-lag);
    float mobility = smoothstep(0.04,0.40,r.y);
    float v = rate*(0.14+0.52*r.y*r.y)*mobility;
    float run = v * (a - 0.21 * (1.0-exp(-a/0.21)));
    float join = 0.064 + 0.18 * q.x;
    float merged = smoothstep(join-0.043, join+0.017, run);
    run += 0.018 * merged;
    float head = start-run;
    float tail = min(run,0.02+0.64*v);
    float y = p.y-head;
    // The pinned satellite can be well ahead of the head. Test both
    // supports so it does not pop into view as the head approaches.
    float pinY = p.y-start+join;
    bool outsideHead = y < -0.09 || y > tail+0.08;
    if (outsideHead && (merged >= 1.0 || abs(pinY) > 0.025)) return vec2(0.0);

    float radius = pitch*(0.078 + 0.071*r.y);
    float x = pitch*(fract(u)-0.5+0.36*(r.z-0.5));
    if (abs(x)>pitch*0.30) return vec2(0.0);
    float bend = sin(12.0*p.y + 26.0*q.x) + 0.36*sin(37.0*p.y+17.0*q.y);
    x += 0.39 * radius * bend;
    float fade = 1.0-smoothstep(1.46+1.37*q.z,3.02+1.45*q.y,t);
    float size = radius*(0.70+0.30*fade)*(1.0+0.21*merged);
    float stretch = smoothstep(0.015,0.24,run);
    vec2 d = vec2(x*(1.0+0.31*stretch*smoothstep(0.0,size,y)), y/(1.0+0.59*stretch))/size;
    float bead = max(0.0,1.0-dot(d,d));
    vec2 satellite = vec2(x-0.34*radius,pinY)/(radius*0.59);
    float held = max(0.0,1.0-dot(satellite,satellite))*(1.0-merged);
    float wake = smoothstep(0.0,size*0.94,y)*(1.0-smoothstep(0.0,tail+0.002,y));
    float width = size * (0.21+0.31*wake + 0.084*sin(81.0*p.y+q.y*12.0));
    float stream = wake * (1.0-smoothstep(0.0,width,abs(x)));
    float height = bead*bead + 0.46*held*held + 0.18*stream;
    float scatter = 0.86*bead + 0.62*held + 0.37*stream;
    return vec2(0.019*size*height,scatter)*fade;
}

// Condensed droplets stay on the front element. Defocus depends on the
// aperture footprint, not the focal distance of the background scenery.
vec2 ltResidue(vec2 p, float t, vec2 phase) {
    vec2 uv = p*vec2(9.0,10.5) + phase;
    vec3 r = ltWetSite(floor(uv));
    vec2 q = fract(uv)-0.5 + 0.55*(r.xy-0.5);
    float f = 1.0-smoothstep(0.68 + 1.47*r.x,2.28 + 2.10*r.y,t);
    float spot = 1.0-smoothstep(0.0,0.038,dot(q,q));
    spot *= f*smoothstep(0.42,0.98,r.z);
    return vec2(0.000148*spot,0.63*spot);
}

vec4 ltLensFilm(vec2 uv, float age, float seed) {
    vec2 p = vec2((uv.x-0.5)*viewWidth/viewHeight,uv.y);
    vec2 phase = vec2(39.74,79.18)*seed+vec2(4.1,22.9);
    vec2 film = ltDrain(p,age,phase);
    float split = smoothstep(0.07,0.51,age);
    vec2 drops = ltRivulet(p,age,phase.x,0.232,1.0)
               + ltRivulet(p,age,phase.y,0.153,0.66)
               + ltResidue(p,age,phase);
    film += drops * split;
    // The slope of the *combined* thickness field bends the ray, so
    // merged beads share one continuous surface. Derivatives are taken
    // after all local branches have rejoined.
    vec2 slope = vec2(dFdx(film.x),dFdy(film.x))*viewHeight;
    float strength = LT_LENS_DROPS * smoothstep(0.0,0.058,age);
    vec2 shift = -slope * (1.18*strength / (1.0+19.0*length(slope)));
    shift.x *= viewHeight/viewWidth;
    vec2 room = max(min(uv,1.0-uv),vec2(0.00001));
    shift /= 1.0+abs(shift)/room;
    float softness = clamp((film.y+6.5*length(slope))*strength,0.0,1.0);
    return vec4(shift,softness,smoothstep(0.0002,0.036,length(slope))*softness);
}

#endif
