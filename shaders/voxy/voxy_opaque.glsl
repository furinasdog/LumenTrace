layout(location=0) out vec4 ltVxColor;
layout(location=1) out vec4 ltVxNormal;
layout(location=2) out vec4 ltVxRange;
void voxy_emitFragment(VoxyFragmentParameters p){
    uint side=p.face>>1u;
    vec2 uvn=side==0u ? vec2(0.5,float(p.face&1u)) : side==1u ?
        (p.face%2u==1u ? vec2(0.5) : vec2(1.0)) : vec2(float(p.face&1u),0.5);
    uint matId=p.customId>=10001u && p.customId<=10019u ? p.customId-10000u:1u;
    vec3 rgb=p.sampledColour.rgb*p.tinting.rgb;
    ltVxColor=vec4(rgb,float(matId+32u)/255.0);
    ltVxNormal=vec4(uvn,p.lightMap);
    // Reciprocal clip w gives view depth without a far-plane uniform.
    float z=gl_FragCoord.w;
    ltVxRange=vec4(1.0/max(abs(z),0.00001),0.87,0.0,-1.0);
}
