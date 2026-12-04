#version 440

// The default visualizer: a disc of dots that winds in three arms around
// the cover, and a ring at its edge, a tube of dots that swells where the
// spectrum is loud. The disc is tilted away from the viewer and rolled a
// little, so its near half passes in front of the cover. The bass lifts the
// disc, each kick sends a ripple out through it into the ring, and the
// colors are the cover's.
//
// Each dot is a cell of a GridMesh, as in ncs.vert: vertex (i, j) is corner
// (i % 2, j % 2) of dot (i / 2, j / 2), and galaxy.frag throws away the cells
// between two dots. One mesh holds the disc (kind 0), another the ring
// (kind 1), a third the stars around it all (kind 2). Visualizer.qml draws the dots behind the cover, and Main.qml
// draws the ones in front of it over the cover (front 1).

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 corner;
layout(location = 1) out vec2 index;
layout(location = 2) out vec4 tint;   // premultiplied
layout(location = 3) out float size;  // dot radius, px
layout(location = 4) out float depth; // > 0 in front of the cover
layout(location = 5) out float soft;  // 0: a sharp dot, 1: a soft cloud, 2: a sparkle

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 center;      // the cover's center, px
    float side;       // half the cover's side, px
    float ringRadius; // px
    float kind;       // 0 the disc, 1 the ring
    float cols;       // dots across the mesh
    float rows;       // dots down the mesh
    float front;      // 1: draw the dots in front of the cover, 0: behind it
    float spin;       // turns the disc; runs faster while the music is loud
    float flow;       // rolls the ring's tube and makes the dots twinkle
    float travel;     // how far the stars around have flown
    float age;        // seconds since the last kick
    float hit;        // how hard it hit, 0..1
    float bass;       // the bass's loudest point, 0..1; reacts within 16 ms
    float kick;       // 1 on a kick, falling over 120 ms
    float treble;     // 0..1
    float fadeX;      // x where the side panel starts; dots dim under it
    vec4 color0;      // the cover's colors, made light
    vec4 color1;
    vec4 color2;
    vec4 color3;
    vec4 color4;
    vec4 fine0;       // 32 bands, 100 Hz to 8 kHz
    vec4 fine1;
    vec4 fine2;
    vec4 fine3;
    vec4 fine4;
    vec4 fine5;
    vec4 fine6;
    vec4 fine7;
};

out gl_PerVertex { vec4 gl_Position; };

const float TAU = 6.28318531;
// Tilted enough that the arms still read as spirals; the disc's near half
// crosses the bottom of the cover, rolled so it crosses at a slant.
const float TILT = 1.02;
const float ROLL = -0.2;

float spectrum(float u)
{
    vec4 f[8] = vec4[8](fine0, fine1, fine2, fine3, fine4, fine5, fine6, fine7);
    float x = clamp(u, 0.0, 1.0) * 31.0;
    int i = int(floor(x));
    int j = min(i + 1, 31);
    return mix(f[i / 4][i % 4], f[j / 4][j % 4], x - float(i));
}

// The cover's colors in a loop, x from 0 to 5.
vec3 palette(float x)
{
    vec3 c[5] = vec3[5](color0.rgb, color1.rgb, color2.rgb, color3.rgb, color4.rgb);
    float m = mod(x, 5.0);
    int i = int(floor(m));
    return mix(c[i], c[(i + 1) % 5], smoothstep(0.0, 1.0, m - float(i)));
}

void main()
{
    vec2 v = floor(qt_MultiTexCoord0 * vec2(2.0 * cols - 1.0, 2.0 * rows - 1.0) + 0.5);
    vec2 id = floor(v * 0.5);
    corner = mod(v, 2.0) * 2.0 - 1.0;
    index = id;

    // The draft this follows was drawn with a ring of 306 px.
    float scale = ringRadius / 306.0;
    vec3 p;
    float light;
    float radius;
    vec3 color;
    float white;
    soft = 0.0;
    if (kind < 0.5) {
        // Golden-ratio steps spread the dots evenly from the cover out to
        // the ring; every third one joins the same arm.
        float n = id.y * cols + id.x;
        float radial = sqrt(fract(n * 0.61803398875));
        float r = side * 1.05 + (ringRadius * 1.02 - side * 1.05) * radial;
        float arm = mod(n, 3.0);
        // What the dot is: a bright star (3 %), a soft cloud of gas along
        // an arm (10 %), or a dot of an arm.
        float kindOf = fract(n * 0.0331);
        float star = step(kindOf, 0.03);
        float cloud = step(0.03, kindOf) * step(kindOf, 0.13);
        // Log spirals, about 20 degrees open; dots stray further from their
        // arm outside, clouds furthest.
        float stray = (fract(n * 79.19) - 0.5) * (0.3 + 0.5 * radial + 0.4 * cloud);
        float angle = arm / 3.0 * TAU + log(r / side) * 2.6 - spin * (1.8 - radial) + stray;
        float s = spectrum(radial);
        float t = age * 2.6 - radial;
        float ripple = hit * exp(-t * t / 0.012) * max(0.0, 1.0 - age * 1.2);
        float lift = ((bass * 30.0 + 22.0 * ripple) * pow(1.0 - radial, 1.5) + s * 8.0 * radial) * scale;
        float k = min(1.0, s + ripple);
        p = vec3(cos(angle) * r, sin(angle) * r, lift);
        // The inner edge burns brightest, and the side turning towards the
        // viewer is brighter than the side turning away.
        light = (0.14 + 0.4 * pow(1.0 - radial, 2.0) + 0.5 * k) * (1.0 + 0.3 * cos(angle));
        light *= 0.7 + 0.3 * sin(flow * 5.0 + n * 2.39);
        // A kick's wave swells the dots it passes and burns them white.
        radius = 0.8 + 0.5 * k + 0.8 * ripple;
        color = palette(arm + radial * 1.5);
        white = 0.35 * k + 0.5 * ripple;
        if (star > 0.5) {
            radius *= 2.2;
            light *= 1.8;
            white += 0.45;
        } else if (cloud > 0.5) {
            soft = 1.0;
            radius = (9.0 + 9.0 * fract(n * 3.71)) * (1.0 + 0.3 * k);
            light = 0.07 + 0.12 * k;
            white = 0.0;
        }
    } else if (kind > 1.5) {
        // The stars around: each flies out from behind the cover towards
        // the edges, growing as it comes nearer, and starts again from the
        // middle. Their paths fill the stage, not the disc's plane, so they
        // skip the tilt below.
        float n = id.y * cols + id.x;
        float h1 = fract(n * 0.7548776662);
        float h2 = fract(n * 0.5698402910);
        float h3 = fract(sin(n * 12.9898) * 43758.5453);
        float h4 = fract(sin(n * 78.233) * 12543.1234);
        float f = fract(h2 + travel * (0.4 + 0.6 * h3));
        float angle = h1 * TAU - spin * 0.05;
        float r = side * 1.1 + ringRadius * 1.9 * f * f;
        vec2 q = vec2(cos(angle), sin(angle) * 0.75) * r;
        // Most stars are specks; one in fifteen is big, and the biggest
        // sparkle.
        float big = pow(h4, 6.0);
        size = (0.6 + 2.2 * big) * (0.5 + f) * sqrt(max(1.0, scale));
        light = (0.25 + 0.75 * big) * smoothstep(0.0, 0.2, f) * (1.0 - smoothstep(0.8, 1.0, f));
        light *= 0.55 + 0.45 * sin(flow * (1.5 + 3.0 * h3) + n);
        // The treble makes them flare.
        light *= 0.6 + 1.2 * treble;
        size *= 1.0 + 0.5 * treble * big;
        soft = big > 0.35 ? 2.0 : 0.0;
        if (soft > 1.5)
            size *= 4.0;
        color = mix(vec3(1.0), palette(h1 * 5.0), 0.25 + 0.4 * h2);
        depth = -1.0;
        vec2 pos = center + q;
        light *= mix(1.0, 0.25, smoothstep(fadeX - 80.0, fadeX + 80.0, pos.x));
        tint = vec4(color * light, 0.0) * qt_Opacity;
        gl_Position = qt_Matrix * vec4(pos + corner * (size + 1.0), 0.0, 1.0);
        return;
    } else {
        // The tube: its cross-section rolls with the music, and the
        // spectrum runs from the bass at one side to the treble at the other.
        float u = id.x / cols * TAU;
        float s = spectrum(abs(sin((u + spin * 0.4) * 0.5)));
        float t = age * 2.6 - 1.0;
        float ripple = hit * exp(-t * t / 0.012) * max(0.0, 1.0 - age * 1.2);
        float tube = (5.0 + 40.0 * s + 18.0 * ripple) * scale;
        float w = id.y / rows * TAU + flow * 1.5 + id.x * 0.06;
        float r = ringRadius + cos(w) * tube;
        p = vec3(cos(u) * r, sin(u) * r, sin(w) * tube);
        light = (0.25 + 0.6 * s + ripple) * (1.0 + 0.3 * cos(u));
        // The side of the tube that faces the viewer is lit and the far side
        // dim, so it reads as a tube and not as a net of crossing lines.
        float facing = cos(w) * sin(u) * sin(TILT) + sin(w) * cos(TILT);
        light *= 0.35 + 0.65 * max(0.0, facing);
        radius = 1.0 + 0.6 * s + 0.6 * ripple;
        // The cover's colors run once around the ring and drift with it.
        color = palette(u / TAU * 5.0 + spin * 0.3);
        white = 0.1 + 0.4 * s + 0.5 * ripple;
    }

    float y = p.y * cos(TILT) - p.z * sin(TILT);
    depth = p.y * sin(TILT) + p.z * cos(TILT);
    // Dots nearer the viewer are a little bigger; those behind the cover
    // are dimmer.
    radius *= 1.0 + 0.25 * clamp(depth / ringRadius, -1.0, 1.0);
    if (depth < 0.0) {
        radius *= 0.85;
        light *= 0.7;
    }
    // A square dot of the draft's half-side r covers as much as a round one
    // of 1.13 r; bigger stages get somewhat bigger dots.
    size = radius * 1.13 * sqrt(max(1.0, scale));

    // The whole galaxy swells with the bass and jumps on a kick, and its
    // light pumps with the bass.
    vec2 q = vec2(p.x, y) * (1.0 + 0.06 * bass + 0.05 * kick);
    light *= 0.6 + 0.8 * bass;
    vec2 pos = center + vec2(q.x * cos(ROLL) - q.y * sin(ROLL), q.x * sin(ROLL) + q.y * cos(ROLL));
    light *= mix(1.0, 0.25, smoothstep(fadeX - 80.0, fadeX + 80.0, pos.x));
    tint = vec4(mix(color, vec3(1.0), clamp(white, 0.0, 1.0)) * min(light, 1.2), 0.0) * qt_Opacity;

    gl_Position = qt_Matrix * vec4(pos + corner * (size + 1.0), 0.0, 1.0);
}
