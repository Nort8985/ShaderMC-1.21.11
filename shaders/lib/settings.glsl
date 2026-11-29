#ifndef PRISMALUX_SETTINGS_GLSL
#define PRISMALUX_SETTINGS_GLSL

// ============================================================================
// PrismaLux 1.21.11 — Global User Settings & Pipeline Constants
// ============================================================================

// --- Colored Lighting Settings ----------------------------------------------
#define VOXEL_COLORED_LIGHTING
#define STAINED_GLASS_SHADOWS
#define DYNAMIC_HANDLIGHT
#define COLORED_LIGHT_SPECULAR
#define LIGHT_FLICKER
#define GLOWING_ORES

#define COLORED_LIGHT_INTENSITY 1.35 // [0.25 0.50 0.75 1.00 1.20 1.35 1.60 2.00 2.50 3.00]
#define COLORED_LIGHT_SATURATION 1.15 // [0.50 0.75 0.90 1.00 1.15 1.30 1.50]
#define HANDLIGHT_INTENSITY 1.20 // [0.25 0.50 0.75 1.00 1.20 1.50 2.00]
#define EMISSIVE_BRIGHTNESS 1.40 // [0.50 0.75 1.00 1.20 1.40 1.75 2.25 3.00]
#define ORE_GLOW_STRENGTH 0.45 // [0.15 0.30 0.45 0.70 1.00 1.50]

// --- Direct & Indirect Lighting / Shadows -----------------------------------
#define CONTACT_SHADOWS
#define ENABLE_SSAO
#define SUBSURFACE_SCATTERING

const int shadowMapResolution = 2048; // [512 1024 1536 2048 3072 4096]
const float shadowDistance = 160.0; // [64.0 96.0 128.0 160.0 192.0 256.0]
const float voxelDistance = 64.0;
const float sunPathRotation = -28.0; // [-45.0 -35.0 -28.0 -20.0 -10.0 0.0 15.0 30.0]
const float ambientOcclusionLevel = 0.65; // [0.0 0.25 0.50 0.65 0.80 1.0]

#define SHADOW_SOFTNESS 1.25 // [0.50 0.75 1.00 1.25 1.60 2.00 2.50]
#define SHADOW_SAMPLES 8 // [4 6 8 12 16]
#define SUNLIGHT_INTENSITY 1.15 // [0.50 0.75 1.00 1.15 1.35 1.60 2.00]
#define AMBIENT_INTENSITY 1.00 // [0.40 0.60 0.80 1.00 1.25 1.50 2.00]
#define CAVE_MIN_BRIGHTNESS 0.04 // [0.00 0.02 0.04 0.08 0.15 0.30]

// --- Atmosphere, Sky, Clouds & Volumetrics ----------------------------------
#define VOLUMETRIC_CLOUDS
#define CLOUD_SHADOWS
#define VOLUMETRIC_LIGHT
#define COLORED_VOLUMETRIC_MIST
#define AURORA_BOREALIS
#define STARFIELD

#define VOLUMETRIC_STEPS 10 // [4 6 8 10 14 20]
#define VOLUMETRIC_INTENSITY 1.00 // [0.25 0.50 0.75 1.00 1.35 1.75 2.25]
#define CLOUD_COVERAGE 0.52 // [0.25 0.38 0.52 0.65 0.80]
#define FOG_DENSITY 1.00 // [0.25 0.50 0.75 1.00 1.35 1.75 2.50]
#define AURORA_INTENSITY 1.00 // [0.35 0.70 1.00 1.40 2.00]

// --- Water, Reflections & PBR Materials -------------------------------------
#define INTEGRATED_PBR
#define LABPBR_SUPPORT
#define RAIN_PUDDLES
#define WATER_CAUSTICS
#define WATER_FOAM
#define WATER_SSR

#define WATER_WAVE_STRENGTH 1.00 // [0.25 0.50 0.75 1.00 1.35 1.75]
#define WATER_CLARITY 1.00 // [0.40 0.70 1.00 1.40 2.00]
#define SSR_STEPS 14 // [6 10 14 20 28]

// --- Waving Animations ------------------------------------------------------
#define WAVING_FOLIAGE
#define WAVING_LEAVES
#define WAVING_WATER
#define WIND_SPEED 1.00 // [0.40 0.70 1.00 1.40 2.00]

// --- Camera, Anti-Aliasing & Post-Processing --------------------------------
#define ENABLE_TAA
#define ENABLE_BLOOM
#define ENABLE_CAS
#define ENABLE_VIGNETTE
// #define ENABLE_DOF
// #define CHROMATIC_ABERRATION

#define BLOOM_STRENGTH 0.28 // [0.05 0.12 0.20 0.28 0.35 0.40 0.55 0.75]
#define DOF_STRENGTH 1.00 // [0.40 0.70 1.00 1.50 2.20]
#define CAS_SHARPNESS 0.45 // [0.00 0.25 0.45 0.65 0.85 1.00]
#define TONEMAPPER 1 // [1 2 3 4]
#define EXPOSURE 1.00 // [0.60 0.75 0.90 1.00 1.12 1.25 1.45 1.70]
#define SATURATION 1.08 // [0.70 0.85 1.00 1.08 1.18 1.30 1.45]
#define CONTRAST 1.04 // [0.85 0.95 1.00 1.04 1.10 1.18 1.25]
#define COLOR_TEMP 0.00 // [-0.20 -0.10 -0.05 0.00 0.05 0.10 0.20]

// --- Internal Smoothing & Noise Constants -----------------------------------
const int noiseTextureResolution = 256;
const float eyeBrightnessHalflife = 6.0;
const float centerDepthHalflife = 1.4;
const float wetnessHalflife = 220.0;
const float drynessHalflife = 90.0;
const float shadowIntervalSize = 2.0;
const float shadowDistanceRenderMul = 1.0;

// --- Option Registration Confirmations for Iris/OptiFine Scanner ------------
#ifdef VOXEL_COLORED_LIGHTING
#endif
#ifdef STAINED_GLASS_SHADOWS
#endif
#ifdef DYNAMIC_HANDLIGHT
#endif
#ifdef COLORED_LIGHT_SPECULAR
#endif
#ifdef LIGHT_FLICKER
#endif
#ifdef GLOWING_ORES
#endif
#ifdef CONTACT_SHADOWS
#endif
#ifdef ENABLE_SSAO
#endif
#ifdef SUBSURFACE_SCATTERING
#endif
#ifdef VOLUMETRIC_CLOUDS
#endif
#ifdef CLOUD_SHADOWS
#endif
#ifdef VOLUMETRIC_LIGHT
#endif
#ifdef COLORED_VOLUMETRIC_MIST
#endif
#ifdef AURORA_BOREALIS
#endif
#ifdef STARFIELD
#endif
#ifdef INTEGRATED_PBR
#endif
#ifdef LABPBR_SUPPORT
#endif
#ifdef RAIN_PUDDLES
#endif
#ifdef WATER_CAUSTICS
#endif
#ifdef WATER_FOAM
#endif
#ifdef WATER_SSR
#endif
#ifdef WAVING_FOLIAGE
#endif
#ifdef WAVING_LEAVES
#endif
#ifdef WAVING_WATER
#endif
#ifdef ENABLE_TAA
#endif
#ifdef ENABLE_BLOOM
#endif
#ifdef ENABLE_CAS
#endif
#ifdef ENABLE_VIGNETTE
#endif
#ifdef ENABLE_DOF
#endif
#ifdef CHROMATIC_ABERRATION
#endif

// Capability macro: active when Iris provides 3D Custom Images + Compute
#if defined IS_IRIS && defined IRIS_FEATURE_CUSTOM_IMAGES && defined IRIS_FEATURE_COMPUTE_SHADERS && defined VOXEL_COLORED_LIGHTING
    #define PRISMALUX_USE_VOXEL_GI
#endif

#endif // PRISMALUX_SETTINGS_GLSL
