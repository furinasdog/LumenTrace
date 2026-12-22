#ifndef LT_WIND
#define LT_WIND
#ifdef LT_OVERWORLD
// All faces sharing a vertex must agree on its offset. Integer spatial
// frequencies cycle over 1024 blocks, and integer temporal frequencies
// close the loop when Iris wraps its animation clock after one hour.
vec3 ltLeafWind(vec3 pos){
    float d2=dot(pos,pos);
    if(LT_LEAF_WIND<=0.0 || d2>=4096.0)return vec3(0.0);
    vec3 p=(pos+mod(cameraPosition,1024.0))*(1.0/1024.0);
    vec4 cycles=vec4(dot(p,vec3(18.0,2.0,9.0)),
                     dot(p,vec3(72.0,13.0,44.0)),
                     dot(p,vec3(61.0,-28.0,127.0)),
                     dot(p,vec3(358.0,231.0,-187.0)));
    vec4 phase=cycles-vec4(263.0,769.0,1249.0,3079.0)*(frameTimeCounter/3600.0);
    vec4 wave=sin(6.2831853*fract(phase));
    // A travelling gust changes both the branch sway and the finer flutter.
    float bend=0.037*wave.y+0.009*wave.w;
    float twist=0.021*wave.z-0.005*wave.w;
    vec3 shift=vec3(bend-0.45*twist,0.006*wave.z+0.004*wave.w,0.46*bend+twist);
    float fade=1.0-smoothstep(256.0,4096.0,d2);
    return shift*(LT_LEAF_WIND*fade*(1.0+0.37*wave.x+0.32*rainStrength));
}
#endif
#endif
