#version 440

// The core of Galaxy: a soft glow behind the cover in the disc's plane,
// so the cover sits in the light of the galaxy's heart. The bass makes it
// breathe. Additive (alpha 0).

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 center;    // px
    vec2 radii;     // the glow's ellipse, px
    float roll;     // the disc's roll, as in galaxy.vert
    float strength;
    vec4 color;
};

void main()
{
    vec2 d = qt_TexCoord0 * size - center;
    d = vec2(d.x * cos(roll) + d.y * sin(roll), -d.x * sin(roll) + d.y * cos(roll));
    float q = length(d / radii);
    fragColor = vec4(color.rgb * strength * exp(-2.5 * q * q), 0.0) * qt_Opacity;
}
