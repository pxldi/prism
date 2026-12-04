#version 440

// The dots of the "Galaxy" visualizer; galaxy.vert places them. Cells of
// the mesh between two dots are thrown away, and so are the dots on the
// other side of the cover from this pass. Output is additive (alpha 0), so
// dots that overlap in the arms add up.

layout(location = 0) in vec2 corner;
layout(location = 1) in vec2 index;
layout(location = 2) in vec4 tint;
layout(location = 3) in float size;
layout(location = 4) in float depth;
layout(location = 5) in float soft;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 center;
    float side;
    float ringRadius;
    float kind;
    float cols;
    float rows;
    float front;
    float spin;
    float flow;
    float travel;
    float age;
    float hit;
    float bass;
    float kick;
    float treble;
    float fadeX;
    vec4 color0;
    vec4 color1;
    vec4 color2;
    vec4 color3;
    vec4 color4;
    vec4 fine0;
    vec4 fine1;
    vec4 fine2;
    vec4 fine3;
    vec4 fine4;
    vec4 fine5;
    vec4 fine6;
    vec4 fine7;
};

void main()
{
    vec2 off = abs(fract(index + 0.5) - 0.5);
    if (max(off.x, off.y) > 0.02 || (depth > 0.0) != (front > 0.5) || length(corner) > 1.0)
        discard;
    float l = length(corner);
    float t;
    if (soft > 1.5) {
        // A sparkle: a bright core and four thin rays.
        vec2 a = abs(corner);
        t = exp(-l * l * 40.0) + 0.7 * (exp(-a.y * 30.0) * (1.0 - a.x) + exp(-a.x * 30.0) * (1.0 - a.y));
        t = min(t, 1.0);
    } else if (soft > 0.5) {
        t = exp(-4.0 * l * l) * (1.0 - l);
    } else {
        t = clamp((1.0 - l) * (size + 1.0), 0.0, 1.0);
    }
    fragColor = tint * t;
}
