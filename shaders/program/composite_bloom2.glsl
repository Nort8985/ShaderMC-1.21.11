// ============================================================================
// PrismaLux 1.21.11 — Multi-Octave HDR Bloom Tent Upsample & Wide Halo Synthesis
// Runs in `composite3` -> reads 4 mip tiles from `colortex5` and writes the
// unified full-screen smooth 4-octave HDR Bloom into `colortex5`!
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D colortex5;
uniform float viewWidth;
uniform float viewHeight;

#ifdef STAGE_VERTEX

varying vec2 vUV;

void main() {
    vUV = gl_MultiTexCoord0.xy;
    gl_Position = ftransform();
}

#endif // STAGE_VERTEX

#ifdef STAGE_FRAGMENT

varying vec2 vUV;

vec3 sampleTileTent9(vec2 uv, vec2 tileOrigin, float tileSize, vec2 texelStep) {
    vec2 clampedLocal = clamp(uv, vec2(0.008), vec2(0.992));
    vec2 center = tileOrigin + clampedLocal * tileSize;
    vec2 minB = tileOrigin + vec2(0.003 * tileSize);
    vec2 maxB = tileOrigin + vec2(0.997 * tileSize);

    vec3 sum = vec3(0.0);
    sum += textureLod(colortex5, clamp(center + vec2(-1.0, -1.0) * texelStep, minB, maxB), 0.0).rgb * 1.0;
    sum += textureLod(colortex5, clamp(center + vec2( 0.0, -1.0) * texelStep, minB, maxB), 0.0).rgb * 2.0;
    sum += textureLod(colortex5, clamp(center + vec2( 1.0, -1.0) * texelStep, minB, maxB), 0.0).rgb * 1.0;

    sum += textureLod(colortex5, clamp(center + vec2(-1.0,  0.0) * texelStep, minB, maxB), 0.0).rgb * 2.0;
    sum += textureLod(colortex5, clamp(center,                                minB, maxB), 0.0).rgb * 4.0;
    sum += textureLod(colortex5, clamp(center + vec2( 1.0,  0.0) * texelStep, minB, maxB), 0.0).rgb * 2.0;

    sum += textureLod(colortex5, clamp(center + vec2(-1.0,  1.0) * texelStep, minB, maxB), 0.0).rgb * 1.0;
    sum += textureLod(colortex5, clamp(center + vec2( 0.0,  1.0) * texelStep, minB, maxB), 0.0).rgb * 2.0;
    sum += textureLod(colortex5, clamp(center + vec2( 1.0,  1.0) * texelStep, minB, maxB), 0.0).rgb * 1.0;

    return sum * (1.0 / 16.0);
}

void main() {
#ifndef ENABLE_BLOOM
    gl_FragData[0] = vec4(0.0);
    return;
#else
    vec2 invView = 1.0 / max(vec2(viewWidth, viewHeight), vec2(1.0));

    vec3 b0 = sampleTileTent9(vUV, vec2(0.01, 0.01), 0.48, invView * 1.5);
    vec3 b1 = sampleTileTent9(vUV, vec2(0.53, 0.01), 0.24, invView * 2.0);
    vec3 b2 = sampleTileTent9(vUV, vec2(0.53, 0.29), 0.12, invView * 2.4);
    vec3 b3 = sampleTileTent9(vUV, vec2(0.69, 0.29), 0.06, invView * 2.8);

    vec3 bloomCombined = b0 * 0.34 + b1 * 0.30 + b2 * 0.22 + b3 * 0.14;
    gl_FragData[0] = vec4(sanitizeHDR(bloomCombined), 1.0);
#endif
}

#endif // STAGE_FRAGMENT
