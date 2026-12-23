#include "/lib/common.glsl"
#include "/lib/wet_lens.glsl"
uniform sampler2D colortex5,colortex6,colortex11,colortex2;
#ifdef LT_DOF
uniform sampler2D colortex1;
#include "/lib/defocus.glsl"
#endif
in vec2 ltUV;
layout(location=0) out vec4 displayColor;
// GLSL adaptation of Krzysztof Narkowicz's ACESFilm fit (2016).
// CC0-1.0 for this fit. See PROVENANCE.md for the original publication.
vec3 ltTone(vec3 x){
    vec3 a=x*(2.51*x+0.03);
    vec3 b=x*(2.43*x+0.59)+0.14;
    return clamp(a/b,0.0,1.0);
}
void main(){
    vec4 state=texelFetch(colortex6,ivec2(0),0);
    float exposure=state.r*LT_EXPOSURE;
    vec4 film=vec4(0.0);
    bool wetLens=LT_LENS_DROPS > 0.0 && isEyeInWater == 0 && state.b > 0.0 && state.b < 4.5;
    float blur=0.0;
    if (wetLens) {
        film=ltLensFilm(ltUV,state.b,state.a);
        blur=film.z*(3.65+log2(max(0.60,viewHeight/1080.0)));
    }
    vec2 lensUV=ltUV+film.xy;
    vec4 center=textureLod(colortex5,lensUV,blur);
    vec3 rgb=center.rgb;
#ifdef LT_DOF
    // Mip-filtered film depth straddles multiple objects. Let the water
    // film control the local blur wherever it obscures the lens.
    if(blur<0.10)rgb=ltDefocus(lensUV,center,state.g);
#endif
    if(LT_GLOW>0.001){
        vec3 nearBlur=textureLod(colortex5,lensUV,3.5).rgb;
        vec3 farBlur=textureLod(colortex5,lensUV,5.75).rgb;
        vec3 glow=mix(nearBlur,farBlur,0.4);
        float y=dot(glow,ltLuma)*exposure;
        rgb+=max(glow-rgb*0.91,vec3(0.0))*LT_GLOW*(0.058+0.26*smoothstep(0.10,1.2,y));
    }
#ifdef LT_OVERWORLD
    // Light from narrow openings scatters into adjacent silhouettes.
    // The angular footprint follows the display height. Use the adapted
    // exposure instead of the single-frame meter to avoid visible pumping.
    float adapted=smoothstep(0.89,1.21,state.r);
    if (LT_GLOW>0.0 && adapted>0.0 && isEyeInWater==0) {
        vec3 ray=ltViewRay(lensUV);
        vec3 sun=ltSolar();
        float up=smoothstep(0.13,0.66,ray.y)*smoothstep(0.02,0.42,sun.y);
        if (up>0.0) {
            float lod=log2(max(0.5,viewHeight/1080.0));
            float gap=textureLod(colortex11,lensUV,4.6+lod).a;
            float area=textureLod(colortex11,lensUV,6.6+lod).a;
            // Scattering from the larger footprint is diffuse. The
            // sharper term tracks small, high-contrast openings.
            float view=0.82*gap+0.18*area;
            float mu=ltSat(dot(ray,sun));
            // Constrain lens glare to the immediate perimeter of a bright
            // gap. Atmospheric scatter is integrated along the view ray.
            float glare=LT_GLOW*adapted*up*(1.0-ltRain())*view*(0.38+0.36*gap);
            rgb+=vec3(1.0,0.79,0.53)*glare*(0.22+0.55*mu*mu);
        }
    }
#endif
    if (LT_LAMP_HALO>0.0) {
        float lod=log2(max(1.0,viewHeight/1080.0));
        vec3 core=textureLod(colortex11,lensUV,lod+4.0).rgb;
        vec3 middle=textureLod(colortex11,lensUV,lod+5.6).rgb;
        vec3 air=textureLod(colortex11,lensUV,lod+6.9).rgb;
        vec3 halo=core*0.060+middle*0.115+air*0.163;
        rgb+=LT_LAMP_HALO*halo/(1.0+2.5*dot(rgb,ltLuma));
    }
    // Out-of-focus water scatters the actual surrounding image. Use
    // the HDR scene before tonemapping, with no painted glint or outline.
    if (wetLens && film.z>0.001) {
        vec3 surround=textureLod(colortex5,lensUV,5.45).rgb;
        rgb=mix(rgb,surround,0.24*film.z)+surround*(0.16*film.w);
    }
#ifdef LT_OVERWORLD
    // Estimate the open, sunlit part of the view independently of
    // nearby diffuse walls. The scene-wide gain still drives recovery
    // after the observer crosses an opening. No screen-space window mask.
    float surround=texelFetch(colortex6,ivec2(1,0),0).r;
    if(surround>0.001 && isEyeInWater==0){
        float access=textureLod(colortex2,lensUV,0.0).w;
        float viewOpen=center.a<=0.0 ? 1.0 :
             smoothstep(4.0,14.0,center.a)*smoothstep(0.48,0.92,access);
        float highlight=smoothstep(0.025,0.23,dot(rgb,ltLuma));
        float room=mix(-0.66,-0.08,highlight);
        float exterior=1.76-0.58*ltRain();
        // Spread the radiance of bright openings into their surrounds.
        // The average comes from the resolved scene, never the raw sun.
        if(LT_GLOW>0.0){
            float lod=clamp(log2(viewHeight*0.085),3.0,9.0);
            vec3 local=textureLod(colortex5,lensUV,lod).rgb;
            float y=dot(local,ltLuma);
            float spill=smoothstep(0.08,0.39,y)*surround*LT_GLOW;
            rgb+=0.14*spill*max(vec3(0),local-0.48*rgb)/(1.0+y);
        }
        exposure*=exp2(surround*mix(room,exterior,viewOpen));
    }
#endif
    // Keep the coloured shoulder of a bright surface instead of
    // pushing all three channels independently towards white.
    vec3 exposed=rgb*exposure*vec3(1.032,1.0,0.983);
    vec3 mapped=ltTone(exposed);
    float peak=max(exposed.r,max(exposed.g,exposed.b));
    float gain=max(mapped.r,max(mapped.g,mapped.b))/max(peak,0.0001);
    mapped=mix(mapped,exposed*gain,0.15*smoothstep(0.26,1.15,peak));
    mapped=mix(vec3(dot(mapped,ltLuma)),mapped,0.97-0.115*ltRain());
    mapped*=1.0-0.83*ltSat(blindness+darknessFactor);
    float dither=fract(52.982*fract(dot(gl_FragCoord.xy,vec2(0.06711,0.00583))))-0.5;
    displayColor=vec4(pow(max(mapped,vec3(0.0)),vec3(1.0/2.2))+dither/255.0,1.0);
}
