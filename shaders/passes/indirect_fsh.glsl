#include "/lib/common.glsl"
#include "/lib/vox/trace.glsl"
#include "/lib/vox/points.glsl"
uniform sampler2D colortex2,colortex3,colortex7,colortex10;
const bool colortex7Clear = false;
const bool colortex10Clear = false;
#include "/lib/probes.glsl"
/* RENDERTARGETS: 7,10 */
layout(location=1) out vec4 guide;
layout(location=0) out vec4 indirect;
void main(){
    ivec2 pixel=ivec2(gl_FragCoord.xy)*2;
    float range=texelFetch(colortex3,pixel,0).x;
    indirect=vec4(0.0);
    guide=vec4(0.0);
    if(range<=0.0||range>66.0)return;
    vec4 data=texelFetch(colortex2,pixel,0);
    vec3 n=ltNormal(data.rg);
    vec3 p=ltViewRay((vec2(pixel)+0.5)/vec2(viewWidth,viewHeight))*range;
    vec3 sun=ltSolar();
    vec3 localBounce;
    float horizon=ltScreenProbe(pixel,p,n,range,ltDay(sun),localBounce);
    vec4 savedFlux=vec4(0.0);
#ifdef LT_TEMPORAL
    // Reproject the guide separately from scene colour. Never re-use another
    // normal or a background depth when the foreground silhouette moves.
    if(frameCounter>1 && range<60.0){
        vec3 past=p+(cameraPosition-previousCameraPosition);
        vec4 clip=gbufferPreviousProjection*gbufferPreviousModelView*vec4(past,1.0);
        vec2 uv=0.5+0.5*clip.xy/max(clip.w,0.001);
        ivec2 dims=textureSize(colortex10,0);
        ivec2 addr=ivec2(floor(uv*vec2(dims)+0.25));
        if(clip.w>0.0 && all(lessThan(uvec2(addr),uvec2(dims)))){
            vec4 sampleGuide=texelFetch(colortex10,addr,0);
            float error=abs(length(past)-sampleGuide.w);
            if(error<0.012+range*0.006 && dot(n,ltNormal(sampleGuide.xy))>0.965 &&
               sampleGuide.b>=0.0 && sampleGuide.b<=1.0){
                float movement=length(uv*vec2(dims)-gl_FragCoord.xy+0.25);
                float retain=mix(0.88,0.52,smoothstep(0.04,4.0,movement));
                vec3 last=texelFetch(colortex7,addr,0).rgb;
                if(all(greaterThanEqual(last,vec3(0))) && all(lessThan(last,vec3(4))))
                    savedFlux=vec4(last,mix(0.95,0.70,smoothstep(0.03,5.0,movement)));
                horizon=mix(horizon,clamp(sampleGuide.b,horizon-0.21,horizon+0.21),retain);
            }
        }
    }
#endif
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
