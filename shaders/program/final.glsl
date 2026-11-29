// ============================================================================
// PrismaLux 1.21.11 — Final Display Composite:
//   Bokeh DoF + Multi-Scale HDR Bloom + Chromatic Aberration +
//   Prisma AgX Hue-Preserving Tonemapper + CAS Sharpening + Vignette + Dither
// ============================================================================

#include "/lib/settings.glsl"
#include "/lib/common.glsl"
#include "/lib/tonemap.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex2;
uniform sampler2D colortex5;
uniform sampler2D depthtex0;

uniform float viewWidth;
uniform float viewHeight;
uniform float near;
uniform float far;
uniform float centerDepthSmooth;
uniform float aspectRatio;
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

vec3 sampleSceneHDR(vec2 uv, vec2 invView) {
    vec2 cUV = clamp(uv, vec2(0.001), vec2(0.999));

#ifdef CHROMATIC_ABERRATION
    vec2 centered = cUV - 0.5;
    float r2 = dot(centered, centered);
    vec2 caShift = centered * (r2 * 0.0085);
    float rCh = textureLod(colortex0, clamp(cUV + caShift, vec2(0.001), vec2(0.999)), 0.0).r;
    float gCh = textureLod(colortex0, cUV, 0.0).g;
    float bCh = textureLod(colortex0, clamp(cUV - caShift, vec2(0.001), vec2(0.999)), 0.0).b;
    return sanitizeHDR(vec3(rCh, gCh, bCh));
#else
    return sanitizeHDR(textureLod(colortex0, cUV, 0.0).rgb);
#endif
}

vec3 applyBokehDoF(vec2 uv, vec3 baseHDR, vec2 invView) {
#ifndef ENABLE_DOF
    return baseHDR;
#else
    ivec2 pix = ivec2(gl_FragCoord.xy);
    float gMatW = texelFetch(colortex2, pix, 0).w;
    bool isHand = (int(round(gMatW * 31.0)) == 12);
    if (isHand) return baseHDR;

    float depth = textureLod(depthtex0, uv, 0.0).r;
    float linD = linearizeDepthFast(depth, near, far);
    float focusD = linearizeDepthFast(clamp(centerDepthSmooth, 0.0001, 0.9999), near, far);

    float coc = abs(linD - focusD) / max(linD + focusD * 0.35, 1.0);
    coc = smoothstep(0.08, 0.65, coc) * DOF_STRENGTH;
    if (coc < 0.015) return baseHDR;

    vec2 bokehRadius = vec2(1.0 / max(aspectRatio, 0.5), 1.0) * (coc * 0.0075);
    vec3 acc = baseHDR;
    float wSum = 1.0;

    for (int i = 0; i < 12; i++) {
        float r = sqrt((float(i) + 0.5) / 12.0);
        float ang = float(i) * GOLDEN_ANGLE;
        vec2 sUV = clamp(uv + vec2(cos(ang), sin(ang)) * (r * bokehRadius), vec2(0.002), vec2(0.998));
        float sDepth = textureLod(depthtex0, sUV, 0.0).r;
        float sLin = linearizeDepthFast(sDepth, near, far);
        float sCoc = smoothstep(0.06, 0.65, abs(sLin - focusD) / max(sLin + focusD * 0.35, 1.0));
        float w = mix(0.25, 1.0, sCoc);
        acc += sanitizeHDR(textureLod(colortex0, sUV, 0.0).rgb) * w;
        wSum += w;
    }
    return acc / wSum;
#endif
}

void main() {
    vec2 viewSize = max(vec2(viewWidth, viewHeight), vec2(1.0));
    vec2 invView = 1.0 / viewSize;

    // 1. Base HDR + Contrast Adaptive Sharpening (CAS) in perceptual HDR domain
    vec3 centerHDR = sampleSceneHDR(vUV, invView);

#if defined ENABLE_CAS && !defined ENABLE_DOF
    if (CAS_SHARPNESS > 0.01) {
        vec3 n = textureLod(colortex0, clamp(vUV + vec2( 0.0, -invView.y), vec2(0.001), vec2(0.999)), 0.0).rgb;
        vec3 s = textureLod(colortex0, clamp(vUV + vec2( 0.0,  invView.y), vec2(0.001), vec2(0.999)), 0.0).rgb;
        vec3 w = textureLod(colortex0, clamp(vUV + vec2(-invView.x,  0.0), vec2(0.001), vec2(0.999)), 0.0).rgb;
        vec3 e = textureLod(colortex0, clamp(vUV + vec2( invView.x,  0.0), vec2(0.001), vec2(0.999)), 0.0).rgb;

        // Operate in soft-compressed perceptual space so bright edges never produce dark halos
        vec3 cComp = centerHDR / (1.0 + centerHDR);
        vec3 nComp = n / (1.0 + n);
        vec3 sComp = s / (1.0 + s);
        vec3 wComp = w / (1.0 + w);
        vec3 eComp = e / (1.0 + e);

        vec3 minCross = min(cComp, min(min(nComp, sComp), min(wComp, eComp)));
        vec3 maxCross = max(cComp, max(max(nComp, sComp), max(wComp, eComp)));
        vec3 amp = sqrt(clamp(min(minCross, 1.0 - maxCross) / max(maxCross, vec3(1e-4)), vec3(0.0), vec3(1.0)));
        vec3 weight = -amp * (0.125 * CAS_SHARPNESS);
        vec3 sharpComp = clamp((cComp + (nComp + sComp + wComp + eComp) * weight) / (1.0 + 4.0 * weight), vec3(0.0), vec3(0.9995));
        centerHDR = sanitizeHDR(sharpComp / max(vec3(1.0) - sharpComp, vec3(1e-4)));
    }
#endif

    // 2. Optional Bokeh Depth of Field
    vec3 hdr = applyBokehDoF(vUV, centerHDR, invView);

    // 3. Multi-Scale 4-Octave HDR Bloom Composite
#ifdef ENABLE_BLOOM
    vec3 bloomHDR = sanitizeHDR(textureLod(colortex5, vUV, 0.0).rgb);
    hdr = mix(hdr, hdr + bloomHDR, BLOOM_STRENGTH);
#endif

    // 4. Hue-Preserving Prisma AgX / Filmic Tonemapping & Color Grading
    vec3 displaySRGB = applyPrismaTonemapAndGrade(hdr);

    // 5. Subtle Cinematic Lens Vignette
#ifdef ENABLE_VIGNETTE
    vec2 vigCoord = vUV - 0.5;
    float vigDist2 = dot(vigCoord, vigCoord);
    float vignette = 1.0 - vigDist2 * 0.42;
    displaySRGB *= clamp(vignette, 0.55, 1.0);
#endif

    // 6. Sub-LSB Triangular Dithering (eliminates 8-bit sky & dark cave banding!)
    float ditherA = ign(gl_FragCoord.xy, frameCounter);
    float ditherB = ign(gl_FragCoord.xy + vec2(17.0, 31.0), frameCounter);
    float triDither = (ditherA + ditherB - 1.0) / 255.0;
    displaySRGB = clamp(displaySRGB + vec3(triDither), vec3(0.0), vec3(1.0));

    gl_FragColor = vec4(displaySRGB, 1.0);
}

#endif // STAGE_FRAGMENT
