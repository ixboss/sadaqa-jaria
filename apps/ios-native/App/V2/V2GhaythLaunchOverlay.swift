// ============================================================================
// V2GhaythLaunchOverlay.swift — Wave 2.8 Unified Rub-el-Hizb V2MathabEmblem
// + Organic 0.72s Curved KeyframeAnimator Cold-Launch Reveal:
// - Interlocking 8-point Rub-el-Hizb geometry in warm muted gold (#D4B56A)
//   with a calm emerald/mint luminous core (#A7E8B5) on #0C1813.
// - Curved CubicKeyframe(_:duration:) convergence (0.60s) with synchronized
//   scale, opacity, blur (10pt -> 2pt -> 0pt), and gentle rotation, followed
//   by a 120ms critically-damped spring (.spring(response: 0.34, dampingFraction: 0.90))
//   crossfade into the Today header.
// - Respects @Environment(\.accessibilityReduceMotion): 0.18s opacity-only
//   crossfade with zero translation, blur, or rotation.
// ============================================================================

import SwiftUI

/// Reusable pure-SwiftUI Mathab Rub-el-Hizb emblem shared by Launch Reveal,
/// Onboarding 1/4 hero, and Branded Share Cards.
public struct V2MathabEmblem: View {
    public let isDark: Bool
    public let frameAOffset: CGSize
    public let frameBOffset: CGSize
    public let frameARotation: Double
    public let frameBRotation: Double
    public let frameScale: CGFloat
    public let frameOpacity: Double
    public let coreScale: CGFloat
    public let coreOpacity: Double

    public init(
        isDark: Bool = true,
        frameAOffset: CGSize = .zero,
        frameBOffset: CGSize = .zero,
        frameARotation: Double = 0,
        frameBRotation: Double = 0,
        frameScale: CGFloat = 1,
        frameOpacity: Double = 1,
        coreScale: CGFloat = 1,
        coreOpacity: Double = 1
    ) {
        self.isDark = isDark
        self.frameAOffset = frameAOffset
        self.frameBOffset = frameBOffset
        self.frameARotation = frameARotation
        self.frameBRotation = frameBRotation
        self.frameScale = frameScale
        self.frameOpacity = frameOpacity
        self.coreScale = coreScale
        self.coreOpacity = coreOpacity
    }

    private var sanctuaryBase: Color { AtharTheme.color(hex: "#0C1813") }
    private var warmGold: Color { AtharTheme.color(hex: "#D4B56A") }
    private var luminousMint: Color { AtharTheme.color(hex: "#A7E8B5") }

    public var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let outerSide = s * 0.62
            let innerSide = s * 0.49
            let cornerRadius = s * 0.10
            let strokeWidth = max(2.2, s * 0.048)

            ZStack {
                // Deep emerald sanctuary medallion ensures crisp gold + mint legibility on both light & dark canvases
                Circle()
                    .fill(sanctuaryBase)
                    .frame(width: s * 0.94, height: s * 0.94)
                    .overlay(
                        Circle()
                            .strokeBorder(warmGold.opacity(isDark ? 0.22 : 0.42), lineWidth: max(1.0, s * 0.014))
                    )
                    .opacity(frameOpacity)

                // Soft mint radial aura behind the luminous core
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [luminousMint.opacity(0.32), luminousMint.opacity(0.0)],
                            center: .center,
                            startRadius: s * 0.02,
                            endRadius: s * 0.34
                        )
                    )
                    .frame(width: s * 0.68, height: s * 0.68)
                    .scaleEffect(coreScale)
                    .opacity(coreOpacity)

                // Interlocking Frame A (0°)
                rubElHizbSquare(side: outerSide, innerSide: innerSide, cornerRadius: cornerRadius, strokeWidth: strokeWidth)
                    .rotationEffect(.degrees(frameARotation))
                    .offset(frameAOffset)
                    .scaleEffect(frameScale)
                    .opacity(frameOpacity)

                // Interlocking Frame B (45°)
                rubElHizbSquare(side: outerSide, innerSide: innerSide, cornerRadius: cornerRadius, strokeWidth: strokeWidth)
                    .rotationEffect(.degrees(45 + frameBRotation))
                    .offset(frameBOffset)
                    .scaleEffect(frameScale)
                    .opacity(frameOpacity)

                // Calm emerald/mint luminous 8-point core
                ZStack {
                    RoundedRectangle(cornerRadius: s * 0.03, style: .continuous)
                        .fill(luminousMint)
                        .frame(width: s * 0.16, height: s * 0.16)
                    RoundedRectangle(cornerRadius: s * 0.03, style: .continuous)
                        .fill(luminousMint)
                        .frame(width: s * 0.16, height: s * 0.16)
                        .rotationEffect(.degrees(45))
                }
                .shadow(color: luminousMint.opacity(0.55), radius: max(2, s * 0.06))
                .scaleEffect(coreScale)
                .opacity(coreOpacity)
            }
            .frame(width: s, height: s)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func rubElHizbSquare(side: CGFloat, innerSide: CGFloat, cornerRadius: CGFloat, strokeWidth: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(warmGold, lineWidth: strokeWidth)
                .frame(width: side, height: side)
            RoundedRectangle(cornerRadius: cornerRadius * 0.78, style: .continuous)
                .strokeBorder(warmGold.opacity(0.36), lineWidth: max(1.0, strokeWidth * 0.34))
                .frame(width: innerSide, height: innerSide)
        }
    }
}

// MARK: - Launch Hero Environment Keys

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

private struct MathabLaunchKeyframeValues: Sendable {
    var frameAX: CGFloat = -26
    var frameAY: CGFloat = -20
    var frameBX: CGFloat = 26
    var frameBY: CGFloat = 20
    var rotationA: Double = -24
    var rotationB: Double = 24
    var scale: CGFloat = 0.74
    var opacity: Double = 0.0
    var blur: CGFloat = 10.0
    var coreScale: CGFloat = 0.45
    var coreOpacity: Double = 0.0
    var wordmarkOpacity: Double = 0.0
    var wordmarkOffset: CGFloat = 10.0
}

/// Cold-launch 0.72s organic curved KeyframeAnimator reveal mounted above V2AppRootView.
public struct V2GhaythLaunchOverlay: View {
    nonisolated public static let totalDuration: TimeInterval = 0.72
    nonisolated public static let reduceMotionDuration: TimeInterval = 0.18
    nonisolated public static let emblemConvergeDuration: TimeInterval = 0.60
    nonisolated public static let crossfadeDuration: TimeInterval = 0.12
    nonisolated public static let heroWordmarkID: String = "mathab.launch.wordmark"

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(V2ThemePreference.storageKey) private var themeRaw: String = V2ThemePreference.system.rawValue
    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode

    private let heroNamespace: Namespace.ID?
    @Binding private var isWordmarkInOverlay: Bool

    @State private var animationTrigger = false
    @State private var backdropOpacity: Double = 1
    @State private var contentOpacity: Double = 1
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

                if reduceMotion {
                    VStack(spacing: 14) {
                        V2MathabEmblem(isDark: effectiveColorScheme == .dark)
                            .frame(width: 96, height: 96)
                        Text(brandWordmark)
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(palette.primaryInk)
                            .lineLimit(1)
                    }
                    .opacity(contentOpacity)
                } else {
                    curvedRevealContent
                        .opacity(contentOpacity)
                }
            }
            .allowsHitTesting(!isFadingOut)
            .task { await runLaunchSequence() }
        }
    }

    private var curvedRevealContent: some View {
        KeyframeAnimator(initialValue: MathabLaunchKeyframeValues(), trigger: animationTrigger) { values in
            VStack(spacing: 14) {
                V2MathabEmblem(
                    isDark: effectiveColorScheme == .dark,
                    frameAOffset: CGSize(width: values.frameAX, height: values.frameAY),
                    frameBOffset: CGSize(width: values.frameBX, height: values.frameBY),
                    frameARotation: values.rotationA,
                    frameBRotation: values.rotationB,
                    frameScale: values.scale,
                    frameOpacity: values.opacity,
                    coreScale: values.coreScale,
                    coreOpacity: values.coreOpacity
                )
                .frame(width: 96, height: 96)
                .blur(radius: values.blur)

                Text(brandWordmark)
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                    .offset(y: values.wordmarkOffset)
                    .opacity(values.wordmarkOpacity)
            }
        } keyframes: { _ in
            KeyframeTrack(\.frameAX) {
                CubicKeyframe(-7, duration: 0.34)
                CubicKeyframe(0, duration: 0.26)
            }
            KeyframeTrack(\.frameAY) {
                CubicKeyframe(6, duration: 0.34)
                CubicKeyframe(0, duration: 0.26)
            }
            KeyframeTrack(\.frameBX) {
                CubicKeyframe(7, duration: 0.34)
                CubicKeyframe(0, duration: 0.26)
            }
            KeyframeTrack(\.frameBY) {
                CubicKeyframe(-6, duration: 0.34)
                CubicKeyframe(0, duration: 0.26)
            }
            KeyframeTrack(\.rotationA) {
                CubicKeyframe(-4, duration: 0.36)
                CubicKeyframe(0, duration: 0.24)
            }
            KeyframeTrack(\.rotationB) {
                CubicKeyframe(4, duration: 0.36)
                CubicKeyframe(0, duration: 0.24)
            }
            KeyframeTrack(\.scale) {
                CubicKeyframe(1.04, duration: 0.38)
                CubicKeyframe(1.0, duration: 0.22)
            }
            KeyframeTrack(\.opacity) {
                CubicKeyframe(0.88, duration: 0.24)
                CubicKeyframe(1.0, duration: 0.36)
            }
            KeyframeTrack(\.blur) {
                CubicKeyframe(2.0, duration: 0.36)
                CubicKeyframe(0.0, duration: 0.24)
            }
            KeyframeTrack(\.coreScale) {
                CubicKeyframe(0.92, duration: 0.36)
                CubicKeyframe(1.0, duration: 0.24)
            }
            KeyframeTrack(\.coreOpacity) {
                CubicKeyframe(0.65, duration: 0.30)
                CubicKeyframe(1.0, duration: 0.30)
            }
            KeyframeTrack(\.wordmarkOpacity) {
                CubicKeyframe(0.0, duration: 0.22)
                CubicKeyframe(1.0, duration: 0.38)
            }
            KeyframeTrack(\.wordmarkOffset) {
                CubicKeyframe(3.0, duration: 0.28)
                CubicKeyframe(0.0, duration: 0.32)
            }
        }
    }

    @MainActor
    private func runLaunchSequence() async {
        if reduceMotion {
            isFadingOut = true
            withAnimation(.easeOut(duration: Self.reduceMotionDuration)) {
                isWordmarkInOverlay = false
                backdropOpacity = 0
                contentOpacity = 0
            }
            try? await Task.sleep(nanoseconds: UInt64(Self.reduceMotionDuration * 1_000_000_000))
            isDismissed = true
            return
        }

        animationTrigger = true
        try? await Task.sleep(nanoseconds: UInt64(Self.emblemConvergeDuration * 1_000_000_000))

        isFadingOut = true
        withAnimation(.spring(response: 0.34, dampingFraction: 0.90)) {
            isWordmarkInOverlay = false
            backdropOpacity = 0
            contentOpacity = 0
        }
        try? await Task.sleep(nanoseconds: UInt64(Self.crossfadeDuration * 1_000_000_000))
        isDismissed = true
    }
}
