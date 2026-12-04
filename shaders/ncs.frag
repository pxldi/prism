#version 440

// The dots of the "NCS" visualizer; ncs.vert places them. Cells of the mesh
// that lie between two dots have an index between two whole numbers there
// and are thrown away.

layout(location = 0) in vec2 corner;
layout(location = 1) in vec2 index;
layout(location = 2) in float rim;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 center;
    float extent;
    float firstRow;
    float noiseOffset;
    float amplitude;
    float seed;
    float sphereRadius;
    float feather;
    vec4 color;
};

void main()
{
    vec2 off = abs(fract(index + 0.5) - 0.5);
    if (max(off.x, off.y) > 0.02)
        discard;
    float radius = 0.9 / 322.0 * extent;
    float t = clamp((1.0 - length(corner)) * (radius + 1.0), 0.0, 1.0);
    // The ring burns white, as on the channel; the lines inside keep a
    // little of the song's color.
    fragColor = vec4(mix(color.rgb, vec3(1.0), 0.9 * rim), 1.0) * t * qt_Opacity;
}
