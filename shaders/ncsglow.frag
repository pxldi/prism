#version 440

// The NCS orb with its glow: the sharp dots, plus a tight and a wide blur of
// them added as light in the glow color. The glow adds to whatever lies
// below, inside the ring as well as outside, so the ring itself shines.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 color; // the glow's color
};

layout(binding = 1) uniform sampler2D dots;
layout(binding = 2) uniform sampler2D tight;
layout(binding = 3) uniform sampler2D wide;

void main()
{
    vec4 d = texture(dots, qt_TexCoord0);
    float g = 1.1 * texture(tight, qt_TexCoord0).a + 0.9 * texture(wide, qt_TexCoord0).a;
    fragColor = (d + vec4(color.rgb * min(g, 1.2), 0.0)) * qt_Opacity;
}
