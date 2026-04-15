#version 430 core
// ============================================================
// SCENE 01 — LATTICE
// Infinite crystalline grid of smooth-rounded boxes
// Metallic PBR material, animated camera orbit
// Ferris / Logicoma aesthetic
// ============================================================

#include "common.glsl"

uniform vec2  iResolution;
uniform float iTime;
uniform float iSceneTime;
uniform float iBeat;
uniform int   iFrame;

out vec4 fragColor;
in  vec2 v_uv;

// ─── MATERIAL IDS ────────────────────────────────────────────
#define MAT_METAL  1
#define MAT_FLOOR  2
#define MAT_GLOW   3

struct Hit { float t; int mat; float id; };

// ─── SCENE SDF ───────────────────────────────────────────────

float mapScene(vec3 p) {
    float t = iSceneTime;

    // Infinite grid of rounded boxes
    float cell = 2.6;
    vec3  q = opRep(p, vec3(cell, cell, cell));

    // Animate individual cells with phase offset
    vec2  cell_id = round(p.xz / cell);
    float phase   = hash12(cell_id) * TAU;
    float pulse   = 0.5 + 0.5 * sin(t * 1.5 + phase);

    float size = 0.55 + 0.15 * pulse;
    float box  = sdRoundBox(q, vec3(size), 0.12);

    // Vertical column elements
    float col_cell = 5.2;
    vec3  qc = opRep(p, vec3(col_cell, 1.0, col_cell));
    float pillar = sdCylinder(qc, 0.08, 4.0);

    float d = opSmoothUnion(box, pillar, 0.3);

    // Floating spheres at cell corners
    vec3 qsph = opRep(p + vec3(cell * 0.5), vec3(cell));
    float sph_pulse = 0.5 + 0.5 * sin(t * 0.9 + phase * 0.7);
    float sphere = sdSphere(qsph, 0.18 + 0.06 * sph_pulse);
    d = opSmoothUnion(d, sphere, 0.15);

    // Floor plane
    float floor_d = p.y + 4.5;
    d = min(d, floor_d);

    return d;
}

float mapFloor(vec3 p) { return p.y + 4.5; }
float mapMetal(vec3 p) { return mapScene(p) - mapFloor(p) > -0.01 ? mapScene(p) : INF; }

Hit castRay(vec3 ro, vec3 rd) {
    float t = 0.01;
    int mat = 0;
    for (int i = 0; i < 128; i++) {
        vec3  p = ro + rd * t;
        float d = mapScene(p);
        if (d < 0.0005 * t) {
            // Determine material by which surface is closest
            float fl = mapFloor(p);
            mat = (fl < 0.02) ? MAT_FLOOR : MAT_METAL;

            // Glow on beat
            if (iBeat > 0.5 && mat == MAT_METAL) mat = MAT_GLOW;
            break;
        }
        t += d * 0.9;
        if (t > 80.0) { mat = 0; break; }
    }
    return Hit(t, mat, 0.0);
}

float softShadow(vec3 ro, vec3 rd, float tmin, float tmax) {
    float res = 1.0, t = tmin;
    for (int i = 0; i < 32; i++) {
        float d = mapScene(ro + rd * t);
        res = min(res, 8.0 * d / t);
        t += clamp(d, 0.02, 0.3);
        if (res < 0.005 || t > tmax) break;
    }
    return clamp(res, 0.0, 1.0);
}

float calcAO_scene(vec3 p, vec3 n) {
    float occ = 0.0, sca = 1.0;
    for (int i = 0; i < 6; i++) {
        float h = 0.01 + 0.15 * float(i) / 5.0;
        float d = mapScene(p + n * h);
        occ += (h - d) * sca;
        sca *= 0.85;
    }
    return clamp(1.0 - 2.0 * occ, 0.0, 1.0);
}

vec3 calcNormal(vec3 p) {
    const float e = 0.0005;
    return normalize(vec3(
        mapScene(p + vec3(e,0,0)) - mapScene(p - vec3(e,0,0)),
        mapScene(p + vec3(0,e,0)) - mapScene(p - vec3(0,e,0)),
        mapScene(p + vec3(0,0,e)) - mapScene(p - vec3(0,0,e))
    ));
}

// ─── SHADING ─────────────────────────────────────────────────

vec3 shade(vec3 ro, vec3 rd, Hit hit) {
    if (hit.mat == 0) {
        // Sky gradient
        float y = rd.y * 0.5 + 0.5;
        vec3 sky = mix(vec3(0.02, 0.02, 0.05), vec3(0.05, 0.08, 0.18), y);
        sky += 0.03 * pow(max(dot(rd, normalize(vec3(1,0.6,-0.4))), 0.0), 8.0);
        return sky;
    }

    vec3 p  = ro + rd * hit.t;
    vec3 n  = calcNormal(p);
    vec3 v  = -rd;

    // Lights
    vec3 L1  = normalize(vec3(1.0, 0.8, -0.5));
    vec3 L2  = normalize(vec3(-0.6, 0.4, 0.8));
    vec3 lc1 = vec3(0.9, 0.85, 0.8) * 3.5;
    vec3 lc2 = vec3(0.3, 0.5, 1.0) * 1.5;

    float shadow1 = softShadow(p + n * 0.01, L1, 0.02, 40.0);
    float shadow2 = softShadow(p + n * 0.01, L2, 0.02, 40.0);
    float ao      = calcAO_scene(p, n);

    vec3 albedo, emissive = vec3(0.0);
    float metallic, roughness;

    if (hit.mat == MAT_FLOOR) {
        // Tiled dark floor with subtle grid pattern
        vec2 grid = abs(fract(p.xz * 0.5) - 0.5);
        float line = min(grid.x, grid.y);
        albedo    = mix(vec3(0.05, 0.06, 0.08), vec3(0.12, 0.14, 0.18), smoothstep(0.01, 0.05, line));
        metallic  = 0.8;
        roughness = 0.25;
    } else if (hit.mat == MAT_GLOW) {
        albedo    = vec3(0.6, 0.8, 1.0);
        metallic  = 1.0;
        roughness = 0.05;
        emissive  = vec3(0.3, 0.6, 1.0) * iBeat * 2.0;
    } else {
        // Metallic boxes — slight iridescence
        float ir = 0.5 + 0.5 * sin(p.x * 2.3 + p.y * 1.7 + p.z * 3.1);
        albedo    = mix(vec3(0.4, 0.45, 0.55), vec3(0.55, 0.5, 0.6), ir);
        metallic  = 0.95;
        roughness = 0.15;
    }

    // Ambient (image-based approximation)
    vec3 F0  = mix(vec3(0.04), albedo, metallic);
    vec3 amb = albedo * vec3(0.03, 0.04, 0.06) * ao;

    // Diffuse + specular from two lights
    vec3 lighting  = pbrLight(n, v, L1, lc1 * shadow1, albedo, metallic, roughness);
         lighting += pbrLight(n, v, L2, lc2 * shadow2, albedo, metallic, roughness);
         lighting += amb;
         lighting += emissive;

    // Fog
    float fog = 1.0 - exp(-hit.t * 0.018);
    vec3  fogCol = vec3(0.02, 0.025, 0.04);
    lighting = mix(lighting, fogCol, fog);

    return lighting;
}

// ─── CAMERA ──────────────────────────────────────────────────

void main() {
    vec2 fc = gl_FragCoord.xy;
    float t = iSceneTime;

    // Animated camera orbit
    float camR   = 7.0 + 1.5 * sin(t * 0.15);
    float camAngle = t * 0.18;
    float camY   = -1.5 + sin(t * 0.1) * 1.0;
    vec3 ro = vec3(cos(camAngle) * camR, camY, sin(camAngle) * camR);
    vec3 ta = vec3(0.0, -1.5, 0.0);

    mat3 cam = lookAt(ro, ta, 0.0);

    // Anti-aliasing: 2x2 supersampling
    vec3 col = vec3(0.0);
    for (int sx = 0; sx < 2; sx++) {
    for (int sy = 0; sy < 2; sy++) {
        vec2 uv = fc + vec2(sx, sy) * 0.5;
        vec3 rd  = rayDir(cam, uv, iResolution, 1.6);
        Hit  hit = castRay(ro, rd);
        col += shade(ro, rd, hit);
    }
    }
    col /= 4.0;

    fragColor = vec4(col, 1.0);
}
