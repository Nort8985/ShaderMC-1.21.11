#ifndef PRISMALUX_SHADOWS_GLSL
#define PRISMALUX_SHADOWS_GLSL

#include "/lib/common.glsl"

// --- Soft Vogel-Disk PCF + Stained Glass Chromatic Shadow Evaluation --------
vec3 computeCelestialShadow(
    sampler2D shadowTexAll,
    sampler2D shadowTexOpaque,
    sampler2D shadowCol0,
    vec3 feetPlayerPos,
    vec3 worldGeoNormal,
    vec3 worldLightDir,
    mat4 shModelView,
    mat4 shProj,
    float ditherNoise,
    float sssAmount
) {
#if defined DIMENSION_NETHER
    return vec3(0.0);
#else
    float distSq = dot(feetPlayerPos, feetPlayerPos);
    float maxDist = shadowDistance - 6.0;
    float distanceFade = 1.0 - smoothstep((maxDist - 16.0) * (maxDist - 16.0), maxDist * maxDist, distSq);
    if (distanceFade <= 0.001) {
        return vec3(1.0);
    }

    float NdotL = dot(worldGeoNormal, worldLightDir);
    // Normal offset bias scaled smoothly with shadow distortion & grazing angle
    vec4 rawShadowView = shModelView * vec4(feetPlayerPos, 1.0);
    vec4 rawShadowClip = shProj * rawShadowView;
    float distortFactor = getShadowDistortFactor(rawShadowClip.xy);

    float worldTexelSize = (shadowDistance * 2.0) / float(shadowMapResolution);
    float normalBiasScale = worldTexelSize * distortFactor * mix(2.2, 0.85, clamp(abs(NdotL), 0.0, 1.0));
    vec3 biasedFeetPos = feetPlayerPos + worldGeoNormal * normalBiasScale;

    vec4 shView = shModelView * vec4(biasedFeetPos, 1.0);
    vec4 shClip = shProj * shView;
    vec3 distortedClip = distortShadowClipPos(shClip.xyz);
    vec3 shadowScreen = distortedClip * 0.5 + 0.5;

    if (shadowScreen.x <= 0.002 || shadowScreen.x >= 0.998 ||
        shadowScreen.y <= 0.002 || shadowScreen.y >= 0.998 ||
        shadowScreen.z <= 0.0001 || shadowScreen.z >= 0.9999) {
        return vec3(1.0);
    }

    float depthBias = (0.00032 * distortFactor) + 0.00015 * (1.0 - clamp(NdotL, 0.0, 1.0));
    if (sssAmount > 0.25) {
        depthBias *= 1.35;
    }
    float compareZ = shadowScreen.z - depthBias;

    float filterRadius = (1.35 * SHADOW_SOFTNESS) / float(shadowMapResolution);
    float baseAngle = ditherNoise * TAU;

    vec3 shadowSum = vec3(0.0);
    const int tapCount = SHADOW_SAMPLES;
    float invTapCount = 1.0 / float(tapCount);

    for (int i = 0; i < tapCount; i++) {
        float r = sqrt((float(i) + 0.5) * invTapCount) * filterRadius;
        float theta = float(i) * GOLDEN_ANGLE + baseAngle;
        vec2 offset = vec2(cos(theta), sin(theta)) * r;
        vec2 sampleUV = shadowScreen.xy + offset;

        float zOpaque = textureLod(shadowTexOpaque, sampleUV, 0.0).r;
        if (compareZ > zOpaque) {
            // Fully occluded by opaque terrain/entity
            continue;
        }

#ifdef STAINED_GLASS_SHADOWS
        float zAll = textureLod(shadowTexAll, sampleUV, 0.0).r;
        if (compareZ > zAll) {
            vec4 glassCol = textureLod(shadowCol0, sampleUV, 0.0);
            vec3 tinted = mix(vec3(1.0), glassCol.rgb, clamp(glassCol.a, 0.0, 1.0));
            shadowSum += tinted;
        } else {
            shadowSum += vec3(1.0);
        }
#else
        shadowSum += vec3(1.0);
#endif
    }

    vec3 filteredShadow = shadowSum * invTapCount;
    return mix(vec3(1.0), filteredShadow, distanceFade);
#endif
}

// --- Screen-Space Contact Shadows (Micro-Relief & Grass Detail) -------------
float computeContactShadow(
    sampler2D depthTex,
    vec3 viewPos,
    vec3 viewLightDir,
    mat4 proj,
    mat4 projInv,
    float ditherNoise,
    bool isHand
) {
#ifndef CONTACT_SHADOWS
    return 1.0;
#else
    if (isHand) return 1.0;
    float viewDist = length(viewPos);
    if (viewDist > 42.0) return 1.0;

    float rayLen = mix(0.28, 0.85, clamp(viewDist / 42.0, 0.0, 1.0));
    vec3 rayStep = viewLightDir * (rayLen / 6.0);
    vec3 currView = viewPos + rayStep * (0.35 + ditherNoise * 0.65);

    for (int i = 0; i < 6; i++) {
        vec3 sc = viewToScreenPos(currView, proj);
        if (sc.x < 0.001 || sc.x > 0.999 || sc.y < 0.001 || sc.y > 0.999) {
            break;
        }
        float sceneDepth = textureLod(depthTex, sc.xy, 0.0).r;
        if (sceneDepth >= 0.99999) {
            currView += rayStep;
            continue;
        }
        vec4 sv = projInv * vec4(sc.xy * 2.0 - 1.0, sceneDepth * 2.0 - 1.0, 1.0);
        float sceneViewZ = sv.z / sv.w;
        float diffTowardCam = sceneViewZ - currView.z;
        float thickness = 0.08 + viewDist * 0.015;
        if (diffTowardCam > 0.012 && diffTowardCam < thickness) {
            float fade = 1.0 - smoothstep(28.0, 42.0, viewDist);
            return mix(1.0, 0.22, fade);
        }
        currView += rayStep;
    }
    return 1.0;
#endif
}

// --- 8-Tap Hemisphere Screen-Space Ambient Occlusion (SSAO) -----------------
float computeSSAO(
    sampler2D depthTex,
    vec2 uv,
    vec3 viewPos,
    vec3 viewNormal,
    mat4 proj,
    mat4 projInv,
    vec2 jitterNDC,
    float ditherNoise,
    bool isHand
) {
#ifndef ENABLE_SSAO
    return 1.0;
#else
    if (isHand) return 1.0;
    float dist = -viewPos.z;
    if (dist <= 0.05 || dist > 96.0) return 1.0;

    float radiusWorld = clamp(0.58, 0.25, 0.85);
    vec2 projRadius = vec2(proj[0][0], proj[1][1]) * (radiusWorld / max(dist, 0.4)) * 0.5;
    projRadius = clamp(projRadius, vec2(0.0015), vec2(0.045));

    float baseAng = ditherNoise * TAU;
    float occ = 0.0;

    for (int i = 0; i < 8; i++) {
        float fi = (float(i) + 0.5) / 8.0;
        float r = sqrt(fi);
        float ang = float(i) * GOLDEN_ANGLE + baseAng;
        vec2 offsetUV = uv + vec2(cos(ang), sin(ang)) * (r * projRadius);
        if (offsetUV.x < 0.001 || offsetUV.x > 0.999 || offsetUV.y < 0.001 || offsetUV.y > 0.999) {
            continue;
        }
        float sDepth = textureLod(depthTex, offsetUV, 0.0).r;
        if (sDepth >= 0.99999) continue;

        vec3 sampleView = screenToViewPos(offsetUV, sDepth, false, projInv, jitterNDC);
        vec3 delta = sampleView - viewPos;
        float deltaLen = length(delta);
        if (deltaLen > 1e-4) {
            vec3 dir = delta / deltaLen;
            float horizon = max(dot(viewNormal, dir) - 0.08, 0.0);
            float rangeCheck = smoothstep(radiusWorld * 2.2, radiusWorld * 0.35, deltaLen);
            occ += horizon * rangeCheck;
        }
    }

    float ao = 1.0 - clamp((occ / 8.0) * 1.65 * ambientOcclusionLevel, 0.0, 0.78);
    float distFade = 1.0 - smoothstep(64.0, 96.0, dist);
    return mix(1.0, ao, distFade);
#endif
}

#endif // PRISMALUX_SHADOWS_GLSL
