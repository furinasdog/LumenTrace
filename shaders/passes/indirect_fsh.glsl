#include "/lib/common.glsl"
#include "/lib/vox/trace.glsl"
uniform sampler2D colortex2,colortex3;
/* RENDERTARGETS: 7 */
layout(location=0) out vec4 indirect;
void main(){
    ivec2 pixel=ivec2(gl_FragCoord.xy)*2;
    float range=texelFetch(colortex3,pixel,0).x;
    indirect=vec4(0.0);
#if LT_GI_RAYS > 0
    if(range<=0.0||range>66.0)return;
    vec3 n=ltNormal(texelFetch(colortex2,pixel,0).rg);
    vec3 p=ltViewRay((vec2(pixel)+0.5)/vec2(viewWidth,viewHeight))*range;
    vec3 sun=ltSolar();
    indirect=vec4(ltVoxelGI(p,n,sun,ltDay(sun),ltRain()),range);
#endif
}
