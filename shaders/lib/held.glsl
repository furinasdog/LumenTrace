#ifndef LT_HELD
#define LT_HELD
uniform int heldBlockLightValue,heldBlockLightValue2;
float ltHeldIntensity(){
    return float(max(heldBlockLightValue,heldBlockLightValue2))/15.0;
}
vec3 ltLampPosition(float held){
    float side=float(heldBlockLightValue-heldBlockLightValue2)/(15.0*held);
    vec3 offset=mat3(gbufferModelViewInverse)*vec3(0.225*side,-0.24,-0.13);
    return ltEye()+offset;
}
// A small area source attached to the view. The eye sees this surface,
// so a blocker near the outer edge of the lamp covers only a fraction
// of it. Fade coverage by the chord inside the blocker. A ray merely
// touching a voxel corner has zero weight on either side of the edge.
float ltHeldVisibility(vec3 p,vec3 plane,vec3 dir,float distanceToLamp){
    if(LT_HELD_SHADOW<=0.0 || distanceToLamp>=7.0)return 1.0;
    vec3 origin=ltVoxOrigin(p,plane);
    vec3 face;
    float t;
    uint word=ltVoxWalk(origin,dir,14,distanceToLamp,face,t);
    if(word==0u)return 1.0;
    vec3 inside=origin+dir*t;
    vec3 center=floor(inside-face*0.001)+0.5;
    vec3 toExit=0.5-sign(dir)*(inside-center);
    vec3 exitT=toExit/max(abs(dir),vec3(1e-5));
    float chord=min(distanceToLamp-t,min(exitT.x,min(exitT.y,exitT.z)));
    float fraction=t/distanceToLamp;
    float blocked=smoothstep(0.0,0.09+0.32*fraction,chord);
    uint kind=(word>>24u)&31u;
    if(kind==3u || kind==16u || kind==17u)blocked*=0.44;
    return 1.0-LT_HELD_SHADOW*blocked*(1.0-smoothstep(4.0,7.0,distanceToLamp));
}

#endif
