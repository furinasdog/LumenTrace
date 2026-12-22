#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
#include "/lib/vox/trace.glsl"
#include "/lib/vox/points.glsl"

layout(local_size_x=4,local_size_y=4,local_size_z=4) in;
const ivec3 workGroups=ivec3(12,8,12);

// Compute once per exposed surface. Neighbour reads are restricted to the
// previous frame, so work groups never depend on each other's execution order.
void main(){
    ivec3 c=ivec3(gl_GlobalInvocationID);
    ivec3 cell=c+ltFieldOffset;
    uint word=texelFetch(ltVoxelSampler,cell,0).r;
    imageStore(ltFieldImage,ltFieldAddress(c,6,0),uvec4(word));
    if(word==0u || ltFlameCell(word)){
        for(int f=0;f<6;f++)imageStore(ltFieldImage,ltFieldAddress(c,f,0),uvec4(0));
        return;
    }
    ivec3 delta=ivec3(floor(cameraPosition)-floor(previousCameraPosition));
    ivec3 past=c+delta;
    bool history=frameCounter>1 && ltInField(past) && all(lessThan(abs(delta),ivec3(8)));
    if(history)history=word==ltFieldRead(past,6,1);
    vec3 sun=ltSolar();
    float day=ltDay(sun), rain=ltRain();
    vec3 albedo=ltVoxAlbedo(word);
    uint kind=(word>>24u)&31u;
    float sky=float((word>>20u)&15u)/15.0;
    float block=float((word>>16u)&15u)/15.0;
    vec3 center=vec3(c-ltFieldSize/2)+0.5-fract(cameraPosition);
    for(int f=0;f<6;f++){
        vec3 n=ltFaceNormal(f);
        ivec3 addr=ltFieldAddress(c,f,0);
        uint neighbour=texelFetch(ltVoxelSampler,cell+ivec3(n),0).r;
        uint other=(neighbour>>24u)&31u;
        if(neighbour!=0u && other<11u && kind<11u){
            imageStore(ltFieldImage,addr,uvec4(0));
            continue;
        }
        vec3 surface=center+0.5*n;
        float visibility=1.0;
#ifndef LT_NETHER
        if(dot(n,sun)>0.0 && day>0.0 && rain<0.99)
            visibility=ltVisible(surface,n,sky);
#endif
        float share=0.0;
        vec3 point=vec3(0.0);
        bool emissive=ltPointEmitter(kind) || kind==13u || kind==19u;
        if(LT_POINT_LIGHTS>0.0 && !emissive)
            point=ltPointLight(surface,n,block,day,sky,share);
        vec3 direct=ltVoxLit(word,n,sun,day,rain,visibility,share)+albedo*point;
        vec3 bounce=vec3(0.0);
        if(history && LT_INDIRECT>0.0 && !emissive){
            // Trace one bounded secondary gather. A world-anchored azimuth
            // avoids aligned sampling bands when the grid follows the camera.
            vec3 world=vec3(c)+floor(cameraPosition);
            float phase=fract(dot(mod(world,256.0),vec3(0.118,0.476,0.291))+
                              0.381966*float(frameCounter&63));
            float a=6.2831853*phase;
            vec3 t=ltFaceNormal((f+2)%6);
            vec3 dir=n*0.7071068+(t*cos(a)+cross(n,t)*sin(a))*0.7071068;
            vec3 origin=ltVoxOrigin(surface,n), hitNormal;
            float dist;
            uint hit=ltVoxWalk(origin,dir,10,5.0,hitNormal,dist);
            if(hit!=0u){
                ivec3 h=ivec3(floor(origin+dir*dist-hitNormal*0.004))-ltFieldOffset+delta;
                if(ltInField(h) && ltFieldRead(h,6,1)==hit){
                    vec3 incoming=ltUnpackFlux(ltFieldRead(h,ltFaceId(hitNormal),1));
                    bounce=0.50*albedo*min(incoming,vec3(0.95))*(1.0-smoothstep(2.5,5.0,dist));
                }
            }
            uint saved=ltFieldRead(past,f,1);
            if(saved!=0u){
                vec3 previous=clamp(ltUnpackFlux(saved)-direct,vec3(0.0),0.48*albedo);
                bounce=mix(bounce,previous,0.79);
            }
        }
        imageStore(ltFieldImage,addr,uvec4(ltPackFlux(direct+bounce)));
    }
}
