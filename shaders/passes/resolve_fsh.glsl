#include "/lib/common.glsl"
flat in vec3 ltPastOffset;
uniform sampler2D colortex8,colortex3,colortex4,colortex5;
uniform sampler2D colortex9,depthtex0,depthtex1;
#include "/lib/sky.glsl"
#include "/lib/water.glsl"
in vec2 ltUV;
const int R16F = 33325;
const int colortex9Format = R16F;
const vec4 colortex9ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
/* RENDERTARGETS: 5,11 */
layout(location=1) out vec4 lightSeed;
layout(location=0) out vec4 result;
const int RGBA16F = 34842;
const int RGBA8 = 32856;
const int colortex8Format = RGBA16F;
const int colortex1Format = RGBA8;
const int colortex10Format = RGBA16F;
const int colortex11Format = RGBA8;
const int colortex2Format = RGBA8;
const int colortex3Format = RGBA16F;
const int colortex4Format = RGBA16F;
const int colortex5Format = RGBA16F;
// Two persistent texels for lens state and surround metering. Full precision keeps small time steps at high FPS.
const int RGBA32F = 34836;
const int colortex6Format = RGBA32F;
const int colortex7Format = RGBA16F;
const bool colortex5Clear = false;
const bool colortex6Clear = false;
const vec4 colortex3ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex4ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
vec3 ltCombined(ivec2 p){
    vec4 translucent=texelFetch(colortex4,p,0);
    return texelFetch(colortex8,p,0).rgb*(1.0-translucent.a)+translucent.rgb;
}
void main(){
    ivec2 xy=ivec2(gl_FragCoord.xy);
    vec4 lit=texelFetch(colortex8,xy,0);
    vec4 overlay=texelFetch(colortex4,xy,0);
    vec3 rgb=lit.rgb*(1.0-overlay.a)+overlay.rgb;
    // Use actual visible radiance and transmittance. Sky and white surfaces
    // cannot feed this lens term. Normalise bright cores without losing hue.
    float peak=max(lit.r,max(lit.g,lit.b));
    float seed=lit.a*(1.0-overlay.a)*smoothstep(0.15,0.95,peak);
    vec4 meta=texelFetch(colortex3,xy,0);
    // Store sky visibility separately in unused alpha. Mip averages
    // estimate the solid angle of gaps independently of lamp brightness.
    float skyOpen=float(meta.x<=0.0)*(1.0-overlay.a);
    lightSeed=vec4(lit.rgb*(seed/max(1.0,peak)),skyOpen);
    vec3 view=ltViewRay(ltUV);
    float d=meta.w<0.0 ? ltDistance(view,meta.x):meta.x;
    float waterDepth=texelFetch(colortex9,xy,0).r;
    float distanceToLayer=ltDistance(view,waterDepth);
    bool distantWater=waterDepth>1.0 && overlay.a<0.995 && (d<=0.0 || distanceToLayer<d);
    if(distantWater){
        lightSeed=vec4(0);
        vec3 s=ltSolar();
        vec3 surface=ltWater(ltEye()+view*distanceToLayer,vec3(0,1,0),ltUV,s,ltDay(s),ltRain(),
                             0.98,0.90,vec3(0.26,0.45,0.89));
        rgb=overlay.rgb+surface*(1.0-overlay.a);
        d=distanceToLayer;
    }
    // The moving water interface has a different parallax from its bed.
    if(overlay.a>0.995 && !distantWater){
        float front=texelFetch(depthtex0,xy,0).r;
        if(front<1.0)d=length(ltWaterView(ltUV,front)-ltViewOffset());
    }
    // Form the current sample in the same medium as the history. Applying
    // absorption after accumulation would attenuate old frames repeatedly.
    vec3 transmission=vec3(1.0), scatter=vec3(0.0);
    if(isEyeInWater==1){
        float path=d>0.01?min(d,128.0):128.0;
        transmission=ltWaterTransmission(path);
        scatter=(1.0-transmission)*ltWaterScatter(ltDay(ltSolar()));
        rgb=rgb*transmission+scatter;
        lightSeed.rgb*=transmission;
    }
#ifdef LT_TEMPORAL
    vec3 prevPoint=ltEye()+view*d+(cameraPosition-previousCameraPosition);
    vec4 pastView=gbufferPreviousModelView*(d>0.0?vec4(prevPoint,1.0):vec4(view,0.0));
    vec4 clip=gbufferPreviousProjection*pastView;
    vec2 old=clip.xy*0.5/max(clip.w,0.0001)+0.5;
    if(clip.w>0.0&&!distantWater&&frameCounter>1&&all(lessThan(abs(old-0.5),vec2(0.4999)))){
        vec4 history=textureLod(colortex5,old,0.0);
        float delta=abs(history.w-(d==0.0 ? 0.0:length(pastView.xyz-ltPastOffset)));
        if(delta<0.08+0.012*d && !any(isnan(history.rgb)) && !any(isinf(history.rgb))){
            vec3 lo=rgb, hi=rgb;
            vec3 sum=vec3(0.0);
            for(int axis=0;axis<4;++axis){
                ivec2 tap=ivec2(1-(axis&1),axis&1)*(axis<2?1:-1);
                vec3 c=ltCombined(clamp(xy+tap,ivec2(0),textureSize(colortex8,0)-1))*transmission+scatter;
                sum+=c;
                lo=min(lo,c); hi=max(hi,c);
            }
            float motion=length((old-ltUV)*vec2(viewWidth,viewHeight));
            // Suppress isolated extrema in distant cutouts and repeating
            // subpixel terrain. A coherent contour has neighbours on the
            // same side of the edge, so its curvature response stays small.
            float opacity=overlay.a;
            float farWeight=smoothstep(24.0,80.0,d)*(1.0-opacity);
            vec3 mean=0.25*sum;
            float curvature=abs(dot(rgb-mean,ltLuma))/(0.018+dot(hi-lo,ltLuma));
            rgb=mix(rgb,mean,0.48*farWeight*smoothstep(0.28,0.78,curvature));
            float weight=mix(0.81,0.36+0.18*farWeight,smoothstep(0.05,6.0,motion))*(1.0-0.65*opacity);
#ifdef LT_OVERWORLD
            // Sky history has rotation but no cloud parallax or wind.
            if (d == 0.0) weight *= 0.46 / (1.0 + 2.0 * length(cameraPosition-previousCameraPosition));
#endif
            // A newly exposed air path has the same clamped front depth
            // as a submerged ray near the lens. Discard that stale colour.
            if(isEyeInWater==1 && opacity>0.995)weight*=smoothstep(near,5.0*near,d);
            vec3 slack=vec3(0.0025)+0.065*rgb;
            rgb=mix(rgb,clamp(history.rgb,lo-slack,hi+slack),weight);
        }
    }
#endif
    result=vec4(clamp(rgb,vec3(0.0),vec3(128.0)),min(64000.0,d));
}
