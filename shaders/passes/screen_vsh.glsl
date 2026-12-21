out vec2 ltUV;
#if defined LT_DEFERRED || defined LT_COMPOSITE
uniform mat4 gbufferPreviousProjection;
flat out vec3 ltPastOffset;
#endif
void main() {
    gl_Position = ftransform();
#if defined LT_DEFERRED || defined LT_COMPOSITE
    // Remove the previous bob translation once per full-screen vertex.
    vec4 centre=inverse(gbufferPreviousProjection)[2];
    ltPastOffset=abs(centre.w)>1e-7 ? centre.xyz/centre.w : vec3(0.0);
#endif
    ltUV = gl_MultiTexCoord0.xy;
}
