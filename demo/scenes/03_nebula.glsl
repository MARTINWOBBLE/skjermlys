#version 430 core
// ============================================================
// SCENE 03 — NEBULA
// Volumetric raymarched gas cloud with embedded geometry,
// emission, scattering — Logicoma space atmosphere
// ============================================================

#include "common.glsl"

uniform vec2  iResolution;
uniform float iTime;
uniform float iSceneTime;
uniform float iBeat;
uniform int   iFrame;

out vec4 fragColor;
in  vec2 v_uv;

// ─── VOLUME / DENSITY ────────────────────────────────────────

float density(vec3 p, float t) {
    // Layered noise for volumetric cloud
    vec3  q  = p * 0.25 + vec3(0.0, 0.0, t * 0.04);
    float d  = fbm(q, 4);
    d = max(0.0, d - 0.45);

    // Carve out sphere region so there's a distinct core
    float shell = smoothstep(8.0, 5.0, length(p));
    d *= shell;

    return d * 2.5;
}

// Embedded hard geometry: a cracked sphere at centre
float mapCore(vec3 p) {
    float t   = iSceneTime;
    float rot = t * 0.12;
    vec3  q   = rotY(rot) * rotX(rot * 0.7) * p;

    float sphere = sdSphere(q, 1.8);

    // Hexagonal panels (approximate with boxes + rep)
    vec3  qp    = opTwist(q, 0.3);
    float panels = sdBox(opRep(qp, vec3(1.1, 1.1, 1.1)), vec3(0.42)) - 0.06;
    sphere = opSmoothSub(sphere, panels, 0.15);

    // Cracks / seams via intersected thin cylinders
    float seam = sdCylinder(q.xzy, 1.82, 0.03);
    float seam2 = sdCylinder(rotZ(PI*0.333) * q, 1.82, 0.03);
    sphere = min(sphere, seam);
    sphere = min(sphere, seam2);

    return sphere;
}

vec3 calcNormalCore(vec3 p) {
    const float e = 0.0005;
    return normalize(vec3(
        mapCore(p + vec3(e,0,0)) - mapCore(p - vec3(e,0,0)),
        mapCore(p + vec3(0,e,0)) - mapCore(p - vec3(0,e,0)),
        mapCore(p + vec3(0,0,e)) - mapCore(p - vec3(0,0,e))
    ));
}

// ─── VOLUME MARCH ────────────────────────────────────────────

vec4 marchVolume(vec3 ro, vec3 rd) {
    float t    = 0.1;
    float dt   = 0.18;
    vec4  acc  = vec4(0.0);  // rgb=emission, a=opacity
    float ts   = iSceneTime;

    // Star field background contribution
    for (int i = 0; i < 80; i++) {
        if (acc.a > 0.98) break;

        vec3 p = ro + rd * t;

        float d = density(p, ts);

        if (d > 0.001) {
            // Emission color — nebula palette
            float dc = d * 0.4;
            vec3 emColor = palette(
                length(p) * 0.08 + ts * 0.06 + d,
                vec3(0.5, 0.5, 0.5),
                vec3(0.5, 0.5, 0.5),
                vec3(1.0, 1.0, 1.0),
                vec3(0.0, 0.33, 0.67)
            );

            // Self-shadowing approximation (cheap)
            float shadow = exp(-density(p + vec3(0.5, 1.0, 0.3), ts) * 2.0);

            vec4 src = vec4(emColor * d * shadow * 0.6, dc);
            src.rgb *= src.a;
            acc += src * (1.0 - acc.a);
        }

        t += dt;
        dt = mix(dt, 0.35, 0.01);  // Increase step size with distance
    }
    return acc;
}

// ─── SHADING ─────────────────────────────────────────────────

vec3 shadeCore(vec3 ro, vec3 rd, float tCore) {
    vec3 p  = ro + rd * tCore;
    vec3 n  = calcNormalCore(p);
    vec3 v  = -rd;
    float ts = iSceneTime;

    // Light: warm core glow + rim
    vec3 L1  = normalize(vec3(0.5, 1.0, -0.3));
    vec3 lc1 = vec3(1.0, 0.8, 0.6) * 3.0;
    vec3 L2  = normalize(vec3(-1.0, -0.5, 0.8));
    vec3 lc2 = vec3(0.3, 0.5, 1.0) * 1.5;

    // Seam emissive glow
    float seamGlow = smoothstep(0.05, 0.0, abs(mapCore(p) - min(sdCylinder(p.xzy, 1.82, 0.03), sdCylinder(rotZ(PI*0.333)*p, 1.82, 0.03))));
    vec3 emissive  = palette(ts * 0.3 + n.y, vec3(0.5), vec3(0.5), vec3(1.0), vec3(0.0, 0.33, 0.67));
    emissive *= seamGlow * (2.0 + iBeat * 4.0);

    vec3 albedo   = vec3(0.08, 0.09, 0.12);
    vec3 lighting = pbrLight(n, v, L1, lc1, albedo, 0.9, 0.15);
         lighting += pbrLight(n, v, L2, lc2, albedo, 0.9, 0.15);
         lighting += albedo * 0.05;
         lighting += emissive;

    return lighting;
}

vec3 starField(vec3 rd) {
    // Simple hash-based stars
    vec3 col = vec3(0.0);
    for (int i = 0; i < 3; i++) {
        vec3 dir = abs(rd);
        vec2 uv = (i == 0) ? rd.yz/rd.x : (i == 1) ? rd.xz/rd.y : rd.xy/rd.z;
        uv = fract(uv * 13.7 + float(i) * 5.3);
        float star = pow(max(0.0, 1.0 - length(fract(uv * 80.0) - 0.5) * 8.0), 3.0);
        col += star * 0.5;
    }
    return col;
}

void main() {
    vec2  fc = gl_FragCoord.xy;
    float ts = iSceneTime;

    // Slow camera orbit + slight drift
    float camR    = 12.0 + sin(ts * 0.07) * 2.0;
    float camAngle = ts * 0.06;
    vec3  ro = vec3(cos(camAngle)*camR, sin(ts*0.05)*2.0, sin(camAngle)*camR);
    vec3  ta = vec3(0.0);
    mat3  cam = lookAt(ro, ta, sin(ts * 0.04) * 0.08);

    vec3 col = vec3(0.0);
    for (int sx = 0; sx < 2; sx++) {
    for (int sy = 0; sy < 2; sy++) {
        vec2 uv = fc + vec2(sx, sy) * 0.5;
        vec3 rd  = rayDir(cam, uv, iResolution, 1.6);

        // Background stars
        vec3 bg = starField(rd) * 0.8 + vec3(0.005, 0.006, 0.01);

        // March volumetric nebula
        vec4 vol = marchVolume(ro, rd);

        // Raymarch hard core geometry
        float tc = 0.05;
        bool  coreHit = false;
        for (int i = 0; i < 96; i++) {
            float d = mapCore(ro + rd * tc);
            if (d < 0.001) { coreHit = true; break; }
            tc += max(d * 0.9, 0.005);
            if (tc > 60.0) break;
        }

        vec3 pixel;
        if (coreHit) {
            // Hard surface in front of volume
            vec3 surface = shadeCore(ro, rd, tc);
            // Apply fog from volume in front
            float volFogFront = min(tc / 8.0, 1.0);
            pixel = mix(surface, vol.rgb, vol.a * 0.4);
            pixel = mix(pixel, surface, 0.7);
        } else {
            pixel = mix(bg, vol.rgb, vol.a);
        }

        col += pixel;
    }
    }
    col /= 4.0;

    fragColor = vec4(col, 1.0);
}
