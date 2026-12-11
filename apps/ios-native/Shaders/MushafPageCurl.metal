// ============================================================================
// MushafPageCurl.metal — True 2D Finger-Following 120fps Cylindrical Page-Curl
// SwiftUI `layerEffect` shader anchored to the Arabic RTL right spine (x = W).
// - Applied directly onto the live top `V2MushafPageCanvas` over the live
//   underlying `V2MushafPageCanvas` in a ZStack (zero snapshots, 0 GPU cost idle).
// - Opaque matte theme-matched backface (`backfaceColor`) with zero bleed-through.
// ============================================================================

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static inline bool inPageRect(float2 p, float2 viewSize) {
    return p.x >= 0.0 && p.x <= viewSize.x && p.y >= 0.0 && p.y <= viewSize.y;
}

static inline float rectOutsideDistance(float2 p, float2 viewSize) {
    float2 d = max(max(-p, p - viewSize), float2(0.0));
    return length(d);
}

/// Stitchable SwiftUI `layerEffect` shader rendering a physically anchored 2D
/// cylindrical paper curl toward the RTL right spine (`x = viewSize.x`).
[[ stitchable ]] half4 mushafPageCurl(
    float2 position,
    SwiftUI::Layer layer,
    float2 viewSize,
    float2 dragStart,
    float2 dragCurrent,
    float curlRadius,
    half4 backfaceColor,
    float spineShadowStrength
) {
    float2 safeSize = max(viewSize, float2(1.0, 1.0));
    float2 rawDrag = dragCurrent - dragStart;
    float dragLen = length(rawDrag);

    // Guard zero/sub-pixel drag: exact pass-through with zero NaN.
    if (dragLen < 1.0 || rawDrag.x <= 0.5) {
        return layer.sample(position);
    }

    float W = safeSize.x;
    float H = safeSize.y;

    // Horizontal fold progress anchored to the RTL right spine (x = W).
    // Slight overshoot past W allows the cylinder to clear seamlessly at progress = 1.
    float baseR = clamp(curlRadius, 8.0, min(W, H) * 0.24);
    float maxFoldX = W + baseR * 1.25;
    float foldX = clamp(rawDrag.x, 0.0, maxFoldX);
    float normX = clamp(foldX / W, 0.0, 1.0);

    // Taper curl radius near start/spine for crisp corner lift & clean spine tuck.
    float edgeTaper = smoothstep(0.0, 0.18, normX) * (1.0 - 0.35 * smoothstep(0.82, 1.0, normX));
    float R = clamp(baseR * mix(0.28, 1.0, edgeTaper), 6.0, min(W, H) * 0.24);

    // 2D finger vertical anchor + smoothed fold normal (atan2 + smoothstep dampening)
    // so small drag offsets never snap and the RTL right spine (x = W) never detaches.
    float foldY = clamp(dragCurrent.y, 0.0, H);
    float spineClearance = max(W - foldX, 0.0);
    float angleRamp = smoothstep(0.0, max(W * 0.18, 48.0), foldX);
    float spineRelease = smoothstep(0.0, max(W * 0.20, 56.0), spineClearance);
    float rawAngle = atan2(rawDrag.y, foldX + baseR * 0.5);
    float dampedAngle = clamp(rawAngle * angleRamp * spineRelease, -0.78, 0.78);
    float dampedSlope = tan(dampedAngle);
    float maxNegSlope = min(1.05, spineClearance / max(H - foldY, 24.0));
    float maxPosSlope = min(1.05, spineClearance / max(foldY, 24.0));
    float clampedSlope = clamp(dampedSlope, -maxNegSlope, maxPosSlope);

    float2 dir = normalize(float2(1.0, clampedSlope));
    float2 foldOrigin = float2(foldX, foldY);

    // Signed distance along fold normal from cylinder tangent contact line.
    float s = dot(position - foldOrigin, dir);

    // Smooth shadow envelope fading to zero at rest and completion.
    float startFade = smoothstep(0.0, 18.0, foldX);
    float endFade = 1.0 - smoothstep(W * 0.90, maxFoldX, foldX);
    float activity = startFade * endFade;

    // Right-spine binding crease shadow along x = W.
    float spineDist = max(W - position.x, 0.0);
    float spineFactor = (1.0 - smoothstep(0.0, 22.0, spineDist)) * clamp(spineShadowStrength, 0.0, 1.0) * activity;

    // Theme-matched opaque matte backface lighting tuned for light & dark themes.
    half3 matteBase = backfaceColor.rgb;
    float baseLum = dot(float3(matteBase), float3(0.299, 0.587, 0.114));
    float lightFactor = smoothstep(0.15, 0.75, baseLum);
    float specBoost = mix(0.09, 0.20, lightFactor);
    float shadeDepth = mix(0.22, 0.16, lightFactor);
    float shadowPeak = mix(0.28, 0.24, lightFactor);
    float shadowSpan = max(R * 1.85, 32.0);

    // Region 1: Left of cylinder rim (s < -R) -> revealed live page underneath + soft drop shadow.
    if (s < -R) {
        float distBeyondRim = -R - s;
        float2 pRimPaper = position + dir * (-R * (M_PI_F * 0.5) - s);
        float outRim = rectOutsideDistance(pRimPaper, safeSize);
        float totalDist = length(float2(distBeyondRim, outRim));
        float falloff = 1.0 - smoothstep(0.0, shadowSpan, totalDist);
        float shadowAlpha = falloff * falloff * shadowPeak * activity;
        return half4(0.0h, 0.0h, 0.0h, half(clamp(shadowAlpha, 0.0, 0.55)));
    }

    // Region 2: Curling cylinder (-R <= s <= 0) -> upper backface arc, lower front arc, or revealed shadow.
    if (s <= 0.0) {
        float sinTheta = clamp(-s / R, 0.0, 1.0);
        float thetaFront = asin(sinTheta);         // [0, pi/2]
        float thetaBack = M_PI_F - thetaFront;     // [pi/2, pi]

        // 2a. Upper cylinder backface arc (opaque matte, closest to viewer).
        float2 pBack = position + dir * (-R * thetaBack - s);
        if (inPageRect(pBack, safeSize)) {
            float nz = clamp(cos(thetaFront), 0.0, 1.0);
            float highlight = pow(clamp(sin(thetaFront * 1.35 + 0.35), 0.0, 1.0), 3.0) * specBoost;
            float rimShade = mix(1.0 - shadeDepth, 1.0, smoothstep(0.0, 0.85, nz));
            float edgeDist = min(min(pBack.x, W - pBack.x), min(pBack.y, H - pBack.y));
            float edgeBevel = 1.0 - smoothstep(0.0, 1.5, edgeDist);
            half3 col = matteBase * half(rimShade) + half3(half(highlight + edgeBevel * 0.04));
            col *= half(1.0 - spineFactor * 0.45);
            return half4(clamp(col, half3(0.0h), half3(1.0h)), 1.0h);
        }

        // 2b. Lower cylinder front arc (cylindrical UV wrap sampling live page).
        float2 pFront = position + dir * (-R * thetaFront - s);
        if (inPageRect(pFront, safeSize)) {
            float2 safeUV = clamp(pFront, float2(0.0), safeSize - float2(0.5));
            half4 frontSample = layer.sample(safeUV);
            float nz = clamp(cos(thetaFront), 0.0, 1.0);
            float frontShade = mix(1.0 - shadeDepth * 0.72, 1.0, smoothstep(0.0, 0.9, nz));
            half3 col = frontSample.rgb * half(frontShade * (1.0 - spineFactor * 0.55));
            return half4(clamp(col, half3(0.0h), half3(1.0h)), frontSample.a);
        }

        // 2c. Peeled corner region -> continuous drop shadow over revealed underlying page.
        float outFront = rectOutsideDistance(pFront, safeSize);
        float falloff = 1.0 - smoothstep(0.0, shadowSpan, outFront);
        float shadowAlpha = falloff * falloff * shadowPeak * activity;
        return half4(0.0h, 0.0h, 0.0h, half(clamp(shadowAlpha, 0.0, 0.55)));
    }

    // Region 3: Curled-over flat backface flap (s > 0 where mapped paper lies in bounds).
    float2 pBackFlat = position - dir * (M_PI_F * R + 2.0 * s);
    if (inPageRect(pBackFlat, safeSize)) {
        float crestGlow = (1.0 - smoothstep(0.0, R * 0.85, s)) * (specBoost * 0.42);
        float edgeDist = min(min(pBackFlat.x, W - pBackFlat.x), min(pBackFlat.y, H - pBackFlat.y));
        float edgeBevel = 1.0 - smoothstep(0.0, 1.5, edgeDist);
        float creaseShade = 1.0 - 0.05 * smoothstep(0.0, W * 0.45, s);
        half3 col = matteBase * half(creaseShade) + half3(half(crestGlow + edgeBevel * mix(0.012, 0.035, lightFactor)));
        col *= half(1.0 - spineFactor * 0.50);
        return half4(clamp(col, half3(0.0h), half3(1.0h)), 1.0h);
    }

    // Region 4: Unturned flat front page + subtle cylinder/flap ambient drop shadow & spine crease.
    half4 flatSample = layer.sample(position);
    float flapOutDist = rectOutsideDistance(pBackFlat, safeSize);
    float flapFade = 1.0 - smoothstep(0.0, max(R * 1.15, 24.0), flapOutDist);
    float innerShadow = flapFade * flapFade * mix(0.14, 0.12, lightFactor) * activity;
    float contactFade = 1.0 - smoothstep(0.0, 16.0, s);
    float contactShadow = contactFade * contactFade * mix(0.08, 0.06, lightFactor) * activity;
    float totalDarken = clamp(max(innerShadow, contactShadow) + spineFactor * 0.42, 0.0, 0.44);
    half3 shaded = flatSample.rgb * half(1.0 - totalDarken);
    return half4(clamp(shaded, half3(0.0h), half3(1.0h)), flatSample.a);
}
