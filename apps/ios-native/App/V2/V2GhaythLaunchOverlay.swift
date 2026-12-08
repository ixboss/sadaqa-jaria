// ============================================================================
// V2GhaythLaunchOverlay.swift — Wave 2.10 Unified Rub-el-Hizb V2MathabEmblem
// + Zero-Flight 0.78s Phase-Locked Atmospheric Cold-Launch Reveal:
// - Fresh install (Onboarding active): skipped completely so Onboarding 1/4
//   opens directly with zero center-pop jump.
// - Opaque #0C1813 veil renders BEHIND V2MathabEmblem + "مَثَاب" inside a
//   ZStack (never .overlay() on top) so Today's mint card never ghosts through.
// - 0% -> 40% (0.31s): veil holds 1.0; identity settles in place
//   (scale 1.02 -> 1.00, blur 2 -> 0, opacity 1.0, y = 0).
// - 40% -> 65% (0.20s): identity dissolves cleanly in place
//   (opacity 1.0 -> 0.0, y 0 -> -8pt, scale 1.00 -> 0.99) while veil 1.0 -> 0.85.
// - 65% -> 100% (0.27s): veil clears (0.85 -> 0.0, allowsHitTesting(false))
//   revealing Today smoothly beneath it, then removes overlay from hierarchy.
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
    var veilOpacity: Double = 1.0
    var identityOpacity: Double = 1.0
    var identityScale: CGFloat = 1.02
    var identityBlur: CGFloat = 2.0
    var identityOffsetY: CGFloat = 0.0
}

/// Cold-launch 0.78s Zero-Flight phase-locked KeyframeAnimator reveal mounted above V2AppRootView.
public struct V2GhaythLaunchOverlay: View {
    nonisolated public static let totalDuration: TimeInterval = 0.78
    nonisolated public static let reduceMotionDuration: TimeInterval = 0.18
    nonisolated public static let settleDuration: TimeInterval = 0.31
    nonisolated public static let identityDissolveDuration: TimeInterval = 0.20
    nonisolated public static let veilClearDuration: TimeInterval = 0.27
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
    @State private var reduceMotionOpacity: Double = 1.0
    @State private var isVeilClearing = false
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
            Group {
                if reduceMotion {
                    ZStack {
                        backdropColor.ignoresSafeArea()
                        identityStack
                    }
                    .opacity(reduceMotionOpacity)
                } else {
                    zeroFlightRevealContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(!isVeilClearing)
            .task { await runLaunchSequence() }
        }
    }

    private var identityStack: some View {
        VStack(spacing: 14) {
            V2MathabEmblem(isDark: effectiveColorScheme == .dark)
                .frame(width: 96, height: 96)
            Text(brandWordmark)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(palette.primaryInk)
                .lineLimit(1)
        }
    }

    private var zeroFlightRevealContent: some View {
        KeyframeAnimator(initialValue: MathabLaunchKeyframeValues(), trigger: animationTrigger) { values in
            ZStack {
                backdropColor
                    .ignoresSafeArea()
                    .opacity(values.veilOpacity)

                identityStack
                    .scaleEffect(values.identityScale)
                    .blur(radius: values.identityBlur)
                    .offset(y: values.identityOffsetY)
                    .opacity(values.identityOpacity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } keyframes: { _ in
            KeyframeTrack(\.veilOpacity) {
                LinearKeyframe(1.0, duration: Self.settleDuration)
                CubicKeyframe(0.85, duration: Self.identityDissolveDuration)
                CubicKeyframe(0.0, duration: Self.veilClearDuration)
            }
            KeyframeTrack(\.identityOpacity) {
                LinearKeyframe(1.0, duration: Self.settleDuration)
                CubicKeyframe(0.0, duration: Self.identityDissolveDuration)
                LinearKeyframe(0.0, duration: Self.veilClearDuration)
            }
            KeyframeTrack(\.identityScale) {
                CubicKeyframe(1.00, duration: Self.settleDuration)
                CubicKeyframe(0.99, duration: Self.identityDissolveDuration)
                LinearKeyframe(0.99, duration: Self.veilClearDuration)
            }
            KeyframeTrack(\.identityBlur) {
                CubicKeyframe(0.0, duration: Self.settleDuration)
                LinearKeyframe(0.0, duration: Self.identityDissolveDuration + Self.veilClearDuration)
            }
            KeyframeTrack(\.identityOffsetY) {
                LinearKeyframe(0.0, duration: Self.settleDuration)
                CubicKeyframe(-8.0, duration: Self.identityDissolveDuration)
                LinearKeyframe(-8.0, duration: Self.veilClearDuration)
            }
        }
    }

    @MainActor
    private func runLaunchSequence() async {
        if reduceMotion {
            isVeilClearing = true
            withAnimation(.easeOut(duration: Self.reduceMotionDuration)) {
                isWordmarkInOverlay = false
                reduceMotionOpacity = 0.0
            }
            try? await Task.sleep(nanoseconds: UInt64(Self.reduceMotionDuration * 1_000_000_000))
            isDismissed = true
            return
        }

        // Phase 1 & 2 (0.00s -> 0.51s): Identity settles in place, then dissolves while veil holds >= 0.85.
        animationTrigger = true
        let identityDoneSeconds = Self.settleDuration + Self.identityDissolveDuration
        try? await Task.sleep(nanoseconds: UInt64(identityDoneSeconds * 1_000_000_000))

        // Phase 3 (0.51s -> 0.78s): Veil clears smoothly with hit-testing disabled, revealing Today beneath.
        isWordmarkInOverlay = false
        isVeilClearing = true
        try? await Task.sleep(nanoseconds: UInt64(Self.veilClearDuration * 1_000_000_000))
        isDismissed = true
    }
}
