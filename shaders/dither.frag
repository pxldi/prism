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
    float radius; // window corners, left clear
};

float roundBox(vec2 p, vec2 halfSize, float r)
{
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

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
    vec2 p = qt_TexCoord0 * size;
    float inside = 1.0 - smoothstep(-0.8, 0.8, roundBox(p - size * 0.5, size * 0.5, radius));
    fragColor = vec4(vec3(max(a, 0.0)), max(-a, 0.0)) * inside * qt_Opacity;
}
