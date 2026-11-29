// ============================================================================
// PrismaLux 1.21.11 — Volumetric Light Shafts, Stained-Glass Sunbeams,
//                     3D Colored Voxel Volumetric Mist & Atmospheric Fog
// Reads: colortex0, depthtex0, shadowtex0/1, shadowcolor0, floodfillSamplerB
// Writes: colortex0 (RGBA16F)
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/atmosphere.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex2;
uniform sampler2D depthtex0;
uniform sampler2D noisetex;
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;

#ifdef PRISMALUX_USE_VOXEL_GI
uniform sampler3D floodfillSamplerB;
#endif

uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjectionInverse;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;

uniform vec3 cameraPosition;
uniform vec3 sunPosition;
uniform vec3 moonPosition;
uniform vec3 shadowLightPosition;
uniform vec3 fogColor;
uniform float far;
uniform float near;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform float viewWidth;
uniform float viewHeight;
uniform float blindness;
uniform ivec2 eyeBrightnessSmooth;
uniform int frameCounter;
uniform int moonPhase;
uniform int isEyeInWater;

#ifdef IS_IRIS
uniform float darknessFactor;
uniform vec3 endFlashPosition;
uniform float endFlashIntensity;
#endif

#ifdef STAGE_VERTEX

varying vec2 vUV;

void main() {
    vUV = gl_MultiTexCoord0.xy;
    gl_Position = ftransform();
}

#endif // STAGE_VERTEX

#ifdef STAGE_FRAGMENT

varying vec2 vUV;

void main() {
    ivec2 pix = ivec2(gl_FragCoord.xy);
    vec2 viewSize = vec2(viewWidth, viewHeight);
    vec2 jitterNDC = getTAAJitterNDC(frameCounter, viewSize);
    float dither = ign(gl_FragCoord.xy, frameCounter);

    vec3 sceneHDR = texelFetch(colortex0, pix, 0).rgb;
    float depth = texelFetch(depthtex0, pix, 0).r;
    vec4 gLightMat = texelFetch(colortex2, pix, 0);
    bool isHand = (int(round(gLightMat.w * 31.0)) == 12);

    vec3 viewPos = screenToViewPos(vUV, depth, isHand, gbufferProjectionInverse, jitterNDC);
    vec3 feetEnd = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
    float rawDist = length(feetEnd);
    vec3 worldRayDir = rawDist > 1e-5 ? (feetEnd / rawDist) : vec3(0.0, 0.0, -1.0);

    vec3 worldSunDir = safeNormalize(mat3(gbufferModelViewInverse) * (sunPosition * 0.01));
    vec3 worldMoonDir = safeNormalize(mat3(gbufferModelViewInverse) * (moonPosition * 0.01));
    vec3 worldShadowLightDir = safeNormalize(mat3(gbufferModelViewInverse) * (shadowLightPosition * 0.01));

    float flashAmt = 0.0;
#ifdef IS_IRIS
    flashAmt = endFlashIntensity;
#endif

    vec3 directLightCol, skyZenithCol, skyHorizonCol;
    getCelestialColors(worldSunDir, worldMoonDir, rainStrength, moonPhase, flashAmt, directLightCol, skyZenithCol, skyHorizonCol);
    vec3 vanillaFogLin = srgbToLinear(fogColor);

    // First-person hand skips atmospheric/volumetric fog so held items stay sharp
    if (isHand) {
        gl_FragData[0] = vec4(sanitizeHDR(sceneHDR), 1.0);
        return;
    }

    bool isSky = (depth >= 0.999999);
    float maxMarchDist = isSky ? min(shadowDistance * 0.85, 112.0) : min(rawDist, min(shadowDistance * 0.92, 112.0));

    // --- 1. Raymarched Volumetric Godrays + Colored Voxel Mist --------------
    vec3 volScatter = vec3(0.0);

#if defined VOLUMETRIC_LIGHT || defined COLORED_VOLUMETRIC_MIST
    if (maxMarchDist > 0.35 && isEyeInWater <= 1) {
        const int steps = VOLUMETRIC_STEPS;
        float invSteps = 1.0 / float(steps);
        float cosTheta = dot(worldRayDir, worldShadowLightDir);
        float phase = dualLobedMie(cosTheta) * 2.35 + 0.08;

        // Outdoor camera factor prevents underground sun-shaft bleed while preserving cave entrance beams!
        float camSkySmooth = float(eyeBrightnessSmooth.y) / 240.0;
        float twilightBoost = 1.0 + exp(-pow(worldSunDir.y / 0.18, 2.0)) * 0.95;
        float rainMistBoost = 1.0 + rainStrength * 1.45;
        float underwaterBoost = (isEyeInWater == 1) ? 2.40 : 1.0;

        vec3 celestialShaftAcc = vec3(0.0);
        vec3 voxelMistAcc = vec3(0.0);

        for (int i = 0; i < steps; i++) {
            float u = (float(i) + dither) * invSteps;
            // Quadratic step distribution: finer detail near camera for colored lantern mist!
            float t = maxMarchDist * mix(u, u * u, 0.45);
            float dt = maxMarchDist * invSteps * mix(1.0, 2.0 * u, 0.45);
            vec3 sampleFeet = worldRayDir * t;
            vec3 sampleWorld = sampleFeet + cameraPosition;

            // Height-based valley mist modulation
            float heightMist = exp(-max(sampleWorld.y - 62.0, 0.0) * 0.022);

#if defined VOLUMETRIC_LIGHT && !defined DIMENSION_NETHER
            vec4 shView = shadowModelView * vec4(sampleFeet, 1.0);
            vec4 shClip = shadowProjection * shView;
            vec3 shScreen = distortShadowClipPos(shClip.xyz) * 0.5 + 0.5;

            if (shScreen.x > 0.002 && shScreen.x < 0.998 &&
                shScreen.y > 0.002 && shScreen.y < 0.998 &&
                shScreen.z > 0.0002 && shScreen.z < 0.9998) {
                float zOp = textureLod(shadowtex1, shScreen.xy, 0.0).r;
                if (shScreen.z <= zOp) {
                    vec3 beamTint = vec3(1.0);
    #ifdef STAINED_GLASS_SHADOWS
                    float zAll = textureLod(shadowtex0, shScreen.xy, 0.0).r;
                    if (shScreen.z > zAll) {
                        vec4 gCol = textureLod(shadowcolor0, shScreen.xy, 0.0);
                        beamTint = mix(vec3(1.0), gCol.rgb * 1.35, clamp(gCol.a, 0.0, 1.0));
                    }
    #endif
                    celestialShaftAcc += beamTint * (heightMist * dt);
                }
            }
#endif

#if defined COLORED_VOLUMETRIC_MIST && defined PRISMALUX_USE_VOXEL_GI
            if (t < VOXEL_HALF_F - 2.0) {
                vec3 voxCoord = feetPlayerToVoxelPos(sampleFeet, cameraPosition);
                if (isInsideVoxelVolume(voxCoord, 1.5)) {
                    vec3 voxRGB = textureLod(floodfillSamplerB, voxCoord / VOXEL_VOLUME_F, 0.0).rgb;
                    float edgeFade = 1.0 - smoothstep(VOXEL_HALF_F - 14.0, VOXEL_HALF_F - 2.0, t);
                    voxelMistAcc += voxRGB * (edgeFade * dt);
                }
            }
#endif
        }

        vec3 shaftColor = directLightCol * celestialShaftAcc * (0.0115 * phase * twilightBoost * rainMistBoost * underwaterBoost * mix(0.35, 1.0, camSkySmooth));
        if (isEyeInWater == 1) {
            shaftColor *= vec3(0.24, 0.82, 0.96);
        }
        if (isSky) {
            shaftColor *= 0.32;
        }

        vec3 coloredMistColor = voxelMistAcc * (0.0185 * COLORED_LIGHT_INTENSITY * FOG_DENSITY * mix(1.0, 1.85, rainStrength));
        volScatter = (shaftColor + coloredMistColor) * VOLUMETRIC_INTENSITY;
    }
#endif

    // --- 2. Analytic Aerial Perspective & Medium Fog ------------------------
    if (!isSky) {
        if (isEyeInWater == 1) {
            // Underwater turquoise volume fog
            float waterFogF = 1.0 - exp(-rawDist * 0.042 / max(WATER_CLARITY, 0.25));
            vec3 uwFogCol = vec3(0.03, 0.22, 0.32) * (directLightCol * 0.28 + skyHorizonCol * 0.65 + vec3(0.02));
            sceneHDR = mix(sceneHDR, uwFogCol, clamp(waterFogF, 0.0, 0.95));
        } else if (isEyeInWater == 2) {
            // Submerged in Lava
            float lavaFogF = 1.0 - exp(-rawDist * 0.65);
            sceneHDR = mix(sceneHDR, vec3(1.80, 0.32, 0.03), clamp(lavaFogF, 0.0, 0.98));
        } else if (isEyeInWater == 3) {
            // Submerged in Powder Snow
            float snowFogF = 1.0 - exp(-rawDist * 0.55);
            sceneHDR = mix(sceneHDR, vec3(0.72, 0.84, 0.95) * (skyHorizonCol + vec3(0.15)), clamp(snowFogF, 0.0, 0.98));
        } else {
#if defined DIMENSION_NETHER
            float netherDensity = 0.0095 * FOG_DENSITY;
            float fogFactor = 1.0 - exp(-rawDist * netherDensity);
            float borderFade = smoothstep(far * 0.68, far * 0.98, rawDist);
            fogFactor = clamp(max(fogFactor, borderFade), 0.0, 1.0);
            vec3 nFog = max(vanillaFogLin, vec3(0.08, 0.025, 0.015)) * (1.15 * AMBIENT_INTENSITY);
            sceneHDR = mix(sceneHDR, nFog, fogFactor);
#elif defined DIMENSION_END
            float endDensity = 0.0028 * FOG_DENSITY;
            float fogFactor = clamp(max(1.0 - exp(-rawDist * endDensity), smoothstep(far * 0.72, far * 0.99, rawDist)), 0.0, 1.0);
            vec3 eFog = skyHorizonCol * 0.55;
            sceneHDR = mix(sceneHDR, eFog, fogFactor);
#else
            float twilightMist = exp(-pow(worldSunDir.y / 0.16, 2.0)) * 0.65;
            float baseDensity = (0.0014 + rainStrength * 0.0048 + twilightMist * 0.0016) * FOG_DENSITY;
            float camOutdoors = smoothstep(0.05, 0.45, float(eyeBrightnessSmooth.y) / 240.0);
            float aerialFactor = (1.0 - exp(-rawDist * baseDensity)) * mix(0.20, 1.0, camOutdoors);
            float borderFog = smoothstep(far * 0.76, far * 0.995, rawDist) * camOutdoors;
            float totalFog = clamp(max(aerialFactor, borderFog * 0.88), 0.0, 0.96);

            float cosS = dot(worldRayDir, worldSunDir);
            vec3 aerialColor = skyHorizonCol + directLightCol * (hgPhase(cosS, 0.62) * 0.35 * (1.0 - rainStrength * 0.8));
            sceneHDR = mix(sceneHDR, aerialColor, totalFog);
#endif
        }
    }

    sceneHDR += volScatter;

    // Blindness & Warden Darkness status effects
    float darkEffect = clamp(blindness, 0.0, 1.0);
#ifdef IS_IRIS
    darkEffect = max(darkEffect, clamp(darknessFactor, 0.0, 1.0));
#endif
    if (darkEffect > 0.001) {
        float darkFog = smoothstep(2.0, mix(24.0, 5.5, darkEffect), rawDist);
        sceneHDR *= (1.0 - darkFog * darkEffect * 0.96);
    }

    gl_FragData[0] = vec4(sanitizeHDR(sceneHDR), 1.0);
}

#endif // STAGE_FRAGMENT
