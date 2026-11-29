#ifndef PRISMALUX_ATMOSPHERE_GLSL
#define PRISMALUX_ATMOSPHERE_GLSL

#include "/lib/common.glsl"

// --- Henyey-Greenstein Phase Function ---------------------------------------
float hgPhase(float cosTheta, float g) {
    float g2 = g * g;
    float denom = max(1.0 + g2 - 2.0 * g * cosTheta, 1e-4);
    return (1.0 - g2) / (4.0 * PI * pow(denom, 1.5));
}

float dualLobedMie(float cosTheta) {
    return mix(hgPhase(cosTheta, 0.76), hgPhase(cosTheta, -0.25), 0.18);
}

// --- Celestial Direct & Ambient Palette -------------------------------------
void getCelestialColors(
    vec3 worldSunDir,
    vec3 worldMoonDir,
    float rain,
    int moonPhaseIdx,
    float endFlashAmt,
    out vec3 directLightColor,
    out vec3 skyZenithColor,
    out vec3 skyHorizonColor
) {
#if defined DIMENSION_NETHER
    directLightColor = vec3(0.0);
    skyZenithColor = vec3(0.18, 0.05, 0.03) * AMBIENT_INTENSITY;
    skyHorizonColor = vec3(0.45, 0.14, 0.06) * AMBIENT_INTENSITY;
    return;
#elif defined DIMENSION_END
    // Base cosmic End ambient + 1.21.11 Purple Celestial End Flashes!
    float flash = clamp(endFlashAmt, 0.0, 1.0);
    directLightColor = vec3(0.86, 0.42, 1.00) * (0.28 + flash * 2.40) * SUNLIGHT_INTENSITY;
    skyZenithColor = (vec3(0.035, 0.022, 0.068) + vec3(0.12, 0.05, 0.20) * flash) * AMBIENT_INTENSITY;
    skyHorizonColor = (vec3(0.095, 0.055, 0.165) + vec3(0.24, 0.10, 0.36) * flash) * AMBIENT_INTENSITY;
    return;
#else
    float sunElev = worldSunDir.y;

    // Day / Golden Hour / Night weights
    float dayFactor = smoothstep(-0.06, 0.24, sunElev);
    float twilightFactor = exp(-pow(sunElev / 0.13, 2.0));
    float nightFactor = smoothstep(0.06, -0.16, sunElev);

    // Sun color transitions from deep fiery sunset amber -> warm natural noon white
    vec3 noonSun = vec3(1.00, 0.95, 0.87) * 3.10;
    vec3 sunsetSun = vec3(1.00, 0.42, 0.12) * 2.25;
    float highNoon = smoothstep(0.04, 0.48, sunElev);
    vec3 sunCol = mix(sunsetSun, noonSun, highNoon) * smoothstep(-0.05, 0.06, sunElev);

    // Moon phase brightness (0 = full moon, 4 = new moon)
    float phaseFactor = 1.0 - 0.62 * (float(abs(moonPhaseIdx - 0) <= 4 ? abs(moonPhaseIdx) : 8 - abs(moonPhaseIdx)) / 4.0);
    vec3 moonCol = vec3(0.22, 0.34, 0.58) * (0.42 * phaseFactor) * smoothstep(-0.04, 0.12, worldMoonDir.y);

    directLightColor = (sunElev >= 0.0 ? sunCol : moonCol) * (1.0 - rain * 0.82) * SUNLIGHT_INTENSITY;

    // Sky Dome Zenith & Horizon
    vec3 zenithDay = vec3(0.11, 0.32, 0.84);
    vec3 zenithTwilight = vec3(0.14, 0.13, 0.42);
    vec3 zenithNight = vec3(0.009, 0.016, 0.042);

    vec3 horizonDay = vec3(0.42, 0.68, 0.98);
    vec3 horizonTwilight = vec3(1.05, 0.44, 0.18);
    vec3 horizonNight = vec3(0.022, 0.038, 0.085);

    skyZenithColor = mix(zenithNight, zenithDay, dayFactor);
    skyZenithColor = mix(skyZenithColor, zenithTwilight, twilightFactor * 0.55);

    skyHorizonColor = mix(horizonNight, horizonDay, dayFactor);
    skyHorizonColor = mix(skyHorizonColor, horizonTwilight, twilightFactor * 0.85);

    // Overcast storm desaturation & darkening
    float stormLuma = luma(skyHorizonColor) * 0.52 + 0.015;
    vec3 stormSky = vec3(0.72, 0.80, 0.92) * stormLuma;
    skyZenithColor = mix(skyZenithColor, stormSky * 0.78, rain * 0.88) * AMBIENT_INTENSITY;
    skyHorizonColor = mix(skyHorizonColor, stormSky * 1.05, rain * 0.88) * AMBIENT_INTENSITY;
#endif
}

// --- Seamless Cloud Density Field & Terrain Cloud Shadows -------------------
float sampleCloudDensity2D(sampler2D noiseSampler, vec2 worldXZ, float timeSec, float rain) {
    vec2 wind1 = vec2(timeSec * 2.4 * WIND_SPEED, timeSec * 0.8 * WIND_SPEED);
    vec2 wind2 = vec2(timeSec * 4.1 * WIND_SPEED, -timeSec * 1.3 * WIND_SPEED);

    vec2 uv1 = (worldXZ + wind1) * 0.00055;
    vec2 uv2 = (worldXZ * 2.13 + wind2) * 0.00055;
    vec2 uv3 = (worldXZ * 4.70 - wind1 * 1.5) * 0.00055;

    float n1 = textureLod(noiseSampler, uv1, 0.0).r;
    float n2 = textureLod(noiseSampler, uv2, 0.0).r;
    float n3 = textureLod(noiseSampler, uv3, 0.0).g;

    float fbm = n1 * 0.58 + n2 * 0.29 + (1.0 - n3) * 0.13;
    float coverage = mix(CLOUD_COVERAGE, 0.86, rain);
    float threshold = 1.0 - coverage;
    return smoothstep(threshold, threshold + 0.34, fbm);
}

float computeTerrainCloudShadow(sampler2D noiseSampler, vec3 feetPlayerPos, vec3 camPos, vec3 worldLightDir, float timeSec, float rain) {
#if defined CLOUD_SHADOWS && defined DIMENSION_OVERWORLD
    vec3 worldPos = feetPlayerPos + camPos;
    float cloudAlt = 196.0;
    float dy = cloudAlt - worldPos.y;
    vec2 projXZ = worldPos.xz + worldLightDir.xz * (dy / max(worldLightDir.y, 0.15));
    float dens = sampleCloudDensity2D(noiseSampler, projXZ, timeSec, rain);
    return mix(1.0, 0.32, dens * (1.0 - rain * 0.5));
#else
    return 1.0;
#endif
}

// --- Procedural Starfield & Northern Aurora ---------------------------------
vec3 renderStarsAndAurora(sampler2D noiseSampler, vec3 worldDir, vec3 worldSunDir, float timeSec, float rain) {
    vec3 result = vec3(0.0);
    float nightVis = smoothstep(0.04, -0.14, worldSunDir.y) * (1.0 - rain);
    if (nightVis <= 0.001 || worldDir.y <= -0.02) {
        return vec3(0.0);
    }

    float horizonFade = smoothstep(0.0, 0.22, worldDir.y);

#ifdef STARFIELD
    // Rotate star sphere smoothly with sun/moon progression
    float angle = atan(worldSunDir.y, worldSunDir.x);
    float cs = cos(angle), sn = sin(angle);
    vec3 starDir = vec3(cs * worldDir.x - sn * worldDir.y, sn * worldDir.x + cs * worldDir.y, worldDir.z);

    vec3 grid = floor(starDir * 240.0);
    vec3 fracP = fract(starDir * 240.0) - 0.5;
    float h = hash13(grid);
    if (h > 0.9915) {
        float dist2 = dot(fracP, fracP);
        float twinkle = 0.72 + 0.28 * sin(timeSec * (2.5 + h * 6.0) + h * 97.0);
        float starSpot = exp(-dist2 * 26.0) * smoothstep(0.9915, 0.9995, h) * twinkle;
        // Blackbody star tint from blue-white to warm amber
        float temp = fract(h * 31.7);
        vec3 starHue = mix(vec3(1.00, 0.76, 0.54), vec3(0.68, 0.84, 1.00), temp);
        result += starHue * (starSpot * 1.45 * horizonFade * nightVis);
    }
#endif

#ifdef AURORA_BOREALIS
    if (worldDir.y > 0.04) {
        vec2 aurUV = worldDir.xz / (worldDir.y + 0.28);
        vec3 auroraAcc = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            float fi = float(i);
            float hFrac = fi / 3.0;
            vec2 p = aurUV * (0.28 + hFrac * 0.14);
            float warp = textureLod(noiseSampler, p * 0.18 + vec2(timeSec * 0.006, -timeSec * 0.004), 0.0).r;
            float ribbon = sin((p.x * 3.6 + warp * 4.2 + timeSec * 0.08) + p.y * 1.7);
            float curtain = exp(-abs(ribbon) * 4.8) * smoothstep(0.25, 0.78, warp);
            vec3 aurCol = mix(vec3(0.08, 0.96, 0.52), vec3(0.62, 0.20, 0.98), clamp(hFrac + warp * 0.35 - 0.15, 0.0, 1.0));
            auroraAcc += aurCol * curtain * (1.0 - hFrac * 0.45);
        }
        float bandMask = smoothstep(0.04, 0.30, worldDir.y) * (1.0 - smoothstep(0.75, 0.99, worldDir.y));
        result += auroraAcc * (0.24 * AURORA_INTENSITY * bandMask * nightVis);
    }
#endif

    return result;
}

// --- Full HDR Sky + Clouds + Celestial Discs Renderer -----------------------
vec3 renderSkyAndClouds(
    sampler2D noiseSampler,
    vec3 worldDir,
    vec3 worldSunDir,
    vec3 worldMoonDir,
    vec3 camPos,
    vec3 vanillaFogLinear,
    float timeSec,
    float rain,
    int moonPhaseIdx,
    float endFlashAmt,
    vec3 worldEndFlashDir
) {
#if defined DIMENSION_NETHER
    float up = clamp(worldDir.y * 0.5 + 0.5, 0.0, 1.0);
    vec3 baseFog = max(vanillaFogLinear, vec3(0.08, 0.025, 0.015));
    vec3 lavaGlow = baseFog * vec3(1.55, 0.85, 0.65) * (1.0 - smoothstep(-0.35, 0.45, worldDir.y));
    return (baseFog * mix(1.15, 0.48, up) + lavaGlow * 0.55) * AMBIENT_INTENSITY;

#elif defined DIMENSION_END
    // Cosmic End Nebula + Star Clusters + Minecraft 1.21.11 Purple End Flashes!
    vec3 voidBase = vec3(0.018, 0.010, 0.038);
    vec2 nebUV = worldDir.xz / (abs(worldDir.y) + 0.45) * 0.16;
    float neb1 = textureLod(noiseSampler, nebUV + vec2(timeSec * 0.002, 0.0), 0.0).r;
    float neb2 = textureLod(noiseSampler, nebUV * 2.3 - vec2(0.0, timeSec * 0.003), 0.0).g;
    float swirl = smoothstep(0.32, 0.86, neb1 * 0.68 + (1.0 - neb2) * 0.32);

    vec3 nebulaCol = mix(vec3(0.20, 0.06, 0.42), vec3(0.10, 0.36, 0.48), neb2) * swirl * 0.65;
    vec3 endSky = voidBase + nebulaCol * smoothstep(-0.4, 0.5, worldDir.y);

#ifdef STARFIELD
    vec3 sGrid = floor(worldDir * 210.0);
    vec3 sFrac = fract(worldDir * 210.0) - 0.5;
    float sh = hash13(sGrid);
    if (sh > 0.990) {
        endSky += mix(vec3(0.88, 0.62, 1.00), vec3(0.55, 0.95, 1.00), fract(sh * 19.3))
                * exp(-dot(sFrac, sFrac) * 24.0) * 1.3;
    }
#endif

    // 1.21.11 End Flash Celestial Burst!
    if (endFlashAmt > 0.001) {
        float cosFlash = max(dot(worldDir, safeNormalize(worldEndFlashDir)), 0.0);
        float flashHalo = pow(cosFlash, 6.0) * 0.85 + pow(cosFlash, 48.0) * 4.2;
        endSky += vec3(0.92, 0.45, 1.00) * (flashHalo * endFlashAmt);
    }
    return endSky;

#else
    vec3 directCol, skyZenith, skyHorizon;
    getCelestialColors(worldSunDir, worldMoonDir, rain, moonPhaseIdx, 0.0, directCol, skyZenith, skyHorizon);

    float up = max(worldDir.y, 0.0);
    float horizonCurve = pow(1.0 - up, 3.2);
    vec3 sky = mix(skyZenith, skyHorizon, horizonCurve);

    // Lower void / ground bounce below horizon
    if (worldDir.y < 0.0) {
        vec3 groundBounce = skyHorizon * 0.42;
        sky = mix(skyHorizon, groundBounce, smoothstep(0.0, -0.35, worldDir.y));
    }

    // Sunrise / Sunset azimuth glow + Mie solar aureole
    float cosSun = dot(worldDir, worldSunDir);
    float sunVis = (1.0 - rain * 0.92) * smoothstep(-0.08, 0.08, worldSunDir.y);
    float mieSun = dualLobedMie(cosSun);
    float twilight = exp(-pow(worldSunDir.y / 0.16, 2.0));
    vec3 sunsetAzimuth = vec3(1.00, 0.38, 0.10) * pow(max(cosSun, 0.0), 3.0) * twilight * pow(1.0 - up, 2.0) * 1.45;
    sky += sunsetAzimuth * (1.0 - rain * 0.85);
    sky += directCol * (mieSun * 0.32 * sunVis);

    // Crisp Solar Disc & Soft Corona
    float sunDisc = smoothstep(0.99935, 0.99978, cosSun) * smoothstep(-0.02, 0.02, worldDir.y);
    sky += directCol * (sunDisc * 9.5 * (1.0 - rain * 0.96));

    // Lunar Halo & Soft Moon Glow
    float cosMoon = dot(worldDir, worldMoonDir);
    float moonVis = (1.0 - rain * 0.92) * smoothstep(-0.05, 0.10, worldMoonDir.y);
    sky += vec3(0.28, 0.44, 0.78) * (hgPhase(cosMoon, 0.72) * 0.24 * moonVis);
    float moonDisc = smoothstep(0.99945, 0.99980, cosMoon) * smoothstep(-0.02, 0.02, worldDir.y);
    sky += vec3(0.75, 0.86, 1.00) * (moonDisc * 2.2 * (1.0 - rain * 0.96));

    // Stars & Northern Aurora
    sky += renderStarsAndAurora(noiseSampler, worldDir, worldSunDir, timeSec, rain);

    // Volumetric 3D-Shaded Multi-Sample Clouds
#ifdef VOLUMETRIC_CLOUDS
    if (worldDir.y > 0.015) {
        vec3 activeLightDir = worldSunDir.y >= 0.0 ? worldSunDir : worldMoonDir;
        float cosLight = dot(worldDir, activeLightDir);
        float baseAlt = 185.0 - camPos.y;
        float topAlt = 245.0 - camPos.y;
        float raySlope = max(worldDir.y, 0.035);

        float t0 = max(0.0, baseAlt / raySlope);
        float t1 = max(t0 + 10.0, topAlt / raySlope);
        if (t0 < 2600.0) {
            float dt = (t1 - t0) / 5.0;
            float transmittance = 1.0;
            vec3 cloudLightAcc = vec3(0.0);

            for (int i = 0; i < 5; i++) {
                float t = t0 + (float(i) + 0.5) * dt;
                vec3 samplePos = camPos + worldDir * t;
                float hFrac = clamp((samplePos.y - 185.0) / 60.0, 0.0, 1.0);
                float verticalProfile = sin(hFrac * PI);
                float baseD = sampleCloudDensity2D(noiseSampler, samplePos.xz, timeSec, rain) * verticalProfile;

                if (baseD > 0.005) {
                    // Self-shadowing step toward sun/moon!
                    vec2 lightSampleXZ = samplePos.xz + activeLightDir.xz * 26.0;
                    float shadowD = sampleCloudDensity2D(noiseSampler, lightSampleXZ, timeSec, rain);
                    float lightTrans = exp(-shadowD * 2.35);
                    float silverLining = mix(0.35, 2.35, pow(max(cosLight, 0.0), 5.0)) * hgPhase(cosLight, 0.55) * 4.0 + 0.45;

                    vec3 litCloud = directCol * (lightTrans * silverLining * 0.65)
                                  + mix(skyHorizon * 0.72, skyZenith * 1.15, hFrac * 0.7 + 0.3);

                    float stepAlpha = 1.0 - exp(-baseD * 0.62);
                    cloudLightAcc += transmittance * litCloud * stepAlpha;
                    transmittance *= (1.0 - stepAlpha);
                    if (transmittance < 0.03) break;
                }
            }

            float cloudAlpha = (1.0 - transmittance) * smoothstep(0.015, 0.11, worldDir.y) * (1.0 - smoothstep(1400.0, 2600.0, t0));
            sky = mix(sky, cloudLightAcc / max(1.0 - transmittance, 1e-4), cloudAlpha);
        }
    }
#endif

    return sanitizeHDR(sky);
#endif
}

#endif // PRISMALUX_ATMOSPHERE_GLSL
