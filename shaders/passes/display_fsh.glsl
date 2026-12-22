#include "/lib/common.glsl"
#include "/lib/wet_lens.glsl"
uniform sampler2D colortex5,colortex6,colortex11;
in vec2 ltUV;
layout(location=0) out vec4 displayColor;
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
        blur=min(1.55,32.0*length(film.xy));
    }
    vec2 lensUV=ltUV+film.xy;
    vec3 rgb=textureLod(colortex5,lensUV,blur).rgb;
    if(LT_GLOW>0.001){
        vec3 nearBlur=textureLod(colortex5,lensUV,3.5).rgb;
        vec3 farBlur=textureLod(colortex5,lensUV,5.75).rgb;
        vec3 glow=mix(nearBlur,farBlur,0.4);
        float y=dot(glow,ltLuma)*exposure;
        rgb+=max(glow-rgb*0.91,vec3(0.0))*LT_GLOW*(0.058+0.26*smoothstep(0.10,1.2,y));
    }
    if (LT_LAMP_HALO>0.0) {
        float lod=log2(max(1.0,viewHeight/1080.0));
        vec3 core=textureLod(colortex11,lensUV,lod+4.0).rgb;
        vec3 middle=textureLod(colortex11,lensUV,lod+5.6).rgb;
        vec3 air=textureLod(colortex11,lensUV,lod+6.9).rgb;
        vec3 halo=core*0.060+middle*0.115+air*0.163;
        rgb+=LT_LAMP_HALO*halo/(1.0+2.5*dot(rgb,ltLuma));
    }
    // Specular light follows local illumination, including at night.
    if (wetLens) rgb=rgb*(1.0-min(0.65,film.z))+film.w*sqrt(max(0.0,dot(rgb,ltLuma)))*vec3(0.95,1.0,1.05);
    vec3 mapped=ltTone(rgb*exposure*vec3(1.035,1.0,0.969));
    mapped=mix(vec3(dot(mapped,ltLuma)),mapped,0.97-0.115*ltRain());
    mapped*=1.0-0.83*ltSat(blindness+darknessFactor);
    float dither=fract(52.982*fract(dot(gl_FragCoord.xy,vec2(0.06711,0.00583))))-0.5;
    displayColor=vec4(pow(max(mapped,vec3(0.0)),vec3(1.0/2.2))+dither/255.0,1.0);
}
