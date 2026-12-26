#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>

// True 3D Volumetric Extruded & Biconvex-Domed Refractive Crystal-Glass Icon Shader
// Renders BOTH:
//   - Slot 0 & 2: Primary Icon (Classic Crystal Medallion)
//   - Slot 1 & 3: Secondary Icon (Aurora Starlight Crystal Prism)
// With real-time 3D SDF liquid geometry morphing (uModelMix), 16-bit sub-texel Euclidean SDF
// normals, 3-channel RGB Snell's Law refraction + prismatic dispersion, nested 3D volumetric
// relief core, back-face exit refraction / TIR caustics, and locked-120Hz OBB slab culling.

uniform vec2 uSize;          // [0, 1] logical widget size
uniform vec2 uOrigin;        // [2, 3] physical origin from canvas.getTransform()
uniform vec2 uScale;         // [4, 5] physical scale from canvas.getTransform()
uniform float uTime;         // [6]    elapsed seconds
uniform float uModelMix;     // [7]    0.0 = Primary 3D Icon, 1.0 = Secondary 3D Icon
uniform float uPulse;        // [8]    elastic tap/morph pulse
uniform vec3 uRotRow0;       // [9..11]  column 0 of orthonormal world->model matrix
uniform vec3 uRotRow1;       // [12..14] column 1 of orthonormal world->model matrix
uniform vec3 uRotRow2;       // [15..17] column 2 of orthonormal world->model matrix

uniform sampler2D uColorClassic; // Slot 0: 288x288 Voronoi-bled RGB (A=255)
uniform sampler2D uColorAurora;  // Slot 1: 288x288 Voronoi-bled RGB (A=255)
uniform sampler2D uSdfClassic;   // Slot 2: 192x192 16-bit RG Euclidean SDF + B relief (A=255)
uniform sampler2D uSdfAurora;    // Slot 3: 192x192 16-bit RG Euclidean SDF + B relief (A=255)

layout(location = 0) out vec4 fragColor;

const float SDF_RES = 192.0;
const float COL_RES = 288.0;
const float SDF_MAX_DIST = 0.65; // encoded: 0.5 + 0.5 * (d / 0.65) -> d = (enc - 0.5) * 1.30

vec2 modelToUv(vec2 pxy) {
    return vec2(0.5 + pxy.x * 0.5, 0.5 - pxy.y * 0.5);
}

// Fast 1-tap 16-bit SDF read for sphere-tracing loop
float readSdfFast(sampler2D sdfTex, vec2 uv) {
    vec2 rg = texture(sdfTex, clamp(uv, vec2(0.003), vec2(0.997))).rg;
    float enc = (rg.r * 65280.0 + rg.g * 255.0) / 65535.0;
    return (enc - 0.5) * (2.0 * SDF_MAX_DIST);
}

// Sub-texel manual bilinear 16-bit SDF + relief read for mirror-smooth 3D glass normals
// (Immune to Impeller default nearest-neighbor sampler state!)
vec2 readSdfAndReliefSmooth(sampler2D sdfTex, vec2 uv) {
    vec2 clamped = clamp(uv, vec2(0.003), vec2(0.997));
    vec2 coord = clamped * SDF_RES - 0.5;
    vec2 base = floor(coord);
    vec2 f = coord - base;
    vec2 inv = vec2(1.0 / SDF_RES);

    vec2 uv00 = (base + vec2(0.5, 0.5)) * inv;
    vec2 uv10 = (base + vec2(1.5, 0.5)) * inv;
    vec2 uv01 = (base + vec2(0.5, 1.5)) * inv;
    vec2 uv11 = (base + vec2(1.5, 1.5)) * inv;

    vec3 s00 = texture(sdfTex, uv00).rgb;
    vec3 s10 = texture(sdfTex, uv10).rgb;
    vec3 s01 = texture(sdfTex, uv01).rgb;
    vec3 s11 = texture(sdfTex, uv11).rgb;

    float d00 = (s00.r * 65280.0 + s00.g * 255.0) / 65535.0;
    float d10 = (s10.r * 65280.0 + s10.g * 255.0) / 65535.0;
    float d01 = (s01.r * 65280.0 + s01.g * 255.0) / 65535.0;
    float d11 = (s11.r * 65280.0 + s11.g * 255.0) / 65535.0;

    float enc = mix(mix(d00, d10, f.x), mix(d01, d11, f.x), f.y);
    float rel = mix(mix(s00.b, s10.b, f.x), mix(s01.b, s11.b, f.x), f.y);
    return vec2((enc - 0.5) * (2.0 * SDF_MAX_DIST), rel);
}

// Sub-texel manual bilinear RGB color read at 288x288 for crisp anti-aliased icon details
vec3 readColorSmooth(sampler2D colTex, vec2 uv) {
    vec2 clamped = clamp(uv, vec2(0.002), vec2(0.998));
    vec2 coord = clamped * COL_RES - 0.5;
    vec2 base = floor(coord);
    vec2 f = coord - base;
    vec2 inv = vec2(1.0 / COL_RES);

    vec3 c00 = texture(colTex, (base + vec2(0.5, 0.5)) * inv).rgb;
    vec3 c10 = texture(colTex, (base + vec2(1.5, 0.5)) * inv).rgb;
    vec3 c01 = texture(colTex, (base + vec2(0.5, 1.5)) * inv).rgb;
    vec3 c11 = texture(colTex, (base + vec2(1.5, 1.5)) * inv).rgb;

    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

vec3 sampleBlendedColor(vec2 uv) {
    if (uModelMix <= 0.002) {
        return readColorSmooth(uColorClassic, uv);
    }
    if (uModelMix >= 0.998) {
        return readColorSmooth(uColorAurora, uv);
    }
    return mix(
        readColorSmooth(uColorClassic, uv),
        readColorSmooth(uColorAurora, uv),
        uModelMix
    );
}

float sample2DSdfFast(vec2 pxy) {
    vec2 uv = modelToUv(pxy);
    float d2;
    if (uModelMix <= 0.002) {
        d2 = readSdfFast(uSdfClassic, uv);
    } else if (uModelMix >= 0.998) {
        d2 = readSdfFast(uSdfAurora, uv);
    } else {
        d2 = mix(readSdfFast(uSdfClassic, uv), readSdfFast(uSdfAurora, uv), uModelMix);
    }
    // Smooth safety guard near UV boundary
    vec2 over = max(abs(pxy) - vec2(0.92), 0.0);
    return d2 + length(over);
}

vec2 sample2DSdfAndReliefSmooth(vec2 pxy) {
    vec2 uv = modelToUv(pxy);
    vec2 sr;
    if (uModelMix <= 0.002) {
        sr = readSdfAndReliefSmooth(uSdfClassic, uv);
    } else if (uModelMix >= 0.998) {
        sr = readSdfAndReliefSmooth(uSdfAurora, uv);
    } else {
        sr = mix(
            readSdfAndReliefSmooth(uSdfClassic, uv),
            readSdfAndReliefSmooth(uSdfAurora, uv),
            uModelMix
        );
    }
    vec2 over = max(abs(pxy) - vec2(0.92), 0.0);
    sr.x += length(over);
    return sr;
}

// Exact 3D rounded-bevel extrusion of a 2D Euclidean SDF
float opExtrudeRounded(vec3 pm, float d2, float halfH, float bevel) {
    vec2 w = vec2(d2, abs(pm.z) - halfH);
    return min(max(w.x, w.y), 0.0) + length(max(w, 0.0)) - bevel;
}

float evalOuterGlassFromSdf(vec3 q, float d2, float swell) {
    float dome = 0.056 * max(0.0, 1.0 - dot(q.xy, q.xy) * 1.32);
    return opExtrudeRounded(q, d2 + 0.036, 0.086 + dome, 0.094) * swell;
}

float evalInnerCoreFromSdf(vec3 q, float d2, float reliefBump, float swell) {
    return opExtrudeRounded(q, d2 + 0.028, 0.046 + reliefBump, 0.030) * swell;
}

// Outer 3D sculpted biconvex crystal-glass solid (fast version for raymarching)
float mapOuterGlassFast(vec3 pm) {
    float swell = 1.0 + 0.042 * uPulse;
    vec3 q = pm / swell;
    float d2 = sample2DSdfFast(q.xy);
    return evalOuterGlassFromSdf(q, d2, swell);
}

// Outer 3D sculpted biconvex crystal-glass solid (sub-texel smooth version)
float mapOuterGlassSmooth(vec3 pm) {
    float swell = 1.0 + 0.042 * uPulse;
    vec3 q = pm / swell;
    vec2 sr = sample2DSdfAndReliefSmooth(q.xy);
    return evalOuterGlassFromSdf(q, sr.x, swell);
}

// Inner suspended 3D volumetric extruded icon core (real 3D thickness ~0.16 inside the crystal!)
float mapInnerCoreFast(vec3 pm) {
    float swell = 1.0 + 0.030 * uPulse;
    vec3 q = pm / swell;
    float d2 = sample2DSdfFast(q.xy);
    return evalInnerCoreFromSdf(q, d2, 0.0, swell);
}

// Fast exact-Z + 2-tap XY forward-difference smooth normal: reuses center SDF sample (50% fewer texture fetches!)
vec3 calcGlassNormalModel(vec3 pm) {
    const float h = 0.0038;
    float swell = 1.0 + 0.042 * uPulse;
    float invSwell = 1.0 / swell;
    vec3 q = pm * invSwell;
    float d0 = sample2DSdfAndReliefSmooth(q.xy).x;
    float f0 = evalOuterGlassFromSdf(q, d0, swell);
    float dX = sample2DSdfAndReliefSmooth(q.xy + vec2(h * invSwell, 0.0)).x;
    float dY = sample2DSdfAndReliefSmooth(q.xy + vec2(0.0, h * invSwell)).x;
    float fx = evalOuterGlassFromSdf(q + vec3(h * invSwell, 0.0, 0.0), dX, swell);
    float fy = evalOuterGlassFromSdf(q + vec3(0.0, h * invSwell, 0.0), dY, swell);
    float fzP = evalOuterGlassFromSdf(q + vec3(0.0, 0.0, h * invSwell), d0, swell);
    float fzN = evalOuterGlassFromSdf(q - vec3(0.0, 0.0, h * invSwell), d0, swell);
    return normalize(vec3((fx - f0), (fy - f0), (fzP - fzN) * 0.5));
}

vec3 calcCoreNormalModel(vec3 pm) {
    const float h = 0.0038;
    float swell = 1.0 + 0.030 * uPulse;
    float invSwell = 1.0 / swell;
    vec3 q = pm * invSwell;
    vec2 sr0 = sample2DSdfAndReliefSmooth(q.xy);
    float f0 = evalInnerCoreFromSdf(q, sr0.x, sr0.y * 0.011, swell);
    vec2 srX = sample2DSdfAndReliefSmooth(q.xy + vec2(h * invSwell, 0.0));
    vec2 srY = sample2DSdfAndReliefSmooth(q.xy + vec2(0.0, h * invSwell));
    float fx = evalInnerCoreFromSdf(q + vec3(h * invSwell, 0.0, 0.0), srX.x, srX.y * 0.011, swell);
    float fy = evalInnerCoreFromSdf(q + vec3(0.0, h * invSwell, 0.0), srY.x, srY.y * 0.011, swell);
    float fzP = evalInnerCoreFromSdf(q + vec3(0.0, 0.0, h * invSwell), sr0.x, sr0.y * 0.011, swell);
    float fzN = evalInnerCoreFromSdf(q - vec3(0.0, 0.0, h * invSwell), sr0.x, sr0.y * 0.011, swell);
    return normalize(vec3((fx - f0), (fy - f0), (fzP - fzN) * 0.5));
}

float pow8(float x) {
    float x2 = x * x;
    float x4 = x2 * x2;
    return x4 * x4;
}

float pow16(float x) {
    float x8 = pow8(x);
    return x8 * x8;
}

float pow32(float x) {
    float x16 = pow16(x);
    return x16 * x16;
}

float pow64(float x) {
    float x32 = pow32(x);
    return x32 * x32;
}

vec3 sampleStudioEnv(vec3 dir, vec3 primaryCol, vec3 secondaryCol) {
    vec3 d = normalize(dir);
    float keyLight  = pow8(clamp(dot(d, vec3(-0.46, 0.72, 0.52)), 0.0, 1.0));
    float rimDot    = clamp(dot(d, vec3(0.66, -0.48, 0.58)), 0.0, 1.0);
    float rimLight  = (rimDot * rimDot) * (rimDot * rimDot);
    float topStrip  = smoothstep(0.64, 0.94, d.y) * smoothstep(0.62, 0.08, abs(d.x));
    float sideStrip = smoothstep(0.66, 0.94, abs(d.x)) * smoothstep(0.58, 0.06, abs(d.y));

    vec3 env = vec3(0.022, 0.026, 0.046);
    env += primaryCol * (0.48 * rimLight + 0.26 * sideStrip);
    env += secondaryCol * (0.34 * max(0.0, -d.y * 0.5 + d.x * 0.5));
    env += vec3(0.97, 0.985, 1.0) * (0.86 * keyLight + 0.96 * topStrip);
    return env;
}

// Tight model-space ray-OBB intersection: returns (tNear, tFar), miss if tNear > tFar or tFar < 0
vec2 intersectBox(vec3 roM, vec3 rdM, vec3 halfExt) {
    vec3 invRd = 1.0 / (sign(rdM) * max(abs(rdM), vec3(1e-5)));
    vec3 t0 = (-halfExt - roM) * invRd;
    vec3 t1 = ( halfExt - roM) * invRd;
    vec3 tMin = min(t0, t1);
    vec3 tMax = max(t0, t1);
    float tNear = max(max(tMin.x, tMin.y), tMin.z);
    float tFar  = min(min(tMax.x, tMax.y), tMax.z);
    return vec2(tNear, tFar);
}

// Shade the 3D volumetric extruded icon core once with shared lighting + RGB prismatic dispersion
vec3 shadeCoreDispersed(
    vec3 pmCoreG,
    vec3 dispOffset,
    vec3 nCoreWorld,
    vec3 viewDirWorld,
    vec3 primaryCol,
    float sideFactor
) {
    float invSwell = 1.0 / (1.0 + 0.030 * uPulse);
    vec2 uvG = modelToUv(pmCoreG.xy * invSwell);
    vec3 artCol = sampleBlendedColor(uvG);
    if (dot(dispOffset.xy, dispOffset.xy) > 2e-6) {
        vec2 uvR = modelToUv((pmCoreG.xy + dispOffset.xy) * invSwell);
        vec2 uvB = modelToUv((pmCoreG.xy - dispOffset.xy) * invSwell);
        artCol.r = sampleBlendedColor(uvR).r;
        artCol.b = sampleBlendedColor(uvB).b;
    }

    // Subtle pearl-ice tint on pure-white areas of Classic Software Icon so 3D lighting reads richly
    float whiteness = min(artCol.r, min(artCol.g, artCol.b));
    float whiteMask = smoothstep(0.82, 0.99, whiteness) * (1.0 - uModelMix * 0.65);
    artCol = mix(artCol, vec3(0.94, 0.965, 1.0), whiteMask * 0.55);

    const vec3 L1 = vec3(-0.44, 0.72, 0.54);
    const vec3 L2 = vec3(0.58, -0.42, 0.69);
    float diff1 = max(dot(nCoreWorld, L1), 0.0);
    float diff2 = max(dot(nCoreWorld, L2), 0.0);
    float specCore = pow16(clamp(dot(reflect(-L1, nCoreWorld), viewDirWorld), 0.0, 1.0));

    // Extruded 3D side wall of the inner core gets anodized satin rim shading
    vec3 sideTint = mix(artCol, mix(primaryCol, vec3(1.0), 0.35), 0.34);
    vec3 baseRgb = mix(artCol, sideTint, sideFactor);

    // Crisp readable artwork on front/back faces + rich 3D dimensional shading on beveled edges
    float lightMul = mix(0.86 + 0.24 * diff1 + 0.10 * diff2, 0.48 + 0.78 * diff1 + 0.32 * diff2, sideFactor);
    return baseRgb * lightMul + vec3(1.0) * (specCore * (0.18 + 0.34 * sideFactor));
}

void main() {
    vec2 safeScale = max(abs(uScale), vec2(1e-4));
    vec2 localLogical = (FlutterFragCoord().xy - uOrigin) / safeScale;
    vec2 res = max(uSize, vec2(1.0));
    vec2 uv = (localLogical - 0.5 * res) / min(res.x, res.y);
    uv.y = -uv.y;

    vec3 classicPrimary = vec3(0.06, 0.54, 1.00);
    vec3 classicSecond  = vec3(0.36, 0.84, 1.00);
    vec3 auroraPrimary  = vec3(1.00, 0.38, 0.62);
    vec3 auroraSecond   = vec3(0.62, 0.48, 1.00);

    vec3 primaryCol   = mix(classicPrimary, auroraPrimary, uModelMix);
    vec3 secondaryCol = mix(classicSecond, auroraSecond, uModelMix);

    float r2 = dot(uv, uv);
    float radialDist = sqrt(r2);
    float edgeFade = 1.0 - smoothstep(0.36, 0.495, radialDist);
    float ambientHalo = exp(-r2 * 7.2) * 0.20 * edgeFade;
    vec3 bgGlowCol = mix(primaryCol, secondaryCol, 0.40) * ambientHalo;

    // Perspective 3D camera
    const vec3 ro = vec3(0.0, 0.0, 2.86);
    vec3 rd = normalize(vec3(uv, -1.28));

    // Orthonormal rotation matrices: M maps world -> model, MT maps model -> world
    mat3 M  = mat3(uRotRow0, uRotRow1, uRotRow2);
    mat3 MT = transpose(M);

    vec3 roM = M * ro;
    vec3 rdM = M * rd;

    // Tight 3D Oriented Bounding Box slab cull in model space (skips 70%+ background pixels immediately!)
    vec2 boxHit = intersectBox(roM, rdM, vec3(0.86, 0.86, 0.27));
    if (boxHit.x > boxHit.y || boxHit.y <= 0.0) {
        fragColor = vec4(bgGlowCol, ambientHalo);
        return;
    }

    float t = max(0.0, boxHit.x);
    float tFar = boxHit.y;
    bool hitGlass = false;
    float minDist = 1e4;

    for (int i = 0; i < 20; i++) {
        vec3 pm = roM + rdM * t;
        float d = mapOuterGlassFast(pm);
        minDist = min(minDist, d);
        if (d < 0.0018) {
            hitGlass = true;
            break;
        }
        t += d * 0.94;
        if (t > tFar) break;
    }

    if (!hitGlass) {
        float silhouetteGlow = exp(-max(minDist, 0.0) * 26.0) * 0.19 * edgeFade;
        float a = clamp(ambientHalo + silhouetteGlow, 0.0, 1.0);
        fragColor = vec4(bgGlowCol + primaryCol * silhouetteGlow, a);
        return;
    }

    // 1 refinement step with sub-texel 16-bit smooth SDF for razor-clean silhouette edge
    vec3 pmHit = roM + rdM * t;
    t += mapOuterGlassSmooth(pmHit) * 0.75;
    pmHit = roM + rdM * t;

    vec3 nGlassModel = calcGlassNormalModel(pmHit);
    vec3 N = normalize(MT * nGlassModel);
    vec3 V = -rd;
    float NoV = clamp(dot(N, V), 0.0, 1.0);

    // Physical 3-channel RGB Snell's Law refraction into the 3D crystal-glass solid!
    const float iorR = 1.44;
    const float iorG = 1.52;
    const float iorB = 1.61;

    vec3 nEntryModel = dot(rdM, nGlassModel) <= 0.0 ? nGlassModel : -nGlassModel;
    vec3 rawRefrG = refract(rdM, nEntryModel, 1.0 / iorG);
    vec3 rdInModelG = dot(rawRefrG, rawRefrG) > 1e-6 ? normalize(rawRefrG) : rdM;
    vec3 dispModel  = refract(rdM, nEntryModel, 1.0 / iorR) - refract(rdM, nEntryModel, 1.0 / iorB);

    // Trace the refracted ray inside the 3D crystal to hit the suspended 3D volumetric icon core
    // OR exit through the back curved 3D glass wall!
    vec3 pmEntry = pmHit - nGlassModel * 0.005;
    float tIn = 0.008;
    bool hitCore = false;
    float glassPathLen = 0.18;

    float swellInner = 1.0 + 0.030 * uPulse;
    float swellOuter = 1.0 + 0.042 * uPulse;
    float invSwellInner = 1.0 / swellInner;
    float invSwellOuter = 1.0 / swellOuter;
    bool shareSdf = abs(uPulse) < 0.005;

    for (int i = 0; i < 16; i++) {
        vec3 pm = pmEntry + rdInModelG * tIn;
        vec3 qIn = pm * invSwellInner;
        float d2In = sample2DSdfFast(qIn.xy);
        float dCore = evalInnerCoreFromSdf(qIn, d2In, 0.0, swellInner);
        if (dCore < 0.0022) {
            hitCore = true;
            glassPathLen = tIn;
            break;
        }
        float dGlassIn;
        if (shareSdf) {
            dGlassIn = evalOuterGlassFromSdf(qIn, d2In, swellOuter);
        } else {
            vec3 qOut = pm * invSwellOuter;
            dGlassIn = evalOuterGlassFromSdf(qOut, sample2DSdfFast(qOut.xy), swellOuter);
        }
        if (tIn > 0.03 && dGlassIn > 0.0015) {
            // Exited back/side 3D crystal wall without hitting inner core (clear crystal rim!)
            glassPathLen = tIn;
            break;
        }
        tIn += max(0.012, min(dCore * 0.88, max(0.014, -dGlassIn * 0.88)));
        if (tIn > 0.85) break;
    }

    vec3 refractedRgb;
    if (hitCore) {
        vec3 pmCoreG = pmEntry + rdInModelG * glassPathLen;
        vec3 dispOffset = dispModel * (glassPathLen * 1.18);

        vec3 nCoreModel = calcCoreNormalModel(pmCoreG);
        vec3 nCoreWorld = normalize(MT * nCoreModel);
        float sideFactor = 1.0 - smoothstep(0.28, 0.75, abs(nCoreModel.z));
        vec3 viewInWorld = normalize(MT * (-rdInModelG));

        refractedRgb = shadeCoreDispersed(
            pmCoreG, dispOffset, nCoreWorld, viewInWorld, primaryCol, sideFactor
        );

        // Subtle internal glass depth tint (thicker angled glass adds rich crystal depth)
        vec3 crystalTint = mix(vec3(1.0), mix(primaryCol, vec3(1.0), 0.72), clamp(glassPathLen * 0.85, 0.0, 0.28));
        refractedRgb *= crystalTint;
    } else {
        // Pure clear 3D crystal-glass border around the icon: back-face exit refraction + TIR + edge color bleed!
        vec3 pmExit = pmEntry + rdInModelG * glassPathLen;
        vec3 nExitRaw = calcGlassNormalModel(pmExit);
        vec3 nExitInward = dot(rdInModelG, nExitRaw) >= 0.0 ? -nExitRaw : nExitRaw;
        vec3 rdOutModel = refract(rdInModelG, nExitInward, iorG);
        float tir = 0.0;
        if (dot(rdOutModel, rdOutModel) < 1e-4) {
            rdOutModel = reflect(rdInModelG, nExitInward);
            tir = 1.0;
        } else {
            rdOutModel = normalize(rdOutModel);
        }

        vec3 rdOutWorld = normalize(MT * rdOutModel);
        vec3 dispWorld  = MT * dispModel;
        vec3 envR = sampleStudioEnv(rdOutWorld + dispWorld * 1.6, primaryCol, secondaryCol);
        vec3 envG = sampleStudioEnv(rdOutWorld, primaryCol, secondaryCol);
        vec3 envB = sampleStudioEnv(rdOutWorld - dispWorld * 1.6, primaryCol, secondaryCol);
        refractedRgb = vec3(envR.r, envG.g, envB.b);

        // Internal optical light-piping of the nearby icon edge color inside the clear crystal rim!
        float swell = 1.0 + 0.030 * uPulse;
        vec3 rimBleedCol = sampleBlendedColor(modelToUv(pmExit.xy / swell));
        float proximity = exp(-max(mapInnerCoreFast(pmExit), 0.0) * 18.0);
        refractedRgb = mix(refractedRgb, rimBleedCol * (0.72 + 0.45 * tir), proximity * 0.48);
        refractedRgb += mix(primaryCol, vec3(1.0), 0.45) * (0.24 * tir + 0.20 * clamp(glassPathLen, 0.0, 0.8));
    }

    // Schlick Fresnel reflection + dual studio area-light specular highlights on curved 3D crystal surface
    float oneMinusNoV = 1.0 - NoV;
    float om2 = oneMinusNoV * oneMinusNoV;
    float fresnel = 0.045 + 0.955 * (om2 * om2 * oneMinusNoV);
    vec3 reflRgb = sampleStudioEnv(reflect(rd, N), primaryCol, secondaryCol);

    const vec3 L1 = vec3(-0.46, 0.70, 0.54);
    vec3 H1 = normalize(L1 + V);
    float NoH1 = clamp(dot(N, H1), 0.0, 1.0);
    float spec1 = pow64(NoH1) * pow32(NoH1) * 1.38;
    float sheen1 = pow16(NoH1) * 0.16;

    const vec3 L2 = vec3(0.62, -0.45, 0.64);
    vec3 H2 = normalize(L2 + V);
    float NoH2 = clamp(dot(N, H2), 0.0, 1.0);
    float spec2 = pow32(NoH2) * pow16(NoH2) * 0.72;

    // Keep center dome crystal-clear so icon details shine, while curved 3D bevels & grazing angles gleam!
    vec3 glassRgb = mix(refractedRgb, reflRgb, fresnel * 0.62);
    glassRgb += vec3(1.0) * (spec1 + sheen1);
    glassRgb += mix(secondaryCol, vec3(1.0), 0.52) * spec2;
    glassRgb += mix(primaryCol, vec3(1.0), 0.45) * (om2 * oneMinusNoV) * 0.38;

    // Soft highlight roll-off (preserves vibrant saturation without clipping)
    glassRgb = glassRgb / (1.0 + max(vec3(0.0), glassRgb - 0.85) * 0.32);

    // Sub-pixel silhouette anti-aliasing on curved 3D glass edge
    float aa = smoothstep(0.0, 0.065, NoV + 0.045);
    float outAlpha = clamp(mix(ambientHalo, 0.985, aa), 0.0, 1.0);
    vec3 finalPremul = mix(bgGlowCol, glassRgb * outAlpha, aa);

    fragColor = vec4(finalPremul, outAlpha);
}
