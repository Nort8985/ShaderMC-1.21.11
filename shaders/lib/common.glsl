#ifndef PRISMALUX_COMMON_GLSL
#define PRISMALUX_COMMON_GLSL

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float INV_PI = 0.31830988618;
const float GOLDEN_ANGLE = 2.39996322973;
const float SHADOW_DISTORT = 0.85;

const int VOXEL_VOLUME_SIZE = 128;
const float VOXEL_VOLUME_F = 128.0;
const float VOXEL_HALF_F = 64.0;

// --- Safe Clamping & Sanitization -------------------------------------------
float saturate1(float x) {
    return clamp(x, 0.0, 1.0);
}

vec2 saturate2(vec2 x) {
    return clamp(x, vec2(0.0), vec2(1.0));
}

vec3 saturate3(vec3 x) {
    return clamp(x, vec3(0.0), vec3(1.0));
}

vec3 safeNormalize(vec3 v) {
    float len2 = dot(v, v);
    return len2 > 1e-10 ? v * inversesqrt(len2) : vec3(0.0, 1.0, 0.0);
}

vec3 sanitizeHDR(vec3 c) {
    bvec3 bad = bvec3(isnan(c.r) || isinf(c.r), isnan(c.g) || isinf(c.g), isnan(c.b) || isinf(c.b));
    vec3 safe = vec3(bad.x ? 0.0 : c.r, bad.y ? 0.0 : c.g, bad.z ? 0.0 : c.b);
    return clamp(safe, vec3(0.0), vec3(32768.0));
}

// --- Color Space & Perceptual Helpers ---------------------------------------
float luma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 srgbToLinear(vec3 srgb) {
    vec3 c = max(srgb, vec3(0.0));
    return pow(c, vec3(2.2));
}

vec3 linearToSrgb(vec3 lin) {
    vec3 c = max(lin, vec3(0.0));
    return pow(c, vec3(1.0 / 2.2));
}

vec3 boostSaturation(vec3 c, float sat) {
    float y = luma(c);
    return max(vec3(0.0), mix(vec3(y), c, sat));
}

// --- Octahedral Normal Codec (16-bit friendly [0, 1]^2) ---------------------
vec2 octWrap(vec2 v) {
    return (1.0 - abs(v.yx)) * vec2(v.x >= 0.0 ? 1.0 : -1.0, v.y >= 0.0 ? 1.0 : -1.0);
}

vec2 encodeNormal(vec3 n) {
    n = safeNormalize(n);
    n /= max(abs(n.x) + abs(n.y) + abs(n.z), 1e-6);
    n.xy = n.z >= 0.0 ? n.xy : octWrap(n.xy);
    return n.xy * 0.5 + 0.5;
}

vec3 decodeNormal(vec2 e) {
    vec2 f = e * 2.0 - 1.0;
    vec3 n = vec3(f.x, f.y, 1.0 - abs(f.x) - abs(f.y));
    float t = clamp(-n.z, 0.0, 1.0);
    n.xy += vec2(n.x >= 0.0 ? -t : t, n.y >= 0.0 ? -t : t);
    return safeNormalize(n);
}

// --- Noise & Dithering ------------------------------------------------------
float ign(vec2 pixelCoord, int frame) {
    vec2 p = pixelCoord + float(frame % 64) * vec2(5.588238, 3.388238);
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
    p3 = fract(p3 * 0.1031);
    p3 += dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}

// --- 8-Sample Halton(2, 3) Subpixel TAA Jitter ------------------------------
vec2 getTAAJitterNDC(int frame, vec2 viewSize) {
#ifdef ENABLE_TAA
    const vec2 halton8[8] = vec2[8](
        vec2(0.500000, 0.333333),
        vec2(0.250000, 0.666667),
        vec2(0.750000, 0.111111),
        vec2(0.125000, 0.444444),
        vec2(0.625000, 0.777778),
        vec2(0.375000, 0.222222),
        vec2(0.875000, 0.555556),
        vec2(0.062500, 0.888889)
    );
    vec2 offsetPx = halton8[frame & 7] - 0.5;
    return (offsetPx * 2.0) / max(viewSize, vec2(1.0));
#else
    return vec2(0.0);
#endif
}

// --- Coordinate Space Helpers -----------------------------------------------
vec3 screenToViewPos(vec2 uv, float depth, bool isHand, mat4 projInv, vec2 jitterNDC) {
    vec2 ndcXY = (uv * 2.0 - 1.0) - (isHand ? vec2(0.0) : jitterNDC);
    float ndcZ = depth * 2.0 - 1.0;
#ifdef MC_HAND_DEPTH
    if (isHand) {
        ndcZ /= MC_HAND_DEPTH;
    }
#else
    if (isHand) {
        ndcZ /= 0.125;
    }
#endif
    vec4 viewH = projInv * vec4(ndcXY, ndcZ, 1.0);
    return viewH.xyz / max(abs(viewH.w), 1e-7) * sign(viewH.w + 1e-12);
}

vec3 viewToScreenPos(vec3 viewPos, mat4 proj) {
    vec4 clip = proj * vec4(viewPos, 1.0);
    vec3 ndc = clip.xyz / max(abs(clip.w), 1e-6);
    return ndc * 0.5 + 0.5;
}

float linearizeDepthFast(float depth, float nearPlane, float farPlane) {
    float z = depth * 2.0 - 1.0;
    return (2.0 * nearPlane * farPlane) / max(farPlane + nearPlane - z * (farPlane - nearPlane), 1e-4);
}

// --- Shadow Distortion ------------------------------------------------------
float getShadowDistortFactor(vec2 clipXY) {
    float dist = length(clipXY);
    return mix(1.0, dist, SHADOW_DISTORT);
}

vec3 distortShadowClipPos(vec3 clipPos) {
    float factor = getShadowDistortFactor(clipPos.xy);
    clipPos.xy /= max(factor, 1e-4);
    clipPos.z *= 0.5;
    return clipPos;
}

// --- Voxel Grid Coordinate Mapping ------------------------------------------
vec3 feetPlayerToVoxelPos(vec3 feetPlayerPos, vec3 camPos) {
    return feetPlayerPos + fract(camPos) + vec3(VOXEL_HALF_F);
}

bool isInsideVoxelVolume(vec3 voxelPos, float margin) {
    return all(greaterThanEqual(voxelPos, vec3(margin))) &&
           all(lessThan(voxelPos, vec3(VOXEL_VOLUME_F - margin)));
}

#endif // PRISMALUX_COMMON_GLSL
