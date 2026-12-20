out vec2 ltUV;
void main() {
    gl_Position = ftransform();
    ltUV = gl_MultiTexCoord0.xy;
}
