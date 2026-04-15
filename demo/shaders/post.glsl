#version 430 core
// ============================================================
// POST-PROCESSING PASS
// Bloom, chromatic aberration, vignette, ACES tonemapping
// ============================================================

uniform sampler2D iChannel0;   // Scene render
uniform vec2  iResolution;
uniform float iTime;
uniform float iBeat;           // [0..1] beat pulse

out vec4 fragColor;
in  vec2 v_uv;

// ─── ACES tonemapping ────────────────────────────────────────
vec3 aces(vec3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x*(a*x+b))/(x*(c*x+d)+e), 0.0, 1.0);
}

// ─── Bloom ───────────────────────────────────────────────────
vec3 bloom(sampler2D tex, vec2 uv, vec2 res) {
    vec3 col = vec3(0.0);
    float w = 0.0;
    float sigma = 0.018 + 0.008 * iBeat;
    for (int i = -8; i <= 8; i++) {
    for (int j = -8; j <= 8; j++) {
        vec2 offset = vec2(i, j) / res;
        float weight = exp(-float(i*i + j*j) / (2.0 * sigma * res.y * sigma * res.y));
        vec3 s = texture(tex, uv + offset).rgb;
        // Only bloom bright pixels
        float lum = dot(s, vec3(0.2126, 0.7152, 0.0722));
        s *= smoothstep(0.7, 1.5, lum);
        col += s * weight;
        w += weight;
    }
    }
    return col / w;
}

// ─── Chromatic aberration ─────────────────────────────────────
vec3 chromAberr(sampler2D tex, vec2 uv, float strength) {
    vec2 dir = (uv - 0.5);
    float len = length(dir);
    dir = normalize(dir) * len * len * strength;
    float r = texture(tex, uv + dir * 1.0).r;
    float g = texture(tex, uv).g;
    float b = texture(tex, uv - dir * 1.0).b;
    return vec3(r, g, b);
}

// ─── Vignette ────────────────────────────────────────────────
float vignette(vec2 uv, float strength) {
    uv = uv * 2.0 - 1.0;
    return 1.0 - dot(uv, uv) * strength;
}

// ─── Scanlines (subtle CRT feel) ─────────────────────────────
float scanline(vec2 uv, float res, float strength) {
    return 1.0 - strength * (0.5 + 0.5 * sin(uv.y * res * PI));
}

// ─── Dithering (Bayer 4x4) ────────────────────────────────────
float bayer4(vec2 p) {
    const mat4 m = mat4(
         0, 12,  3, 15,
         8,  4, 11,  7,
         2, 14,  1, 13,
        10,  6,  9,  5
    ) / 16.0;
    ivec2 i = ivec2(mod(p, 4.0));
    return m[i.x][i.y];
}

#define PI 3.14159265359

void main() {
    vec2 uv = v_uv;

    // Chromatic aberration
    float aberrStr = 0.012 + 0.006 * iBeat;
    vec3 col = chromAberr(iChannel0, uv, aberrStr);

    // Add bloom
    col += bloom(iChannel0, uv, iResolution) * 0.4;

    // Vignette
    col *= vignette(uv, 0.45);

    // Beat-synced brightness flash
    col += 0.04 * iBeat;

    // Tonemap
    col = aces(col * 1.2);

    // Subtle dither to kill banding
    col += (bayer4(gl_FragCoord.xy) - 0.5) / 255.0;

    // sRGB
    col = pow(max(col, 0.0), vec3(1.0 / 2.2));

    fragColor = vec4(col, 1.0);
}
