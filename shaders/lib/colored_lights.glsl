#ifndef PRISMALUX_COLORED_LIGHTS_GLSL
#define PRISMALUX_COLORED_LIGHTS_GLSL

#include "/lib/common.glsl"

// --- Subtle Organic Flame Flicker -------------------------------------------
float computeFlameFlicker(vec3 worldSeedPos, float timeSec) {
#ifdef LIGHT_FLICKER
    float phase = dot(floor(worldSeedPos), vec3(12.73, 7.19, 19.41));
    float f1 = sin(timeSec * 6.7 + phase);
    float f2 = sin(timeSec * 13.3 + phase * 1.73);
    float f3 = cos(timeSec * 21.1 + phase * 0.61);
    return 1.0 + (f1 * 0.50 + f2 * 0.32 + f3 * 0.18) * 0.065;
#else
    return 1.0;
#endif
}

// --- Block Light Emitter Palette (Minecraft 1.21.11 Complete) ---------------
bool getBlockEmitterData(int blockId, vec3 worldPos, float timeSec, out vec3 emitColor, out float emitStrength) {
    emitColor = vec3(0.0);
    emitStrength = 0.0;
    if (blockId < 10101 || blockId > 10136) {
        return false;
    }

    bool hasFlicker = false;

    if (blockId == 10101) {
        // Warm Torch, Lantern, Campfire, Fire, Lit Furnaces
        emitColor = vec3(1.00, 0.55, 0.18);
        emitStrength = 0.96;
        hasFlicker = true;
    } else if (blockId == 10102) {
        // Soul Torch, Soul Lantern, Soul Campfire, Soul Fire
        emitColor = vec3(0.14, 0.84, 1.00);
        emitStrength = 0.88;
        hasFlicker = true;
    } else if (blockId == 10103) {
        // Minecraft 1.21.9 - 1.21.11 Copper Torch & Copper Lanterns (Emerald-Mint Flame!)
        emitColor = vec3(0.18, 1.00, 0.50);
        emitStrength = 0.96;
        hasFlicker = true;
    } else if (blockId == 10104) {
        // Lava, Lava Cauldron, Magma Block
        emitColor = vec3(1.00, 0.32, 0.05);
        emitStrength = 1.00;
        hasFlicker = true;
    } else if (blockId == 10105) {
        // Glowstone
        emitColor = vec3(1.00, 0.76, 0.32);
        emitStrength = 1.00;
    } else if (blockId == 10106) {
        // Shroomlight
        emitColor = vec3(1.00, 0.48, 0.22);
        emitStrength = 1.00;
    } else if (blockId == 10107) {
        // Lit Redstone Lamp
        emitColor = vec3(1.00, 0.65, 0.28);
        emitStrength = 0.98;
    } else if (blockId == 10108) {
        // Redstone Torch, Lit Redstone Ore, Powered Redstone Wire
        emitColor = vec3(1.00, 0.10, 0.13);
        emitStrength = 0.72;
    } else if (blockId == 10109) {
        // Sea Lantern
        emitColor = vec3(0.46, 0.91, 1.00);
        emitStrength = 1.00;
    } else if (blockId == 10110) {
        // Conduit & Waterlogged Sea Pickle
        emitColor = vec3(0.20, 0.95, 0.84);
        emitStrength = 0.92;
    } else if (blockId == 10111) {
        // End Rod
        emitColor = vec3(0.93, 0.86, 1.00);
        emitStrength = 0.94;
    } else if (blockId == 10112) {
        // Beacon
        emitColor = vec3(0.62, 0.96, 1.00);
        emitStrength = 1.00;
    } else if (blockId == 10113) {
        // Ochre Froglight
        emitColor = vec3(1.00, 0.80, 0.38);
        emitStrength = 1.00;
    } else if (blockId == 10114) {
        // Verdant Froglight
        emitColor = vec3(0.36, 1.00, 0.44);
        emitStrength = 1.00;
    } else if (blockId == 10115) {
        // Pearlescent Froglight
        emitColor = vec3(1.00, 0.42, 0.88);
        emitStrength = 1.00;
    } else if (blockId == 10116) {
        // Amethyst Cluster & Buds
        emitColor = vec3(0.76, 0.30, 1.00);
        emitStrength = 0.68;
    } else if (blockId == 10117) {
        // Nether Portal, Crying Obsidian, Charged Respawn Anchor
        emitColor = vec3(0.70, 0.16, 1.00);
        emitStrength = 0.90;
    } else if (blockId == 10118) {
        // End Portal, End Gateway, Ender Chest, Dragon Egg, Enchanting Table
        emitColor = vec3(0.38, 0.72, 1.00);
        emitStrength = 0.85;
    } else if (blockId == 10119) {
        // Glow Berries
        emitColor = vec3(1.00, 0.75, 0.22);
        emitStrength = 0.92;
    } else if (blockId == 10120) {
        // Glow Lichen & Brewing Stand
        emitColor = vec3(0.56, 0.90, 0.72);
        emitStrength = 0.56;
    } else if (blockId == 10121) {
        // Sculk Catalyst & Sculk Sensors
        emitColor = vec3(0.06, 0.82, 0.92);
        emitStrength = 0.68;
    } else if (blockId == 10122) {
        // Copper Bulb (Unoxidized / Exposed)
        emitColor = vec3(1.00, 0.68, 0.30);
        emitStrength = 0.98;
    } else if (blockId == 10123) {
        // Copper Bulb (Weathered)
        emitColor = vec3(0.54, 0.94, 0.66);
        emitStrength = 0.82;
    } else if (blockId == 10124) {
        // Copper Bulb (Oxidized)
        emitColor = vec3(0.22, 0.96, 0.82);
        emitStrength = 0.68;
    } else if (blockId == 10125) {
        // Pale Garden Creaking Heart & Open Eyeblossom
        emitColor = vec3(1.00, 0.45, 0.08);
        emitStrength = 0.72;
    } else if (blockId == 10126) {
        // Firefly Bush & Torchflower
        emitColor = vec3(0.84, 1.00, 0.24);
        emitStrength = 0.58;
        hasFlicker = true;
    } else if (blockId == 10127) {
        // Normal Trial Spawner, Vault, Spawner
        emitColor = vec3(1.00, 0.50, 0.15);
        emitStrength = 0.78;
        hasFlicker = true;
    } else if (blockId == 10128) {
        // Ominous Trial Spawner & Ominous Vault
        emitColor = vec3(0.16, 0.85, 0.98);
        emitStrength = 0.78;
        hasFlicker = true;
    } else if (blockId == 10129) {
        // Mapmaker Light Block
        emitColor = vec3(1.00, 0.94, 0.86);
        emitStrength = 0.95;
    } else if (blockId == 10130) {
        // White / Uncolored / Light Gray Lit Candles
        emitColor = vec3(1.00, 0.78, 0.46);
        emitStrength = 0.66;
        hasFlicker = true;
    } else if (blockId == 10131) {
        // Orange / Yellow / Brown Lit Candles
        emitColor = vec3(1.00, 0.62, 0.18);
        emitStrength = 0.66;
        hasFlicker = true;
    } else if (blockId == 10132) {
        // Red / Pink Lit Candles
        emitColor = vec3(1.00, 0.32, 0.46);
        emitStrength = 0.66;
        hasFlicker = true;
    } else if (blockId == 10133) {
        // Magenta / Purple Lit Candles
        emitColor = vec3(0.88, 0.36, 1.00);
        emitStrength = 0.66;
        hasFlicker = true;
    } else if (blockId == 10134) {
        // Blue / Light Blue / Cyan Lit Candles
        emitColor = vec3(0.30, 0.76, 1.00);
        emitStrength = 0.66;
        hasFlicker = true;
    } else if (blockId == 10135) {
        // Lime / Green Lit Candles
        emitColor = vec3(0.42, 0.96, 0.40);
        emitStrength = 0.66;
        hasFlicker = true;
    } else if (blockId == 10136) {
        // Gray / Black / Cake Lit Candles
        emitColor = vec3(0.96, 0.62, 0.32);
        emitStrength = 0.58;
        hasFlicker = true;
    }

    emitColor = boostSaturation(emitColor, COLORED_LIGHT_SATURATION);
    float maxComp = max(emitColor.r, max(emitColor.g, emitColor.b));
    if (maxComp > 1e-4) {
        emitColor /= maxComp;
    }
    if (hasFlicker) {
        emitStrength = clamp(emitStrength * computeFlameFlicker(worldPos, timeSec), 0.05, 1.0);
    }
    return true;
}

// --- Translucent Stained Glass & Liquid Chromatic Filter Palette ------------
bool getGlassFilterData(int blockId, out vec3 filterTint, out float filterStrength) {
    filterTint = vec3(1.0);
    filterStrength = 0.0;
    if (blockId < 10200 || blockId > 10220) {
        return false;
    }
    if (blockId == 10218) {
        // Clear glass: passes light untouched
        return false;
    }

    filterStrength = 0.68;
    if (blockId == 10200) { filterTint = vec3(0.34, 0.80, 0.92); filterStrength = 0.35; } // Water
    else if (blockId == 10201) { filterTint = vec3(0.95, 0.95, 0.97); filterStrength = 0.30; } // White
    else if (blockId == 10202) { filterTint = vec3(1.00, 0.48, 0.10); } // Orange
    else if (blockId == 10203) { filterTint = vec3(0.95, 0.22, 0.88); } // Magenta
    else if (blockId == 10204) { filterTint = vec3(0.30, 0.74, 1.00); } // Light Blue
    else if (blockId == 10205) { filterTint = vec3(1.00, 0.88, 0.14); } // Yellow
    else if (blockId == 10206) { filterTint = vec3(0.46, 0.98, 0.18); } // Lime
    else if (blockId == 10207) { filterTint = vec3(1.00, 0.50, 0.74); } // Pink
    else if (blockId == 10208) { filterTint = vec3(0.34, 0.36, 0.40); filterStrength = 0.55; } // Gray
    else if (blockId == 10209) { filterTint = vec3(0.64, 0.66, 0.68); filterStrength = 0.40; } // Light Gray
    else if (blockId == 10210) { filterTint = vec3(0.12, 0.78, 0.86); } // Cyan
    else if (blockId == 10211) { filterTint = vec3(0.60, 0.18, 0.98); } // Purple
    else if (blockId == 10212) { filterTint = vec3(0.14, 0.28, 1.00); } // Blue
    else if (blockId == 10213) { filterTint = vec3(0.58, 0.35, 0.18); } // Brown
    else if (blockId == 10214) { filterTint = vec3(0.20, 0.70, 0.18); } // Green
    else if (blockId == 10215) { filterTint = vec3(0.98, 0.12, 0.14); } // Red
    else if (blockId == 10216) { filterTint = vec3(0.10, 0.10, 0.12); filterStrength = 0.82; } // Black
    else if (blockId == 10217) { filterTint = vec3(0.02, 0.02, 0.03); filterStrength = 0.98; } // Tinted Glass blocks light!
    else if (blockId == 10219) { filterTint = vec3(0.56, 0.82, 1.00); filterStrength = 0.42; } // Ice
    else if (blockId == 10220) { filterTint = vec3(0.75, 0.92, 0.30); filterStrength = 0.55; } // Slime / Honey

    return true;
}

// --- Handheld Item Dynamic Colored Light Palette (Dual-Hand Ready) ----------
vec3 getHeldItemColoredLight(int itemId, int vanillaLightVal, float timeSec) {
#ifndef DYNAMIC_HANDLIGHT
    return vec3(0.0);
#else
    vec3 col = vec3(0.0);
    float intensity = 0.0;

    if (itemId == 20101) { col = vec3(1.00, 0.56, 0.19); intensity = 1.00; }
    else if (itemId == 20102) { col = vec3(0.15, 0.85, 1.00); intensity = 0.92; }
    else if (itemId == 20103) { col = vec3(0.18, 1.00, 0.50); intensity = 1.00; } // Copper Torch/Lantern
    else if (itemId == 20104) { col = vec3(1.00, 0.33, 0.06); intensity = 1.05; }
    else if (itemId == 20105) { col = vec3(1.00, 0.76, 0.34); intensity = 0.95; }
    else if (itemId == 20106) { col = vec3(1.00, 0.48, 0.22); intensity = 0.95; }
    else if (itemId == 20107) { col = vec3(1.00, 0.66, 0.30); intensity = 0.92; }
    else if (itemId == 20108) { col = vec3(1.00, 0.11, 0.14); intensity = 0.72; }
    else if (itemId == 20109) { col = vec3(0.48, 0.92, 1.00); intensity = 0.95; }
    else if (itemId == 20110) { col = vec3(0.22, 0.95, 0.85); intensity = 0.88; }
    else if (itemId == 20111) { col = vec3(0.93, 0.87, 1.00); intensity = 0.92; }
    else if (itemId == 20112) { col = vec3(0.64, 0.96, 1.00); intensity = 1.05; }
    else if (itemId == 20113) { col = vec3(1.00, 0.80, 0.38); intensity = 0.98; }
    else if (itemId == 20114) { col = vec3(0.36, 1.00, 0.44); intensity = 0.98; }
    else if (itemId == 20115) { col = vec3(1.00, 0.42, 0.88); intensity = 0.98; }
    else if (itemId == 20116) { col = vec3(0.76, 0.32, 1.00); intensity = 0.74; }
    else if (itemId == 20117) { col = vec3(0.70, 0.18, 1.00); intensity = 0.88; }
    else if (itemId == 20118) { col = vec3(0.38, 0.72, 1.00); intensity = 0.78; }
    else if (itemId == 20119) { col = vec3(1.00, 0.75, 0.24); intensity = 0.88; }
    else if (itemId == 20120) { col = vec3(0.56, 0.90, 0.72); intensity = 0.62; }
    else if (itemId == 20121) { col = vec3(0.10, 0.84, 0.92); intensity = 0.74; }
    else if (itemId == 20125) { col = vec3(1.00, 0.45, 0.09); intensity = 0.78; }
    else if (itemId == 20126) { col = vec3(0.84, 1.00, 0.26); intensity = 0.65; }
    else if (itemId == 20130) { col = vec3(1.00, 0.76, 0.44); intensity = 0.68; }
    else if (vanillaLightVal > 0) {
        // Fallback for modded light-emitting items!
        col = vec3(1.00, 0.68, 0.36);
        intensity = clamp(float(vanillaLightVal) / 15.0, 0.0, 1.2);
    }

    if (intensity <= 0.0) {
        return vec3(0.0);
    }

    col = boostSaturation(col, COLORED_LIGHT_SATURATION);
    float flicker = (itemId == 20101 || itemId == 20102 || itemId == 20103 || itemId == 20104 || itemId == 20130)
        ? computeFlameFlicker(vec3(1.0, 2.0, 3.0), timeSec)
        : 1.0;

    return col * (intensity * flicker * HANDLIGHT_INTENSITY);
#endif
}

// --- Glowing Entity Colored Light Palette -----------------------------------
bool getEntityEmitterData(int entId, out vec3 emitColor, out float emitStrength) {
    emitColor = vec3(0.0);
    emitStrength = 0.0;
    if (entId < 30101 || entId > 30107) {
        return false;
    }
    if (entId == 30101) { emitColor = vec3(1.00, 0.46, 0.10); emitStrength = 0.90; } // Blaze / Magma Cube / Fireball
    else if (entId == 30102) { emitColor = vec3(0.28, 0.88, 1.00); emitStrength = 0.78; } // Allay / Vex / Breeze
    else if (entId == 30103) { emitColor = vec3(0.18, 0.96, 0.84); emitStrength = 0.82; } // Glow Squid
    else if (entId == 30104) { emitColor = vec3(0.82, 0.24, 1.00); emitStrength = 0.88; } // End Crystal / Dragon Fireball
    else if (entId == 30105) { emitColor = vec3(0.68, 1.00, 0.28); emitStrength = 0.64; } // XP Orb / Spectral Arrow / Glow Frame
    else if (entId == 30106) { emitColor = vec3(0.08, 0.80, 0.92); emitStrength = 0.65; } // Warden
    else if (entId == 30107) { emitColor = vec3(1.00, 0.45, 0.08); emitStrength = 0.65; } // Creaking

    emitColor = boostSaturation(emitColor, COLORED_LIGHT_SATURATION);
    return true;
}

// --- Voxel RGBA8 Packing & Unpacking ----------------------------------------
// Alpha bands inside `voxelImg` (RGBA8 normalized [0..1]):
//   a == 0.00          -> Empty Air
//   0.02 .. 0.44       -> Chromatic Filter (Stained Glass / Water / Ice / Tinted Glass)
//   0.46 .. 0.95       -> Colored Light Emitter (rgb = normalized hue, a = intensity)
//   a >= 0.98          -> Solid Opaque Wall Occluder
vec4 packVoxelGlass(vec3 tint, float strength) {
    float a = mix(0.04, 0.44, clamp(strength, 0.0, 1.0));
    return vec4(saturate3(tint), a);
}

vec4 packVoxelEmitter(vec3 normColor, float strength) {
    float a = mix(0.47, 0.95, clamp(strength, 0.0, 1.0));
    return vec4(saturate3(normColor), a);
}

vec4 packVoxelOccluder() {
    return vec4(0.0, 0.0, 0.0, 1.0);
}

// --- Sample 3D Voxel Colored Light + 3D Dominant Light Direction ------------
vec3 sampleVoxelLightWithGradient(
    sampler3D floodfillTex,
    vec3 feetPlayerPos,
    vec3 worldNormal,
    vec3 camPos,
    float vanillaBlockLight,
    out vec3 lightDirWorld,
    out float voxelFade
) {
    vec3 voxelPos = feetPlayerToVoxelPos(feetPlayerPos, camPos);
    vec3 distFromCenter = abs(voxelPos - vec3(VOXEL_HALF_F));
    float maxAxisDist = max(distFromCenter.x, max(distFromCenter.y, distFromCenter.z));
    voxelFade = 1.0 - smoothstep(VOXEL_HALF_F - 12.0, VOXEL_HALF_F - 2.0, maxAxisDist);

    lightDirWorld = worldNormal;
    if (voxelFade <= 0.001) {
        float bl = pow(max(vanillaBlockLight, 0.0), 2.3);
        return vec3(1.00, 0.62, 0.28) * (bl * 1.15 * COLORED_LIGHT_INTENSITY);
    }

    vec3 sampleCenter = clamp(voxelPos + worldNormal * 0.55, vec3(1.0), vec3(VOXEL_VOLUME_F - 1.0));
    vec3 invRes = vec3(1.0 / VOXEL_VOLUME_F);
    vec3 uvC = sampleCenter * invRes;

    vec3 colC = texture(floodfillTex, uvC).rgb;

    // 3-axis forward/central finite difference to recover 3D light direction for bump & GGX specular!
    float stepVox = 0.85 / VOXEL_VOLUME_F;
    float lumC = luma(colC);
    float lumX = luma(texture(floodfillTex, uvC + vec3(stepVox, 0.0, 0.0)).rgb) -
                 luma(texture(floodfillTex, uvC - vec3(stepVox, 0.0, 0.0)).rgb);
    float lumY = luma(texture(floodfillTex, uvC + vec3(0.0, stepVox, 0.0)).rgb) -
                 luma(texture(floodfillTex, uvC - vec3(0.0, stepVox, 0.0)).rgb);
    float lumZ = luma(texture(floodfillTex, uvC + vec3(0.0, 0.0, stepVox)).rgb) -
                 luma(texture(floodfillTex, uvC - vec3(0.0, 0.0, stepVox)).rgb);

    vec3 grad = vec3(lumX, lumY, lumZ);
    if (dot(grad, grad) > 1e-6) {
        lightDirWorld = safeNormalize(grad + worldNormal * 0.25);
    }

    vec3 voxelLight = colC * COLORED_LIGHT_INTENSITY;

    // Gentle distant fallback outside the 64-block 3D voxel cube
    float blFallback = pow(max(vanillaBlockLight, 0.0), 2.35);
    vec3 distantWarm = vec3(1.00, 0.62, 0.28) * (blFallback * 1.15 * COLORED_LIGHT_INTENSITY);

    // Also preserve tiny ambient fill when block lightmap > 0 inside complex sub-voxel geometry
    vec3 microFill = max(voxelLight, vec3(1.00, 0.66, 0.34) * (blFallback * 0.14 * COLORED_LIGHT_INTENSITY));
    return mix(distantWarm, microFill, voxelFade);
}

#endif // PRISMALUX_COLORED_LIGHTS_GLSL
