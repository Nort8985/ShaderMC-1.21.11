// ============================================================================
// PrismaLux 1.21.11 — Shadow Map + Stained-Glass Shadow Filter + 3D Voxelizer
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/colored_lights.glsl"
#include "/lib/waving.glsl"

uniform mat4 shadowModelView;
uniform mat4 shadowModelViewInverse;
uniform mat4 shadowProjection;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform int renderStage;
uniform int blockEntityId;
uniform int entityId;
uniform sampler2D gtexture;

#ifdef STAGE_VERTEX

attribute vec4 mc_Entity;
attribute vec2 mc_midTexCoord;
attribute vec4 at_midBlock;

#ifdef PRISMALUX_USE_VOXEL_GI
layout(rgba8) writeonly uniform image3D voxelImg;
#endif

varying vec2 vTexCoord;
varying vec4 vVertColor;
flat varying int vBlockId;
flat varying int vIsTranslucentStage;

void main() {
    vTexCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    bool isTerrainVert = true;
#ifdef MC_RENDER_STAGE_ENTITIES
    if (renderStage == MC_RENDER_STAGE_ENTITIES) isTerrainVert = false;
#endif
#ifdef MC_RENDER_STAGE_BLOCK_ENTITIES
    if (renderStage == MC_RENDER_STAGE_BLOCK_ENTITIES) isTerrainVert = false;
#endif
    vVertColor = vec4(gl_Color.rgb, isTerrainVert ? 1.0 : gl_Color.a);

    int blockId = int(floor(mc_Entity.x + 0.5));
    if (blockId <= 0 && blockEntityId > 0 && blockEntityId < 65535) {
        blockId = blockEntityId;
    }
    vBlockId = blockId;

    bool isTranslucent = false;
#ifdef MC_RENDER_STAGE_TERRAIN_TRANSLUCENT
    if (renderStage == MC_RENDER_STAGE_TERRAIN_TRANSLUCENT) {
        isTranslucent = true;
    }
#endif
    if (blockId >= 10200 && blockId <= 10220 && blockId != 10218) {
        isTranslucent = true;
    }
    vIsTranslucentStage = isTranslucent ? 1 : 0;

    vec4 shadowViewPos = gl_ModelViewMatrix * gl_Vertex;
    vec3 feetPlayerPos = (shadowModelViewInverse * shadowViewPos).xyz;

    // --- 3D Voxelization of Colored Emitters, Stained Glass & Solid Walls ---
#ifdef PRISMALUX_USE_VOXEL_GI
    bool isTerrain = true;
    bool isBlockEnt = false;
    bool isEnt = false;
    bool isSolidTerrain = true;

#ifdef MC_RENDER_STAGE_BLOCK_ENTITIES
    if (renderStage == MC_RENDER_STAGE_BLOCK_ENTITIES) {
        isTerrain = false;
        isBlockEnt = true;
        isSolidTerrain = false;
    }
#endif
#ifdef MC_RENDER_STAGE_ENTITIES
    if (renderStage == MC_RENDER_STAGE_ENTITIES) {
        isTerrain = false;
        isEnt = true;
        isSolidTerrain = false;
    }
#endif
#ifdef MC_RENDER_STAGE_TERRAIN_TRANSLUCENT
    if (renderStage == MC_RENDER_STAGE_TERRAIN_TRANSLUCENT) {
        isSolidTerrain = false;
    }
#endif

    bool shouldWriteCheck = isTerrain ? ((gl_VertexID & 3) == 0) : ((gl_VertexID & 7) == 0);
    if (shouldWriteCheck) {
        vec3 blockCenterFeet = isTerrain ? (feetPlayerPos + at_midBlock.xyz / 64.0) : feetPlayerPos;
        vec3 voxPosF = feetPlayerToVoxelPos(blockCenterFeet, cameraPosition);
        ivec3 voxCoord = ivec3(floor(voxPosF));

        if (all(greaterThanEqual(voxCoord, ivec3(0))) && all(lessThan(voxCoord, ivec3(VOXEL_VOLUME_SIZE)))) {
            vec3 emitCol;
            float emitStr;
            vec3 glassTint;
            float glassAmt;

            if (getBlockEmitterData(blockId, blockCenterFeet + cameraPosition, frameTimeCounter, emitCol, emitStr)) {
                imageStore(voxelImg, voxCoord, packVoxelEmitter(emitCol, emitStr));
            } else if (isEnt && getEntityEmitterData(entityId, emitCol, emitStr)) {
                imageStore(voxelImg, voxCoord, packVoxelEmitter(emitCol, emitStr));
            }
#ifdef IRIS_FEATURE_BLOCK_EMISSION_ATTRIBUTE
            else if (isTerrain && at_midBlock.w > 0.5) {
                // Automatic colored emission for modded / custom light blocks!
                vec4 sampleTex = textureLod(gtexture, mc_midTexCoord, 0.0);
                vec3 rawLin = srgbToLinear(sampleTex.rgb * vVertColor.rgb);
                vec3 boosted = boostSaturation(max(rawLin, vec3(0.08, 0.06, 0.04)), 1.35 * COLORED_LIGHT_SATURATION);
                float maxCh = max(boosted.r, max(boosted.g, boosted.b));
                vec3 normHue = maxCh > 1e-4 ? (boosted / maxCh) : vec3(1.0, 0.72, 0.42);
                float autoStr = clamp(at_midBlock.w / 15.0, 0.12, 1.0);
                imageStore(voxelImg, voxCoord, packVoxelEmitter(normHue, autoStr));
            }
#endif
            else if (isTerrain && getGlassFilterData(blockId, glassTint, glassAmt)) {
                imageStore(voxelImg, voxCoord, packVoxelGlass(glassTint, glassAmt));
            } else if (isTerrain && isSolidTerrain) {
                bool isCutoutNonOccluder = (blockId >= 10301 && blockId <= 10310) || (blockId == 10218);
                bool isFullCube = all(greaterThan(abs(at_midBlock.xyz), vec3(30.2)));
                if (!isCutoutNonOccluder && isFullCube) {
                    imageStore(voxelImg, voxCoord, packVoxelOccluder());
                }
            }
        }
    }
#endif

    // Apply synchronized wind displacement to shadow caster geometry
    vec2 lm = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    vec3 windOffset = computeWindDisplacement(
        blockId,
        feetPlayerPos + cameraPosition,
        vTexCoord,
        mc_midTexCoord,
        clamp(lm.y, 0.0, 1.0),
        rainStrength,
        frameTimeCounter
    );
    if (dot(windOffset, windOffset) > 1e-10) {
        feetPlayerPos += windOffset;
        shadowViewPos = shadowModelView * vec4(feetPlayerPos, 1.0);
    }

    vec4 clipPos = gl_ProjectionMatrix * shadowViewPos;
    clipPos.xyz = distortShadowClipPos(clipPos.xyz);
    gl_Position = clipPos;
}

#endif // STAGE_VERTEX

#ifdef STAGE_FRAGMENT

varying vec2 vTexCoord;
varying vec4 vVertColor;
flat varying int vBlockId;
flat varying int vIsTranslucentStage;

void main() {
    vec4 tex = texture2D(gtexture, vTexCoord);
    tex.rgb *= vVertColor.rgb;
    float alpha = tex.a * vVertColor.a;

    if (alpha < 0.08) {
        discard;
    }

    vec3 glassTint;
    float glassAmt;
    if (getGlassFilterData(vBlockId, glassTint, glassAmt)) {
        // Blend texture detail with physical stained-glass chromatic filter
        vec3 texLinear = srgbToLinear(max(tex.rgb, vec3(0.02)));
        vec3 combinedTint = boostSaturation(mix(glassTint, texLinear, 0.30), 1.25);
        float maxC = max(combinedTint.r, max(combinedTint.g, combinedTint.b));
        if (maxC > 1.0) combinedTint /= maxC;
        float filterOpacity = (vBlockId == 10217) ? 0.98 : clamp(max(glassAmt, alpha * 0.85), 0.25, 0.92);
        gl_FragData[0] = vec4(combinedTint, filterOpacity);
    } else if (vIsTranslucentStage == 1 || alpha < 0.95) {
        vec3 transCol = boostSaturation(srgbToLinear(tex.rgb), 1.15);
        gl_FragData[0] = vec4(saturate3(transCol), clamp(alpha * 0.82, 0.15, 0.90));
    } else {
        gl_FragData[0] = vec4(1.0, 1.0, 1.0, 0.0);
    }
}

#endif // STAGE_FRAGMENT
