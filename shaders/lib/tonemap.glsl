#ifndef PRISMALUX_TONEMAP_GLSL
#define PRISMALUX_TONEMAP_GLSL

#include "/lib/common.glsl"

// ============================================================================
// PrismaLux Display Tonemappers & Color Grading
// Option 1 (Default): Prisma AgX-Filmic — engineered specifically for colored
// lighting so intense ruby/cyan/emerald/violet light rolls off smoothly
// without nasty yellow/magenta hue skews!
// ============================================================================

vec3 tonemapPrismaAgX(vec3 color) {
    color = max(color, vec3(0.0));

    // AgX-inspired inset crosstalk matrix: gently mixes channels at extreme HDR
    // so bright colored cores retain pure hue on walls while lantern cores reach crisp white!
    const mat3 agxInset = mat3(
        0.856627153, 0.095121240, 0.048251606,
        0.137318972, 0.761241990, 0.101439038,
        0.111898213, 0.076799418, 0.811302369
    );
    const mat3 agxOutset = mat3(
         1.196879005, -0.098020881, -0.098858124,
        -0.188029764,  1.385900216, -0.197870452,
        -0.147439318, -0.076799418,  1.224238736
    );

    vec3 v = agxInset * color;
    const float minEv = -12.47393;
    const float maxEv = 4.026069;
    v = clamp(log2(max(v, vec3(1e-6))), minEv, maxEv);
    v = (v - minEv) / (maxEv - minEv);

    // 6th-order smooth sigmoid polynomial
    vec3 v2 = v * v;
    vec3 v4 = v2 * v2;
    v = 15.5 * v4 * v2
      - 40.14 * v4 * v
      + 31.96 * v4
      - 6.868 * v2 * v
      + 0.4298 * v2
      + 0.1191 * v
      - 0.00232;

    // Linearize sigmoid & apply outset punch restoration
    vec3 lin = pow(max(v, vec3(0.0)), vec3(2.2));
    lin = agxOutset * lin;
    return clamp(lin, vec3(0.0), vec3(1.0));
}

vec3 tonemapACESFitted(vec3 x) {
    x = max(x, vec3(0.0)) * 0.82;
    const float a = 2.51;
    const float b = 0.03;
    const float c = 2.43;
    const float d = 0.59;
    const float e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3(0.0), vec3(1.0));
}

vec3 hableCurve(vec3 x) {
    const float A = 0.15;
    const float B = 0.50;
    const float C = 0.10;
    const float D = 0.20;
    const float E = 0.02;
    const float F = 0.30;
    return ((x * (A * x + C * B) + D * E) / (x * (A * x + B) + D * F)) - E / F;
}

vec3 tonemapHable(vec3 color) {
    vec3 curr = hableCurve(max(color, vec3(0.0)) * 2.1);
    vec3 whiteScale = vec3(1.0) / hableCurve(vec3(11.2));
    return clamp(curr * whiteScale, vec3(0.0), vec3(1.0));
}

vec3 tonemapKhronosNeutral(vec3 color) {
    color = max(color, vec3(0.0));
    const float startCompression = 0.8 - 0.04;
    const float desaturation = 0.15;

    float x = min(color.r, min(color.g, color.b));
    float offset = x < 0.08 ? x - 6.25 * x * x : 0.04;
    color -= offset;

    float peak = max(color.r, max(color.g, color.b));
    if (peak < startCompression) return color;

    const float d = 1.0 - startCompression;
    float newPeak = 1.0 - d * d / (peak + d - startCompression);
    color *= newPeak / max(peak, 1e-5);

    float g = 1.0 - 1.0 / (desaturation * (peak - newPeak) + 1.0);
    return clamp(mix(color, vec3(newPeak), g), vec3(0.0), vec3(1.0));
}

vec3 applyPrismaTonemapAndGrade(vec3 hdrLinear) {
    // 1. Exposure + White Balance Warmth
    vec3 wb = vec3(1.0 + COLOR_TEMP * 0.45, 1.0 + COLOR_TEMP * 0.08, 1.0 - COLOR_TEMP * 0.45);
    vec3 exposed = max(hdrLinear * wb * EXPOSURE, vec3(0.0));

    // 2. Display Tonemapper (outputs linear [0..1])
    vec3 mapped;
#if TONEMAPPER == 1
    mapped = tonemapPrismaAgX(exposed);
#elif TONEMAPPER == 2
    mapped = tonemapACESFitted(exposed);
#elif TONEMAPPER == 3
    mapped = tonemapHable(exposed);
#else
    mapped = tonemapKhronosNeutral(exposed);
#endif

    // 3. Perceptual sRGB conversion & Contrast / Saturation Grading
    vec3 srgb = linearToSrgb(mapped);
    srgb = clamp((srgb - 0.5) * CONTRAST + 0.5, vec3(0.0), vec3(1.0));
    srgb = clamp(boostSaturation(srgb, SATURATION), vec3(0.0), vec3(1.0));
    return srgb;
}

#endif // PRISMALUX_TONEMAP_GLSL
