#version 440

// The mesh backdrop: a wash of the main color and five soft blobs, composed
// in float and dithered before the 8-bit output, so the gradients show no
// bands. Qt's Shape radial gradients faceted visibly at this size.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec4 wash;      // rgb, alpha
    vec4 color0;
    vec4 color1;
    vec4 color2;
    vec4 color3;
    vec4 color4;
    vec4 blob0;     // center x, center y (px), radius (px), peak alpha
    vec4 blob1;
    vec4 blob2;
    vec4 blob3;
    vec4 blob4;
    float shade;    // 0..1, darkening towards the bottom for readable text
    float cornerRadius;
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

// Premultiplied "over".
vec4 over(vec4 dst, vec3 color, float a)
{
    return vec4(color * a + dst.rgb * (1.0 - a), a + dst.a * (1.0 - a));
}

vec4 addBlob(vec4 dst, vec2 p, vec4 blob, vec3 color)
{
    float d = length(p - blob.xy) / blob.z;
    // Close to the old stops (0.5 at the center, 0.12 at 70 %, 0 at the rim).
    float a = blob.w * exp(-3.0 * d * d) * (1.0 - smoothstep(0.85, 1.0, d));
    return over(dst, color, a);
}

void main()
{
    vec2 p = qt_TexCoord0 * size;
    vec4 c = vec4(wash.rgb * wash.a, wash.a);
    c = addBlob(c, p, blob0, color0.rgb);
    c = addBlob(c, p, blob1, color1.rgb);
    c = addBlob(c, p, blob2, color2.rgb);
    c = addBlob(c, p, blob3, color3.rgb);
    c = addBlob(c, p, blob4, color4.rgb);

    // Black laid over everything below, stronger towards the bottom (the
    // old 0 / 0.25 / 0.55 stops). Done here so it is dithered too.
    float y = qt_TexCoord0.y;
    float dark = shade * mix(mix(0.0, 0.25, smoothstep(0.0, 0.45, y)), 0.55, smoothstep(0.45, 1.0, y));
    c = vec4(c.rgb * (1.0 - dark), dark + c.a * (1.0 - dark));

    // One 8-bit step of noise, applied while still in float.
    float n = (hash(floor(p)) - 0.5) / 255.0;
    c.rgb = max(c.rgb + n * c.a, 0.0);

    float inside = 1.0 - smoothstep(-0.8, 0.8, roundBox(p - size * 0.5, size * 0.5, cornerRadius));
    fragColor = c * inside * qt_Opacity;
}
