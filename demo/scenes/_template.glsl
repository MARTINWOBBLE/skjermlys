#version 430 core
// ============================================================
// SCENE TEMPLATE
// Copy this file to create a new scene.
// Rename to XX_your_name.glsl and add to demo.json
// ============================================================

#include "common.glsl"

// Standard uniforms provided by the engine:
uniform vec2  iResolution;  // Viewport size in pixels
uniform float iTime;        // Absolute demo time (seconds)
uniform float iSceneTime;   // Time since this scene started
uniform float iBeat;        // Beat envelope [0..1], peaks on beat
uniform int   iFrame;       // Frame counter

out vec4 fragColor;
in  vec2 v_uv;

// ─── SCENE SDF ───────────────────────────────────────────────
// Return the signed distance from p to the scene.
// Negative = inside a surface.

float mapScene(vec3 p) {
    float t = iSceneTime;
    return sdSphere(p, 1.0 + 0.1 * sin(t));
}

vec3 calcNormal(vec3 p) {
    const float e = 0.0005;
    return normalize(vec3(
        mapScene(p + vec3(e,0,0)) - mapScene(p - vec3(e,0,0)),
        mapScene(p + vec3(0,e,0)) - mapScene(p - vec3(0,e,0)),
        mapScene(p + vec3(0,0,e)) - mapScene(p - vec3(0,0,e))
    ));
}

// ─── RAY MARCHING ────────────────────────────────────────────

float castRay(vec3 ro, vec3 rd) {
    float t = 0.01;
    for (int i = 0; i < 128; i++) {
        float d = mapScene(ro + rd * t);
        if (d < 0.001) return t;
        t += d;
        if (t > 100.0) break;
    }
    return -1.0;
}

// ─── SHADING ─────────────────────────────────────────────────

vec3 shade(vec3 ro, vec3 rd, float t) {
    if (t < 0.0) {
        // Sky / background
        return mix(vec3(0.02, 0.02, 0.05), vec3(0.05, 0.1, 0.2), rd.y * 0.5 + 0.5);
    }

    vec3 p  = ro + rd * t;
    vec3 n  = calcNormal(p);
    vec3 v  = -rd;

    // Light
    vec3 L  = normalize(vec3(1.0, 1.5, -0.5));
    vec3 lc = vec3(1.0, 0.9, 0.8) * 2.0;

    // Material
    vec3 albedo   = vec3(0.5, 0.6, 0.8);
    float metallic  = 0.1;
    float roughness = 0.4;

    vec3 col = pbrLight(n, v, L, lc, albedo, metallic, roughness);
    col += albedo * 0.05;  // Ambient

    // Fog
    float fog = 1.0 - exp(-t * 0.03);
    col = mix(col, vec3(0.02, 0.02, 0.05), fog);

    return col;
}

// ─── MAIN ────────────────────────────────────────────────────

void main() {
    vec2  fc = gl_FragCoord.xy;
    float t  = iSceneTime;

    // Camera: place and aim as you like
    vec3 ro = vec3(0.0, 0.5, -4.0 + t * 0.3);
    vec3 ta = vec3(0.0, 0.0, 0.0);
    mat3 cam = lookAt(ro, ta, 0.0);

    // Anti-aliasing 2x2
    vec3 col = vec3(0.0);
    for (int sx = 0; sx < 2; sx++) {
    for (int sy = 0; sy < 2; sy++) {
        vec2 uv  = fc + vec2(sx, sy) * 0.5;
        vec3 rd  = rayDir(cam, uv, iResolution, 1.6);
        float ht = castRay(ro, rd);
        col += shade(ro, rd, ht);
    }
    }
    col /= 4.0;

    fragColor = vec4(col, 1.0);
}
