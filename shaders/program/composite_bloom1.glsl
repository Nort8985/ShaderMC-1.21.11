// ============================================================================
// PrismaLux 1.21.11 — Multi-Scale 4-Octave HDR Bloom Downsample & Prefilter
// Runs in `composite2` -> writes 4 padded mip tiles into `colortex5`:
//   Tile 0 (1/2) : [0.01 .. 0.49] x [0.01 .. 0.49]
//   Tile 1 (1/4) : [0.53 .. 0.77] x [0.01 .. 0.25]
//   Tile 2 (1/8) : [0.53 .. 0.65] x [0.29 .. 0.41]
//   Tile 3 (1/16): [0.69 .. 0.75] x [0.29 .. 0.35]
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/common.glsl"

uniform sampler2D colortex0;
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

// Soft-knee HDR Bloom Prefilter (preserves subtle lantern halos while emphasizing bright HDR)
vec3 bloomPrefilter(vec3 hdr) {
    hdr = sanitizeHDR(hdr);
    // Soft cap extreme specular spikes before wide blur
    float br = max(hdr.r, max(hdr.g, hdr.b));
    if (br > 24.0) {
        hdr *= 24.0 / br;
        br = 24.0;
    }
    const float threshold = 0.72;
    const float knee = 0.52;
    float soft = clamp(br - threshold + knee, 0.0, 2.0 * knee);
    soft = (soft * soft) / (4.0 * knee + 1e-5);
    float contrib = max(soft, br - threshold) / max(br, 1e-4);
    return hdr * clamp(contrib, 0.0, 1.0);
}

vec3 sampleBlurredSource(vec2 srcUV, vec2 radiusUV) {
    srcUV = clamp(srcUV, vec2(0.002), vec2(0.998));
    vec3 acc = vec3(0.0);
    float wSum = 0.0;

    for (int y = -2; y <= 2; y++) {
        for (int x = -2; x <= 2; x++) {
            float w = exp(-0.45 * float(x * x + y * y));
            vec2 sp = clamp(srcUV + vec2(float(x), float(y)) * radiusUV, vec2(0.002), vec2(0.998));
            acc += bloomPrefilter(textureLod(colortex0, sp, 0.0).rgb) * w;
            wSum += w;
        }
    }
    return acc / max(wSum, 1e-4);
}

void main() {
#ifndef ENABLE_BLOOM
    gl_FragData[0] = vec4(0.0);
    return;
#else
    vec2 invView = 1.0 / max(vec2(viewWidth, viewHeight), vec2(1.0));
    vec3 outCol = vec3(0.0);

    // Tile 0 (1/2 scale): [0.01, 0.49] x [0.01, 0.49]
    if (vUV.x >= 0.005 && vUV.x <= 0.495 && vUV.y >= 0.005 && vUV.y <= 0.495) {
        vec2 localUV = (vUV - vec2(0.01)) / 0.48;
        outCol = sampleBlurredSource(localUV, invView * 1.6);
    }
    // Tile 1 (1/4 scale): [0.53, 0.77] x [0.01, 0.25]
    else if (vUV.x >= 0.525 && vUV.x <= 0.775 && vUV.y >= 0.005 && vUV.y <= 0.255) {
        vec2 localUV = (vUV - vec2(0.53, 0.01)) / 0.24;
        outCol = sampleBlurredSource(localUV, invView * 3.8);
    }
    // Tile 2 (1/8 scale): [0.53, 0.65] x [0.29, 0.41]
    else if (vUV.x >= 0.525 && vUV.x <= 0.655 && vUV.y >= 0.285 && vUV.y <= 0.415) {
        vec2 localUV = (vUV - vec2(0.53, 0.29)) / 0.12;
        outCol = sampleBlurredSource(localUV, invView * 8.2);
    }
    // Tile 3 (1/16 scale): [0.69, 0.75] x [0.29, 0.35]
    else if (vUV.x >= 0.685 && vUV.x <= 0.755 && vUV.y >= 0.285 && vUV.y <= 0.355) {
        vec2 localUV = (vUV - vec2(0.69, 0.29)) / 0.06;
        outCol = sampleBlurredSource(localUV, invView * 17.5);
    }

    gl_FragData[0] = vec4(sanitizeHDR(outCol), 1.0);
#endif
}

#endif // STAGE_FRAGMENT
