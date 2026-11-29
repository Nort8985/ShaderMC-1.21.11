// ============================================================================
// PrismaLux 1.21.11 — Post-Deferred Translucent Forward + Refracted PBR
// Handles: Water (Refraction, Beer-Lambert, Caustics, Foam, SSR, Colored Glints),
//          Stained Glass, Portals, Translucent Entities, Particles & Weather
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/colored_lights.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/pbr.glsl"
#include "/lib/shadows.glsl"
#include "/lib/water.glsl"
#include "/lib/waving.glsl"

uniform sampler2D gtexture;
uniform sampler2D colortex4;
uniform sampler2D depthtex1;
uniform sampler2D noisetex;
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;

#ifdef PRISMALUX_USE_VOXEL_GI
uniform sampler3D floodfillSamplerB;
#endif

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;

uniform vec3 cameraPosition;
uniform vec3 sunPosition;
uniform vec3 moonPosition;
uniform vec3 shadowLightPosition;
uniform vec3 fogColor;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;
uniform int moonPhase;
uniform int isEyeInWater;
uniform int heldItemId;
uniform int heldItemId2;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;
uniform int entityId;
uniform int blockEntityId;
uniform vec4 entityColor;

#ifdef IS_IRIS
uniform vec3 endFlashPosition;
uniform float endFlashIntensity;
#endif

#ifdef STAGE_VERTEX

#ifdef TRANS_MODE_WATER
attribute vec4 mc_Entity;
attribute vec2 mc_midTexCoord;
attribute vec4 at_tangent;
#endif

varying vec2 vTexCoord;
varying vec2 vLmCoord;
varying vec4 vColor;
varying vec3 vWorldNormal;
varying vec3 vFeetPlayerPos;
varying vec3 vViewPos;
flat varying int vBlockId;

void main() {
    vTexCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vLmCoord = clamp((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy, vec2(0.0), vec2(1.0));
    vColor = gl_Color;

    int blockId = 0;
#ifdef TRANS_MODE_WATER
    blockId = int(floor(mc_Entity.x + 0.5));
#endif
#ifdef TRANS_MODE_BLOCK
    if (blockEntityId >= 10000 && blockEntityId < 65535) {
        blockId = blockEntityId;
    }
#endif
    vBlockId = blockId;

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 feetPlayerPos = (gbufferModelViewInverse * viewPos).xyz;

#ifdef TRANS_MODE_WATER
    vec3 windDisp = computeWindDisplacement(
        blockId,
        feetPlayerPos + cameraPosition,
        vTexCoord,
        mc_midTexCoord,
        vLmCoord.y,
        rainStrength,
        frameTimeCounter
    );
    if (dot(windDisp, windDisp) > 1e-10) {
        feetPlayerPos += windDisp;
        viewPos = gbufferModelView * vec4(feetPlayerPos, 1.0);
    }
#endif

    vViewPos = viewPos.xyz;
    vFeetPlayerPos = feetPlayerPos;

    vec3 viewN = safeNormalize(gl_NormalMatrix * gl_Normal);
    vWorldNormal = safeNormalize(mat3(gbufferModelViewInverse) * viewN);

    vec4 clipPos = gl_ProjectionMatrix * viewPos;
#ifndef TRANS_MODE_HAND_WATER
    vec2 jitter = getTAAJitterNDC(frameCounter, vec2(viewWidth, viewHeight));
    clipPos.xy += jitter * clipPos.w;
#endif
    gl_Position = clipPos;
}

#endif // STAGE_VERTEX

#ifdef STAGE_FRAGMENT

varying vec2 vTexCoord;
varying vec2 vLmCoord;
varying vec4 vColor;
varying vec3 vWorldNormal;
varying vec3 vFeetPlayerPos;
varying vec3 vViewPos;
flat varying int vBlockId;

void main() {
    vec4 rawTex = texture2D(gtexture, vTexCoord);

#ifdef TRANS_MODE_WATER
    // With separateAo = true, vColor.a is AO on terrain translucents!
    float vertAO = clamp(vColor.a, 0.25, 1.0);
    float alpha = rawTex.a;
#else
    float vertAO = 1.0;
    float alpha = rawTex.a * vColor.a;
#endif

    if (alpha < 0.01) {
        discard;
    }

    vec2 viewSize = vec2(viewWidth, viewHeight);
    vec2 screenUV = gl_FragCoord.xy / max(viewSize, vec2(1.0));
    vec2 jitterNDC = getTAAJitterNDC(frameCounter, viewSize);
    float dither = ign(gl_FragCoord.xy, frameCounter);

    vec3 worldPos = vFeetPlayerPos + cameraPosition;
    vec3 worldViewDir = safeNormalize(-vFeetPlayerPos + gbufferModelViewInverse[3].xyz);

    vec3 worldSunDir = safeNormalize(mat3(gbufferModelViewInverse) * (sunPosition * 0.01));
    vec3 worldMoonDir = safeNormalize(mat3(gbufferModelViewInverse) * (moonPosition * 0.01));
    vec3 worldShadowLightDir = safeNormalize(mat3(gbufferModelViewInverse) * (shadowLightPosition * 0.01));

    float flashAmt = 0.0;
    vec3 worldEndFlashDir = worldShadowLightDir;
#ifdef IS_IRIS
    flashAmt = endFlashIntensity;
    if (dot(endFlashPosition, endFlashPosition) > 0.01) {
        worldEndFlashDir = safeNormalize(mat3(gbufferModelViewInverse) * (endFlashPosition * 0.01));
    }
#endif

    vec3 directLightCol, skyZenithCol, skyHorizonCol;
    getCelestialColors(worldSunDir, worldMoonDir, rainStrength, moonPhase, flashAmt, directLightCol, skyZenithCol, skyHorizonCol);

    vec3 vanillaFogLin = srgbToLinear(fogColor);

    // Sample 3D Voxel Colored Light at this translucent point
    vec3 voxelLightDir = vWorldNormal;
    vec3 coloredBlockIrr = vec3(0.0);
#ifdef PRISMALUX_USE_VOXEL_GI
    float voxFade;
    coloredBlockIrr = sampleVoxelLightWithGradient(
        floodfillSamplerB, vFeetPlayerPos, vWorldNormal, cameraPosition, vLmCoord.x, voxelLightDir, voxFade
    );
#else
    coloredBlockIrr = vec3(1.00, 0.62, 0.28) * (pow(vLmCoord.x, 2.3) * 1.15 * COLORED_LIGHT_INTENSITY);
#endif

    // Dual-hand colored light on world translucent surfaces (never self-blasting hand or player)
#if defined DYNAMIC_HANDLIGHT && !defined TRANS_MODE_HAND_WATER
    bool isPlayerEntity = false;
#ifdef TRANS_MODE_ENTITIES
    isPlayerEntity = (entityId == 30200);
#endif
    if (!isPlayerEntity) {
        vec3 hMain = getHeldItemColoredLight(heldItemId, heldBlockLightValue, frameTimeCounter);
        vec3 hOff  = getHeldItemColoredLight(heldItemId2, heldBlockLightValue2, frameTimeCounter);
        float playerDist2 = dot(vFeetPlayerPos, vFeetPlayerPos);
        if (playerDist2 < 225.0) {
            float hAtt = (1.0 / (2.2 + 0.32 * playerDist2)) * (1.0 - smoothstep(10.5, 15.5, sqrt(playerDist2)));
            coloredBlockIrr += (hMain + hOff) * hAtt * 0.85;
        }
    }
#endif

    // ========================================================================
    // PATH A: Realistic Water (Refraction, Beer-Lambert, Caustics, Foam, SSR)
    // ========================================================================
#ifdef TRANS_MODE_WATER
    if (vBlockId == 10200) {
        vec3 baseN = safeNormalize(vWorldNormal);
        vec3 waveWorldN = computeWaterWaveNormal(noisetex, worldPos, baseN, frameTimeCounter);
        if (isEyeInWater == 1 && dot(waveWorldN, worldViewDir) < 0.0) {
            waveWorldN = -waveWorldN;
        }

        // Compute refracted background UV & true opaque depth behind water
        vec2 waveScreenDelta = (mat3(gbufferModelView) * (waveWorldN - baseN)).xy;
        vec2 refractOffset = waveScreenDelta * (0.045 / max(-vViewPos.z * 0.25 + 1.0, 1.0));
        vec2 refractUV = clamp(screenUV + refractOffset, vec2(0.002), vec2(0.998));

        float opaqueDepthRefr = textureLod(depthtex1, refractUV, 0.0).r;
        vec3 opaqueViewRefr = screenToViewPos(refractUV, opaqueDepthRefr, false, gbufferProjectionInverse, jitterNDC);
        if (-opaqueViewRefr.z < -vViewPos.z - 0.02) {
            // Foreground object occluding refracted sample: revert to unperturbed pixel!
            refractUV = screenUV;
            opaqueDepthRefr = texelFetch(depthtex1, ivec2(gl_FragCoord.xy), 0).r;
            opaqueViewRefr = screenToViewPos(screenUV, opaqueDepthRefr, false, gbufferProjectionInverse, jitterNDC);
        }

        vec3 refractedScene = textureLod(colortex4, refractUV, 0.0).rgb;
        float waterThickness = max(0.0, (-opaqueViewRefr.z) - (-vViewPos.z));

        // Add shimmering underwater caustics onto submerged seafloor!
        if (opaqueDepthRefr < 0.9999 && isEyeInWater == 0 && waterThickness < 28.0) {
            vec3 seafloorFeet = (gbufferModelViewInverse * vec4(opaqueViewRefr, 1.0)).xyz;
            vec3 seafloorWorld = seafloorFeet + cameraPosition;
            vec3 caust = computeUnderwaterCaustics(noisetex, seafloorWorld, worldShadowLightDir, frameTimeCounter);
            float shallowFade = smoothstep(0.05, 0.85, waterThickness) * (1.0 - smoothstep(12.0, 28.0, waterThickness));
            refractedScene += refractedScene * caust * (directLightCol * 0.38 * shallowFade * pow(vLmCoord.y, 2.0));
        }

        // Beer-Lambert wavelength-selective absorption (absorbs red fastest -> lush turquoise/sapphire!)
        vec3 biomeTint = srgbToLinear(max(vColor.rgb, vec3(0.15)));
        vec3 sigmaAbsorb = vec3(0.42, 0.11, 0.065) / max(WATER_CLARITY, 0.2);
        vec3 transmittance = exp(-sigmaAbsorb * min(waterThickness, 40.0));

        vec3 sunShadow = computeCelestialShadow(
            shadowtex0, shadowtex1, shadowcolor0,
            vFeetPlayerPos, baseN, worldShadowLightDir,
            shadowModelView, shadowProjection, dither, 0.4
        );

        vec3 scatterTint = mix(vec3(0.04, 0.28, 0.36), biomeTint * 0.55, 0.45);
        vec3 inScatterLight = directLightCol * sunShadow * 0.28
                            + mix(skyHorizonCol, skyZenithCol, 0.6) * pow(vLmCoord.y, 1.8) * 0.55
                            + coloredBlockIrr * 0.85;
        vec3 waterBodyHDR = refractedScene * transmittance + scatterTint * inScatterLight * (1.0 - transmittance);

        // Shoreline Foam
#ifdef WATER_FOAM
        if (isEyeInWater == 0 && abs(baseN.y) > 0.65 && waterThickness > 0.001 && waterThickness < 0.55) {
            float foamCell = 1.0 - textureLod(noisetex, worldPos.xz * 0.14 + vec2(frameTimeCounter * 0.02), 0.0).g;
            float edgeLine = 1.0 - smoothstep(0.02, 0.48, waterThickness);
            float foamMask = smoothstep(0.32, 0.78, edgeLine + foamCell * 0.42) * edgeLine;
            vec3 foamLit = (directLightCol * sunShadow * 0.32 + skyHorizonCol * pow(vLmCoord.y, 1.6) + coloredBlockIrr) * 0.85;
            waterBodyHDR = mix(waterBodyHDR, foamLit, clamp(foamMask * 0.78, 0.0, 0.85));
        }
#endif

        // Fresnel Sky + SSR Reflection on Rippled Water Surface
        float NdotV = max(dot(waveWorldN, worldViewDir), 1e-4);
        float fresnel = clamp(0.022 + 0.978 * pow(1.0 - NdotV, 5.0), 0.02, 0.96);
        if (isEyeInWater == 1) {
            fresnel *= 0.42;
        }

        vec3 worldReflDir = reflect(-worldViewDir, waveWorldN);
        vec3 viewReflDir = safeNormalize(mat3(gbufferModelView) * worldReflDir);

        vec3 skyRefl = renderSkyAndClouds(
            noisetex, worldReflDir, worldSunDir, worldMoonDir,
            cameraPosition, vanillaFogLin, frameTimeCounter,
            rainStrength, moonPhase, flashAmt, worldEndFlashDir
        ) * mix(0.18, 1.0, pow(vLmCoord.y, 1.5));

        float ssrHit = 0.0;
        vec3 ssrCol = traceSSR(
            colortex4, depthtex1, vViewPos, viewReflDir,
            gbufferProjection, gbufferProjectionInverse, dither, ssrHit
        );
        vec3 finalRefl = mix(skyRefl, ssrCol, ssrHit);

        // Crisp Solar/Lunar GGX Glints + Colored Voxel Specular Glints on Waves!
        vec3 sunSpec = evaluatePBRDirect(
            vec3(0.0), waveWorldN, worldViewDir, worldShadowLightDir,
            directLightCol * sunShadow * PI, 0.94, 0.025, 0.0, true
        );
        vec3 coloredWaveSpec = vec3(0.0);
#ifdef COLORED_LIGHT_SPECULAR
        if (dot(coloredBlockIrr, coloredBlockIrr) > 1e-5) {
            coloredWaveSpec = evaluatePBRDirect(
                vec3(0.0), waveWorldN, worldViewDir, voxelLightDir,
                coloredBlockIrr * (1.8 * PI), 0.90, 0.03, 0.0, true
            );
        }
#endif

        vec3 finalWater = mix(waterBodyHDR, finalRefl, fresnel) + sunSpec + coloredWaveSpec;
        gl_FragData[0] = vec4(sanitizeHDR(finalWater), 1.0);
        return;
    }
#endif

    // ========================================================================
    // PATH B: Stained Glass, Portals, Ice, Translucent Entities/Items, Particles & Weather
    // ========================================================================
    vec3 baseSrgb = rawTex.rgb * vColor.rgb;
#ifdef TRANS_MODE_ENTITIES
    if (entityColor.a > 0.001) {
        baseSrgb = mix(baseSrgb, entityColor.rgb, clamp(entityColor.a, 0.0, 1.0));
    }
#endif
    vec3 albedoLin = srgbToLinear(saturate3(baseSrgb));
    vec3 worldN = safeNormalize(vWorldNormal);

    // Weather (Rain / Snow) subtle translucent streak lighting
#ifdef TRANS_MODE_WEATHER
    vec3 rainLit = (directLightCol * 0.18 + skyHorizonCol * 0.75 + coloredBlockIrr * 0.85) * albedoLin;
    gl_FragData[0] = vec4(sanitizeHDR(rainLit), clamp(alpha * 0.42, 0.0, 0.65));
    return;
#endif

    // Particles (sparks, flames, soul flames, copper flames, petals, smoke!)
#ifdef TRANS_MODE_PARTICLES
    float isBrightParticle = smoothstep(0.65, 0.98, vLmCoord.x);
    vec3 partAmbient = mix(skyHorizonCol * 0.45, skyZenithCol, 0.5) * pow(vLmCoord.y, 1.7)
                     + directLightCol * 0.25 * pow(vLmCoord.y, 2.0)
                     + coloredBlockIrr
                     + vec3(CAVE_MIN_BRIGHTNESS);
    vec3 partGlow = boostSaturation(albedoLin, 1.25) * (isBrightParticle * 2.20 * EMISSIVE_BRIGHTNESS);
    vec3 partHDR = albedoLin * partAmbient + partGlow;
    gl_FragData[0] = vec4(sanitizeHDR(partHDR), alpha);
    return;
#endif

    // Block / Radiant-Mob Emissive (never applies to player or items!)
    vec3 emitHue;
    float emitStr;
    vec3 portalGlow = vec3(0.0);
    if (vBlockId >= 10101 && getBlockEmitterData(vBlockId, worldPos, frameTimeCounter, emitHue, emitStr)) {
        portalGlow = mix(albedoLin, emitHue, 0.45) * (emitStr * 2.85 * EMISSIVE_BRIGHTNESS);
    }
#ifdef TRANS_MODE_ENTITIES
    vec3 entHue;
    float entStr;
    if (entityId >= 30101 && entityId <= 30107 && getEntityEmitterData(entityId, entHue, entStr)) {
        if (entityId == 30106) {
            float sculkSpot = smoothstep(0.08, 0.26, albedoLin.b + albedoLin.g * 0.5 - albedoLin.r * 1.2);
            portalGlow += entHue * (sculkSpot * entStr * 1.9 * EMISSIVE_BRIGHTNESS);
        } else if (entityId == 30107) {
            float eyeSpot = smoothstep(0.18, 0.48, albedoLin.r - albedoLin.b * 1.4);
            portalGlow += entHue * (eyeSpot * entStr * 2.8 * EMISSIVE_BRIGHTNESS);
        } else {
            portalGlow += mix(albedoLin, entHue, 0.45) * (entStr * 2.10 * EMISSIVE_BRIGHTNESS);
        }
    }
#endif

    vec3 shadowRGB = vec3(1.0);
    float caveSkyGate = 1.0;
#ifdef DIMENSION_OVERWORLD
    caveSkyGate = smoothstep(0.02, 0.25, vLmCoord.y);
#endif
#ifndef DIMENSION_NETHER
#ifdef TRANS_MODE_HAND_WATER
    shadowRGB = vec3(caveSkyGate);
#else
    if (caveSkyGate > 0.001) {
        shadowRGB = computeCelestialShadow(
            shadowtex0, shadowtex1, shadowcolor0,
            vFeetPlayerPos, worldN, worldShadowLightDir,
            shadowModelView, shadowProjection, dither, 0.0
        ) * caveSkyGate;
    } else {
        shadowRGB = vec3(0.0);
    }
#endif
#endif

#ifdef DIMENSION_NETHER
    vec3 ambientIrr = mix(vanillaFogLin * 0.58 + vec3(0.040, 0.014, 0.008), vec3(0.085, 0.032, 0.020), worldN.y * 0.5 + 0.5);
#elif defined DIMENSION_END
    vec3 ambientIrr = vec3(0.050, 0.036, 0.078) * (0.75 + 0.25 * worldN.y) + directLightCol * flashAmt * 0.28;
#else
    float skyFactor = pow(vLmCoord.y, 1.85);
    float hemiUp = clamp(worldN.y * 0.45 + 0.55, 0.0, 1.0);
    vec3 skyIrradiance = mix(skyHorizonCol * 0.55, skyZenithCol * 1.20, hemiUp);
    vec3 groundBounce = (directLightCol * 0.07 + skyHorizonCol * 0.22) * clamp(-worldN.y * 0.5 + 0.5, 0.0, 1.0);
    vec3 ambientIrr = (skyIrradiance + groundBounce) * skyFactor + vec3(CAVE_MIN_BRIGHTNESS);
#endif

    float transSmooth = clamp(0.08 + luma(albedoLin) * 0.14, 0.05, 0.26);
    vec3 directLit = vec3(0.0);
#ifndef DIMENSION_NETHER
    directLit = evaluatePBRDirect(
        albedoLin, worldN, worldViewDir, worldShadowLightDir,
        directLightCol * shadowRGB * PI,
        transSmooth, 0.04, 0.0, true
    );
#endif

    float voxDirW = max(dot(worldN, voxelLightDir), 0.0) * 0.58 + 0.42;
    vec3 voxelLit = albedoLin * coloredBlockIrr * voxDirW;

    vec3 litTrans = (directLit + albedoLin * ambientIrr + voxelLit) * vertAO + portalGlow;

    // Crisp Glass / Ice Fresnel Reflection + Specular Highlight!
    bool isReflectiveGlass = (vBlockId >= 10201 && vBlockId <= 10220);
    if (isReflectiveGlass) {
        float NdotV = max(dot(worldN, worldViewDir), 1e-4);
        float glassF = clamp(0.04 + 0.85 * pow(1.0 - NdotV, 5.0), 0.04, 0.88);
        vec3 reflWorld = reflect(-worldViewDir, worldN);
        vec3 reflView = safeNormalize(mat3(gbufferModelView) * reflWorld);

        vec3 glassSkyRefl = renderSkyAndClouds(
            noisetex, reflWorld, worldSunDir, worldMoonDir,
            cameraPosition, vanillaFogLin, frameTimeCounter,
            rainStrength, moonPhase, flashAmt, worldEndFlashDir
        ) * pow(vLmCoord.y, 1.5);

        float ssrHit = 0.0;
        vec3 glassSSR = traceSSR(
            colortex4, depthtex1, vViewPos, reflView,
            gbufferProjection, gbufferProjectionInverse, dither, ssrHit
        );
        vec3 glassSpec = evaluatePBRDirect(
            vec3(0.0), worldN, worldViewDir, worldShadowLightDir,
            directLightCol * shadowRGB * PI, 0.92, 0.05, 0.0, true
        );

        litTrans += mix(glassSkyRefl, glassSSR, ssrHit) * glassF + glassSpec;
        alpha = clamp(max(alpha, glassF * 0.65), 0.12, 0.96);
    }

    gl_FragData[0] = vec4(sanitizeHDR(litTrans), alpha);
#if defined TRANS_MODE_ENTITIES || defined TRANS_MODE_BLOCK
    gl_FragData[1] = vec4(0.0, 0.0, 0.0, (alpha >= 0.90) ? 1.0 : 0.0);
#endif
}

#endif // STAGE_FRAGMENT
