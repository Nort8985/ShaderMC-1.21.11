#ifndef PRISMALUX_WATER_GLSL
#define PRISMALUX_WATER_GLSL

#include "/lib/common.glsl"

// --- Multi-Octave Animated Water Wave Height & Normal -----------------------
float sampleWaterWaveHeight(sampler2D noiseSampler, vec2 xz, float timeSec) {
    float t = timeSec * WIND_SPEED;
    vec2 uv1 = xz * 0.032 + vec2(t * 0.022, t * 0.014);
    vec2 uv2 = xz * 0.078 + vec2(-t * 0.019, t * 0.027);
    vec2 uv3 = xz * 0.190 + vec2(t * 0.031, -t * 0.024);

    float w1 = textureLod(noiseSampler, uv1, 0.0).r;
    float w2 = textureLod(noiseSampler, uv2, 0.0).r;
    float w3 = 1.0 - textureLod(noiseSampler, uv3, 0.0).g;

    float swell = sin(xz.x * 0.65 + xz.y * 0.42 + t * 1.45) * 0.22;
    return (w1 * 0.48 + w2 * 0.32 + w3 * 0.20 + swell) * WATER_WAVE_STRENGTH;
}

vec3 computeWaterWaveNormal(sampler2D noiseSampler, vec3 worldPos, vec3 baseWorldNormal, float timeSec) {
    // Apply full waves on horizontal water surfaces, gentle vertical flow on waterfalls
    if (abs(baseWorldNormal.y) > 0.55) {
        float eps = 0.16;
        float hC = sampleWaterWaveHeight(noiseSampler, worldPos.xz, timeSec);
        float hX = sampleWaterWaveHeight(noiseSampler, worldPos.xz + vec2(eps, 0.0), timeSec);
        float hZ = sampleWaterWaveHeight(noiseSampler, worldPos.xz + vec2(0.0, eps), timeSec);
        vec3 n = vec3(-(hX - hC) * 0.85, 1.0, -(hZ - hC) * 0.85);
        if (baseWorldNormal.y < 0.0) n.y = -n.y;
        return safeNormalize(n);
    } else {
        // Flowing waterfall ripples
        vec2 flowUV = vec2(worldPos.x + worldPos.z, worldPos.y * 0.65 + timeSec * 1.6);
        float r1 = textureLod(noiseSampler, flowUV * 0.08, 0.0).r - 0.5;
        float r2 = textureLod(noiseSampler, flowUV * 0.19, 0.0).g - 0.5;
        return safeNormalize(baseWorldNormal + vec3(r1, r2 * 0.5, -r1) * (0.28 * WATER_WAVE_STRENGTH));
    }
}

// --- Underwater Chromatic Worley Caustics -----------------------------------
vec3 computeUnderwaterCaustics(sampler2D noiseSampler, vec3 worldPos, vec3 worldLightDir, float timeSec) {
#ifndef WATER_CAUSTICS
    return vec3(0.0);
#else
    vec2 projXZ = worldPos.xz - worldLightDir.xz * (worldPos.y / max(abs(worldLightDir.y), 0.35));
    float t = timeSec * 0.032;

    vec2 uvA = projXZ * 0.065 + vec2(t, t * 0.72);
    vec2 uvB = projXZ * 0.082 - vec2(t * 0.84, -t * 0.61);

    // Subtle chromatic dispersion across R/G/B channels
    float disp = 0.0028;
    float cR = (1.0 - textureLod(noiseSampler, uvA + vec2(disp, 0.0), 0.0).g) *
               (1.0 - textureLod(noiseSampler, uvB - vec2(disp, 0.0), 0.0).g);
    float cG = (1.0 - textureLod(noiseSampler, uvA, 0.0).g) *
               (1.0 - textureLod(noiseSampler, uvB, 0.0).g);
    float cB = (1.0 - textureLod(noiseSampler, uvA - vec2(disp, 0.0), 0.0).g) *
               (1.0 - textureLod(noiseSampler, uvB + vec2(disp, 0.0), 0.0).g);

    vec3 caustics = pow(max(vec3(cR, cG, cB), vec3(0.0)), vec3(2.4)) * 2.8;
    return caustics;
#endif
}

// --- Screen-Space Raymarched Reflections (SSR) ------------------------------
vec3 traceSSR(
    sampler2D litOpaqueTex,
    sampler2D opaqueDepthTex,
    vec3 viewPos,
    vec3 viewReflectDir,
    mat4 proj,
    mat4 projInv,
    float ditherNoise,
    out float hitMask
) {
    hitMask = 0.0;
#ifndef WATER_SSR
    return vec3(0.0);
#else
    if (viewReflectDir.z > 0.75) {
        // Ray pointing strongly backward behind camera
        return vec3(0.0);
    }

    const int steps = SSR_STEPS;
    float startDist = max(0.18, -viewPos.z * 0.03);
    vec3 currPos = viewPos + viewReflectDir * (startDist * (0.5 + ditherNoise * 0.5));
    float stepSize = max(0.32, -viewPos.z * 0.065);

    vec3 prevPos = viewPos;
    bool hit = false;

    for (int i = 0; i < steps; i++) {
        vec3 sc = viewToScreenPos(currPos, proj);
        if (sc.x <= 0.002 || sc.x >= 0.998 || sc.y <= 0.002 || sc.y >= 0.998 || sc.z >= 0.9999) {
            break;
        }
        float d = textureLod(opaqueDepthTex, sc.xy, 0.0).r;
        if (d < 0.99995) {
            vec4 sv = projInv * vec4(sc.xy * 2.0 - 1.0, d * 2.0 - 1.0, 1.0);
            float sceneZ = sv.z / sv.w;
            float depthDiff = sceneZ - currPos.z;
            float maxThick = stepSize * 2.4 + 0.35;
            if (depthDiff > 0.0 && depthDiff < maxThick) {
                hit = true;
                break;
            }
        }
        prevPos = currPos;
        stepSize *= 1.16;
        currPos += viewReflectDir * stepSize;
    }

    if (!hit) {
        return vec3(0.0);
    }

    // 4-step binary search refinement for razor-clean reflection edges!
    vec3 lo = prevPos;
    vec3 hi = currPos;
    for (int j = 0; j < 4; j++) {
        vec3 mid = (lo + hi) * 0.5;
        vec3 sc = viewToScreenPos(mid, proj);
        float d = textureLod(opaqueDepthTex, sc.xy, 0.0).r;
        vec4 sv = projInv * vec4(sc.xy * 2.0 - 1.0, d * 2.0 - 1.0, 1.0);
        float sceneZ = sv.z / sv.w;
        if (sceneZ > mid.z) {
            hi = mid;
        } else {
            lo = mid;
        }
    }

    vec3 hitScreen = viewToScreenPos(hi, proj);
    vec2 edgeDist = min(hitScreen.xy, 1.0 - hitScreen.xy);
    float edgeFade = smoothstep(0.0, 0.09, min(edgeDist.x, edgeDist.y));
    float camBackFade = 1.0 - smoothstep(0.25, 0.72, viewReflectDir.z);
    hitMask = clamp(edgeFade * camBackFade, 0.0, 1.0);

    return sanitizeHDR(textureLod(litOpaqueTex, hitScreen.xy, 0.0).rgb);
#endif
}

#endif // PRISMALUX_WATER_GLSL
