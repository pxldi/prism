#version 440

// Light on the edge of a glass panel, drawn over the blurred backdrop.
// Output is premultiplied: color with zero alpha adds light, alpha without
// color darkens. Three modes:
//   1 grain   film grain over the panel and an inner glow in the accent color
//   2 prism   a thin spectral rim, as if the edge splits light
//   3 aurora  rim and inner glow in the cover's colors, running around the panel

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    float radius;
    float mode;
    vec4 accent;
    vec4 color0;
    vec4 color1;
    vec4 color2;
};

float roundBox(vec2 p, vec2 halfSize, float r)
{
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec3 hsv(float h, float s, float v)
{
    vec3 k = clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
    return v * mix(vec3(1.0), k, s);
}

float hash(vec2 p)
{
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Cyclic blend of the three cover colors around the panel.
vec3 aroundColor(float t)
{
    t = fract(t) * 3.0;
    if (t < 1.0) return mix(color0.rgb, color1.rgb, smoothstep(0.0, 1.0, t));
    if (t < 2.0) return mix(color1.rgb, color2.rgb, smoothstep(0.0, 1.0, t - 1.0));
    return mix(color2.rgb, color0.rgb, smoothstep(0.0, 1.0, t - 2.0));
}

void main()
{
    vec2 halfSize = size * 0.5;
    vec2 p = qt_TexCoord0 * size - halfSize;
    float d = roundBox(p, halfSize, radius); // < 0 inside
    float inside = 1.0 - smoothstep(-0.8, 0.8, d);

    vec2 e = vec2(1.0, 0.0);
    vec2 n = vec2(roundBox(p + e.xy, halfSize, radius) - roundBox(p - e.xy, halfSize, radius),
                  roundBox(p + e.yx, halfSize, radius) - roundBox(p - e.yx, halfSize, radius));
    n = n / max(length(n), 1e-4);
    // More light on edges that face the top of the window.
    float lit = 0.55 + 0.45 * dot(n, vec2(0.0, -1.0));

    float hairline = smoothstep(1.3, 0.0, abs(d + 0.8));
    // Position along the outline, 0..1, starting on the left.
    float around = atan(p.y, p.x) / 6.2831853 + 0.5;

    vec3 light = vec3(0.0);
    float dark = 0.0;

    if (mode < 1.5) {
        float g = hash(floor(qt_TexCoord0 * size)) - 0.5;
        light += vec3(max(g, 0.0) * 0.07);
        dark += max(-g, 0.0) * 0.07;
        light += accent.rgb * exp(d / 16.0) * 0.22;
        light += vec3(hairline * 0.16 * lit);
    } else if (mode < 2.5) {
        // Hue runs along the outline and shifts a little across the panel,
        // so long straight edges are not one flat color.
        float hue = fract(around * 1.5 + qt_TexCoord0.x * 0.35);
        vec3 spectrum = hsv(hue, 0.55, 1.0);
        light += spectrum * hairline * 0.55 * lit;
        light += spectrum * exp(d / 7.0) * 0.10 * lit;
        light += vec3(hairline * 0.06);
    } else {
        vec3 c = aroundColor(around + qt_TexCoord0.x * 0.15);
        light += c * hairline * 0.75 * lit;
        light += c * exp(d / 24.0) * 0.20;
    }

    fragColor = vec4(light, dark) * inside * qt_Opacity;
}
