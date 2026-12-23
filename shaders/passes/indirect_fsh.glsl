#include "/lib/common.glsl"
flat in vec3 ltPastOffset;
#include "/lib/vox/trace.glsl"
#include "/lib/vox/points.glsl"
uniform sampler2D colortex2,colortex3,colortex7,colortex10;
const bool colortex7Clear = false;
const bool colortex10Clear = false;
#include "/lib/probes.glsl"
#include "/lib/held.glsl"
const int R8 = 33321;
const int colortex12Format = R8;
/* RENDERTARGETS: 7,10,12 */
layout(location=2) out float lampBlock;
layout(location=1) out vec4 guide;
layout(location=0) out vec4 indirect;
void main(){
    ivec2 pixel=ivec2(gl_FragCoord.xy)*2;
    vec4 meta=texelFetch(colortex3,pixel,0);
    float range=meta.x;
    lampBlock=0.0;
    indirect=vec4(0.0);
    guide=vec4(0.0);
    if(range<=0.0||range>66.0||meta.w<0.0)return;
    vec4 data=texelFetch(colortex2,pixel,0);
    vec3 n=ltNormal(data.rg);
    vec3 p=ltEye()+ltViewRay((vec2(pixel)+0.5)/vec2(viewWidth,viewHeight))*range;
    // Trace once per probe, before any history shortcut. Reuse the
    // normal/depth weights for the penumbra, never its previous pose.
    float held=ltHeldIntensity();
    if(held>0.0 && LT_HELD_SHADOW>0.0 && LT_HELD_LIGHT>0.0 && range<7.5){
        vec3 delta=ltLampPosition(held)-p;
        float r=max(length(delta),0.001);
        vec3 plane=ltBiasNormal(n,floor(meta.y*0.5));
        if(dot(delta,plane)>0.0)
            lampBlock=1.0-ltHeldVisibility(p,plane,delta/r,r);
    }
    vec2 savedHorizon=vec2(0.0);
    vec4 savedFlux=vec4(0.0);
#ifdef LT_TEMPORAL
    // Reproject the guide separately from scene colour. Never re-use another
    // normal or a background depth when the foreground silhouette moves.
    if(frameCounter>1 && range<60.0){
        vec3 past=p+(cameraPosition-previousCameraPosition);
        vec4 pastView=gbufferPreviousModelView*vec4(past,1.0);
        vec4 clip=gbufferPreviousProjection*pastView;
        vec2 uv=0.5+0.5*clip.xy/max(clip.w,0.001);
        ivec2 dims=textureSize(colortex10,0);
        ivec2 addr=ivec2(floor(uv*vec2(dims)+0.25));
        if(clip.w>0.0 && all(lessThan(uvec2(addr),uvec2(dims)))){
            vec4 sampleGuide=texelFetch(colortex10,addr,0);
            float error=abs(length(pastView.xyz-ltPastOffset)-sampleGuide.w);
            if(error<0.012+range*0.006 && dot(n,ltNormal(sampleGuide.xy))>0.965 &&
               sampleGuide.b>=0.0 && sampleGuide.b<=1.0){
                float movement=length(uv*vec2(dims)-gl_FragCoord.xy+0.25);
                float retain=mix(0.88,0.52,smoothstep(0.04,4.0,movement));
                vec4 last=texelFetch(colortex7,addr,0);
                if(all(greaterThanEqual(last,vec4(0))) && all(lessThan(last,vec4(4)))){
                    // Stagger stable probe tiles by one frame. Align the tile
                    // to groups of lanes, and refresh immediately on motion,
                    // disocclusion or a change to the depth/normal guide.
                    ivec2 tile=pixel/16;
                    bool refresh=((tile.x+tile.y+frameCounter)&1)==0;
                    if(!refresh && frameCounter>3 && movement<0.07 &&
                       error<0.002+0.0008*range && dot(n,ltNormal(sampleGuide.xy))>0.999){
                        guide=vec4(data.xy,sampleGuide.b,range);
                        indirect=last;
                        return;
                    }
                    savedFlux=vec4(last.rgb,mix(0.936,0.74,smoothstep(0.03,5.0,movement)));
                }
                savedHorizon=vec2(sampleGuide.b,retain);
            }
        }
    }
#endif
    vec3 sun=ltSolar();
    vec3 localBounce;
    float horizon=ltScreenProbe(pixel,p,n,range,ltDay(sun),localBounce);
    horizon=mix(horizon,clamp(savedHorizon.x,horizon-0.21,horizon+0.21),savedHorizon.y);
    guide=vec4(data.xy,horizon,range);
    vec3 flux=vec3(0);
#if LT_GI_RAYS > 0
    if (LT_INDIRECT>0.0) {
        vec3 distant=ltVoxelGI(pixel/2,p,n,sun,ltDay(sun),ltRain());
        flux=(distant*(0.75-0.30*horizon)+0.55*localBounce)*LT_INDIRECT;
    }
#endif
    float share=0.0;
    if (LT_POINT_LIGHTS>0.0) flux+=ltPointLight(p,n,data.z,ltDay(sun),data.w,share);
    // Reconstruct irradiance before applying the detailed albedo. Limit
    // lag when a lamp disappears, without clipping every low sample to black.
    vec3 limit=vec3(0.085)+0.42*flux;
    flux=mix(flux,clamp(savedFlux.rgb,flux-limit,flux+limit),savedFlux.a);
    indirect=vec4(flux,share);
}
