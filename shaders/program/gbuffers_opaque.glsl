// ============================================================================
// PrismaLux 1.21.11 — Unified Opaque & Special G-Buffer Program
// Populates:
//   colortex0 (RGBA16F): sRGB Albedo.rgb + Geometry Mask (1.0)
//   colortex1 (RGBA16) : Octahedral World Normal.xy + Smoothness.z + Metal/F0.w
//   colortex2 (RGBA8)  : Lightmap.xy + Combined AO.z + Material Class.w
//   colortex3 (RGBA16F): HDR Emissive Radiance.rgb + Subsurface Scattering.a
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/colored_lights.glsl"
#include "/lib/pbr.glsl"
#include "/lib/waving.glsl"

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjection;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform float viewWidth;
uniform float viewHeight;
uniform float alphaTestRef;
uniform int frameCounter;
uniform int renderStage;
uniform int blockEntityId;
uniform int entityId;
uniform int heldItemId;
uniform int heldItemId2;
uniform int currentRenderedItemId;
uniform vec4 entityColor;

uniform sampler2D gtexture;
#ifdef LABPBR_SUPPORT
uniform sampler2D normals;
uniform sampler2D specular;
#endif

#ifdef STAGE_VERTEX

#ifdef GBUF_MODE_TERRAIN
attribute vec4 mc_Entity;
attribute vec2 mc_midTexCoord;
attribute vec4 at_tangent;
attribute vec4 at_midBlock;
#endif
#if defined GBUF_MODE_BLOCK || defined GBUF_MODE_ENTITIES || defined GBUF_MODE_HAND
attribute vec4 at_tangent;
#endif

varying vec2 vTexCoord;
varying vec2 vLmCoord;
varying vec4 vColor;
varying vec3 vWorldNormal;
varying vec3 vWorldTangent;
varying float vTangentSign;
varying vec3 vFeetPlayerPos;
flat varying int vBlockId;
flat varying float vBlockEmission;

void main() {
    vTexCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vLmCoord = clamp((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy, vec2(0.0), vec2(1.0));
    vColor = gl_Color;

    int blockId = 0;
    vBlockEmission = 0.0;
#ifdef GBUF_MODE_TERRAIN
    blockId = int(floor(mc_Entity.x + 0.5));
    #ifdef IRIS_FEATURE_BLOCK_EMISSION_ATTRIBUTE
    vBlockEmission = at_midBlock.w;
    #endif
#elif defined GBUF_MODE_BLOCK
    if (blockEntityId > 0 && blockEntityId < 65535) {
        blockId = blockEntityId;
    }
#endif
    vBlockId = blockId;

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 feetPlayerPos = (gbufferModelViewInverse * viewPos).xyz;

#ifdef GBUF_MODE_TERRAIN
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

    vFeetPlayerPos = feetPlayerPos;

    vec3 viewNormal = safeNormalize(gl_NormalMatrix * gl_Normal);
    vWorldNormal = safeNormalize(mat3(gbufferModelViewInverse) * viewNormal);

#if defined GBUF_MODE_TERRAIN || defined GBUF_MODE_BLOCK || defined GBUF_MODE_ENTITIES || defined GBUF_MODE_HAND
    vec3 viewTan = safeNormalize(gl_NormalMatrix * at_tangent.xyz);
    vWorldTangent = safeNormalize(mat3(gbufferModelViewInverse) * viewTan);
    vTangentSign = at_tangent.w >= 0.0 ? 1.0 : -1.0;
#else
    vWorldTangent = vec3(1.0, 0.0, 0.0);
    vTangentSign = 1.0;
#endif

    vec4 clipPos = gl_ProjectionMatrix * viewPos;

    // Apply subpixel TAA jitter to world geometry (excluding first-person hand!)
#if !defined GBUF_MODE_HAND && !defined GBUF_MODE_SKYBASIC && !defined GBUF_MODE_SKYTEXTURED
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
varying vec3 vWorldTangent;
varying float vTangentSign;
varying vec3 vFeetPlayerPos;
flat varying int vBlockId;
flat varying float vBlockEmission;

void main() {
    // --- Special Mode 1: Enchanted Armor / Item Glint (Additive Emissive) ---
#ifdef GBUF_MODE_GLINT
    vec4 glintTex = texture2D(gtexture, vTexCoord) * vColor;
    if (glintTex.a < 0.01) discard;
    vec3 glintGlow = srgbToLinear(glintTex.rgb) * (glintTex.a * 1.45 * EMISSIVE_BRIGHTNESS);
    gl_FragData[0] = vec4(glintGlow, 0.0);
    return;
#endif

    // --- Special Mode 1b: Spider / Enderman / Phantom / Creaking Eyes -------
#ifdef GBUF_MODE_SPIDEREYES
    vec4 eyeTex = texture2D(gtexture, vTexCoord) * vColor;
    if (eyeTex.a < 0.01 || dot(eyeTex.rgb, eyeTex.rgb) < 0.0005) discard;
    vec3 eyeGlow = boostSaturation(srgbToLinear(eyeTex.rgb), 1.35) * (3.10 * EMISSIVE_BRIGHTNESS);
    gl_FragData[0] = vec4(sanitizeHDR(eyeGlow), 0.0);
    return;
#endif

    // --- Special Mode 2: Block-Breaking Cracks (Multiplicative Albedo) ------
#ifdef GBUF_MODE_DAMAGED
    vec4 dmgTex = texture2D(gtexture, vTexCoord);
    if (dmgTex.a < 0.10) discard;
    gl_FragData[0] = vec4(dmgTex.rgb, 1.0);
    return;
#endif

    // --- Special Mode 3: Sky Basic Fallback ---------------------------------
#ifdef GBUF_MODE_SKYBASIC
    gl_FragData[0] = vec4(vColor.rgb, 0.0);
    return;
#endif

    // --- Special Mode 4: Sky Textured (Sun/Moon when custom skybox active) --
#ifdef GBUF_MODE_SKYTEXTURED
    vec4 skyTex = texture2D(gtexture, vTexCoord) * vColor;
    if (skyTex.a < 0.02) discard;
    gl_FragData[0] = vec4(skyTex.rgb, 0.0);
    return;
#endif

    // --- Standard Opaque G-Buffer Path --------------------------------------
#ifdef GBUF_MODE_BASIC
    vec4 tex = vColor;
    float vanillaAO = 1.0;
    float alpha = tex.a;
#else
    vec4 rawTex = texture2D(gtexture, vTexCoord);
    #ifdef GBUF_MODE_TERRAIN
        // With `separateAo = true`, vColor.a holds Vanilla Smooth AO on terrain!
        float vanillaAO = clamp(vColor.a, 0.15, 1.0);
        float alpha = rawTex.a;
    #else
        float vanillaAO = 1.0;
        float alpha = rawTex.a * vColor.a;
    #endif
    vec4 tex = vec4(rawTex.rgb * vColor.rgb, alpha);
#endif

    float cutoff = max(alphaTestRef, 0.10);
#if defined GBUF_MODE_BASIC
    cutoff = 0.02;
#endif
    if (tex.a < cutoff) {
        discard;
    }

#ifdef GBUF_MODE_ENTITIES
    // Entity hurt red flash / creeper white flash overlay
    tex.rgb = mix(tex.rgb, entityColor.rgb, entityColor.a);
#endif

    bool isHandPass = false;
#ifdef GBUF_MODE_HAND
    isHandPass = true;
#endif

    int gmat = mapBlockIdToGMat(vBlockId, isHandPass);
    vec3 albedoLinear = srgbToLinear(tex.rgb);

    // Default Integrated PBR properties
    float smoothness;
    float f0Code;
    float sssAmount;
    vec3 extraEmissive;
    getIntegratedPBR(vBlockId, gmat, albedoLinear, smoothness, f0Code, sssAmount, extraEmissive);

#if defined GBUF_MODE_HAND || defined GBUF_MODE_ENTITIES
    if (currentRenderedItemId == 20200) {
        smoothness = 0.80;
        f0Code = 230.0 / 255.0;
    }
#endif

    vec3 worldN = safeNormalize(vWorldNormal);
    float labAO = 1.0;
    float labEmissive = 0.0;

    // LabPBR 1.3 Normal & Specular Map Decoding
#if defined LABPBR_SUPPORT && (defined GBUF_MODE_TERRAIN || defined GBUF_MODE_BLOCK || defined GBUF_MODE_ENTITIES || defined GBUF_MODE_HAND)
    vec4 normSample = texture2D(normals, vTexCoord);
    if (dot(normSample.rgb, normSample.rgb) > 0.01) {
        vec2 nXY = normSample.rg * 2.0 - 1.0;
        if (dot(nXY, nXY) > 1e-5) {
            float nZ = sqrt(max(1.0 - dot(nXY, nXY), 0.0));
            vec3 tNorm = safeNormalize(vec3(nXY, nZ));
            vec3 T = safeNormalize(vWorldTangent - worldN * dot(worldN, vWorldTangent));
            vec3 B = cross(worldN, T) * vTangentSign;
            worldN = safeNormalize(T * tNorm.x + B * tNorm.y + worldN * tNorm.z);
        }
        if (normSample.b > 0.01 && normSample.b < 0.999) {
            labAO = normSample.b;
        }
    }

    vec4 specSample = texture2D(specular, vTexCoord);
    if (specSample.r > 0.004 || specSample.g > 0.004) {
        smoothness = specSample.r;
        f0Code = max(specSample.g, 0.04);
        if (specSample.b >= 64.5 / 255.0) {
            sssAmount = max(sssAmount, (specSample.b * 255.0 - 65.0) / 190.0);
        }
        // LabPBR 1.3 rule: alpha == 1.0 (255) means NO emission (default white fallback)!
        if (specSample.a < 254.5 / 255.0 && specSample.a > 0.004) {
            labEmissive = specSample.a;
        }
    }
#endif

    // --- Direct Surface Emissive Glow Computation ---------------------------
    vec3 emissiveHDR = extraEmissive;

    vec3 blockEmitHue;
    float blockEmitStr;
    if (getBlockEmitterData(vBlockId, vFeetPlayerPos + cameraPosition, frameTimeCounter, blockEmitHue, blockEmitStr)) {
        // Luminance-contrast mask so dark lantern iron cages stay dark while flame blazes HDR!
        float texLum = luma(albedoLinear);
        float maxCh = max(albedoLinear.r, max(albedoLinear.g, albedoLinear.b));
        float glowMask = smoothstep(0.06, 0.42, max(texLum, maxCh * 0.85));
        if (vBlockId == 10104 || vBlockId == 10117 || vBlockId == 10118) {
            glowMask = max(glowMask, 0.55);
        }
        vec3 surfaceGlowCol = mix(albedoLinear, blockEmitHue * max(texLum * 1.4, 0.35), 0.38);
        emissiveHDR += surfaceGlowCol * (glowMask * blockEmitStr * 2.45 * EMISSIVE_BRIGHTNESS);
    } else if (vBlockEmission > 0.5) {
        float texLum = luma(albedoLinear);
        float glowMask = smoothstep(0.08, 0.45, texLum);
        emissiveHDR += albedoLinear * (glowMask * (vBlockEmission / 15.0) * 2.10 * EMISSIVE_BRIGHTNESS);
    }

#ifdef GBUF_MODE_ENTITIES
    vec3 entHue;
    float entStr;
    if (getEntityEmitterData(entityId, entHue, entStr)) {
        float texLum = luma(albedoLinear);
        float mask = (entityId == 30106 || entityId == 30107)
            ? smoothstep(0.18, 0.55, max(albedoLinear.r, max(albedoLinear.g, albedoLinear.b)))
            : smoothstep(0.05, 0.38, texLum);
        emissiveHDR += mix(albedoLinear, entHue, 0.35) * (mask * entStr * 2.25 * EMISSIVE_BRIGHTNESS);
    }
#endif

#ifdef GBUF_MODE_HAND
    int activeHandItem = currentRenderedItemId > 0 ? currentRenderedItemId : heldItemId;
    vec3 heldGlow = getHeldItemColoredLight(activeHandItem, 0, frameTimeCounter);
    if (dot(heldGlow, heldGlow) > 1e-4) {
        float brightPart = smoothstep(0.14, 0.52, max(albedoLinear.r, max(albedoLinear.g, albedoLinear.b)));
        emissiveHDR += mix(albedoLinear, heldGlow, 0.40) * (brightPart * 2.15 * EMISSIVE_BRIGHTNESS);
    }
#endif

#ifdef GBUF_MODE_SPIDEREYES
    emissiveHDR += boostSaturation(albedoLinear, 1.35) * (2.80 * EMISSIVE_BRIGHTNESS);
#endif

#ifdef GBUF_MODE_BEACON
    emissiveHDR += boostSaturation(albedoLinear, 1.20) * (3.20 * EMISSIVE_BRIGHTNESS);
#endif

#ifdef GBUF_MODE_BASIC
    // Keep block outline / debug lines legible in dark caves
    emissiveHDR += albedoLinear * 0.12;
#endif

    if (labEmissive > 0.001) {
        emissiveHDR = max(emissiveHDR, albedoLinear * (labEmissive * 3.0 * EMISSIVE_BRIGHTNESS));
    }

    float combinedAO = clamp(vanillaAO * labAO, 0.10, 1.0);

    gl_FragData[0] = vec4(saturate3(tex.rgb), 1.0);
    gl_FragData[1] = vec4(encodeNormal(worldN), clamp(smoothness, 0.0, 1.0), clamp(f0Code, 0.0, 1.0));
    gl_FragData[2] = vec4(vLmCoord.x, vLmCoord.y, combinedAO, packGMat(gmat));
    gl_FragData[3] = vec4(sanitizeHDR(emissiveHDR), clamp(sssAmount, 0.0, 1.0));
}

#endif // STAGE_FRAGMENT
