#version 440

// A glass panel's view of the shared blurred backdrop: reads the panel's own
// patch out of one window-sized blurred texture and cuts the rounded shape.
// All panels share that texture, so the scene is captured and blurred once
// per frame instead of once per panel.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;        // panel size in px
    vec2 offset;      // panel position in the blurred texture's item, px
    vec2 sourceSize;  // size of the blurred texture's item, px
    float radius;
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
    vec4 c = texture(source, (offset + p) / sourceSize);
    float d = roundBox(p - size * 0.5, size * 0.5, radius);
    fragColor = c * (1.0 - smoothstep(-0.8, 0.8, d)) * qt_Opacity;
}
