// ============================================================================
// V2GhaythLaunchOverlay.swift — Wave 2.9 Unified Rub-el-Hizb V2MathabEmblem
// + Organic 0.95s Curved Launch-to-Header Glide Choreography:
// - Fresh install (Onboarding active): skipped completely so Onboarding 1/4
//   opens directly with zero center-pop jump.
// - Returning cold launch (0.00s -> 0.42s): V2MathabEmblem + "مَثَاب" unblur
//   (8pt -> 0pt) and breathe softly in center (scale 0.92 -> 1.0, opacity 0 -> 1).
// - Header glide (0.42s -> 0.95s): "مَثَاب" glides along a gentle curved arc
//   up-right toward Today's header slot (.spring(response: 0.48, dampingFraction: 0.90),
//   scale 1.28 -> 1.0) while emblem + #0C1813 backdrop dissolve cleanly (1 -> 0).
// - Respects @Environment(\.accessibilityReduceMotion): 0.18s opacity-only.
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
    var frameAX: CGFloat = -14
    var frameAY: CGFloat = -10
    var frameBX: CGFloat = 14
    var frameBY: CGFloat = 10
    var rotationA: Double = -12
    var rotationB: Double = 12
    var scale: CGFloat = 0.92
    var opacity: Double = 0.0
    var blur: CGFloat = 8.0
    var coreScale: CGFloat = 0.80
    var coreOpacity: Double = 0.0
}

private struct MathabWordmarkGlideModifier: ViewModifier, Animatable {
    var progress: CGFloat
    let targetOffset: CGSize
    let arcLift: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let t = progress
        let inv = 1.0 - t
        let ctrlX = targetOffset.width * 0.32
        let ctrlY = targetOffset.height * 0.72 - arcLift
        let x = 2.0 * inv * t * ctrlX + t * t * targetOffset.width
        let y = 2.0 * inv * t * ctrlY + t * t * targetOffset.height
        let scale = 1.28 - (0.28 * t)
        content
            .scaleEffect(scale)
            .offset(x: x, y: y)
    }
}

/// Cold-launch 0.95s organic curved KeyframeAnimator + header-glide reveal mounted above V2AppRootView.
public struct V2GhaythLaunchOverlay: View {
    nonisolated public static let totalDuration: TimeInterval = 0.95
    nonisolated public static let reduceMotionDuration: TimeInterval = 0.18
    nonisolated public static let emblemConvergeDuration: TimeInterval = 0.42
    nonisolated public static let crossfadeDuration: TimeInterval = 0.53
    nonisolated public static let heroWordmarkID: String = "mathab.launch.wordmark"

    /// Fresh installs skip the standalone launch overlay so Onboarding 1/4 opens directly.
    nonisolated public static func shouldPresent(isOnboardingActive: Bool) -> Bool {
        !isOnboardingActive
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(V2ThemePreference.storageKey) private var themeRaw: String = V2ThemePreference.system.rawValue
    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode

    private let heroNamespace: Namespace.ID?
    @Binding private var isWordmarkInOverlay: Bool

    @State private var animationTrigger = false
    @State private var backdropOpacity: Double = 1
    @State private var emblemDissolveOpacity: Double = 1
    @State private var wordmarkOpacity: Double = 1
    @State private var glideProgress: CGFloat = 0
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
    private var language: V2AppLanguagePreference { V2AppLanguagePreference(rawValue: appLanguageCode) ?? .arabic }
    private var brandWordmark: String { V2L10n.text(.brandName, language: language) }
    private var backdropColor: Color { effectiveColorScheme == .dark ? AtharTheme.color(hex: "#0C1813") : palette.canvas }

    public var body: some View {
        if !isDismissed {
            GeometryReader { geo in
                ZStack {
                    backdropColor
                        .ignoresSafeArea()
                        .opacity(backdropOpacity)

                    if reduceMotion {
                        VStack(spacing: 14) {
                            V2MathabEmblem(isDark: effectiveColorScheme == .dark)
                                .frame(width: 96, height: 96)
                            Text(brandWordmark)
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(palette.primaryInk)
                                .lineLimit(1)
                        }
                        .opacity(wordmarkOpacity)
                    } else {
                        curvedRevealContent(in: geo)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .allowsHitTesting(!isFadingOut)
            .task { await runLaunchSequence() }
        }
    }

    private func curvedRevealContent(in geo: GeometryProxy) -> some View {
        let isRTL = language == .arabic
        let headerX = (isRTL ? 1.0 : -1.0) * max(40, geo.size.width * 0.5 - 64)
        let headerY = -(max(120, geo.size.height * 0.5 - 82))

        return KeyframeAnimator(initialValue: MathabLaunchKeyframeValues(), trigger: animationTrigger) { values in
            ZStack {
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
                .offset(y: -26)
                .opacity(emblemDissolveOpacity)

                Text(brandWordmark)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                    .scaleEffect(values.scale)
                    .blur(radius: values.blur)
                    .opacity(values.opacity * wordmarkOpacity)
                    .offset(y: 44)
                    .modifier(MathabWordmarkGlideModifier(
                        progress: glideProgress,
                        targetOffset: CGSize(width: headerX, height: headerY - 44),
                        arcLift: 28
                    ))
            }
        } keyframes: { _ in
            KeyframeTrack(\.frameAX) {
                CubicKeyframe(-4, duration: 0.24)
                CubicKeyframe(0, duration: 0.18)
            }
            KeyframeTrack(\.frameAY) {
                CubicKeyframe(3, duration: 0.24)
                CubicKeyframe(0, duration: 0.18)
            }
            KeyframeTrack(\.frameBX) {
                CubicKeyframe(4, duration: 0.24)
                CubicKeyframe(0, duration: 0.18)
            }
            KeyframeTrack(\.frameBY) {
                CubicKeyframe(-3, duration: 0.24)
                CubicKeyframe(0, duration: 0.18)
            }
            KeyframeTrack(\.rotationA) {
                CubicKeyframe(-2, duration: 0.24)
                CubicKeyframe(0, duration: 0.18)
            }
            KeyframeTrack(\.rotationB) {
                CubicKeyframe(2, duration: 0.24)
                CubicKeyframe(0, duration: 0.18)
            }
            KeyframeTrack(\.scale) {
                CubicKeyframe(0.98, duration: 0.24)
                CubicKeyframe(1.0, duration: 0.18)
            }
            KeyframeTrack(\.opacity) {
                CubicKeyframe(0.82, duration: 0.20)
                CubicKeyframe(1.0, duration: 0.22)
            }
            KeyframeTrack(\.blur) {
                CubicKeyframe(1.5, duration: 0.24)
                CubicKeyframe(0.0, duration: 0.18)
            }
            KeyframeTrack(\.coreScale) {
                CubicKeyframe(0.96, duration: 0.24)
                CubicKeyframe(1.0, duration: 0.18)
            }
            KeyframeTrack(\.coreOpacity) {
                CubicKeyframe(0.75, duration: 0.20)
                CubicKeyframe(1.0, duration: 0.22)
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
                wordmarkOpacity = 0
            }
            try? await Task.sleep(nanoseconds: UInt64(Self.reduceMotionDuration * 1_000_000_000))
            isDismissed = true
            return
        }

        // Phase 1 (0.00s -> 0.42s): Unblur & breathe softly in center
        animationTrigger = true
        try? await Task.sleep(nanoseconds: UInt64(Self.emblemConvergeDuration * 1_000_000_000))

        // Phase 2 (0.42s -> 0.95s): Glide title along curved arc up-right while emblem + backdrop dissolve
        isFadingOut = true
        withAnimation(.spring(response: 0.48, dampingFraction: 0.90)) {
            glideProgress = 1.0
            emblemDissolveOpacity = 0
            backdropOpacity = 0
        }
        try? await Task.sleep(nanoseconds: 360_000_000)

        withAnimation(.easeOut(duration: 0.17)) {
            isWordmarkInOverlay = false
            wordmarkOpacity = 0
        }
        try? await Task.sleep(nanoseconds: 170_000_000)
        isDismissed = true
    }
}
