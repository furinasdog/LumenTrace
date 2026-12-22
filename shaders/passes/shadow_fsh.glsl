uniform sampler2D gtexture;
in vec2 ltTex;
flat in int ltId;
/* RENDERTARGETS: 0 */
layout(location=0) out vec4 tint;
void main(){
    if(ltId==14||ltId==10||ltId==9||texture(gtexture,ltTex).a<0.25)discard;
    tint=vec4(1.0);
}
