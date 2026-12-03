#version 440

// Liquid-glass rim for a rounded rectangle: near the edge the blurred
// backdrop is sampled from further inside, so it bends like light through a
// thick lens, with a slight color split and a highlight lit from the top left.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;        // item size in px
    float radius;     // corner radius in px
    float bezel;      // width of the bending rim in px
    float strength;   // largest displacement in px, reached at the edge
    float highlight;  // 0..1
};

layout(binding = 1) uniform sampler2D source;

float roundBox(vec2 p, vec2 halfSize, float r)
{
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main()
{
    vec2 halfSize = size * 0.5;
    vec2 p = qt_TexCoord0 * size - halfSize;
    float d = roundBox(p, halfSize, radius); // < 0 inside

    // Outward normal from the distance field.
    vec2 e = vec2(1.0, 0.0);
    vec2 n = vec2(roundBox(p + e.xy, halfSize, radius) - roundBox(p - e.xy, halfSize, radius),
                  roundBox(p + e.yx, halfSize, radius) - roundBox(p - e.yx, halfSize, radius));
    n = n / max(length(n), 1e-4);

    // 0 in the flat middle, 1 at the edge; squared so the bend starts soft.
    float t = clamp(1.0 + d / bezel, 0.0, 1.0);
    float bend = t * t * strength;
    vec2 uv = (p - n * bend + halfSize) / size;

    vec2 split = n * (t * t * 1.6) / size;
    vec4 c = texture(source, uv);
    c.r = texture(source, uv - split).r;
    c.b = texture(source, uv + split).b;

    // Highlights: strong on the top-left rim, weak on the bottom right.
    float rim = smoothstep(bezel * 0.8, 0.0, -d);
    vec2 light = normalize(vec2(-0.55, -0.85));
    float spec = pow(max(dot(n, light), 0.0), 2.5) * rim * highlight * 0.45
               + pow(max(dot(n, -light), 0.0), 3.0) * rim * highlight * 0.12;
    // A hairline just inside the edge.
    float line = smoothstep(1.4, 0.0, abs(d + 0.9)) * 0.18 * highlight;

    c.rgb += vec3(spec + line) * c.a + vec3(spec + line) * (1.0 - c.a) * 0.6;
    c.a = max(c.a, spec + line);

    float inside = 1.0 - smoothstep(-0.8, 0.8, d); // anti-aliased edge
    fragColor = c * inside * qt_Opacity;
}
