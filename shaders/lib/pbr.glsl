#ifndef PRISMALUX_PBR_GLSL
#define PRISMALUX_PBR_GLSL

#include "/lib/common.glsl"

// --- G-Buffer Material Class Compact IDs (0..31 packed in colortex2.w) ------
const int GMAT_SKY       = 0;
const int GMAT_SOLID     = 1;
const int GMAT_FOLIAGE   = 2;
const int GMAT_POLISHED  = 3;
const int GMAT_GOLD      = 4;
const int GMAT_IRON      = 5;
const int GMAT_COPPER    = 6;
const int GMAT_GEM       = 7;
const int GMAT_ORE       = 8;
const int GMAT_SSS_SOFT  = 9;
const int GMAT_SCULK_WET = 10;
const int GMAT_EMISSIVE  = 11;
const int GMAT_HAND      = 12;
const int GMAT_WATER     = 13;
const int GMAT_GLASS     = 14;
const int GMAT_PLAYER    = 16;
const int GMAT_PRELIT    = 31;

float packGMat(int gmat) {
    return float(clamp(gmat, 0, 31)) / 31.0;
}

int unpackGMat(float w) {
    return int(round(clamp(w, 0.0, 1.0) * 31.0));
}

int mapBlockIdToGMat(int blockId, bool isHandPass) {
    if (isHandPass) return GMAT_HAND;
    if (blockId >= 10101 && blockId <= 10136) return GMAT_EMISSIVE;
    if (blockId == 10200) return GMAT_WATER;
    if (blockId >= 10201 && blockId <= 10220) return GMAT_GLASS;
    if (blockId >= 10301 && blockId <= 10306) return GMAT_FOLIAGE;
    if (blockId == 10320) return GMAT_POLISHED;
    if (blockId == 10321) return GMAT_GOLD;
    if (blockId == 10322) return GMAT_IRON;
    if (blockId == 10323) return GMAT_COPPER;
    if (blockId == 10324) return GMAT_GEM;
    if (blockId == 10325) return GMAT_ORE;
    if (blockId == 10326) return GMAT_SSS_SOFT;
    if (blockId == 10327) return GMAT_SCULK_WET;
    return GMAT_SOLID;
}

// --- Integrated PBR Material Properties (Works on Vanilla 1.21.11!) ---------
void getIntegratedPBR(
    int blockId,
    int gmat,
    vec3 albedoLinear,
    out float smoothness,
    out float f0OrMetal,
    out float sssAmount,
    out vec3 extraEmissive
) {
    float lum = luma(albedoLinear);
    smoothness = clamp(0.08 + lum * 0.14, 0.05, 0.28);
    f0OrMetal = 0.04;
    sssAmount = 0.0;
    extraEmissive = vec3(0.0);

#ifdef INTEGRATED_PBR
    if (gmat == GMAT_FOLIAGE) {
        smoothness = 0.22;
        f0OrMetal = 0.035;
        sssAmount = 0.72;
    } else if (gmat == GMAT_POLISHED) {
        smoothness = clamp(0.58 + lum * 0.22, 0.52, 0.84);
        f0OrMetal = 0.055;
    } else if (gmat == GMAT_GOLD) {
        smoothness = 0.85;
        f0OrMetal = 231.0 / 255.0; // LabPBR Gold code
    } else if (gmat == GMAT_IRON) {
        smoothness = 0.78;
        f0OrMetal = 230.0 / 255.0; // LabPBR Iron code
    } else if (gmat == GMAT_COPPER) {
        smoothness = 0.76;
        // Detect oxidized turquoise patina vs orange metallic copper from texture color!
        float patina = clamp((albedoLinear.g + albedoLinear.b) * 0.65 - albedoLinear.r, 0.0, 1.0);
        f0OrMetal = patina > 0.08 ? 0.07 : (234.0 / 255.0);
        smoothness = mix(0.80, 0.46, clamp(patina * 3.0, 0.0, 1.0));
    } else if (gmat == GMAT_GEM) {
        smoothness = 0.90;
        f0OrMetal = 0.11;
        sssAmount = 0.30;
    } else if (gmat == GMAT_ORE) {
        // Detect high-chroma / bright mineral vein pixels vs host stone/deepslate!
        float maxC = max(albedoLinear.r, max(albedoLinear.g, albedoLinear.b));
        float minC = min(albedoLinear.r, min(albedoLinear.g, albedoLinear.b));
        float chroma = maxC - minC;
        float veinMask = smoothstep(0.045, 0.16, chroma) + smoothstep(0.32, 0.62, lum) * 0.65;
        veinMask = clamp(veinMask, 0.0, 1.0);
        smoothness = mix(0.16, 0.84, veinMask);
        f0OrMetal = mix(0.04, 0.14, veinMask);
#ifdef GLOWING_ORES
        extraEmissive = boostSaturation(albedoLinear, 1.35) * (veinMask * ORE_GLOW_STRENGTH * 0.95);
#endif
    } else if (gmat == GMAT_SSS_SOFT) {
        smoothness = 0.14;
        sssAmount = 0.58;
    } else if (gmat == GMAT_SCULK_WET) {
        smoothness = 0.72;
        f0OrMetal = 0.06;
        // Bright cyan sculk spots glow subtly!
        float cyanSpot = smoothstep(0.06, 0.25, albedoLinear.b + albedoLinear.g * 0.5 - albedoLinear.r * 1.4);
        extraEmissive = vec3(0.05, 0.78, 0.92) * (cyanSpot * 0.55);
    }
#endif
}

// --- Decode Metal F0 Tint (LabPBR 1.3 Hardcoded Metals + Albedo Conductors) -
vec3 getConductorF0(float f0Code, vec3 albedoLinear, out float metallic) {
    if (f0Code < 229.5 / 255.0) {
        metallic = 0.0;
        return vec3(max(f0Code, 0.02));
    }
    metallic = 1.0;
    int id = int(round(f0Code * 255.0));
    if (id == 230) return mix(albedoLinear, vec3(0.56, 0.57, 0.58), 0.65); // Iron
    if (id == 231) return mix(albedoLinear, vec3(1.00, 0.78, 0.34), 0.70); // Gold
    if (id == 232) return vec3(0.91, 0.92, 0.92); // Aluminum
    if (id == 233) return vec3(0.55, 0.56, 0.55); // Chrome
    if (id == 234) return mix(albedoLinear, vec3(0.95, 0.64, 0.54), 0.70); // Copper
    if (id == 235) return vec3(0.63, 0.62, 0.64); // Lead
    if (id == 236) return vec3(0.67, 0.64, 0.58); // Platinum
    if (id == 237) return vec3(0.97, 0.96, 0.91); // Silver
    return clamp(albedoLinear * 1.05, vec3(0.04), vec3(1.0));
}

// --- Cook-Torrance GGX Microfacet BRDF + Subsurface Scattering --------------
vec3 fresnelSchlick(float cosTheta, vec3 F0) {
    float m = clamp(1.0 - cosTheta, 0.0, 1.0);
    float m2 = m * m;
    return F0 + (1.0 - F0) * (m2 * m2 * m);
}

float distributionGGX(float NdotH, float alphaRoughness) {
    float a2 = alphaRoughness * alphaRoughness;
    float denom = NdotH * NdotH * (a2 - 1.0) + 1.0;
    return a2 / max(PI * denom * denom, 1e-6);
}

float geometrySmithGGX(float NdotV, float NdotL, float alphaRoughness) {
    float r = alphaRoughness + 1.0;
    float k = (r * r) * 0.125;
    float gv = NdotV / max(NdotV * (1.0 - k) + k, 1e-5);
    float gl = NdotL / max(NdotL * (1.0 - k) + k, 1e-5);
    return gv * gl;
}

vec3 evaluatePBRDirect(
    vec3 albedo,
    vec3 N,
    vec3 V,
    vec3 L,
    vec3 lightRadiance,
    float smoothness,
    float f0Code,
    float sssAmount,
    bool enableSpecular
) {
    float perceptualRoughness = clamp(1.0 - smoothness, 0.045, 1.0);
    float alpha = perceptualRoughness * perceptualRoughness;

    float metallic;
    vec3 F0 = getConductorF0(f0Code, albedo, metallic);

    vec3 H = safeNormalize(V + L);
    float NdotL = max(dot(N, L), 0.0);
    float NdotV = max(dot(N, V), 1e-4);
    float NdotH = max(dot(N, H), 0.0);
    float VdotH = max(dot(V, H), 0.0);

    vec3 F = fresnelSchlick(VdotH, F0);
    vec3 kD = (vec3(1.0) - F) * (1.0 - metallic);
    vec3 diffuse = kD * albedo * INV_PI * NdotL;

    vec3 specular = vec3(0.0);
    if (enableSpecular && NdotL > 0.0) {
        float D = distributionGGX(NdotH, alpha);
        float G = geometrySmithGGX(NdotV, NdotL, alpha);
        specular = (D * G * F) / max(4.0 * NdotV * NdotL, 1e-4);
        // Clamp extreme pinpoint fireflies so TAA & Bloom remain butter-smooth
        specular = min(specular, vec3(18.0));
    }

    // Backlit & wrap Subsurface Scattering for leaves, flowers, grass, snow, crystals!
    vec3 sssContrib = vec3(0.0);
#ifdef SUBSURFACE_SCATTERING
    if (sssAmount > 0.001) {
        float wrap = clamp((dot(N, L) + 0.45) / 1.45, 0.0, 1.0);
        float backScatter = pow(clamp(dot(V, -L), 0.0, 1.0), 3.0) * 0.85 + 0.25;
        vec3 sssTint = boostSaturation(albedo, 1.25);
        sssContrib = sssTint * (INV_PI * sssAmount * (wrap * 0.55 + backScatter * 0.55) * (1.0 - metallic));
    }
#endif

    return (diffuse + specular + sssContrib) * lightRadiance;
}

#endif // PRISMALUX_PBR_GLSL
