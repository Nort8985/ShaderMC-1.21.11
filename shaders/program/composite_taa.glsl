// ============================================================================
// PrismaLux 1.21.11 — Temporal Anti-Aliasing (TAA) with YCoCg Variance Clipping
// Runs in `composite1` BEFORE Bloom to eliminate subpixel specular flicker!
// Reads: colortex0 (Current HDR), colortex6 (Previous TAA History), depthtex0
// Writes: colortex0 (Resolved HDR), colortex6 (Updated TAA History)
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex2;
uniform sampler2D colortex6;
uniform sampler2D depthtex0;

uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;

uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

#ifdef STAGE_VERTEX

varying vec2 vUV;

void main() {
    vUV = gl_MultiTexCoord0.xy;
    gl_Position = ftransform();
}

#endif // STAGE_VERTEX

#ifdef STAGE_FRAGMENT

varying vec2 vUV;

vec3 rgbToYCoCg(vec3 c) {
    return vec3(
         0.25 * c.r + 0.50 * c.g + 0.25 * c.b,
         0.50 * c.r              - 0.50 * c.b,
        -0.25 * c.r + 0.50 * c.g - 0.25 * c.b
    );
}

vec3 yCoCgToRgb(vec3 ycc) {
    float tmp = ycc.x - ycc.z;
    return max(vec3(0.0), vec3(tmp + ycc.y, ycc.x + ycc.z, tmp - ycc.y));
}

// Reinhard-style HDR perceptual compression for stable YCoCg neighborhood box
vec3 compressHDR(vec3 c) {
    return c / (1.0 + luma(c));
}

vec3 decompressHDR(vec3 c) {
    return c / max(1.0 - min(luma(c), 0.9995), 1e-4);
}

void main() {
    ivec2 pix = ivec2(gl_FragCoord.xy);
    vec2 viewSize = vec2(viewWidth, viewHeight);
    vec3 currHDR = sanitizeHDR(texelFetch(colortex0, pix, 0).rgb);

#ifndef ENABLE_TAA
    gl_FragData[0] = vec4(currHDR, 1.0);
    gl_FragData[1] = vec4(currHDR, 1.0);
    return;
#else
    float depth = texelFetch(depthtex0, pix, 0).r;
    vec4 gLightMat = texelFetch(colortex2, pix, 0);
    bool isHand = (int(round(gLightMat.w * 31.0)) == 12);

    vec2 jitterNDC = getTAAJitterNDC(frameCounter, viewSize);

    // Reconstruct current unjittered view/player position & project into previous frame
    vec2 prevUV = vUV;
    if (!isHand) {
        vec3 currView = screenToViewPos(vUV, depth, false, gbufferProjectionInverse, jitterNDC);
        if (depth >= 0.999999) {
            // Sky pixel: pure rotational reprojection at infinity
            vec3 worldDir = mat3(gbufferModelViewInverse) * currView;
            vec3 prevView = mat3(gbufferPreviousModelView) * worldDir;
            vec4 prevClip = gbufferPreviousProjection * vec4(prevView, 1.0);
            prevUV = (prevClip.xy / max(abs(prevClip.w), 1e-6)) * 0.5 + 0.5;
        } else {
            vec3 feetPos = (gbufferModelViewInverse * vec4(currView, 1.0)).xyz;
            vec3 prevFeetPos = feetPos + (cameraPosition - previousCameraPosition);
            vec4 prevView = gbufferPreviousModelView * vec4(prevFeetPos, 1.0);
            vec4 prevClip = gbufferPreviousProjection * prevView;
            prevUV = (prevClip.xy / max(abs(prevClip.w), 1e-6)) * 0.5 + 0.5;
        }
    }

    if (prevUV.x <= 0.001 || prevUV.x >= 0.999 || prevUV.y <= 0.001 || prevUV.y >= 0.999 || frameCounter < 2) {
        gl_FragData[0] = vec4(currHDR, 1.0);
        gl_FragData[1] = vec4(currHDR, 1.0);
        return;
    }

    // Gather 3x3 neighborhood in compressed YCoCg space for ghost-free variance clipping
    vec3 m1 = vec3(0.0);
    vec3 m2 = vec3(0.0);
    ivec2 maxPix = ivec2(viewSize) - ivec2(1);

    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            ivec2 sp = clamp(pix + ivec2(dx, dy), ivec2(0), maxPix);
            vec3 nHDR = sanitizeHDR(texelFetch(colortex0, sp, 0).rgb);
            vec3 ycc = rgbToYCoCg(compressHDR(nHDR));
            m1 += ycc;
            m2 += ycc * ycc;
        }
    }

    vec3 mean = m1 * (1.0 / 9.0);
    vec3 stddev = sqrt(max(m2 * (1.0 / 9.0) - mean * mean, vec3(0.0)));
    float gammaBox = isHand ? 0.65 : 1.25;
    vec3 minBox = mean - stddev * gammaBox;
    vec3 maxBox = mean + stddev * gammaBox;

    vec3 prevHDR = sanitizeHDR(textureLod(colortex6, prevUV, 0.0).rgb);
    vec3 prevYCC = rgbToYCoCg(compressHDR(prevHDR));
    vec3 clampedYCC = clamp(prevYCC, minBox, maxBox);
    vec3 clampedPrevHDR = decompressHDR(yCoCgToRgb(clampedYCC));

    // Motion-adaptive history weight (faster response under rapid camera sweeps & on hands)
    vec2 pixelVel = (vUV - prevUV) * viewSize;
    float velLen = length(pixelVel);
    float historyWeight = isHand ? 0.55 : mix(0.90, 0.72, clamp(velLen * 0.08, 0.0, 1.0));

    vec3 resolved = sanitizeHDR(mix(currHDR, clampedPrevHDR, historyWeight));

    gl_FragData[0] = vec4(resolved, 1.0);
    gl_FragData[1] = vec4(resolved, 1.0);
#endif
}

#endif // STAGE_FRAGMENT
