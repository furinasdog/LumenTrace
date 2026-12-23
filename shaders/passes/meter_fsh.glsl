#include "/lib/common.glsl"
uniform sampler2D colortex5,colortex6,colortex1,colortex2;
#ifdef LT_DOF
float ltFocusTarget() {
    if (LT_FOCUS_DISTANCE>0.0) return 1.0/max(1.0,LT_FOCUS_DISTANCE);
    // Median of a narrow cross, in dioptres. A single pixel of grass
    // or a crack through a fence cannot pull focus to the other plane.
    ivec2 center=textureSize(colortex5,0)/2;
    int radius=max(1,int(viewHeight*0.009));
    int count=0;
    float sampleD[5];
    for(int i=0;i<5;i++){
        ivec2 axis=ivec2(int(i==1)-int(i==2),int(i==3)-int(i==4));
        ivec2 p=clamp(center+axis*radius,ivec2(0),textureSize(colortex5,0)-1);
        float z=texelFetch(colortex5,p,0).a;
        bool hand=int(texelFetch(colortex1,p,0).a*255.0+0.5)==21;
        if(hand)continue;
        float power=z>0.0 ? 1.0/max(z,0.72):0.0;
        int j=count++;
        while(j>0 && sampleD[j-1]>power){
            sampleD[j]=sampleD[j-1];
            --j;
        }
        sampleD[j]=power;
    }
    // If the hand fills the metering spot, hold the prior focus.
    if(count==0)return -1.0;
    return 0.5*(sampleD[(count-1)/2]+sampleD[count/2]);
}
#endif
const bool colortex5MipmapEnabled = true;
const bool colortex11MipmapEnabled = true;
/* RENDERTARGETS: 6 */
layout(location=0) out vec4 meter;
void main(){
    float stops=0.0, bright=0.0, enclosed=0.0, surround=0.0;
    float level=max(0.0,floor(log2(viewHeight/7.0)));
    for(int y=0;y<5;++y)for(int x=0;x<7;++x){
        vec2 uv=(vec2(x,y)+0.5)/vec2(7,5);
        float luma=clamp(dot(textureLod(colortex5,uv,level).rgb,ltLuma),0.008,1.8);
        stops+=log2(luma);
        bright+=luma;
#ifdef LT_OVERWORLD
        // Measure the solid angle of shaded nearby surfaces. Sky holes
        // have zero range. Distant silhouettes are not part of the room.
        float z=textureLod(colortex5,uv,0.0).w;
        float access=textureLod(colortex2,uv,0.0).w;
        surround+=float(z>0.0)*(1.0-smoothstep(5.0,14.0,z))
                 *(1.0-0.54*smoothstep(0.62,0.98,access));
        enclosed+=float(z>0.0)*(1.0-smoothstep(4.0,12.0,z))
                  *(1.0-smoothstep(0.62,1.0,access));
#endif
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
    // The surround sets adaptation, so that the first outdoor frames
    // retain the gain of the previous room. Do not adapt to a lone lamp.
    float shelter=smoothstep(0.17,0.68,enclosed/35.0)*(1.0-0.75*openSky);
    float adaptation=day*shelter*float(isEyeInWater==0);
    desired*=exp2(0.94*adaptation);
#endif
    // Immersion is independent of the optional wet lens. An underwater
    // scene cannot be metered against the daylight ceiling above water.
    bool submerged=isEyeInWater==1;
    vec4 context=texelFetch(colortex6,ivec2(1,0),0);
    bool crossed=submerged!=(context.b>0.5);
    if(submerged){
        desired=clamp(pow(0.135/max(scene,0.008),0.48),0.80,2.55);
    }
    vec4 state=texelFetch(colortex6,ivec2(0),0);
    float previous=state.r;
    bool reset=frameCounter<2 || !(previous>0.3&&previous<4.0)
               || distance(cameraPosition,previousCameraPosition)>8.0;
    if(reset)previous=desired;
    else if(crossed){
        // Leave some adaptation for the eye, without a dark entry frame
        // or a white flash when a bright sky replaces deep water.
        previous=clamp(previous,desired*(submerged?0.70:0.92),desired*1.055);
    }
    float dt=clamp(frameTime,0.0,0.125);
    // Separate slower retinal adaptation from local contrast. Limit
    // contrast compensation to views dominated by short, shaded paths.
    if(gl_FragCoord.x>1.0){
        // Close, fully sunlit ground must not act like a ceiling.
        float cover=1.0-smoothstep(0.87,1.0,sky);
        float target=day*float(isEyeInWater==0)*smoothstep(0.24,0.66,surround/35.0)
                    *mix(0.35,1.0,max(cover,smoothstep(0.08,0.32,enclosed/35.0)));
        float last=texelFetch(colortex6,ivec2(1,0),0).r;
        if(!reset && !crossed && last>=0.0 && last<=1.0 && LT_ADAPTATION>0.0)
            target=mix(target,last,exp(-6.0*dt/max(0.01,LT_ADAPTATION)));
        meter=vec4(target,scene,float(submerged),0.0);
        return;
    }
    float rate=desired>previous ? 1.45:2.25;
    float follow=LT_ADAPTATION>0.0 ? exp(-rate*dt/max(0.01,LT_ADAPTATION)) : 0.0;
    float adapted=exp2(mix(log2(desired),log2(previous),follow));
    float focus=0.0;
#ifdef LT_DOF
    focus=ltFocusTarget();
    if(focus<0.0)focus=(!reset && state.g>=0.0 && state.g<=1.4) ? state.g:0.0;
    if(!reset && !crossed && state.g>=0.0 && state.g<=1.4 && LT_FOCUS_DISTANCE==0.0){
        float response=LT_FOCUS_SPEED*mix(4.5,8.5,smoothstep(0.008,0.18,abs(state.g-focus)));
        focus=mix(focus,state.g,exp(-response*dt));
    }
#endif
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
    meter=vec4(adapted,focus,age,seed);
}
