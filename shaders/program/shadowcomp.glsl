// ============================================================================
// PrismaLux 1.21.11 — Dual-Bounce 3D Compute Voxel Colored Light Floodfill
// Unconditionally stable LPV diffusion with Stained-Glass Chromatic Filtering
// & Dual-Hand Colored Dynamic Light Injection
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/colored_lights.glsl"

layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;

uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform mat4 gbufferModelViewInverse;
uniform float frameTimeCounter;
uniform int heldItemId;
uniform int heldItemId2;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;

#ifdef PRISMALUX_USE_VOXEL_GI
uniform sampler3D voxelSampler;
#if FLOODFILL_PASS == 0
uniform sampler3D floodfillSamplerB;
layout(rgba16f) writeonly uniform image3D floodfillImgA;
#else
uniform sampler3D floodfillSamplerA;
layout(rgba16f) writeonly uniform image3D floodfillImgB;
#endif

vec3 fetchLightSafe(ivec3 coord, ivec3 shift) {
    ivec3 q = coord + shift;
    if (any(lessThan(q, ivec3(0))) || any(greaterThanEqual(q, ivec3(VOXEL_VOLUME_SIZE)))) {
        return vec3(0.0);
    }
#if FLOODFILL_PASS == 0
    return texelFetch(floodfillSamplerB, q, 0).rgb;
#else
    return texelFetch(floodfillSamplerA, q, 0).rgb;
#endif
}
#endif

void main() {
#ifdef PRISMALUX_USE_VOXEL_GI
    ivec3 p = ivec3(gl_GlobalInvocationID.xyz);
    if (any(greaterThanEqual(p, ivec3(VOXEL_VOLUME_SIZE)))) {
        return;
    }

    vec4 vox = texelFetch(voxelSampler, p, 0);

    // 1. Solid Opaque Wall Occluder: strictly zero light (zero wall bleed!)
    if (vox.a >= 0.97) {
#if FLOODFILL_PASS == 0
        imageStore(floodfillImgA, p, vec4(0.0));
#else
        imageStore(floodfillImgB, p, vec4(0.0));
#endif
        return;
    }

#if FLOODFILL_PASS == 0
    ivec3 camShift = ivec3(floor(cameraPosition)) - ivec3(floor(previousCameraPosition));
    if (any(greaterThan(abs(camShift), ivec3(VOXEL_VOLUME_SIZE)))) {
        camShift = ivec3(0);
    }
#else
    ivec3 camShift = ivec3(0);
#endif

    // 2. Gather 6-Connected Cardinal Neighbors
    vec3 sum6 = fetchLightSafe(p + ivec3( 1,  0,  0), camShift)
              + fetchLightSafe(p + ivec3(-1,  0,  0), camShift)
              + fetchLightSafe(p + ivec3( 0,  1,  0), camShift)
              + fetchLightSafe(p + ivec3( 0, -1,  0), camShift)
              + fetchLightSafe(p + ivec3( 0,  0,  1), camShift)
              + fetchLightSafe(p + ivec3( 0,  0, -1), camShift);

    const float STEP_DECAY = 0.912;
    vec3 propagated = (sum6 * (1.0 / 6.0)) * STEP_DECAY;

    // 3. Stained-Glass / Tinted-Glass / Water Chromatic Light Filtering!
    if (vox.a >= 0.02 && vox.a < 0.46) {
        float filterAmt = clamp((vox.a - 0.04) / 0.40, 0.0, 1.0);
        if (filterAmt > 0.94 && max(vox.r, max(vox.g, vox.b)) < 0.06) {
            // Tinted Glass absorbs light
            propagated *= 0.03;
        } else {
            vec3 filterColor = clamp(vox.rgb, vec3(0.0), vec3(0.98));
            propagated *= mix(vec3(1.0), filterColor, filterAmt * 0.92);
        }
    }

    vec3 prevSelf = fetchLightSafe(p, camShift);
    vec3 nextLight = mix(prevSelf * 0.88, propagated, 0.68);

    // 4. Direct Block & Entity Colored Light Emitter Injection
    if (vox.a >= 0.46 && vox.a < 0.97) {
        float emitStr = clamp((vox.a - 0.47) / 0.48, 0.05, 1.0);
        vec3 emitted = vox.rgb * (emitStr * 3.35);
        nextLight = max(emitted, propagated * 0.72 + emitted * 0.55);
    }

    // 5. Dual-Hand Player Colored Dynamic Light Injection into 3D Voxels!
#ifdef DYNAMIC_HANDLIGHT
    vec3 handColMain = getHeldItemColoredLight(heldItemId, heldBlockLightValue, frameTimeCounter);
    vec3 handColOff  = getHeldItemColoredLight(heldItemId2, heldBlockLightValue2, frameTimeCounter);

    if (dot(handColMain, handColMain) > 1e-5 || dot(handColOff, handColOff) > 1e-5) {
        vec3 rightVec = safeNormalize(gbufferModelViewInverse[0].xyz);
        vec3 fwdVec   = safeNormalize(-gbufferModelViewInverse[2].xyz);
        vec3 camHeadFeet = gbufferModelViewInverse[3].xyz;

        vec3 mainPosVox = feetPlayerToVoxelPos(camHeadFeet + rightVec * 0.35 + fwdVec * 0.35 - vec3(0.0, 0.25, 0.0), cameraPosition);
        vec3 offPosVox  = feetPlayerToVoxelPos(camHeadFeet - rightVec * 0.35 + fwdVec * 0.35 - vec3(0.0, 0.25, 0.0), cameraPosition);

        vec3 voxelCenter = vec3(p) + vec3(0.5);
        if (dot(handColMain, handColMain) > 1e-5 && distance(voxelCenter, mainPosVox) < 1.35) {
            nextLight = max(nextLight, handColMain * 2.45);
        }
        if (dot(handColOff, handColOff) > 1e-5 && distance(voxelCenter, offPosVox) < 1.35) {
            nextLight = max(nextLight, handColOff * 2.45);
        }
    }
#endif

    nextLight = sanitizeHDR(nextLight);

#if FLOODFILL_PASS == 0
    imageStore(floodfillImgA, p, vec4(nextLight, 1.0));
#else
    imageStore(floodfillImgB, p, vec4(nextLight, 1.0));
#endif
#endif
}
