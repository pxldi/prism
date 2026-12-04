#version 440

// The "Trap Nation" visualizer: a white shape around the round cover drawn
// from the bass alone, 30 Hz at the top to 160 Hz at the bottom, the same
// on both sides, as measured on the channel's videos. Rainbow layers behind
// it lag the white one, so thin colors trail wherever the shape falls back.
// White particles fly out of the center, faster on the bass.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 center;    // the cover's center, px
    float radius;   // the cover's radius, px
    float len;      // the spectrum's full height, px
    float flight;   // particle clock, runs faster on the bass
    float bass;
    vec4 fine0;     // 32 points of the bass, 30 to 160 Hz
    vec4 fine1;
    vec4 fine2;
    vec4 fine3;
    vec4 fine4;
    vec4 fine5;
    vec4 fine6;
    vec4 fine7;
    vec4 slow0;     // the same with a slow release
    vec4 slow1;
    vec4 slow2;
    vec4 slow3;
    vec4 slow4;
    vec4 slow5;
    vec4 slow6;
    vec4 slow7;
};

float fine[32];
float slow[32];

void unpack()
{
    vec4 f[8] = vec4[8](fine0, fine1, fine2, fine3, fine4, fine5, fine6, fine7);
    vec4 s[8] = vec4[8](slow0, slow1, slow2, slow3, slow4, slow5, slow6, slow7);
    for (int i = 0; i < 8; i++)
        for (int j = 0; j < 4; j++) {
            fine[i * 4 + j] = f[i][j];
            slow[i * 4 + j] = s[i][j];
        }
}

// Catmull-Rom through the bands, so the outline has no corners.
float curve(float u, bool lagged)
{
    int i = int(floor(u));
    float t = u - float(i);
    float p0 = lagged ? slow[clamp(i - 1, 0, 31)] : fine[clamp(i - 1, 0, 31)];
    float p1 = lagged ? slow[clamp(i, 0, 31)] : fine[clamp(i, 0, 31)];
    float p2 = lagged ? slow[clamp(i + 1, 0, 31)] : fine[clamp(i + 1, 0, 31)];
    float p3 = lagged ? slow[clamp(i + 2, 0, 31)] : fine[clamp(i + 2, 0, 31)];
    return max(0.0, 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
                           + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t));
}

float hash(vec2 p)
{
    p = fract(p * vec2(443.897, 441.423));
    p += dot(p, p.yx + 19.19);
    return fract((p.x + p.y) * p.x);
}

vec4 over(vec4 dst, vec3 color, float a)
{
    return vec4(color * a + dst.rgb * (1.0 - a), a + dst.a * (1.0 - a));
}

// Particles on three depths that come towards the viewer from the center.
float particles(vec2 d)
{
    float light = 0.0;
    for (int i = 0; i < 3; i++) {
        float z = fract(flight * 0.1 + float(i) / 3.0);
        float zoom = mix(2.6, 0.35, z);
        vec2 q = d / size.y * zoom * 9.0 + float(i) * 17.3;
        vec2 cell = floor(q);
        float h = hash(cell);
        if (h > 0.22)
            continue;
        vec2 spot = vec2(hash(cell + 3.1), hash(cell + 7.7)) * 0.8 + 0.1;
        // Size in px: they grow as they come closer.
        float dist = length(fract(q) - spot) / (zoom * 9.0) * size.y;
        float r = mix(0.6, 2.4, z) * (0.6 + h);
        float fade = smoothstep(0.0, 0.35, z) * (1.0 - smoothstep(0.8, 1.0, z));
        light += (1.0 - smoothstep(r - 0.7, r + 0.7, dist)) * fade * 0.8;
    }
    return light;
}

void main()
{
    unpack();
    vec2 p = qt_TexCoord0 * size;
    vec2 d = p - center;
    float r = length(d);
    // 0 at the top, pi at the bottom, the same on both sides.
    float a = acos(clamp(-d.y / max(r, 1e-3), -1.0, 1.0));
    float u = a / 3.14159265 * 31.0;
    // The channel's shape moves least at the bottom (its spread there is
    // two thirds of the sides'), which also keeps it off the title.
    float weight = mix(1.0, 0.6, smoothstep(0.55, 1.0, a / 3.14159265));
    float v = curve(u, false) * weight;
    float lag = curve(u, true) * weight;

    vec4 c = vec4(0.0);
    c = over(c, vec3(1.0), min(1.0, particles(d)));

    // Seven colors behind the white, red outermost and lagging most.
    vec3 rainbow[7] = vec3[7](vec3(1.0, 0.15, 0.25), vec3(1.0, 0.55, 0.1), vec3(1.0, 0.95, 0.2),
                              vec3(0.2, 1.0, 0.4), vec3(0.1, 0.85, 1.0), vec3(0.2, 0.35, 1.0),
                              vec3(0.55, 0.2, 1.0));
    float base = radius + radius * 0.05;
    for (int k = 0; k < 7; k++) {
        float f = float(7 - k) / 7.0;
        // On the channel the colors run a sixth past the white on a hit
        // and leave a thin fringe at rest.
        float rk = base + len * mix(v, max(v, lag), f) * (1.0 + 0.15 * f) + f * radius * 0.04;
        float mask = 1.0 - smoothstep(rk - 0.8, rk + 0.8, r);
        c = over(c, rainbow[k], mask * 0.95);
    }

    float rw = base + len * v;
    float white = 1.0 - smoothstep(rw - 0.8, rw + 0.8, r);
    // A soft white glow just outside the shape.
    float glow = r > rw ? exp(-(r - rw) / (6.0 + 10.0 * bass)) * 0.35 : 0.0;
    c = over(c, vec3(1.0), max(white, glow));

    fragColor = c * qt_Opacity;
}
