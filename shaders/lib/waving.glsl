#ifndef PRISMALUX_WAVING_GLSL
#define PRISMALUX_WAVING_GLSL

#include "/lib/common.glsl"

vec3 computeWindDisplacement(
    int blockId,
    vec3 worldPos,
    vec2 texcoord,
    vec2 midTexCoord,
    float skyLight,
    float rain,
    float timeSec
) {
    float t = timeSec * WIND_SPEED;
    float outdoorMask = mix(0.22, 1.0, smoothstep(0.05, 0.65, skyLight));
    float stormBoost = 1.0 + rain * 0.75;
    bool isTopVertex = texcoord.y < midTexCoord.y;

    // --- Water Vertex Wave (`10200`) ----------------------------------------
#ifdef WAVING_WATER
    if (blockId == 10200) {
        float fractY = fract(worldPos.y + 0.005);
        // Displace surface vertices (typically y ~ 0.875..0.90 in water blocks)
        if (fractY > 0.72 && fractY < 0.96) {
            float w1 = sin(worldPos.x * 1.35 + worldPos.z * 0.95 + t * 2.10);
            float w2 = cos(worldPos.x * 0.75 - worldPos.z * 1.55 + t * 1.65);
            return vec3(0.0, (w1 * 0.55 + w2 * 0.45) * 0.042 * WATER_WAVE_STRENGTH, 0.0);
        }
        return vec3(0.0);
    }
#endif

    // --- Tree Leaves (`10304`) ----------------------------------------------
#ifdef WAVING_LEAVES
    if (blockId == 10304) {
        float gust = 0.65 + 0.35 * sin(worldPos.x * 0.14 + worldPos.z * 0.11 + t * 0.85);
        float px = sin(t * 2.15 + worldPos.x * 1.15 + worldPos.y * 0.85 + worldPos.z * 0.65);
        float py = cos(t * 1.75 + worldPos.y * 1.35 + worldPos.x * 0.55) * 0.45;
        float pz = cos(t * 1.95 + worldPos.z * 1.20 + worldPos.y * 0.75 - worldPos.x * 0.45);
        return vec3(px, py, pz) * (0.036 * gust * outdoorMask * stormBoost);
    }
#endif

    // --- Ground Grass, Crops, Double-Tall Flowers & Hanging Vines -----------
#ifdef WAVING_FOLIAGE
    float weight = 0.0;
    if (blockId == 10301 || blockId == 10126) {
        weight = isTopVertex ? 1.0 : 0.0;
    } else if (blockId == 10302) {
        weight = isTopVertex ? 0.50 : 0.0;
    } else if (blockId == 10303) {
        weight = isTopVertex ? 1.00 : 0.50;
    } else if (blockId == 10305 || blockId == 10119) {
        weight = isTopVertex ? 0.18 : 0.68;
    } else if (blockId == 10306) {
        // Lily pad gentle bobbing
        float bob = sin(worldPos.x * 1.35 + worldPos.z * 0.95 + t * 2.10) * 0.025;
        return vec3(0.0, bob, 0.0);
    }

    if (weight > 0.001) {
        float gust = 0.60 + 0.40 * sin(worldPos.x * 0.18 + worldPos.z * 0.15 + t * 1.10);
        float swayX = sin(t * 2.65 + worldPos.x * 1.45 + worldPos.z * 0.85)
                    + 0.35 * sin(t * 4.80 + worldPos.x * 2.30);
        float swayZ = cos(t * 2.25 + worldPos.z * 1.35 - worldPos.x * 0.75)
                    + 0.35 * cos(t * 4.30 + worldPos.z * 2.10);
        return vec3(swayX, -abs(swayX) * 0.12, swayZ) * (0.052 * weight * gust * outdoorMask * stormBoost);
    }
#endif

    return vec3(0.0);
}

#endif // PRISMALUX_WAVING_GLSL
