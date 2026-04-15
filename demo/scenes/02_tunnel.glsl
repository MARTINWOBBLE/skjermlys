#version 430 core
// ============================================================
// SCENE 02 — TUNNEL
// Infinite procedural tunnel with repeated geometry,
// trim lighting, atmospheric fog, forward camera motion
// Classic demoscene tube / Ferris Logicoma atmosphere
// ============================================================

#include "common.glsl"

uniform vec2  iResolution;
uniform float iTime;
uniform float iSceneTime;
uniform float iBeat;
uniform int   iFrame;

out vec4 fragColor;
in  vec2 v_uv;

// ─── TUNNEL SDF ──────────────────────────────────────────────

#define TUNNEL_R  3.2
#define RING_STEP 4.0

float mapTunnel(vec3 p) {
    float t = iSceneTime;

    // Main tunnel cylinder (negative = inside)
    float tunnel = TUNNEL_R - length(p.xy);

    // Repeating rings along Z
    float zmod = mod(p.z, RING_STEP) - RING_STEP * 0.5;
    float ring  = sdTorus(vec3(p.xy, zmod), vec2(TUNNEL_R - 0.25, 0.12));

    // Side pillars
    float pillarAngle = PI / 3.0;
    float bestPillar  = INF;
    for (int i = 0; i < 6; i++) {
        float a    = float(i) * pillarAngle;
        vec2  pos  = vec2(cos(a), sin(a)) * (TUNNEL_R - 0.18);
        float pd   = sdCylinder(vec3(p.xy - pos, zmod), 0.06, RING_STEP * 0.4);
        bestPillar = min(bestPillar, pd);
    }

    // Detail: small notches cut into ring
    float notchZ = mod(p.z + 0.5, RING_STEP) - RING_STEP * 0.5;
    float notch  = sdBox(vec3(p.xy * 0.0 + vec2(p.x, p.y), notchZ), vec3(TUNNEL_R, 0.03, 0.02));

    // Greeble boxes on wall
    float greebleZ = mod(p.z + RING_STEP * 0.25, RING_STEP * 0.5) - RING_STEP * 0.25;
    float greebleA = atan(p.y, p.x);
    float greebleR = length(p.xy);
    float greeble  = sdBox(
        vec3(greebleR - TUNNEL_R + 0.35, mod(greebleA, PI * 0.333) - PI * 0.166, greebleZ),
        vec3(0.12, 0.05, 0.15)
    );

    // Union of interior details (these appear INSIDE the tunnel)
    float d = -tunnel;  // Invert: inside = negative
    d = min(d, ring);
    d = min(d, bestPillar);
    d = min(d, greeble);

    return d;
}

// Map that only returns floor/ceiling/wall for material classification
float mapWall(vec3 p) { return TUNNEL_R - length(p.xy); }
float mapRing(vec3 p) {
    float zmod = mod(p.z, RING_STEP) - RING_STEP * 0.5;
    return sdTorus(vec3(p.xy, zmod), vec2(TUNNEL_R - 0.25, 0.12));
}

vec3 calcNormal(vec3 p) {
    const float e = 0.0004;
    return normalize(vec3(
        mapTunnel(p + vec3(e,0,0)) - mapTunnel(p - vec3(e,0,0)),
        mapTunnel(p + vec3(0,e,0)) - mapTunnel(p - vec3(0,e,0)),
        mapTunnel(p + vec3(0,0,e)) - mapTunnel(p - vec3(0,0,e))
    ));
}

struct Hit { float t; int mat; };

#define MAT_NONE  0
#define MAT_WALL  1
#define MAT_RING  2
#define MAT_GREEBLE 3
#define MAT_GLOW  4

Hit castRay(vec3 ro, vec3 rd) {
    float t = 0.01;
    Hit hit = Hit(INF, MAT_NONE);
    for (int i = 0; i < 200; i++) {
        vec3  p = ro + rd * t;
        float d = mapTunnel(p);
        if (d < 0.0008 * (1.0 + t * 0.1)) {
            // Classify material
            float w = mapWall(p);
            float r = mapRing(p);
            if (r < 0.03)      hit.mat = MAT_RING;
            else if (w > 0.15) hit.mat = MAT_GREEBLE;
            else               hit.mat = MAT_WALL;
            hit.t = t;
            break;
        }
        t += max(d * 0.85, 0.001);
        if (t > 80.0) break;
    }
    return hit;
}

// Point light contribution with distance attenuation
vec3 pointLight(vec3 p, vec3 n, vec3 lp, vec3 lc) {
    vec3  L    = lp - p;
    float dist = length(L);
    L /= dist;
    float att  = 1.0 / (1.0 + dist * dist * 0.08);
    float diff = max(dot(n, L), 0.0);
    return lc * diff * att;
}

vec3 shade(vec3 ro, vec3 rd, Hit hit) {
    if (hit.mat == MAT_NONE) {
        // End of tunnel: bright exit light
        return vec3(0.8, 0.9, 1.0) * 0.4;
    }

    float t2 = iSceneTime;
    vec3  p  = ro + rd * hit.t;
    vec3  n  = calcNormal(p);
    vec3  v  = -rd;

    // Trim lights: glowing strips inside rings
    float ringZ  = mod(p.z, RING_STEP) - RING_STEP * 0.5;
    float ringR  = abs(length(p.xy) - (TUNNEL_R - 0.25));
    float trimGlow = smoothstep(0.14, 0.0, ringR) * smoothstep(0.5, 0.0, abs(ringZ));

    // Color cycle on rings
    vec3 trimColor = palette(p.z * 0.08 + t2 * 0.15,
        vec3(0.5), vec3(0.5), vec3(1.0), vec3(0.0, 0.33, 0.67));

    // Moving point lights — travel through tunnel
    vec3 lighting = vec3(0.0);
    for (int li = 0; li < 4; li++) {
        float lz  = p.z - mod(p.z + float(li) * RING_STEP + t2 * 6.0, RING_STEP * 4.0);
        vec3  lp  = vec3(0.0, 0.0, lz + p.z);
        vec3  lc  = palette(float(li) * 0.25 + t2 * 0.1,
            vec3(0.5), vec3(0.5), vec3(1.0), vec3(0.0, 0.25, 0.5));
        lighting += pointLight(p, n, lp, lc * 2.0);
    }

    // Beat flash
    float beatFlash = iBeat * 0.5;

    vec3 albedo;
    float metallic, roughness;

    if (hit.mat == MAT_RING) {
        albedo    = vec3(0.15, 0.18, 0.22);
        metallic  = 0.9;
        roughness = 0.1;
        // Emissive glow on rings
        lighting += trimColor * trimGlow * (1.5 + beatFlash * 2.0);
    } else if (hit.mat == MAT_GREEBLE) {
        albedo    = vec3(0.2, 0.22, 0.25);
        metallic  = 0.7;
        roughness = 0.4;
    } else {
        // Tunnel wall: dark with subtle noise
        float ns = vnoise(p * 1.5) * 0.5 + vnoise(p * 3.0) * 0.25;
        albedo    = mix(vec3(0.04, 0.045, 0.055), vec3(0.08, 0.09, 0.12), ns);
        metallic  = 0.3;
        roughness = 0.85;
    }

    // Ambient (very dark — only lit by trim lights)
    vec3 amb = albedo * vec3(0.01, 0.012, 0.02);
    lighting += amb;

    // Basic diffuse shading from lighting accumulation
    vec3 col = albedo * lighting;

    // Fog — exponential, intensifies with distance
    float fog = 1.0 - exp(-hit.t * 0.04);
    vec3 fogCol = vec3(0.01, 0.012, 0.02);
    col = mix(col, fogCol + trimColor * 0.02, fog);

    return col;
}

void main() {
    vec2  fc = gl_FragCoord.xy;
    float t  = iSceneTime;

    // Forward motion with subtle camera sway
    float speed = 5.0 + iBeat * 1.5;
    vec3  ro    = vec3(
        sin(t * 0.2) * 0.3,
        cos(t * 0.15) * 0.2,
        t * speed
    );
    vec3 ta = ro + vec3(sin(t * 0.18) * 0.1, 0.0, 1.0);
    float roll = sin(t * 0.23) * 0.05;

    mat3 cam = lookAt(ro, ta, roll);

    vec3 col = vec3(0.0);
    for (int sx = 0; sx < 2; sx++) {
    for (int sy = 0; sy < 2; sy++) {
        vec2 uv = fc + vec2(sx, sy) * 0.5;
        vec3 rd  = rayDir(cam, uv, iResolution, 1.8);
        Hit  hit = castRay(ro, rd);
        col += shade(ro, rd, hit);
    }
    }
    col /= 4.0;

    fragColor = vec4(col, 1.0);
}
