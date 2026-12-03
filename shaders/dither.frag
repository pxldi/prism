#version 440

// Grain of about two 8-bit steps over the whole window. The large, smooth
// gradients of the backdrop band visibly in 8 bits per channel; the noise
// breaks the steps up so the eye no longer sees them.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    float amount; // in 8-bit steps
};

float hash(vec2 p)
{
    p = fract(p * vec2(443.897, 441.423));
    p += dot(p, p.yx + 19.19);
    return fract((p.x + p.y) * p.x);
}

void main()
{
    float n = hash(floor(qt_TexCoord0 * size)) - 0.5;
    float a = n * 2.0 * amount / 255.0;
    // Premultiplied: color with zero alpha brightens, alpha alone darkens.
    fragColor = vec4(vec3(max(a, 0.0)), max(-a, 0.0)) * qt_Opacity;
}
