#include "/lib/common.glsl"
uniform sampler2D colortex5,colortex6;
const bool colortex5MipmapEnabled = true;
const bool colortex11MipmapEnabled = true;
/* RENDERTARGETS: 6 */
layout(location=0) out vec4 meter;
void main(){
    float stops=0.0, bright=0.0;
    float level=max(0.0,floor(log2(viewHeight/7.0)));
    for(int y=0;y<5;++y)for(int x=0;x<7;++x){
        vec2 uv=(vec2(x,y)+0.5)/vec2(7,5);
        float luma=clamp(dot(textureLod(colortex5,uv,level).rgb,ltLuma),0.008,1.8);
        stops+=log2(luma);
        bright+=luma;
    }
    // The geometric mean protects dark materials. The arithmetic component
    // keeps a lit window in range without driving the room into the toe.
    float scene=mix(exp2(stops/35.0),bright/35.0,0.33);
    float day=ltDay(ltSolar());
    float rain=ltRain();
    float desired=clamp(pow(0.18/max(0.009,scene),0.33),0.74,mix(2.7,1.22,day));
    float sky=clamp(float(eyeBrightnessSmooth.y)/240.0,0.0,1.0);
#ifdef LT_OVERWORLD
    // Avoid compensating for every stop lost at night. Preserve dark
    // adaptation in unlit caves with no access to sky or block light.
    float lamps=smoothstep(0.10,0.76,float(eyeBrightnessSmooth.x)/240.0);
    float openSky=smoothstep(0.12,0.82,sky);
    float ceiling=mix(2.7,mix(2.02,1.18,day),max(lamps,openSky));
    desired=min(desired,ceiling);
    desired*=1.0-0.14*lamps*(1.0-openSky);
    desired*=1.0-0.13*day*rain*(1.0-smoothstep(0.48,0.95,sky));
#endif
    vec4 state=texelFetch(colortex6,ivec2(0),0);
    float previous=state.r;
    if(frameCounter<2 || !(previous>0.3&&previous<4.0))previous=desired;
    float rate=desired>previous?1.5:3.3;
    float adapted=mix(desired,previous,exp(-rate*min(frameTime,0.1)));
    // B stores immersion (-1), dry (0) or seconds since exiting water.
    // Pick a new pattern on exit and keep it fixed across camera motion.
    float age=0.0, seed=0.0;
    if (LT_LENS_DROPS > 0.0) {
        if (isEyeInWater == 1) {
            age=-1.0;
        } else if (isEyeInWater == 0 && frameCounter > 1 && state.r > 0.3 && state.r < 4.0
                   && distance(cameraPosition,previousCameraPosition) < 5.0) {
            if (state.b == -1.0) {
                age=0.001;
                seed=fract(frameTimeCounter * 0.75487767);
            } else if (state.b > 0.0 && state.b < 4.5) {
                age=state.b+max(0.0,frameTime);
                seed=state.a;
                if (age >= 4.5) age=0.0;
            }
        }
    }
    meter=vec4(adapted,scene,age,seed);
}
