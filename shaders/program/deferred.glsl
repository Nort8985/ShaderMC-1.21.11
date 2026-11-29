// ============================================================================
// PrismaLux 1.21.11 — Deferred PBR, 3D Voxel Colored GI & HDR Sky Renderer
// Writes:
//   colortex0 (RGBA16F): Lit Opaque + Sky HDR Scene
//   colortex4 (RGBA16F): Clean Opaque HDR Copy (for Water Refraction & SSR)
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/colored_lights.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/pbr.glsl"
#include "/lib/shadows.glsl"
#include "/lib/water.glsl"

/*
const int colortex0Format = RGBA16F;
const int colortex1Format = RGBA16;
const int colortex2Format = RGBA8;
const int colortex3Format = RGBA16F;
const int colortex4Format = RGBA16F;
const int colortex5Format = RGBA16F;
const int colortex6Format = RGBA16F;
const int shadowcolor0Format = RGBA8;

const bool colortex6Clear = false;
const vec4 colortex0ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex1ClearColor = vec4(0.5, 0.5, 0.0, 0.0);
const vec4 shadowcolor0ClearColor = vec4(1.0, 1.0, 1.0, 0.0);
*/

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform sampler2D depthtex0;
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
uniform float wetness;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;
uniform int moonPhase;
uniform int isEyeInWater;
uniform int heldItemId;
uniform int heldItemId2;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;

#ifdef IS_IRIS
uniform vec4 lightningBoltPosition;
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

// Fallback Screen-Space Colored Bounce GI when 3D Custom Images aren't active
vec3 computeScreenSpaceEmissiveBounce(
    vec2 uv,
    vec3 viewPos,
    vec3 worldNormal,
    vec2 jitterNDC,
    float ditherNoise
) {
    vec3 bounceAcc = vec3(0.0);
    float baseAng = ditherNoise * TAU;
    const float radiusUV = 0.085;

    for (int i = 0; i < 8; i++) {
        float fi = (float(i) + 0.5) / 8.0;
        float r = fi * radiusUV;
        float ang = float(i) * GOLDEN_ANGLE + baseAng;
        vec2 sUV = uv + vec2(cos(ang), sin(ang)) * r;
        if (sUV.x <= 0.002 || sUV.x >= 0.998 || sUV.y <= 0.002 || sUV.y >= 0.998) continue;

        vec3 sEmit = textureLod(colortex3, sUV, 0.0).rgb;
        if (dot(sEmit, sEmit) < 1e-4) continue;

        float sDepth = textureLod(depthtex0, sUV, 0.0).r;
        if (sDepth >= 0.99995) continue;

        vec3 sView = screenToViewPos(sUV, sDepth, false, gbufferProjectionInverse, jitterNDC);
        vec3 deltaWorld = mat3(gbufferModelViewInverse) * (sView - viewPos);
        float dist2 = dot(deltaWorld, deltaWorld);
        if (dist2 > 0.01 && dist2 < 144.0) {
            vec3 dirW = deltaWorld * inversesqrt(dist2);
            float facing = max(dot(worldNormal, dirW) * 0.65 + 0.35, 0.0);
            float atten = 1.0 / (1.0 + dist2 * 0.22);
            bounceAcc += sEmit * (facing * atten);
        }
    }
    return bounceAcc * (0.35 * COLORED_LIGHT_INTENSITY);
}

void main() {
    ivec2 pix = ivec2(gl_FragCoord.xy);
    vec2 viewSize = vec2(viewWidth, viewHeight);
    vec2 jitterNDC = getTAAJitterNDC(frameCounter, viewSize);
    float dither = ign(gl_FragCoord.xy, frameCounter);

    float depth = texelFetch(depthtex0, pix, 0).r;
    vec4 gAlbedo = texelFetch(colortex0, pix, 0);

    vec3 worldSunDir = safeNormalize(mat3(gbufferModelViewInverse) * (sunPosition * 0.01));
    vec3 worldMoonDir = safeNormalize(mat3(gbufferModelViewInverse) * (moonPosition * 0.01));
    vec3 worldShadowLightDir = safeNormalize(mat3(gbufferModelViewInverse) * (shadowLightPosition * 0.01));
    vec3 viewShadowLightDir = safeNormalize(shadowLightPosition * 0.01);

    float flashAmt = 0.0;
    vec3 worldEndFlashDir = worldShadowLightDir;
#ifdef IS_IRIS
    flashAmt = endFlashIntensity;
    if (dot(endFlashPosition, endFlashPosition) > 0.01) {
        worldEndFlashDir = safeNormalize(mat3(gbufferModelViewInverse) * (endFlashPosition * 0.01));
    }
#endif

    vec3 vanillaFogLin = srgbToLinear(fogColor);

    // --- 1. Sky Background Pixels -------------------------------------------
    if (depth >= 0.999999 || gAlbedo.a < 0.01) {
        vec3 skyViewPos = screenToViewPos(vUV, 1.0, false, gbufferProjectionInverse, jitterNDC);
        vec3 worldViewRay = safeNormalize(mat3(gbufferModelViewInverse) * skyViewPos);

        vec3 skyHDR = renderSkyAndClouds(
            noisetex,
            worldViewRay,
            worldSunDir,
            worldMoonDir,
            cameraPosition,
            vanillaFogLin,
            frameTimeCounter,
            rainStrength,
            moonPhase,
            flashAmt,
            worldEndFlashDir
        );

        gl_FragData[0] = vec4(skyHDR, 1.0);
        gl_FragData[1] = vec4(skyHDR, 1.0);
        return;
    }

    // --- 2. Unpack G-Buffer Attributes --------------------------------------
    vec4 gNormPBR = texelFetch(colortex1, pix, 0);
    vec4 gLightMat = texelFetch(colortex2, pix, 0);
    vec4 gEmitSSS = texelFetch(colortex3, pix, 0);

    int gmat = unpackGMat(gLightMat.w);
    if (gmat == GMAT_PRELIT) {
        vec3 prelitHDR = sanitizeHDR(gAlbedo.rgb);
        gl_FragData[0] = vec4(prelitHDR, 1.0);
        gl_FragData[1] = vec4(prelitHDR, 1.0);
        return;
    }
    bool isHand = (gmat == GMAT_HAND);

    vec3 viewPos = screenToViewPos(vUV, depth, isHand, gbufferProjectionInverse, jitterNDC);
    vec3 feetPlayerPos = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
    vec3 worldPos = feetPlayerPos + cameraPosition;
    vec3 worldViewDir = safeNormalize(-feetPlayerPos + gbufferModelViewInverse[3].xyz);

    vec3 albedo = srgbToLinear(gAlbedo.rgb);
    vec3 worldNormal = decodeNormal(gNormPBR.xy);
    float smoothness = gNormPBR.z;
    float f0Code = gNormPBR.w;

    float blockLight = gLightMat.x;
    float skyLight = gLightMat.y;
    float vanillaAO = gLightMat.z;

    vec3 emissiveHDR = gEmitSSS.rgb;
    float sssAmount = gEmitSSS.a;

    // --- 3. Rain Wetness & Puddle Formation (Overworld Outdoors) ------------
    float puddleMask = 0.0;
#if defined RAIN_PUDDLES && defined DIMENSION_OVERWORLD
    if (!isHand && wetness > 0.01 && skyLight > 0.68) {
        float skyExposure = smoothstep(0.68, 0.94, skyLight) * wetness;
        float puddleNoise = textureLod(noisetex, worldPos.xz * 0.045, 0.0).r;
        float upFacing = smoothstep(0.72, 0.96, worldNormal.y);
        puddleMask = smoothstep(0.42, 0.72, puddleNoise) * upFacing * skyExposure;

        // Porous darkening on non-metals
        if (f0Code < 229.5 / 255.0) {
            albedo *= mix(1.0, 0.72, skyExposure * 0.85);
        }
        smoothness = max(smoothness, mix(0.55 * skyExposure, 0.93, puddleMask));
        worldNormal = safeNormalize(mix(worldNormal, vec3(0.0, 1.0, 0.0), puddleMask * 0.78));
    }
#endif

    // --- 4. Ambient Occlusion (Vanilla Smooth AO * Hemisphere SSAO) ---------
    vec3 viewNormal = safeNormalize(mat3(gbufferModelView) * worldNormal);
    float ssao = computeSSAO(
        depthtex0, vUV, viewPos, viewNormal,
        gbufferProjection, gbufferProjectionInverse,
        jitterNDC, dither, isHand
    );
    float totalAO = clamp(vanillaAO * ssao, 0.06, 1.0);

    // --- 5. Direct Celestial PBR + Soft & Stained-Glass Shadows -------------
    vec3 directLightCol, skyZenithCol, skyHorizonCol;
    getCelestialColors(worldSunDir, worldMoonDir, rainStrength, moonPhase, flashAmt, directLightCol, skyZenithCol, skyHorizonCol);

    vec3 totalHDR = vec3(0.0);

    if (dot(directLightCol, directLightCol) > 1e-6) {
        vec3 shadowRGB = computeCelestialShadow(
            shadowtex0, shadowtex1, shadowcolor0,
            feetPlayerPos, worldNormal, worldShadowLightDir,
            shadowModelView, shadowProjection, dither, sssAmount
        );
        float contactSh = computeContactShadow(
            depthtex0, viewPos, viewShadowLightDir,
            gbufferProjection, gbufferProjectionInverse, dither, isHand
        );
        float cloudSh = computeTerrainCloudShadow(
            noisetex, feetPlayerPos, cameraPosition,
            worldShadowLightDir, frameTimeCounter, rainStrength
        );

#if defined DIMENSION_OVERWORLD
        // Attenuate direct sunlight cleanly inside caves where skyLight == 0
        float caveSkyGate = smoothstep(0.02, 0.25, skyLight);
#else
        float caveSkyGate = 1.0;
#endif
        vec3 netShadow = shadowRGB * (contactSh * cloudSh * caveSkyGate);

        // Underwater caustics when player is swimming underwater!
        if (isEyeInWater == 1) {
            vec3 caust = computeUnderwaterCaustics(noisetex, worldPos, worldShadowLightDir, frameTimeCounter);
            netShadow *= (vec3(1.0) + caust * 0.85);
        }

        totalHDR += evaluatePBRDirect(
            albedo, worldNormal, worldViewDir, worldShadowLightDir,
            directLightCol * netShadow * PI,
            smoothness, f0Code, sssAmount, true
        );
    }

    // --- 6. Hemispherical Sky & Ground Indirect Ambient ---------------------
#if defined DIMENSION_NETHER
    float skyAccess = 1.0;
    vec3 netherTone = max(vanillaFogLin, vec3(0.10, 0.03, 0.02)) * (1.85 * AMBIENT_INTENSITY);
    float upHemi = worldNormal.y * 0.35 + 0.65;
    vec3 hemiIrradiance = netherTone * upHemi;
#elif defined DIMENSION_END
    float skyAccess = 1.0;
    float upHemi = worldNormal.y * 0.5 + 0.5;
    vec3 hemiIrradiance = mix(skyHorizonCol * 0.65, skyZenithCol * 1.35, upHemi) * 1.65;
#else
    float skyAccess = pow(clamp(skyLight, 0.0, 1.0), 1.85);
    float upHemi = worldNormal.y * 0.5 + 0.5;
    vec3 skyIrradiance = mix(skyHorizonCol * 0.52, skyZenithCol * 1.25, upHemi);
    vec3 groundBounce = (directLightCol * 0.035 + skyHorizonCol * 0.16) * clamp(0.55 - 0.45 * worldNormal.y, 0.0, 1.0);
    vec3 hemiIrradiance = (skyIrradiance + groundBounce) * skyAccess;
#endif

    float metallic;
    vec3 F0 = getConductorF0(f0Code, albedo, metallic);
    vec3 kD_amb = (vec3(1.0) - F0) * (1.0 - metallic);

    vec3 caveFloorAmb = vec3(0.65, 0.74, 0.92) * CAVE_MIN_BRIGHTNESS;
    totalHDR += kD_amb * albedo * (hemiIrradiance + caveFloorAmb) * totalAO;

    // --- 7. 3D Voxel Floodfill Colored Block Lighting (or SSGI Fallback) ----
    bool enableColSpec = false;
#ifdef COLORED_LIGHT_SPECULAR
    enableColSpec = true;
#endif

#ifdef PRISMALUX_USE_VOXEL_GI
    vec3 voxelLightDir;
    float voxelFade;
    vec3 voxelIrradiance = sampleVoxelLightWithGradient(
        floodfillSamplerB,
        feetPlayerPos,
        worldNormal,
        cameraPosition,
        blockLight,
        voxelLightDir,
        voxelFade
    );

    if (dot(voxelIrradiance, voxelIrradiance) > 1e-7) {
        // Combine directional normal-mapped PBR + Colored GGX Specular with soft volumetric wrap!
        vec3 dirColoredPBR = evaluatePBRDirect(
            albedo, worldNormal, worldViewDir, voxelLightDir,
            voxelIrradiance * (1.55 * PI),
            smoothness, f0Code, sssAmount * 0.65, enableColSpec
        );
        vec3 omniColoredFill = kD_amb * albedo * voxelIrradiance * 0.48;
        totalHDR += (dirColoredPBR * 0.72 + omniColoredFill) * mix(1.0, totalAO, 0.55);
    }
#else
    float blCurve = pow(max(blockLight, 0.0), 2.30);
    vec3 fallbackWarm = vec3(1.00, 0.62, 0.28) * (blCurve * 1.25 * COLORED_LIGHT_INTENSITY);
    vec3 ssgiBounce = computeScreenSpaceEmissiveBounce(vUV, viewPos, worldNormal, jitterNDC, dither);
    vec3 combinedBlockLight = fallbackWarm + ssgiBounce;
    totalHDR += evaluatePBRDirect(
        albedo, worldNormal, worldViewDir, safeNormalize(worldNormal + worldViewDir * 0.35),
        combinedBlockLight * PI,
        smoothness, f0Code, sssAmount * 0.5, enableColSpec
    ) * mix(1.0, totalAO, 0.60);
#endif

    // --- 8. Dual-Hand Player Colored Dynamic Lighting -----------------------
#ifdef DYNAMIC_HANDLIGHT
    if (!isHand && gmat != GMAT_PLAYER) {
        vec3 handMainCol = getHeldItemColoredLight(heldItemId, heldBlockLightValue, frameTimeCounter);
        vec3 handOffCol  = getHeldItemColoredLight(heldItemId2, heldBlockLightValue2, frameTimeCounter);

        vec3 camRight = safeNormalize(gbufferModelViewInverse[0].xyz);
        vec3 camFwd   = safeNormalize(-gbufferModelViewInverse[2].xyz);
        vec3 eyeHead  = gbufferModelViewInverse[3].xyz;

        if (dot(handMainCol, handMainCol) > 1e-5) {
            vec3 mainOrigin = eyeHead + camRight * 0.32 + camFwd * 0.25 - vec3(0.0, 0.20, 0.0);
            vec3 toMain = mainOrigin - feetPlayerPos;
            float d2 = dot(toMain, toMain);
            float d = sqrt(max(d2, 1e-4));
            if (d < 15.5) {
                vec3 Lh = toMain / d;
                float atten = (1.0 / (2.2 + 0.32 * d2)) * (1.0 - smoothstep(10.5, 15.5, d));
                totalHDR += evaluatePBRDirect(
                    albedo, worldNormal, worldViewDir, Lh,
                    handMainCol * (atten * 1.15 * PI),
                    smoothness, f0Code, sssAmount * 0.5, enableColSpec
                );
            }
        }

        if (dot(handOffCol, handOffCol) > 1e-5) {
            vec3 offOrigin = eyeHead - camRight * 0.32 + camFwd * 0.25 - vec3(0.0, 0.20, 0.0);
            vec3 toOff = offOrigin - feetPlayerPos;
            float d2 = dot(toOff, toOff);
            float d = sqrt(max(d2, 1e-4));
            if (d < 15.5) {
                vec3 Lh = toOff / d;
                float atten = (1.0 / (2.2 + 0.32 * d2)) * (1.0 - smoothstep(10.5, 15.5, d));
                totalHDR += evaluatePBRDirect(
                    albedo, worldNormal, worldViewDir, Lh,
                    handOffCol * (atten * 1.15 * PI),
                    smoothness, f0Code, sssAmount * 0.5, enableColSpec
                );
            }
        }
    }
#endif

    // --- 9. Dynamic Lightning Bolt Illumination (Iris 1.21.11) --------------
#ifdef IS_IRIS
    if (lightningBoltPosition.w > 0.5) {
        vec3 toBolt = lightningBoltPosition.xyz - feetPlayerPos;
        float boltD2 = dot(toBolt, toBolt);
        vec3 boltDir = safeNormalize(toBolt);
        float boltAtten = 28.0 / (1.0 + 0.0045 * boltD2);
        vec3 boltRad = vec3(0.55, 0.72, 1.00) * boltAtten;
        totalHDR += evaluatePBRDirect(
            albedo, worldNormal, worldViewDir, boltDir,
            boltRad * PI, smoothness, f0Code, sssAmount, true
        );
    }
#endif

    // --- 10. Environment Specular Reflection (Metals, Gems & Rain Puddles) --
    if (smoothness > 0.42 || metallic > 0.5 || puddleMask > 0.05) {
        float NdotV = max(dot(worldNormal, worldViewDir), 1e-4);
        vec3 F_env = fresnelSchlick(NdotV, F0);
        vec3 reflWorld = reflect(-worldViewDir, worldNormal);
        float reflUp = clamp(reflWorld.y * 0.5 + 0.5, 0.0, 1.0);
        vec3 envSky = mix(skyHorizonCol, skyZenithCol, reflUp) * max(skyAccess, metallic * 0.25);
        float specMask = pow(smoothness, 2.2) * mix(0.35, 1.0, max(metallic, puddleMask));
        totalHDR += envSky * F_env * specMask * totalAO;
    }

    // --- 11. Direct Emissive Self-Glow --------------------------------------
    totalHDR += emissiveHDR;
    totalHDR = sanitizeHDR(totalHDR);

    gl_FragData[0] = vec4(totalHDR, 1.0);
    gl_FragData[1] = vec4(totalHDR, 1.0);
}

#endif // STAGE_FRAGMENT
