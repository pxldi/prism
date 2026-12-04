#version 440

// Galaxy's dots plus a blur of them, added as light. Both carry no alpha,
// so the result adds to the stage below.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float gain;
};

layout(binding = 1) uniform sampler2D dots;
layout(binding = 2) uniform sampler2D glow;

void main()
{
    fragColor = (texture(dots, qt_TexCoord0) + gain * texture(glow, qt_TexCoord0)) * qt_Opacity;
}
