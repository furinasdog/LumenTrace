#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
uniform sampler2D colortex8,depthtex1,gtexture;
#include "/lib/sky.glsl"
#include "/lib/water.glsl"
in vec2 ltTex,ltLevel;
in vec3 ltPos,ltN;
in vec4 ltColor;
flat in int ltId;
/* RENDERTARGETS: 4 */
layout(location=0) out vec4 layer;
void main(){
    vec4 t=texture(gtexture,ltTex)*ltColor;
    vec3 sun=ltSolar();
    float day=ltDay(sun),rain=ltRain();
    vec2 uv=gl_FragCoord.xy/vec2(viewWidth,viewHeight);
    vec3 n=dot(ltN,ltN)>0.1?normalize(ltN):vec3(0,1,0);
    if (ltId==10){
        float light=ltVisible(ltPos,n,ltLevel.y);
        layer=vec4(ltWater(ltPos,n,uv,sun,day,rain,ltLevel.y,light,ltColor.rgb),1.0);
        return;
    }
    if(t.a<0.006)discard;
    float alpha=clamp(t.a,0.0,1.0);
    vec3 value=t.rgb*t.rgb*(vec3(0.055)+vec3(0.9,0.54,0.31)*pow(ltLevel.x,3.0)+day*ltLevel.y*0.66);
#ifdef LT_GBUFFERS_WEATHER
    alpha*=0.16;
    value=vec3(0.39,0.45,0.54)*(0.11+day);
#elif defined LT_GBUFFERS_BEACONBEAM || defined LT_GBUFFERS_ARMOR_GLINT
    value=t.rgb*1.45;
#else
    if(ltId==9){
        vec3 ray=normalize(ltPos);
        float f=0.018+0.40*pow(1.0-abs(dot(n,ray)),5.0);
        alpha=ltSat(0.38*alpha+f);
        value=mix(value,ltSkyFast(reflect(ray,n),sun,day,rain)*ltLevel.y,f/max(alpha,0.001));
    }
#endif
    layer=vec4(value*alpha,alpha);
}
