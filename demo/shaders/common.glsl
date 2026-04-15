// ============================================================
// COMMON GLSL LIBRARY — demoscene framework
// Raymarching, SDF, lighting, noise, color utilities
// Inspired by Ferris / Logicoma visual style
// ============================================================

#define PI  3.14159265358979323846
#define TAU 6.28318530717958647692
#define INF 1e10
#define EPS 1e-4

// ─── HASH / NOISE ────────────────────────────────────────────

float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

float hash13(vec3 p3) {
    p3 = fract(p3 * 0.1031);
    p3 += dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}

// Smooth value noise
float vnoise(vec3 x) {
    vec3 i = floor(x);
    vec3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash13(i + vec3(0,0,0)), hash13(i + vec3(1,0,0)), f.x),
                   mix(hash13(i + vec3(0,1,0)), hash13(i + vec3(1,1,0)), f.x), f.y),
               mix(mix(hash13(i + vec3(0,0,1)), hash13(i + vec3(1,0,1)), f.x),
                   mix(hash13(i + vec3(0,1,1)), hash13(i + vec3(1,1,1)), f.x), f.y), f.z);
}

// Fractal Brownian Motion
float fbm(vec3 p, int oct) {
    float v = 0.0, a = 0.5;
    mat3 m = mat3(0.00, 0.80, 0.60,
                 -0.80, 0.36,-0.48,
                 -0.60,-0.48, 0.64);
    for (int i = 0; i < oct; i++) {
        v += a * vnoise(p);
        p = m * p * 2.0 + 5.7391;
        a *= 0.5;
    }
    return v;
}

// ─── SDF PRIMITIVES ──────────────────────────────────────────

float sdSphere(vec3 p, float r) {
    return length(p) - r;
}

float sdBox(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float sdRoundBox(vec3 p, vec3 b, float r) {
    vec3 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

float sdTorus(vec3 p, vec2 t) {
    vec2 q = vec2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

float sdCylinder(vec3 p, float r, float h) {
    vec2 d = abs(vec2(length(p.xz), p.y)) - vec2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdCapsule(vec3 p, vec3 a, vec3 b, float r) {
    vec3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdOctahedron(vec3 p, float s) {
    p = abs(p);
    float m = p.x + p.y + p.z - s;
    vec3 q;
    if (3.0*p.x < m) q = p.xyz;
    else if (3.0*p.y < m) q = p.yzx;
    else if (3.0*p.z < m) q = p.zxy;
    else return m * 0.57735027;
    float k = clamp(0.5*(q.z - q.y + s), 0.0, s);
    return length(vec3(q.x, q.y - s + k, q.z - k));
}

float sdPlane(vec3 p, vec3 n, float h) {
    return dot(p, n) + h;
}

// ─── SDF OPERATIONS ──────────────────────────────────────────

float opUnion(float a, float b)     { return min(a, b); }
float opSub(float a, float b)       { return max(a, -b); }
float opIntersect(float a, float b) { return max(a, b); }

float opSmoothUnion(float a, float b, float k) {
    float h = clamp(0.5 + 0.5*(b-a)/k, 0.0, 1.0);
    return mix(b, a, h) - k*h*(1.0-h);
}

float opSmoothSub(float a, float b, float k) {
    float h = clamp(0.5 - 0.5*(a+b)/k, 0.0, 1.0);
    return mix(a, -b, h) + k*h*(1.0-h);
}

float opSmoothIntersect(float a, float b, float k) {
    float h = clamp(0.5 - 0.5*(b-a)/k, 0.0, 1.0);
    return mix(b, a, h) + k*h*(1.0-h);
}

// ─── DOMAIN OPS ──────────────────────────────────────────────

vec3 opRep(vec3 p, vec3 c) {
    return mod(p + 0.5*c, c) - 0.5*c;
}

vec3 opRepLim(vec3 p, float c, vec3 l) {
    return p - c * clamp(round(p/c), -l, l);
}

// Twist
vec3 opTwist(vec3 p, float k) {
    float c = cos(k * p.y), s = sin(k * p.y);
    return vec3(c*p.x - s*p.z, p.y, s*p.x + c*p.z);
}

// Bend
vec3 opBend(vec3 p, float k) {
    float c = cos(k * p.x), s = sin(k * p.x);
    return vec3(p.x, c*p.y - s*p.z, s*p.y + c*p.z);
}

// ─── ROTATION MATRICES ────────────────────────────────────────

mat2 rot2(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c, -s, s, c);
}

mat3 rotX(float a) {
    float c = cos(a), s = sin(a);
    return mat3(1,0,0, 0,c,-s, 0,s,c);
}

mat3 rotY(float a) {
    float c = cos(a), s = sin(a);
    return mat3(c,0,s, 0,1,0, -s,0,c);
}

mat3 rotZ(float a) {
    float c = cos(a), s = sin(a);
    return mat3(c,-s,0, s,c,0, 0,0,1);
}

// ─── LIGHTING ────────────────────────────────────────────────

// Compute normal by central differences
// The scene's map function must be defined before using this
// Usage: vec3 n = calcNormal(p, 0.001);
#define CALC_NORMAL(mapfn, p, eps) normalize(vec3( \
    mapfn(p + vec3(eps, 0, 0)) - mapfn(p - vec3(eps, 0, 0)), \
    mapfn(p + vec3(0, eps, 0)) - mapfn(p - vec3(0, eps, 0)), \
    mapfn(p + vec3(0, 0, eps)) - mapfn(p - vec3(0, 0, eps))  \
))

// Soft shadows — call with map function
// Returns [0..1], 1=fully lit
#define CALC_SHADOW(mapfn, ro, rd, tmin, tmax, k) softShadow_impl(#mapfn, ro, rd, tmin, tmax, k)

// GGX / Trowbridge-Reitz BRDF
float ggx(float NdotH, float roughness) {
    float a = roughness * roughness;
    float a2 = a * a;
    float d = NdotH * NdotH * (a2 - 1.0) + 1.0;
    return a2 / (PI * d * d);
}

float schlickG(float NdotV, float roughness) {
    float k = (roughness + 1.0);
    k = k * k / 8.0;
    return NdotV / (NdotV * (1.0 - k) + k);
}

vec3 schlickF(float cosTheta, vec3 F0) {
    return F0 + (1.0 - F0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}

// PBR lighting for a single light
vec3 pbrLight(vec3 N, vec3 V, vec3 L, vec3 lightColor,
              vec3 albedo, float metallic, float roughness) {
    vec3 F0 = mix(vec3(0.04), albedo, metallic);
    vec3 H = normalize(V + L);
    float NdotL = max(dot(N, L), 0.0);
    float NdotV = max(dot(N, V), EPS);
    float NdotH = max(dot(N, H), 0.0);
    float HdotV = max(dot(H, V), 0.0);

    float D = ggx(NdotH, roughness);
    float G = schlickG(NdotL, roughness) * schlickG(NdotV, roughness);
    vec3  F = schlickF(HdotV, F0);

    vec3 specular = D * G * F / max(4.0 * NdotL * NdotV, EPS);
    vec3 kd = (1.0 - F) * (1.0 - metallic);

    return (kd * albedo / PI + specular) * lightColor * NdotL;
}

// Simple ambient occlusion
float calcAO(vec3 p, vec3 n, float mapSdf) {
    float occ = 0.0, sca = 1.0;
    for (int i = 0; i < 5; i++) {
        float h = 0.01 + 0.12 * float(i) / 4.0;
        occ += (h - mapSdf) * sca;
        sca *= 0.95;
        if (occ > 0.35) break;
    }
    return clamp(1.0 - 3.0 * occ, 0.0, 1.0) * (0.5 + 0.5*n.y);
}

// ─── COLOR UTILITIES ─────────────────────────────────────────

// Cosine palette (Inigo Quilez)
vec3 palette(float t, vec3 a, vec3 b, vec3 c, vec3 d) {
    return a + b * cos(TAU * (c * t + d));
}

// ACES filmic tonemapping approximation
vec3 aces(vec3 x) {
    const float a = 2.51, b = 0.03, c = 2.43, d = 0.59, e = 0.14;
    return clamp((x*(a*x+b))/(x*(c*x+d)+e), 0.0, 1.0);
}

// Gamma correction
vec3 linearToSRGB(vec3 c) {
    return pow(max(c, 0.0), vec3(1.0 / 2.2));
}

// ─── CAMERA ──────────────────────────────────────────────────

mat3 lookAt(vec3 ro, vec3 ta, float roll) {
    vec3 fwd = normalize(ta - ro);
    vec3 right = normalize(cross(fwd, vec3(sin(roll), cos(roll), 0.0)));
    vec3 up = cross(right, fwd);
    return mat3(right, up, fwd);
}

// Build ray direction from UV, FOV, camera matrix
vec3 rayDir(mat3 cam, vec2 uv, vec2 res, float fov) {
    vec2 p = (2.0 * uv - res) / res.y;
    return normalize(cam * vec3(p, fov));
}
