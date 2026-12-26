#version 460 core
precision highp float;

// Unified Single-Pass Impeller GLSL 460 Shader:
// - Mode 0 (uMode < 0.5): Mochi LiquidShaders.kt + LiquidRecipe.kt frosted glass
// - Mode 1 (0.5 <= uMode < 1.5): MochiSheet.kt SheetBackdropNode (0.93x live underlying page rounded card over pure black)
// - Mode 2 (uMode >= 1.5): Signature 3D Spherical-Meniscus Refractive Fluid Glass (1:1 single-pass port of
//   liquid_glass_geometry_blended.frag + liquid_glass_final_render.frag with 2-blob smoothUnion metaball fusion,
//   chromatic dispersion, VQ4 adaptive glass tint, anisotropic 135-deg specular rim, Fresnel, finger glow, and
//   analytic hollow exterior erfp drop shadow — zero Picture.toImageSync, locked 120Hz!)

#include <flutter/runtime_effect.glsl>

// Float uniforms (30 slots):
// [0, 1]   uScreenSize      (root screen width, height in physical px)
// [2, 3]   uPlatterCenter   (Mode 0/2: primary blob center x, y in px | Mode 1: x = largeness 0..1, y = statusTop in px)
// [4, 5]   uPlatterHalf     (primary blob half-width, half-height in px)
// [6]      uPlatterRadius   (primary blob corner radius in px)
// [7, 8]   uPartnerCenter   (secondary droplet/pill center x, y in px)
// [9, 10]  uPartnerHalf     (secondary blob half-width, half-height in px)
// [11]     uPartnerRadius   (secondary blob corner radius in px)
// [12]     uBlend           (smooth-union blend radius in px; <=0 means exact min(dA, dB) union)
// [13]     uHasPartner      (1.0 = union with partner blob, 0.0 = single primary blob only)
// [14]     uDpr             (devicePixelRatio)
// [15]     uRefractHeight   (Mode 0: bevel height px | Mode 2: 3D dome uThickness, default 30.0)
// [16]     uRefractAmount   (Mode 0: bevel amount px | Mode 2: uRefractiveIndex, default 1.59)
// [17]     uBlurRadius      (backdrop blur sigma in physical px)
// [18..21] uGlassTint       (Mode 0: extra tint | Mode 2: uGlassColor straight rgba, e.g. Color(0x461C1C1E))
// [22, 23] uTouchPos        (live finger position in physical px)
// [24]     uGlowStrength    (0..1 press / live finger spotlight intensity)
// [25]     uGlowSigma       (radial spotlight sigma in physical px)
// [26]     uShadowAlpha     (0..1 exterior hollow soft drop shadow opacity)
// [27]     uOverallAlpha    (0..1 overall layer opacity)
// [28]     uThick           (Mode 0: Regular<->Thick | Mode 2: uChromaticAberration, default 0.30)
// [29]     uMode            (0.0 = Mochi Frosted, 1.0 = SheetBackdrop, 2.0 = Signature 3D Fluid Glass)

uniform vec2 uScreenSize;
uniform vec2 uPlatterCenter;
uniform vec2 uPlatterHalf;
uniform float uPlatterRadius;
uniform vec2 uPartnerCenter;
uniform vec2 uPartnerHalf;
uniform float uPartnerRadius;
uniform float uBlend;
uniform float uHasPartner;
uniform float uDpr;
uniform float uRefractHeight;
uniform float uRefractAmount;
uniform float uBlurRadius;
uniform vec4 uGlassTint;
uniform vec2 uTouchPos;
uniform float uGlowStrength;
uniform float uGlowSigma;
uniform float uShadowAlpha;
uniform float uOverallAlpha;
uniform float uThick;
uniform float uMode;

uniform sampler2D uBackdrop;

layout(location = 0) out vec4 fragColor;

const float kSuperK = 1.5286649465560913;
const vec3 kLumaW = vec3(0.2126465, 0.7153320, 0.0722046);
const vec3 kBt601 = vec3(0.299, 0.587, 0.114);

vec2 computeCornerK(vec2 halfExt, float r) {
    float rad = clamp(r, 0.0, min(halfExt.x, halfExt.y));
    if (rad <= 0.5) return vec2(1.0);
    float big = rad * kSuperK;
    float den = max(big - rad, 1e-4);
    return clamp((vec2(big) - halfExt) / den, vec2(0.0), vec2(1.0));
}

vec3 supercircle(vec2 pAbs, vec2 b, float rIn, vec2 k) {
    float r = clamp(abs(rIn), 0.5, max(0.5, min(b.x, b.y)));
    float R = r * kSuperK;
    float rr = mix(R, r, max(k.x, k.y));
    vec2 q = pAbs - b + rr;
    vec2 u = abs(max(vec2(0.0), (pAbs - b + R) / max(R, 1e-4)));
    float L = length(u);
    float umax = max(u.x, u.y);
    float umin = min(u.x, u.y);
    float t = umax <= 1e-6 ? 0.0 : clamp(umin / umax, 0.0, 1.0);
    float poly = (((-0.9260540 * t + 3.1560099) * t - 3.6412201) * t + 1.2680300) * t + 0.2685310;
    float denom = max(1.0 - t * t * clamp(L, 0.0, 1.0) * poly, 1e-4);
    float s1 = L + 1.0 - 1.0 / denom;
    vec2 wv = max(vec2(0.0), u * kSuperK - 0.5286650);
    float s2 = length(wv) * 0.65416557 + 0.34583443;
    float sg = (u.y > u.x) ? 1.0 : -1.0;
    float sel = clamp(0.5 - sg + sg * t, 0.0, 1.0);
    float f = mix(mix(s1, s2, k.x), mix(s1, s2, k.y), sel) - 1.0;
    vec2 m = max(vec2(0.0), q);
    float mm = dot(m, m);
    vec2 n = (mm > 0.0 && m.x + m.y > 0.0)
        ? m * inversesqrt(mm)
        : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
    return vec3(min(max(q.x, q.y), 0.0) + R * f, n);
}

float smin(float a, float b, float k) {
    if (k <= 0.05) return min(a, b);
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float sdBlobA(vec2 p) {
    vec2 kA = computeCornerK(uPlatterHalf, uPlatterRadius);
    return supercircle(abs(p - uPlatterCenter), uPlatterHalf, uPlatterRadius, kA).x;
}

float sdBlobB(vec2 p) {
    vec2 kB = computeCornerK(uPartnerHalf, uPartnerRadius);
    return supercircle(abs(p - uPartnerCenter), uPartnerHalf, uPartnerRadius, kB).x;
}

float rawGroupSdf(vec2 p) {
    float dA = sdBlobA(p);
    if (uHasPartner < 0.5) return dA;
    float dB = sdBlobB(p);
    return smin(dA, dB, uBlend);
}

vec2 evalShape(vec2 p, out float dOut, float maxGradDist) {
    if (uHasPartner < 0.5) {
        vec2 rel = p - uPlatterCenter;
        vec2 kA = computeCornerK(uPlatterHalf, uPlatterRadius);
        vec3 sc = supercircle(abs(rel), uPlatterHalf, uPlatterRadius, kA);
        dOut = sc.x;
        if (dOut > maxGradDist) return vec2(1.0, 0.0);
        vec2 sgn = vec2(rel.x >= 0.0 ? 1.0 : -1.0, rel.y >= 0.0 ? 1.0 : -1.0);
        vec2 rawN = sc.yz * sgn;
        float nLen = length(rawN);
        return nLen > 1e-5 ? (rawN / nLen) : vec2(0.0, -1.0);
    }

    float d = rawGroupSdf(p);
    if (d > maxGradDist) {
        dOut = d;
        return vec2(1.0, 0.0);
    }
    float eps = max(0.55, 0.35 * uDpr);
    vec2 g = vec2(
        rawGroupSdf(p + vec2(eps, 0.0)) - rawGroupSdf(p - vec2(eps, 0.0)),
        rawGroupSdf(p + vec2(0.0, eps)) - rawGroupSdf(p - vec2(0.0, eps))
    ) / (2.0 * eps);
    float gLen = length(g);
    vec2 n = gLen > 1e-4 ? (g / gLen) : vec2(0.0, -1.0);
    dOut = d / clamp(gLen, 0.35, 1.0);
    return n;
}

vec4 sampleBackdropPx(vec2 pxCoord) {
    vec2 safeSize = max(uScreenSize, vec2(1.0));
    vec2 uv = pxCoord / safeSize;
    #ifdef IMPELLER_TARGET_OPENGLES
        uv.y = 1.0 - uv.y;
    #endif
    vec2 halfTexel = 0.5 / safeSize;
    return texture(uBackdrop, clamp(uv, halfTexel, 1.0 - halfTexel));
}

vec3 sampleFrostedBackdrop(vec2 centerPx, float blurR, vec2 dispVec) {
    if (blurR <= 0.65) {
        vec3 cG = sampleBackdropPx(centerPx).rgb;
        if (dot(dispVec, dispVec) < 0.25) return cG;
        float cR = sampleBackdropPx(centerPx + dispVec * 0.14).r;
        float cB = sampleBackdropPx(centerPx - dispVec * 0.14).b;
        return vec3(cR, cG.g, cB);
    }

    vec3 acc = sampleBackdropPx(centerPx).rgb * 1.25;
    acc += sampleBackdropPx(centerPx + vec2( 0.2165,  0.0000) * blurR).rgb * 1.000;
    acc += sampleBackdropPx(centerPx + vec2(-0.2260,  0.2062) * blurR).rgb * 0.968;
    acc += sampleBackdropPx(centerPx + vec2( 0.0361, -0.3771) * blurR).rgb * 0.936;
    acc += sampleBackdropPx(centerPx + vec2( 0.3183,  0.3081) * blurR).rgb * 0.904;
    acc += sampleBackdropPx(centerPx + vec2(-0.4884, -0.0602) * blurR).rgb * 0.872;
    acc += sampleBackdropPx(centerPx + vec2( 0.3752, -0.3917) * blurR).rgb * 0.840;
    acc += sampleBackdropPx(centerPx + vec2( 0.0091,  0.5870) * blurR).rgb * 0.808;
    acc += sampleBackdropPx(centerPx + vec2(-0.5196,  0.3627) * blurR).rgb * 0.776;
    acc += sampleBackdropPx(centerPx + vec2( 0.6531,  0.1211) * blurR).rgb * 0.744;
    acc += sampleBackdropPx(centerPx + vec2(-0.3657, -0.5975) * blurR).rgb * 0.712;
    acc += sampleBackdropPx(centerPx + vec2(-0.1533,  0.7280) * blurR).rgb * 0.680;
    acc += sampleBackdropPx(centerPx + vec2( 0.6168, -0.4814) * blurR).rgb * 0.648;
    acc += sampleBackdropPx(centerPx + vec2(-0.7952, -0.1726) * blurR).rgb * 0.616;
    acc += sampleBackdropPx(centerPx + vec2( 0.4495,  0.7266) * blurR).rgb * 0.584;
    acc += sampleBackdropPx(centerPx + vec2(-0.5424,  0.6991) * blurR).rgb * 0.552;
    acc += sampleBackdropPx(centerPx + vec2( 0.1941, -0.9032) * blurR).rgb * 0.520;
    vec3 blurred = acc / 13.41;

    if (dot(dispVec, dispVec) > 1.0) {
        vec2 dispTap = vec2(0.3183, 0.3081) * (blurR * 0.32);
        float rCh = sampleBackdropPx(centerPx + dispVec * 0.17 + dispTap).r;
        float bCh = sampleBackdropPx(centerPx - dispVec * 0.17 - dispTap).b;
        blurred.r = mix(blurred.r, rCh, 0.34);
        blurred.b = mix(blurred.b, bCh, 0.34);
    }
    return blurred;
}

// Rational erf approximation: erfp(-2) ≈ 1.0 (inside), erfp(0) = 0.5 (edge), erfp(+2) ≈ 0.0 (outside)
float erfp(float x) {
    float s = clamp(x * 0.25 + 0.5, 0.0, 1.0) * 4.0 - 2.0;
    float s2 = s * s;
    return (((0.002954483 * s2 - 0.034454346) * s2 + 0.168212891) * s2 - 0.560546875) * s + 0.5;
}

float bevelDisp(float amt, float heightPx, float dNeg) {
    if (heightPx <= 0.5 || abs(amt) <= 0.05 || -dNeg >= heightPx) return 0.0;
    float t = clamp(-dNeg / heightPx, 0.0, 1.0);
    return amt * (1.0 - sqrt(max(0.0, (2.0 - t) * t)));
}

vec3 applyMochiDarkFaceMatrix(vec3 c, float thick, float lumaComp) {
    vec3 x = clamp(c, 0.0, 1.0);
    if (lumaComp > 0.0) {
        float L = dot(kLumaW, x);
        float k = clamp(1.0 - L * lumaComp, 0.0, 1.0);
        x = mix(vec3(k * L), k * x, (1.0 - k) * 0.30005 + 1.0);
    }
    vec3 regRgb = vec3(
        dot(x, vec3( 1.23633, -0.21460, -0.02156)) + 0.125,
        dot(x, vec3(-0.06378,  1.08594, -0.02168)) + 0.125,
        dot(x, vec3(-0.06384, -0.21448,  1.27832)) + 0.125
    );
    float xL = dot(kLumaW, x);
    vec3 sat15 = vec3(xL) + (x - vec3(xL)) * 1.5;
    vec3 thickRgb = sat15 * 0.30 + vec3(32.0 / 255.0);
    return clamp(mix(regRgb, thickRgb, clamp(thick, 0.0, 1.0)), 0.0, 1.08);
}

// ─────────────── Mode 1: MochiSheetBackdrop (0.93x live underlying page card) ───────────────

void renderSheetBackdrop(vec2 P) {
    float l = clamp(uPlatterCenter.x, 0.0, 1.0);
    if (l <= 0.002) {
        fragColor = sampleBackdropPx(P);
        return;
    }
    float statusTopPx = uPlatterCenter.y;
    float scale = 1.0 - 0.07 * l;
    float topShift = statusTopPx * l;
    if (P.y < topShift - 1.0) {
        fragColor = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }

    vec2 cardHalf = uScreenSize * (0.5 * scale);
    vec2 cardCenter = vec2(uScreenSize.x * 0.5, topShift + cardHalf.y);
    float cardR = 32.0 * uDpr * l;
    vec2 cardK = computeCornerK(cardHalf, cardR);
    vec2 rel = P - cardCenter;
    vec3 sc = supercircle(abs(rel), cardHalf, cardR, cardK);
    float dCard = sc.x;
    float aa = max(0.85, 0.65 * uDpr);
    float covCard = clamp(0.5 - dCard / aa, 0.0, 1.0);

    if (covCard <= 0.001) {
        fragColor = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }

    float cx = uScreenSize.x * 0.5;
    vec2 srcP = vec2((P.x - cx) / scale + cx, (P.y - topShift) / scale);
    vec3 cardRgb = sampleBackdropPx(srcP).rgb;

    cardRgb *= (1.0 - 0.34 * l);
    vec2 sgn = vec2(rel.x >= 0.0 ? 1.0 : -1.0, rel.y >= 0.0 ? 1.0 : -1.0);
    vec2 nCard = sc.yz * sgn;
    float topLip = (1.0 - smoothstep(0.0, 1.25 * uDpr, -min(dCard, 0.0))) * clamp(-nCard.y, 0.0, 1.0);
    cardRgb = clamp(cardRgb + vec3(topLip * 0.13 * l), 0.0, 1.0);

    fragColor = vec4(mix(vec3(0.0), cardRgb, covCard), 1.0);
}

// ─────── Mode 2: Signature 3D Spherical-Meniscus Fluid Glass (1:1 liquid_glass_widgets) ───────

float sigRRect(vec2 p, vec2 b, float r) {
    float shortest = min(b.x, b.y);
    float rad = clamp(r, 0.0, shortest);
    vec2 q = abs(p) - b + rad;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - rad;
}

float sigSmoothUnion(float d1, float d2, float k) {
    if (k <= 1e-4) return min(d1, d2);
    float e = max(k - abs(d1 - d2), 0.0);
    return min(d1, d2) - e * e * 0.25 / k;
}

float sigSceneSdf(vec2 p) {
    float d0 = sigRRect(p - uPlatterCenter, uPlatterHalf, uPlatterRadius);
    if (uHasPartner < 0.5) return d0;
    float d1 = sigRRect(p - uPartnerCenter, uPartnerHalf, uPartnerRadius);
    return sigSmoothUnion(d0, d1, uBlend);
}

void renderSignatureLiquidGlass(vec2 P) {
    vec4 baseBg = sampleBackdropPx(P);
    if (uOverallAlpha <= 0.002) {
        fragColor = baseBg;
        return;
    }

    float shRadius = 14.0 * uDpr;
    float shadowReach = (uShadowAlpha > 0.002)
        ? (6.0 * uDpr + 2.0 * shRadius + 2.0 * uDpr)
        : (2.5 * uDpr);

    float sd = sigSceneSdf(P);
    if (sd > shadowReach) {
        fragColor = baseBg;
        return;
    }

    float fgAlpha = (1.0 - smoothstep(-1.75, 0.15, sd)) * uOverallAlpha;

    // 1. Hollow exterior soft drop shadow (strictly outside glass: 0% shadow inside refraction!)
    vec3 outRgb = baseBg.rgb;
    if (fgAlpha < 0.999 && uShadowAlpha > 0.002) {
        float shiftSd = sigSceneSdf(P - vec2(0.0, 5.5 * uDpr));
        float shAmt = clamp(uShadowAlpha * erfp(shiftSd / max(shRadius, 1.0)) * uOverallAlpha, 0.0, 0.36);
        outRgb *= (1.0 - shAmt);
    }

    if (fgAlpha <= 0.004) {
        fragColor = vec4(outRgb, 1.0);
        return;
    }

    // 2 & 3. Exact 3D spherical dome normal, Snell's law refraction & RGB chromatic dispersion
    // Fast-path flat interior (sd <= -uThickness): zero bezel curvature => exact identity normal (0,0,1),
    // zero refraction displacement, zero edge rim — skips 4 SDF evaluations + refract + edge lighting!
    float uThickness = max(uRefractHeight, 1.0);
    float uRefractiveIndex = max(uRefractAmount, 1.001);
    float uChromaticAberration = max(uThick, 0.0);

    float sdIn = min(sd, -0.001);
    vec3 refractRgb = baseBg.rgb;
    vec2 normalXY = vec2(0.0);
    float normalZ = 1.0;
    float height = uThickness;

    if (sdIn > -uThickness) {
        float dx = (sigSceneSdf(P + vec2(0.5, 0.0)) - sd) * 2.0;
        float dy = (sigSceneSdf(P + vec2(0.0, 0.5)) - sd) * 2.0;

        float n_cos = max(uThickness + sdIn, 0.0) / uThickness;
        float n_sin = sqrt(max(0.0, 1.0 - n_cos * n_cos));
        vec3 normal = normalize(vec3(dx * n_cos, dy * n_cos, max(n_sin, 1e-4)));
        normalXY = normal.xy;
        normalZ = normal.z;

        float x = clamp(uThickness + sdIn, 0.0, uThickness);
        height = sqrt(max(0.0, uThickness * uThickness - x * x));

        float baseHeight = uThickness * 8.0;
        vec3 incident = vec3(0.0, 0.0, -1.0);
        vec3 baseRefract = refract(incident, normal, 1.0 / uRefractiveIndex);
        float refractLen = (height + baseHeight) / max(0.001, abs(baseRefract.z));
        vec2 displacement = baseRefract.xy * refractLen;

        if (dot(normalXY, normalXY) >= 1e-4) {
            if (uChromaticAberration < 0.01) {
                refractRgb = sampleBackdropPx(P + displacement).rgb;
            } else {
                float dispStrength = uChromaticAberration * 0.5;
                vec2 greenCenter = P + displacement;
                vec2 redCenter = P + displacement * (1.0 + dispStrength);
                vec2 blueCenter = P + displacement * (1.0 - dispStrength);
                float rCh = sampleBackdropPx(redCenter).r;
                float gCh = sampleBackdropPx(greenCenter).g;
                float bCh = sampleBackdropPx(blueCenter).b;
                refractRgb = vec3(rCh, gCh, bCh);
            }
        }
    }

    // 4. Exact applyGlassColor + VQ4 Content-Adaptive glass strength + bright-webpage obsidian density
    float backdropLuma = dot(refractRgb, kBt601);
    float glassLuma = dot(uGlassTint.rgb, kBt601);
    float darkTintMask = 1.0 - smoothstep(0.18, 0.32, glassLuma);
    float brightPage = smoothstep(0.48, 0.92, backdropLuma) * darkTintMask;
    float effTintA = mix(uGlassTint.a, max(uGlassTint.a, 0.70), brightPage);

    vec3 tinted = clamp(uGlassTint.rgb + (backdropLuma - glassLuma), 0.0, 1.0);
    float chroma = max(max(uGlassTint.r, uGlassTint.g), uGlassTint.b)
                 - min(min(uGlassTint.r, uGlassTint.g), uGlassTint.b);
    float chromaWeight = clamp(chroma * 8.0, 0.0, 1.0);
    vec3 directMix = mix(refractRgb, uGlassTint.rgb, effTintA);
    vec3 lumMix = mix(refractRgb, tinted, effTintA);
    vec3 finalRgb = mix(directMix, lumMix, chromaWeight);

    float adaptiveStrength = mix(1.2, 0.8, backdropLuma);
    float curLuma = dot(finalRgb, kBt601);
    finalRgb = clamp(mix(vec3(curLuma), finalRgb, 0.75 * adaptiveStrength), 0.0, 1.0);
    finalRgb = mix(finalRgb, uGlassTint.rgb, effTintA * 0.12 * (adaptiveStrength - 1.0));

    // 5. Exact Anisotropic 135-deg Edge Lighting & Fresnel Rim (only active on bezel where sdIn > -uThickness)
    if (sdIn > -uThickness) {
        float normalizedHeight = height / uThickness;
        float thicknessScale = clamp(40.0 / max(uThickness, 1.0), 1.0, 4.0);
        float edgeThreshold = mix(0.8, 0.5, 1.0 / thicknessScale);
        float edgeFactor = 1.0 - smoothstep(0.0, edgeThreshold, normalizedHeight);

        if (edgeFactor > 0.01) {
            const vec2 lightDir = vec2(-0.70710678, -0.70710678);
            float mainLight = max(0.0, dot(normalXY, lightDir));
            float oppositeLight = max(0.0, dot(normalXY, -lightDir));
            float totalInfluence = mainLight + oppositeLight * 0.8;

            float directional = totalInfluence * sqrt(totalInfluence) * 0.65 * 3.0;
            float ambient = 0.50;
            float brightnessRaw = (directional + ambient) * edgeFactor * thicknessScale * 0.8;
            float brightness = brightnessRaw / (1.0 + brightnessRaw);

            float maxComp = max(max(refractRgb.r, refractRgb.g), refractRgb.b);
            float lum25 = backdropLuma * 2.5;
            float sat25 = maxComp * 2.5;
            float colorInf = (lum25 / (1.0 + lum25)) * (sat25 / (1.0 + sat25));
            vec3 hlTinted = refractRgb / max(backdropLuma, 0.001);
            vec3 highlightColor = mix(vec3(1.0), hlTinted, colorInf);

            finalRgb = mix(finalRgb, highlightColor, brightness);
        }

        float fresnel = (1.0 - normalZ) * edgeFactor * 0.10;
        finalRgb = clamp(finalRgb + vec3(fresnel), 0.0, 1.0);
    }

    // 6. Silky radial finger spotlight inside glass
    if (uGlowStrength > 0.003) {
        vec2 dg = (P - uTouchPos) / max(uGlowSigma, 12.0);
        float ag = uGlowStrength * 0.25 * exp(-0.5 * dot(dg, dg));
        finalRgb = clamp(finalRgb + vec3(ag) * (1.0 - finalRgb * 0.42), 0.0, 1.0);
    }

    // Interleaved Gradient Noise dithering (eliminates 8-bit banding)
    float ign = fract(52.9829189 * fract(dot(P, vec2(0.06711056, 0.00583715)))) - 0.5;
    finalRgb = clamp(finalRgb + vec3(ign / 255.0), 0.0, 1.0);

    fragColor = vec4(mix(outRgb, finalRgb, fgAlpha), 1.0);
}

void main() {
    vec2 P = FlutterFragCoord().xy;

    if (uMode >= 1.5) {
        renderSignatureLiquidGlass(P);
        return;
    }

    if (uMode >= 0.5) {
        renderSheetBackdrop(P);
        return;
    }

    vec4 baseBg = sampleBackdropPx(P);
    if (uOverallAlpha <= 0.002) {
        fragColor = baseBg;
        return;
    }

    float shRadius = 18.0 * uDpr;
    float shadowReach = (uShadowAlpha > 0.002)
        ? (8.0 * uDpr + 2.0 * shRadius + 3.0 * uDpr)
        : (3.5 * uDpr);

    float d;
    vec2 n = evalShape(P, d, shadowReach);
    if (d > shadowReach) {
        fragColor = baseBg;
        return;
    }

    float fw = max(0.85, (abs(n.x) + abs(n.y)) * 0.62 * uDpr);
    float cov = clamp(0.5 - d / fw, 0.0, 1.0) * uOverallAlpha;

    vec3 outRgb = baseBg.rgb;
    float bgLuma = dot(kLumaW, baseBg.rgb);
    if (cov < 0.999) {
        if (uShadowAlpha > 0.002) {
            float shiftD = rawGroupSdf(P - vec2(0.0, 8.0 * uDpr));
            float amt = uShadowAlpha * erfp(shiftD / max(shRadius, 1.0)) * uOverallAlpha;
            outRgb *= (1.0 - clamp(0.30 * amt, 0.0, 0.32));
        }
        if (bgLuma > 0.55 && d > -0.5 * uDpr && d < 2.2 * uDpr) {
            float microEdge = (1.0 - smoothstep(0.0, 2.2 * uDpr, max(d, 0.0))) * smoothstep(0.55, 0.88, bgLuma);
            outRgb *= (1.0 - 0.14 * microEdge * uOverallAlpha);
        }
    }

    if (cov <= 0.001) {
        fragColor = vec4(outRgb, 1.0);
        return;
    }

    float dNeg = min(d, 0.0);
    float dispInner = bevelDisp(-uRefractAmount, uRefractHeight, dNeg);
    vec2 dispVec = n * dispInner;
    vec2 lensPx = P + dispVec;

    float edgeClear = 1.0 - smoothstep(0.0, max(1.0, uRefractHeight * 0.82), -dNeg);
    float localBlur = uBlurRadius * mix(1.0, 0.36, edgeClear);
    vec3 c = sampleFrostedBackdrop(lensPx, localBlur, dispVec);

    if (uBlurRadius > 2.0) {
        vec2 bfOff = vec2(3.2 * uDpr);
        vec3 bf = 0.5 * (
            sampleBackdropPx(lensPx + bfOff).rgb +
            sampleBackdropPx(lensPx - bfOff).rgb
        );
        vec3 darkened = mix(c, min(c, bf), 0.52);
        c = mix(darkened, bf, 0.18);
    }

    float lipBand = clamp(1.0 - (-dNeg) / max(1.0, 1.15 * uDpr), 0.0, 1.0);
    if (lipBand > 0.01 && uRefractAmount > 0.5) {
        float dispOuter = bevelDisp(uRefractAmount * 0.48, 14.0 * uDpr, dNeg);
        vec3 cLip = sampleFrostedBackdrop(P + n * dispOuter, localBlur * 0.55, n * dispOuter);
        c = mix(c, cLip, lipBand * 0.46);
    }

    float ambientLuma = dot(kLumaW, c);
    float brightPageBoost = smoothstep(0.34, 0.80, ambientLuma);
    float effThick = mix(uThick, max(uThick, 0.78), brightPageBoost);
    float lumaComp = mix(0.46, 0.56, effThick);
    vec3 bodyRgb = applyMochiDarkFaceMatrix(c, effThick, lumaComp);

    if (uGlassTint.a > 0.005) {
        bodyRgb = mix(bodyRgb, uGlassTint.rgb, uGlassTint.a * 0.35);
    }

    if (dNeg > -22.0 * uDpr) {
        float shiftIn = rawGroupSdf(P - vec2(0.0, 8.0 * uDpr)) / max(uDpr, 1.0);
        float a1 = shiftIn * 0.2;
        float a2 = a1 + 0.8;
        float ring = clamp(erfp(a1 * 0.70710678) - erfp(a2 * 0.70710678), 0.0, 1.0)
                   * mix(0.035, 0.065, effThick);
        bodyRgb *= (1.0 - ring);
    }

    if (uGlowStrength > 0.003) {
        vec3 vPress = clamp(
            vec3(
                dot(bodyRgb, vec3( 1.1575, -0.1431, -0.0144)),
                dot(bodyRgb, vec3(-0.0425,  1.0570, -0.0145)),
                dot(bodyRgb, vec3(-0.0426, -0.1430,  1.1856))
            ) + vec3(0.045),
            0.0,
            1.0
        );
        bodyRgb = mix(bodyRgb, vPress, clamp(uGlowStrength * 0.55, 0.0, 0.65));
        vec2 dg = (P - uTouchPos) / max(uGlowSigma, 8.0);
        float ag = uGlowStrength * 0.33 * exp(-0.5 * dot(dg, dg));
        bodyRgb = clamp(vec3(ag) + (1.0 - ag) * bodyRgb, 0.0, 1.0);
    }

    if (dNeg > -10.0 * uDpr) {
        float X = -dNeg / max(uDpr, 1.0);
        float fwDp = max(0.35, (abs(n.x) + abs(n.y)) / max(uDpr, 1.0));
        float dirC = dot(n, vec2(-0.42, -0.9075));
        float aa = clamp(X / fwDp + 0.5, 0.0, 1.0);
        float s1 = clamp(X, 0.0, 1.0);
        float s8 = clamp(X / 8.0, 0.0, 1.0);
        float pk = aa * ((s1 < 1.0 ? 0.25 : 0.0) + 0.75 * (1.0 - s1)) * clamp((1.0 - X) / fwDp + 0.5, 0.0, 1.0);
        float pd = aa * (1.0 - s8) * clamp((8.0 - X) / fwDp + 0.5, 0.0, 1.0);
        float K = pk * clamp((dirC - 0.13049) / 0.86951, 0.0, 1.0);
        float F = pk * clamp((-dirC - 0.13049) / 0.86951, 0.0, 1.0);
        float DK = pd * clamp((dirC - 0.59326) / 0.40674, 0.0, 1.0);
        float DF = pd * clamp((-dirC - 0.59326) / 0.40674, 0.0, 1.0);
        float H = K + F + DK / (1.0 + 11.336 * (1.0 - DK)) + DF / (1.0 + 11.336 * (1.0 - DF));
        if (H > 1e-4) {
            vec3 hlV = clamp(
                1.0864 * (
                    vec3(
                        dot(bodyRgb, vec3( 1.12010, -0.18945, -0.01900)),
                        dot(bodyRgb, vec3(-0.05631,  0.98730, -0.01910)),
                        dot(bodyRgb, vec3(-0.05631, -0.18933,  1.15720))
                    ) + vec3(0.14709)
                ),
                0.0,
                1.0
            );
            bodyRgb = mix(bodyRgb, hlV, clamp(H * 0.88, 0.0, 0.95));
        }
    }

    float ign = fract(52.9829189 * fract(dot(P, vec2(0.06711056, 0.00583715)))) - 0.5;
    bodyRgb = clamp(bodyRgb + vec3(ign / 255.0), 0.0, 1.0);

    vec3 finalRgb = mix(outRgb, bodyRgb, cov);
    fragColor = vec4(finalRgb, 1.0);
}
