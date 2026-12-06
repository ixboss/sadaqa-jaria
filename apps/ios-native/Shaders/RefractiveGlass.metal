// ============================================================================
// RefractiveGlass.metal — Compact GPU-lightweight SwiftUI `layerEffect` shader
// for the iOS 18.0-25.x magnifying refractive glass tab-bar lens fallback.
// Control layer ONLY (never applied to Mushaf or reading content).
// ============================================================================

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static inline float sdRoundedRect(float2 p, float2 halfExtents, float radius) {
    float2 q = abs(p) - halfExtents + float2(radius);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - radius;
}

/// Stitchable SwiftUI `layerEffect` shader that refracts and gently magnifies
/// the underlying control bar inside a rounded-capsule lens region.
[[ stitchable ]] half4 refractiveGlassLens(
    float2 position,
    SwiftUI::Layer layer,
    float2 lensCenter,
    float2 lensSize,
    float cornerRadius,
    float refractionStrength,
    float magnification
) {
    float2 halfSize = max(lensSize * 0.5, float2(1.0));
    float2 delta = position - lensCenter;
    float radius = clamp(cornerRadius, 0.0, min(halfSize.x, halfSize.y));
    float dist = sdRoundedRect(delta, halfSize, radius);

    // Pixels outside the refractive lens pass straight through.
    if (dist > 0.0) {
        return layer.sample(position);
    }

    // Normalized radial factor: 0 at lens center, 1 near lens rim.
    float2 norm = delta / halfSize;
    float radial = clamp(length(norm), 0.0, 1.0);
    float edgeFactor = smoothstep(0.35, 1.0, radial);

    // Subtle magnification toward center + outward rim refraction.
    float safeMag = clamp(magnification, 0.90, 1.20);
    float2 magnifiedPos = lensCenter + delta / safeMag;
    float2 refractDir = (length(delta) > 0.001) ? normalize(delta) : float2(0.0);
    float2 samplePos = magnifiedPos - refractDir * (edgeFactor * refractionStrength);

    // Subtle chromatic dispersion along the outer rim only.
    float chroma = edgeFactor * refractionStrength * 0.18;
    half4 baseSample = layer.sample(samplePos);
    half r = layer.sample(samplePos + refractDir * chroma).r;
    half b = layer.sample(samplePos - refractDir * chroma).b;
    half4 color = half4(r, baseSample.g, b, baseSample.a);

    // Soft glass tint + top-left specular rim highlight.
    float rimMask = 1.0 - smoothstep(-2.2, 0.0, dist);
    float rimEdge = smoothstep(-2.5, -0.4, dist);
    float topLeftLight = clamp((-norm.y * 0.65) + (-norm.x * 0.35), 0.0, 1.0);
    half3 glassTint = half3(0.655h, 0.910h, 0.710h); // Soft Emerald #A7E8B5 hint
    half3 specular = half3(1.0h, 0.985h, 0.94h) * half(rimEdge * (0.14 + 0.22 * topLeftLight));

    color.rgb = mix(color.rgb, color.rgb * 0.92h + glassTint * 0.14h, half(0.45 * (1.0 - rimMask * 0.2)));
    color.rgb = clamp(color.rgb + specular, half3(0.0h), half3(1.0h));

    return color;
}
