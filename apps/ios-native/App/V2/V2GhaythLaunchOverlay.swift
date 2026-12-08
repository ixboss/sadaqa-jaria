// ============================================================================
// V2GhaythLaunchOverlay.swift — 1.0s Cold-Launch Ghayth Micro-Animation +
// Signature Hero Morph (0.55s emblem/rain settle -> 0.45s matchedGeometryEffect
// glide & scale into Today header) + Reusable Vector Emblem.
// - Active theme canvas (#0C1813 dark / #F7F4EC light).
// - Respects accessibilityReduceMotion (0.25s cross-fade, zero glide).
// - Never blocks touch during morph/fade-out or after dismissal.
// ============================================================================

import SwiftUI

/// Reusable vector Ghayth emblem shared by the launch overlay and Screen 1 onboarding.
public struct V2GhaythEmblemView: View {
    public let isDark: Bool
    public let strokeOffsets: [CGFloat]
    public let strokeOpacities: [Double]
    public let arcOffset: CGFloat
    public let arcOpacity: Double
    public let sproutScale: CGFloat

    public init(
        isDark: Bool,
        strokeOffsets: [CGFloat] = [0, 0, 0],
        strokeOpacities: [Double] = [1, 1, 1],
        arcOffset: CGFloat = 0,
        arcOpacity: Double = 1,
        sproutScale: CGFloat = 1
    ) {
        self.isDark = isDark
        self.strokeOffsets = strokeOffsets
        self.strokeOpacities = strokeOpacities
        self.arcOffset = arcOffset
        self.arcOpacity = arcOpacity
        self.sproutScale = sproutScale
    }

    private var rainColor: Color {
        AtharTheme.color(hex: isDark ? AtharTheme.Hex.darkActivePrayerHero : AtharTheme.Hex.darkGoldAccent)
    }

    private var earthColor: Color {
        AtharTheme.color(hex: isDark ? AtharTheme.Hex.darkGoldAccent : "#2E7D52")
    }

    private static let strokes: [(tx: CGFloat, ty: CGFloat, bx: CGFloat, by: CGFloat, w: CGFloat)] = [
        (0.34, 0.22, 0.27, 0.48, 0.055),
        (0.56, 0.14, 0.45, 0.53, 0.068),
        (0.77, 0.23, 0.70, 0.49, 0.055)
    ]

    public var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                ForEach(0..<Self.strokes.count, id: \.self) { idx in
                    let st = Self.strokes[idx]
                    TaperedRainStrokeShape(
                        top: CGPoint(x: st.tx * s, y: st.ty * s),
                        bottom: CGPoint(x: st.bx * s, y: st.by * s),
                        topRadius: st.w * s * 0.28,
                        bottomRadius: st.w * s * 0.62
                    )
                    .fill(rainColor)
                    .offset(y: idx < strokeOffsets.count ? strokeOffsets[idx] : 0)
                    .opacity(idx < strokeOpacities.count ? strokeOpacities[idx] : 1)
                }
                EarthArcShape()
                    .stroke(earthColor, style: StrokeStyle(lineWidth: max(3.5, s * 0.052), lineCap: .round))
                    .offset(y: arcOffset).opacity(arcOpacity)
                SproutTipShape()
                    .stroke(earthColor, style: StrokeStyle(lineWidth: max(2.8, s * 0.036), lineCap: .round, lineJoin: .round))
                    .scaleEffect(sproutScale, anchor: UnitPoint(x: 0.5, y: 0.73))
                    .offset(y: arcOffset).opacity(arcOpacity)
            }
            .frame(width: s, height: s)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct TaperedRainStrokeShape: Shape {
    let top, bottom: CGPoint
    let topRadius, bottomRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let dx = bottom.x - top.x, dy = bottom.y - top.y
        let len = max(hypot(dx, dy), 0.001)
        let nx = -dy / len, ny = dx / len, angle = atan2(dy, dx)
        var p = Path()
        p.move(to: CGPoint(x: top.x + nx * topRadius, y: top.y + ny * topRadius))
        p.addLine(to: CGPoint(x: bottom.x + nx * bottomRadius, y: bottom.y + ny * bottomRadius))
        p.addArc(center: bottom, radius: bottomRadius, startAngle: .radians(angle + .pi / 2), endAngle: .radians(angle - .pi / 2), clockwise: true)
        p.addLine(to: CGPoint(x: top.x - nx * topRadius, y: top.y - ny * topRadius))
        p.addArc(center: top, radius: topRadius, startAngle: .radians(angle - .pi / 2), endAngle: .radians(angle + .pi / 2), clockwise: true)
        p.closeSubpath()
        return p
    }
}

private struct EarthArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.width * 0.16, y: rect.height * 0.80))
        p.addQuadCurve(to: CGPoint(x: rect.width * 0.84, y: rect.height * 0.80), control: CGPoint(x: rect.width * 0.50, y: rect.height * 0.64))
        return p
    }
}

private struct SproutTipShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: w * 0.50, y: h * 0.72)); p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.62))
        p.move(to: CGPoint(x: w * 0.50, y: h * 0.65)); p.addQuadCurve(to: CGPoint(x: w * 0.57, y: h * 0.59), control: CGPoint(x: w * 0.54, y: h * 0.60))
        p.move(to: CGPoint(x: w * 0.50, y: h * 0.66)); p.addQuadCurve(to: CGPoint(x: w * 0.43, y: h * 0.61), control: CGPoint(x: w * 0.46, y: h * 0.62))
        return p
    }
}

// MARK: - Launch Hero Morph Environment Keys

private struct V2LaunchHeroNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

private struct V2LaunchHeroInOverlayKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

public extension EnvironmentValues {
    var v2LaunchHeroNamespace: Namespace.ID? {
        get { self[V2LaunchHeroNamespaceKey.self] }
        set { self[V2LaunchHeroNamespaceKey.self] = newValue }
    }

    var v2LaunchHeroInOverlay: Bool {
        get { self[V2LaunchHeroInOverlayKey.self] }
        set { self[V2LaunchHeroInOverlayKey.self] = newValue }
    }
}

/// Cold-launch 1.0s micro-animation overlay mounted above V2AppRootView.
public struct V2GhaythLaunchOverlay: View {
    nonisolated public static let totalDuration: TimeInterval = 1.0
    nonisolated public static let reduceMotionDuration: TimeInterval = 0.25
    nonisolated public static let strokeStagger: TimeInterval = 0.06
    nonisolated public static let emblemSettleDuration: TimeInterval = 0.55
    nonisolated public static let heroMorphDuration: TimeInterval = 0.45
    nonisolated public static let heroWordmarkID: String = "ghayth.launch.wordmark"

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(V2ThemePreference.storageKey) private var themeRaw: String = V2ThemePreference.system.rawValue
    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode

    private let heroNamespace: Namespace.ID?
    @Binding private var isWordmarkInOverlay: Bool

    @State private var strokeOffsets: [CGFloat] = [-26, -32, -26]
    @State private var strokeOpacities: [Double] = [0, 0, 0]
    @State private var arcOffset: CGFloat = 18
    @State private var arcOpacity: Double = 0
    @State private var sproutScale: CGFloat = 0.88
    @State private var wordmarkOffset: CGFloat = 10
    @State private var wordmarkOpacity: Double = 0
    @State private var backdropOpacity: Double = 1
    @State private var emblemOpacity: Double = 1
    @State private var isFadingOut = false
    @State private var isDismissed = false

    public init(
        heroNamespace: Namespace.ID? = nil,
        isWordmarkInOverlay: Binding<Bool> = .constant(true)
    ) {
        self.heroNamespace = heroNamespace
        self._isWordmarkInOverlay = isWordmarkInOverlay
    }

    private var effectiveColorScheme: ColorScheme {
        (V2ThemePreference(rawValue: themeRaw) ?? .system).preferredColorScheme ?? colorScheme
    }

    private var palette: AtharTheme.Palette { AtharTheme.palette(for: effectiveColorScheme) }

    private var brandWordmark: String {
        V2L10n.text(.brandName, language: V2AppLanguagePreference(rawValue: appLanguageCode) ?? .arabic)
    }

    public var body: some View {
        if !isDismissed {
            ZStack {
                palette.canvas
                    .ignoresSafeArea()
                    .opacity(backdropOpacity)
                VStack(spacing: 14) {
                    V2GhaythEmblemView(
                        isDark: effectiveColorScheme == .dark,
                        strokeOffsets: strokeOffsets, strokeOpacities: strokeOpacities,
                        arcOffset: arcOffset, arcOpacity: arcOpacity, sproutScale: sproutScale
                    )
                    .frame(width: 96, height: 96)
                    .opacity(emblemOpacity)

                    if isWordmarkInOverlay || reduceMotion || heroNamespace == nil {
                        wordmarkText
                    } else {
                        Text(brandWordmark)
                            .font(.system(size: 32, weight: .bold))
                            .lineLimit(1)
                            .opacity(0)
                            .accessibilityHidden(true)
                    }
                }
            }
            .opacity(reduceMotion ? backdropOpacity : 1)
            .allowsHitTesting(!isFadingOut)
            .task { await runLaunchSequence() }
        }
    }

    @ViewBuilder
    private var wordmarkText: some View {
        let base = Text(brandWordmark)
            .font(.system(size: 32, weight: .bold))
            .foregroundStyle(palette.primaryInk)
            .lineLimit(1)
            .offset(y: wordmarkOffset)
            .opacity(wordmarkOpacity)
        if let heroNamespace, !reduceMotion {
            base.matchedGeometryEffect(id: Self.heroWordmarkID, in: heroNamespace)
        } else {
            base
        }
    }

    @MainActor
    private func runLaunchSequence() async {
        if reduceMotion {
            isWordmarkInOverlay = false
            strokeOffsets = [0, 0, 0]; strokeOpacities = [1, 1, 1]; arcOffset = 0; arcOpacity = 1
            sproutScale = 1; wordmarkOffset = 0; wordmarkOpacity = 1; isFadingOut = true
            withAnimation(.easeOut(duration: Self.reduceMotionDuration)) {
                backdropOpacity = 0; emblemOpacity = 0
            }
            try? await Task.sleep(nanoseconds: UInt64(Self.reduceMotionDuration * 1_000_000_000))
            isDismissed = true
            return
        }
        for idx in 0..<3 {
            if idx > 0 { try? await Task.sleep(nanoseconds: UInt64(Self.strokeStagger * 1_000_000_000)) }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { strokeOffsets[idx] = 0; strokeOpacities[idx] = 1 }
        }
        try? await Task.sleep(nanoseconds: 100_000_000)
        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) { arcOffset = 0; arcOpacity = 1; sproutScale = 1.16 }
        try? await Task.sleep(nanoseconds: 120_000_000)
        withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) { sproutScale = 1.0; wordmarkOffset = 0; wordmarkOpacity = 1 }
        try? await Task.sleep(nanoseconds: 210_000_000)
        isFadingOut = true
        withAnimation(.spring(duration: Self.heroMorphDuration, bounce: 0.0)) {
            isWordmarkInOverlay = false
            backdropOpacity = 0
            emblemOpacity = 0
            if heroNamespace == nil { wordmarkOpacity = 0 }
        }
        try? await Task.sleep(nanoseconds: UInt64(Self.heroMorphDuration * 1_000_000_000))
        isDismissed = true
    }
}
