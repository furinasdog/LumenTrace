#ifndef LT_EMITTERS
#define LT_EMITTERS
bool ltPointEmitter(uint kind){
    return kind==11u || kind==12u || kind==14u || kind==15u;
}
vec3 ltPointOffset(uint kind){
    return vec3(0.5,kind==11u ? 0.40:0.5,0.5);
}
// Colours are linear. A portal and a lava surface emit over an area
// and do not inject a point at every block of their volume.
vec3 ltEmitterTint(uint kind){
#ifdef LT_NETHER
    // Incandescent fixtures share one spectrum with their reflected and
    // indirect light. Keep flames and lava on their own emission curves.
    if(kind==11u)return vec3(1.00,0.62,0.34);
#endif
    if(kind==12u)return vec3(0.77,0.94,1.00);
    if(kind==13u)return vec3(1.00,0.20,0.023);
    if(kind==15u)return vec3(0.12,0.66,1.00);
    if(kind==19u)return vec3(0.46,0.076,1.00);
    return vec3(1.00,0.385,0.115);
}
#endif
