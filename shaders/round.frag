#version 440

// An image with rounded corners and an anti-aliased edge. MultiEffect's
// mask cuts at a threshold, which left the corners jagged.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;      // item size in px
    float radius;
    float pixel;    // one device pixel in item px, for the edge's softness
};

layout(binding = 1) uniform sampler2D source;

float roundBox(vec2 p, vec2 halfSize, float r)
{
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main()
{
    vec2 p = qt_TexCoord0 * size;
    float d = roundBox(p - size * 0.5, size * 0.5, radius);
    float inside = 1.0 - smoothstep(-pixel * 0.5, pixel * 0.5, d);
    fragColor = texture(source, qt_TexCoord0) * inside * qt_Opacity;
}
