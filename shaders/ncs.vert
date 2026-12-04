#version 440

// The "NCS" visualizer, after the NCS orb of spicetify-visualizer
// (https://github.com/Konsl/spicetify-visualizer, MIT License,
// Copyright (c) 2026 Konsl). A grid of 322 × 322 dots flows with fractal
// noise; every dot is then pushed onto a sphere that grows with the music,
// so most of them pile up into the ring.
//
// A ShaderEffect cannot draw instances, so each dot is a cell of a
// GridMesh: vertex (i, j) is corner (i % 2, j % 2) of dot (i / 2, j / 2).
// The cells between two dots stretch from one to the next; ncs.frag throws
// them away. One mesh holds ROWS rows of dots, to stay under the 65536
// vertices a mesh may index, and Visualizer.qml stacks seven of them.
//
// The noise is Stefan Gustavson's classic Perlin noise ("noise3D",
// https://github.com/stegu/webgl-noise, MIT License, Copyright (C) 2011
// Ashima Arts and Stefan Gustavson): it needs no integer operations, which
// the GLSL ES 1.00 build of this shader does not have.

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 corner;
layout(location = 1) out vec2 index;
layout(location = 2) out float rim;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 center;        // the orb's center, px
    float extent;       // half the orb's box, px; the sphere is at most 0.9 of it
    float firstRow;     // the first row of dots in this mesh
    float noiseOffset;  // runs faster while the music is loud
    float amplitude;    // loudness, 0..1
    float seed;         // per song, so every song flows its own way
    float sphereRadius; // fraction of extent
    float feather;      // depth of the band pushed onto the rim, fraction of extent
    vec4 color;
};

out gl_PerVertex { vec4 gl_Position; };

const float COUNT = 322.0;
const float ROWS = 46.0;
const float SPACING = 0.9;
const float NOISE_FREQUENCY = 4.0;
const float NOISE_AMPLITUDE = 0.32 * 0.9;
const float FRACTAL_BOUNDING = 1.0 / 1.75;

vec4 mod289(vec4 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec3 mod289(vec3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec4 permute(vec4 x) { return mod289(((x * 34.0) + 10.0) * x); }
vec4 taylorInvSqrt(vec4 r) { return 1.79284291400159 - 0.85373472095314 * r; }
vec3 fade(vec3 t) { return t * t * t * (t * (t * 6.0 - 15.0) + 10.0); }

float cnoise(vec3 P)
{
    vec3 Pi0 = floor(P);
    vec3 Pi1 = Pi0 + vec3(1.0);
    Pi0 = mod289(Pi0);
    Pi1 = mod289(Pi1);
    vec3 Pf0 = fract(P);
    vec3 Pf1 = Pf0 - vec3(1.0);
    vec4 ix = vec4(Pi0.x, Pi1.x, Pi0.x, Pi1.x);
    vec4 iy = vec4(Pi0.yy, Pi1.yy);
    vec4 iz0 = Pi0.zzzz;
    vec4 iz1 = Pi1.zzzz;

    vec4 ixy = permute(permute(ix) + iy);
    vec4 ixy0 = permute(ixy + iz0);
    vec4 ixy1 = permute(ixy + iz1);

    vec4 gx0 = ixy0 * (1.0 / 7.0);
    vec4 gy0 = fract(floor(gx0) * (1.0 / 7.0)) - 0.5;
    gx0 = fract(gx0);
    vec4 gz0 = vec4(0.5) - abs(gx0) - abs(gy0);
    vec4 sz0 = step(gz0, vec4(0.0));
    gx0 -= sz0 * (step(0.0, gx0) - 0.5);
    gy0 -= sz0 * (step(0.0, gy0) - 0.5);

    vec4 gx1 = ixy1 * (1.0 / 7.0);
    vec4 gy1 = fract(floor(gx1) * (1.0 / 7.0)) - 0.5;
    gx1 = fract(gx1);
    vec4 gz1 = vec4(0.5) - abs(gx1) - abs(gy1);
    vec4 sz1 = step(gz1, vec4(0.0));
    gx1 -= sz1 * (step(0.0, gx1) - 0.5);
    gy1 -= sz1 * (step(0.0, gy1) - 0.5);

    vec3 g000 = vec3(gx0.x, gy0.x, gz0.x);
    vec3 g100 = vec3(gx0.y, gy0.y, gz0.y);
    vec3 g010 = vec3(gx0.z, gy0.z, gz0.z);
    vec3 g110 = vec3(gx0.w, gy0.w, gz0.w);
    vec3 g001 = vec3(gx1.x, gy1.x, gz1.x);
    vec3 g101 = vec3(gx1.y, gy1.y, gz1.y);
    vec3 g011 = vec3(gx1.z, gy1.z, gz1.z);
    vec3 g111 = vec3(gx1.w, gy1.w, gz1.w);

    vec4 norm0 = taylorInvSqrt(vec4(dot(g000, g000), dot(g010, g010), dot(g100, g100), dot(g110, g110)));
    g000 *= norm0.x;
    g010 *= norm0.y;
    g100 *= norm0.z;
    g110 *= norm0.w;
    vec4 norm1 = taylorInvSqrt(vec4(dot(g001, g001), dot(g011, g011), dot(g101, g101), dot(g111, g111)));
    g001 *= norm1.x;
    g011 *= norm1.y;
    g101 *= norm1.z;
    g111 *= norm1.w;

    float n000 = dot(g000, Pf0);
    float n100 = dot(g100, vec3(Pf1.x, Pf0.yz));
    float n010 = dot(g010, vec3(Pf0.x, Pf1.y, Pf0.z));
    float n110 = dot(g110, vec3(Pf1.xy, Pf0.z));
    float n001 = dot(g001, vec3(Pf0.xy, Pf1.z));
    float n101 = dot(g101, vec3(Pf1.x, Pf0.y, Pf1.z));
    float n011 = dot(g011, vec3(Pf0.x, Pf1.yz));
    float n111 = dot(g111, Pf1);

    vec3 fade_xyz = fade(Pf0);
    vec4 n_z = mix(vec4(n000, n100, n010, n110), vec4(n001, n101, n011, n111), fade_xyz.z);
    vec2 n_yz = mix(n_z.xy, n_z.zw, fade_xyz.y);
    float n_xyz = mix(n_yz.x, n_yz.y, fade_xyz.x);
    return 2.2 * n_xyz;
}

// Three octaves, as in the original; the seed moves each octave to its own
// part of the noise.
float fractalNoise(vec3 p)
{
    vec3 s = vec3(seed * 13.7, seed * 7.3, 0.0);
    return cnoise(p + s) * FRACTAL_BOUNDING
         + cnoise(p * 1.5 + s + 31.4) * FRACTAL_BOUNDING * 0.5
         + cnoise(p * 2.25 + s + 77.9) * FRACTAL_BOUNDING * 0.25;
}

void main()
{
    vec2 v = floor(qt_MultiTexCoord0 * vec2(2.0 * COUNT - 1.0, 2.0 * ROWS - 1.0) + 0.5);
    vec2 id = floor(v * 0.5) + vec2(0.0, firstRow);
    corner = mod(v, 2.0) * 2.0 - 1.0;
    index = id;

    vec2 uv = (id + 0.5) / COUNT;
    float noise = fractalNoise(vec3(uv * NOISE_FREQUENCY, noiseOffset)) * NOISE_AMPLITUDE;
    vec3 c = vec3(uv * SPACING - SPACING * 0.5 + noise, (noise + 0.5 * NOISE_AMPLITUDE) * amplitude * 0.4);

    // Every dot is pushed out onto the sphere, so only the dots near the
    // middle of the sheet, which point at the viewer, stay inside the ring.
    // Dots already close to the sphere's surface are pushed less: they dip
    // in by up to a quarter of the feather and make the ring thick. In the
    // original every dot turns back at the same depth, so they crowd there
    // into a thin second ring inside the first; a depth that differs a
    // little from dot to dot spreads that line into the ring.
    float dist = max(length(c), 1e-5);
    vec3 dir = c / dist;
    dist = min(sphereRadius, dist);
    float jitter = fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453);
    float f = feather * (0.85 + 0.3 * jitter);
    float strength = 1.0 - clamp((dist - (sphereRadius - f)) / f, 0.0, 1.0);
    dist += strength * (sphereRadius - dist);
    c = dir * dist;
    // 1 for the dots that make the ring, 0 for the globe's lines inside it.
    rim = smoothstep(0.8, 0.95, length(c.xy) / sphereRadius);

    float radius = SPACING / COUNT * extent;
    vec2 pos = center + c.xy * extent + corner * (radius + 1.0);
    gl_Position = qt_Matrix * vec4(pos, 0.0, 1.0);
}
