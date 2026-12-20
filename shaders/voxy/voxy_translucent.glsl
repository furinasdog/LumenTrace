layout(location=1) out float ltWaterRange;
layout(location=0) out vec4 ltVxLayer;
void voxy_emitFragment(VoxyFragmentParameters p){
    float day=smoothstep(-0.14,0.26,normalize(mat3(gbufferModelViewInverse)*sunPosition).y);
    vec3 pigment=p.sampledColour.rgb*p.tinting.rgb;
    bool water=p.customId==10010u;
    float a=water ? 0.0 : min(p.sampledColour.a,0.74);
    ltVxLayer=vec4(a*pigment*pigment*(0.075+day*(0.82-0.39*rainStrength)),a);
    // Preserve far water depth for the same wave and lighting code as terrain water.
    ltWaterRange=water?min(32000.0,1.0/max(gl_FragCoord.w,0.00002)):0.0;
}
