#version 440

// Liquid glass for a rounded panel over the shared scene textures. The
// panel acts like a thick curved lens: everything behind it is magnified,
// and bent further toward the center the closer it is to the rim, where the
// colors also split a little. The middle shows the scene almost sharp, the
// rim more blurred. Light catches the rim at the top left and, weaker, at
// the bottom right.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;        // panel size in px
    vec2 offset;      // panel position in the scene textures' item, px
    vec2 sourceSize;  // size of that item, px
    float radius;     // corner radius in px
    float bezel;      // how far in from the rim the bending reaches, px
    float strength;   // largest bend at the rim, px
    float magnify;    // overall magnification, 1 = none
    float sharpness;  // 0 = blurred scene only, 1 = sharp scene in the middle
    float highlight;  // 0..1
    float edgeFrost;  // detail strength from which the glass frosts over; 0 = off
};

layout(binding = 1) uniform sampler2D sharp;
layout(binding = 2) uniform sampler2D blurred;

float roundBox(vec2 p, vec2 halfSize, float r)
{
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec4 scene(vec2 p, vec2 split, float sharpMix)
{
    vec2 uv = p / sourceSize;
    vec2 s = split / sourceSize;
    vec4 a = texture(sharp, uv);
    a.r = texture(sharp, uv - s).r;
    a.b = texture(sharp, uv + s).b;
    vec4 b = texture(blurred, uv);
    b.r = texture(blurred, uv - s).r;
    b.b = texture(blurred, uv + s).b;
    // Fine detail such as text differs most from its blurred copy; there
    // the glass frosts over, so text behind does not fight the controls on
    // it. Smooth areas (cover colors) stay clear and show the bend.
    float detail = edgeFrost > 0.0 ? smoothstep(edgeFrost * 0.25, edgeFrost, length(a.rgb - b.rgb)) : 0.0;
    return mix(b, a, sharpMix * (1.0 - detail));
}

void main()
{
    vec2 halfSize = size * 0.5;
    vec2 p = qt_TexCoord0 * size - halfSize;
    float d = roundBox(p, halfSize, radius); // < 0 inside

    vec2 e = vec2(1.0, 0.0);
    vec2 n = vec2(roundBox(p + e.xy, halfSize, radius) - roundBox(p - e.xy, halfSize, radius),
                  roundBox(p + e.yx, halfSize, radius) - roundBox(p - e.yx, halfSize, radius));
    n = n / max(length(n), 1e-4);

    // 0 deep inside, 1 at the rim; squared, so the bend grows toward it.
    float t = clamp(1.0 + d / bezel, 0.0, 1.0);
    float bend = t * t * strength;
    vec2 q = p / magnify - n * bend;

    vec4 c = scene(offset + halfSize + q, n * t * t * 2.2, sharpness * (1.0 - 0.7 * t * t));

    // In a translucent window the scene copy is partly see-through. The
    // glass must not be: the page behind would show through it sharp and
    // unbent. Where the copy is see-through, a dark glass base fills in.
    c.rgb += vec3(0.07, 0.07, 0.10) * (1.0 - c.a);
    c.a = 1.0;

    // Glass lifts what it shows a little: brighter, a touch more color.
    float grey = dot(c.rgb, vec3(0.299, 0.587, 0.114));
    c.rgb = mix(vec3(grey), c.rgb, 1.18) * 1.05 + 0.035 * c.a;

    // Over bright content (a white cover) the glass dims that spot, so the
    // white text and icons on it keep their contrast. A soft knee: below it
    // nothing changes, above it brightness grows a seventh as fast, so
    // white ends up at about 45%.
    float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
    float knee = 0.36 * max(c.a, 0.001);
    if (lum > knee)
        c.rgb *= (knee + (lum - knee) * 0.15) / lum;

    // Highlights from lens.frag: the rim lit from the top left, weaker at
    // the bottom right, and a hairline just inside the edge.
    float rim = smoothstep(min(bezel, 14.0), 0.0, -d);
    vec2 light = normalize(vec2(-0.55, -0.85));
    float spec = pow(max(dot(n, light), 0.0), 2.5) * rim * highlight * 0.5
               + pow(max(dot(n, -light), 0.0), 3.0) * rim * highlight * 0.22;
    float line = smoothstep(1.4, 0.0, abs(d + 0.9)) * 0.22 * highlight;
    c.rgb += vec3(spec + line) * c.a;

    float inside = 1.0 - smoothstep(-0.8, 0.8, d); // anti-aliased edge
    fragColor = c * inside * qt_Opacity;
}
