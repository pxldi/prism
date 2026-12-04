#version 440

// One direction of a Gaussian blur, 25 taps (see qml/Blur.qml).

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 delta;  // from one tap to the next, in texture coordinates
    float sigma; // in taps
};

layout(binding = 1) uniform sampler2D source;

void main()
{
    vec4 sum = vec4(0.0);
    float total = 0.0;
    for (int i = -12; i <= 12; i++) {
        float x = float(i);
        float w = exp(-x * x / (2.0 * sigma * sigma));
        sum += texture(source, qt_TexCoord0 + delta * x) * w;
        total += w;
    }
    fragColor = sum / total * qt_Opacity;
}
