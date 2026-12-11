// ============================================================================
// V2MushafBookPageTurnView.swift — Custom 120fps Interactive RTL Right-Spine
// Book-Page-Turn Engine ("تقليب ورقي"):
// - Single source of truth: renders the live `V2MushafPageCanvas` directly for
//   both current and neighbor pages (zero divergent CoreGraphics snapshots,
//   zero UIPageViewController(.pageCurl) double-compositing or gesture lockout).
// - True Arabic RTL right-spine physics:
//   * Forward (L->R swipe, N -> N+1): Page N peels from left edge rightward
//     toward the right spine, revealing live Page N+1 underneath.
//   * Backward (R->L swipe, N -> N-1): Live Page N-1 unfolds leftward out from
//     the right spine over Page N.
// - Opaque matte theme-matched backface flap (`V2MushafPageTurnMode.curlBackfaceHex`),
//   cylindrical paper highlight, dynamic cast fold shadow, right-spine gutter
//   shadow, and interruptible critically-damped spring physics (`bounce: 0`).
// ============================================================================

import Foundation
import SwiftUI

// MARK: - Direction & Deterministic Book-Turn Geometry Math

public enum V2MushafBookTurnDirection: Equatable, Sendable {
    case none
    /// RTL Left-to-Right swipe: advances `N -> N + 1` (fold sweeps `0 -> width` toward right spine).
    case forward
    /// RTL Right-to-Left swipe: retreats `N -> N - 1` (fold sweeps `width -> 0` away from right spine).
    case backward
}

public enum V2MushafBookTurnMath {
    public static let commitDistanceFraction: CGFloat = 0.24
    public static let commitPredictedFraction: CGFloat = 0.42
    public static let maxRubberBandProgress: CGFloat = 0.08
    public static let maxFlapWidthRatio: CGFloat = 0.22
    public static let maxFlapWidthPt: CGFloat = 88.0
    public static let settleDuration: Double = 0.30

    /// Maps horizontal drag delta (`dx`) into normalized `[0, 1]` turn progress,
    /// with gentle rubber-band resistance at Mushaf boundaries (Page 1 / Page 604).
    nonisolated public static func progress(
        forHorizontalTranslation dx: CGFloat,
        direction: V2MushafBookTurnDirection,
        containerWidth: CGFloat,
        hasTargetPage: Bool
    ) -> CGFloat {
        let safeW = max(containerWidth, 1)
        let raw: CGFloat
        switch direction {
        case .forward:
            raw = max(0, dx) / safeW
        case .backward:
            raw = max(0, -dx) / safeW
        case .none:
            return 0
        }
        guard hasTargetPage else {
            return min(maxRubberBandProgress, raw * 0.16)
        }
        return min(max(raw, 0), 1)
    }

    /// Horizontal fold-crease position `x` in `[0, containerWidth]` anchored to the Arabic right spine.
    nonisolated public static func foldX(
        progress: CGFloat,
        direction: V2MushafBookTurnDirection,
        containerWidth: CGFloat
    ) -> CGFloat {
        let p = min(max(progress, 0), 1)
        let safeW = max(containerWidth, 0)
        switch direction {
        case .forward:
            return safeW * p
        case .backward:
            return safeW * (1.0 - p)
        case .none:
            return 0
        }
    }

    /// Smooth sine-enveloped width of the curled-over matte backface flap (`0` at rest & completion).
    nonisolated public static func curlFlapWidth(progress: CGFloat, containerWidth: CGFloat) -> CGFloat {
        let p = min(max(progress, 0), 1)
        guard p > 0.001, p < 0.999, containerWidth > 0 else { return 0 }
        let envelope = sin(p * .pi)
        return min(containerWidth * maxFlapWidthRatio, maxFlapWidthPt) * envelope
    }

    /// Dynamic cast shadow opacity projected onto the underlying page just left of the fold crease.
    nonisolated public static func castShadowOpacity(progress: CGFloat, isLightPaper: Bool) -> Double {
        let p = min(max(progress, 0), 1)
        guard p > 0.001, p < 0.999 else { return 0 }
        let peak = isLightPaper ? 0.24 : 0.44
        return peak * Double(sin(p * .pi))
    }

    /// Subtle right-edge Arabic spine binding gutter shadow opacity during active page turn.
    nonisolated public static func spineShadowOpacity(progress: CGFloat, isLightPaper: Bool) -> Double {
        let p = min(max(progress, 0), 1)
        guard p > 0.001, p < 0.999 else { return 0 }
        let peak = isLightPaper ? 0.16 : 0.30
        return peak * Double(sin(p * .pi))
    }

    /// Commit decision combining drag distance and flick momentum (`predictedEndTranslation`).
    nonisolated public static func shouldCommit(
        progress: CGFloat,
        predictedEndProgress: CGFloat,
        hasTargetPage: Bool
    ) -> Bool {
        guard hasTargetPage else { return false }
        return progress >= commitDistanceFraction || predictedEndProgress >= commitPredictedFraction
    }

    /// RTL neighbor lookup: `.forward` -> `N + 1`, `.backward` -> `N - 1`.
    nonisolated public static func targetPage(
        from currentPage: Int,
        direction: V2MushafBookTurnDirection,
        minPage: Int = V2QPC1FontCache.minPage,
        maxPage: Int = V2QPC1FontCache.maxPage
    ) -> Int? {
        switch direction {
        case .forward:
            return V2MushafPageTurnMode.rtlBeforePage(from: currentPage, minPage: minPage, maxPage: maxPage)
        case .backward:
            return V2MushafPageTurnMode.rtlAfterPage(from: currentPage, minPage: minPage, maxPage: maxPage)
        case .none:
            return nil
        }
    }
}

// MARK: - Interruptible Rapid-Flip State Machine (Zero Gesture Lockout)

public struct V2MushafBookTurnState: Equatable, Sendable {
    public private(set) var direction: V2MushafBookTurnDirection = .none
    public private(set) var basePage: Int
    public private(set) var targetPage: Int? = nil
    public private(set) var progress: CGFloat = 0
    public private(set) var isSettling: Bool = false
    public private(set) var settlingWillCommit: Bool = false
    public private(set) var animationToken: UInt64 = 0

    public init(initialPage: Int) {
        self.basePage = V2QPC1FontCache.clampedPage(initialPage)
    }

    public var isTurnActive: Bool { direction != .none }

    /// Immediately resolves any in-flight settle animation so a rapid follow-up drag
    /// never blocks or drops a page turn.
    @discardableResult
    public mutating func interruptIfSettling() -> Int? {
        guard isSettling else { return nil }
        animationToken &+= 1
        let committed = settlingWillCommit ? targetPage : nil
        if let committed {
            basePage = committed
        }
        direction = .none
        targetPage = nil
        progress = 0
        isSettling = false
        settlingWillCommit = false
        return committed
    }

    /// Starts or updates an interactive drag. Returns any previously settling page that
    /// was immediately committed when interrupted by this rapid follow-up gesture.
    @discardableResult
    public mutating func beginOrUpdateDrag(
        currentPage: Int,
        translationWidth dx: CGFloat,
        containerWidth: CGFloat,
        minPage: Int = V2QPC1FontCache.minPage,
        maxPage: Int = V2QPC1FontCache.maxPage
    ) -> Int? {
        let interruptedCommit = interruptIfSettling()
        let effectiveCurrent = interruptedCommit ?? V2QPC1FontCache.clampedPage(currentPage)

        if direction == .none {
            guard abs(dx) >= 2 else { return interruptedCommit }
            direction = dx > 0 ? .forward : .backward
            basePage = effectiveCurrent
            targetPage = V2MushafBookTurnMath.targetPage(
                from: effectiveCurrent,
                direction: direction,
                minPage: minPage,
                maxPage: maxPage
            )
        }

        progress = V2MushafBookTurnMath.progress(
            forHorizontalTranslation: dx,
            direction: direction,
            containerWidth: containerWidth,
            hasTargetPage: targetPage != nil
        )
        return interruptedCommit
    }

    /// Ends the interactive drag and transitions into a critically-damped settle animation.
    public mutating func endDrag(
        predictedTranslationWidth predictedDx: CGFloat,
        containerWidth: CGFloat
    ) -> (shouldCommit: Bool, targetProgress: CGFloat, token: UInt64) {
        guard direction != .none else { return (false, 0, animationToken) }
        let predictedProgress = V2MushafBookTurnMath.progress(
            forHorizontalTranslation: predictedDx,
            direction: direction,
            containerWidth: containerWidth,
            hasTargetPage: targetPage != nil
        )
        let commit = V2MushafBookTurnMath.shouldCommit(
            progress: progress,
            predictedEndProgress: predictedProgress,
            hasTargetPage: targetPage != nil
        )
        isSettling = true
        settlingWillCommit = commit
        animationToken &+= 1
        let targetP: CGFloat = commit ? 1.0 : 0.0
        progress = targetP
        return (commit, targetP, animationToken)
    }

    /// Completes the settle animation if its token is still current.
    @discardableResult
    public mutating func completeSettle(token: UInt64) -> Int? {
        guard token == animationToken, isSettling else { return nil }
        let committed = settlingWillCommit ? targetPage : nil
        if let committed {
            basePage = committed
        }
        direction = .none
        targetPage = nil
        progress = 0
        isSettling = false
        settlingWillCommit = false
        return committed
    }

    /// Syncs state when the page changes externally (e.g., scrubber, search, undo-jump).
    public mutating func reset(to page: Int) {
        animationToken &+= 1
        basePage = V2QPC1FontCache.clampedPage(page)
        direction = .none
        targetPage = nil
        progress = 0
        isSettling = false
        settlingWillCommit = false
    }
}

// MARK: - 120fps Animatable Right-Spine Clip Shape & Backface Lighting Overlay

private struct V2MushafCurlRightClipShape: Shape {
    var progress: CGFloat
    let direction: V2MushafBookTurnDirection

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard direction != .none else { return Path(rect) }
        let x = V2MushafBookTurnMath.foldX(progress: progress, direction: direction, containerWidth: rect.width)
        let clampedX = min(max(x, 0), rect.width)
        return Path(CGRect(x: clampedX, y: 0, width: max(0, rect.width - clampedX), height: rect.height))
    }
}

private struct V2MushafCurlLightingOverlay: View, Animatable {
    var progress: CGFloat
    let direction: V2MushafBookTurnDirection
    let backfaceColor: Color
    let borderColor: Color
    let isLightPaper: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let foldX = V2MushafBookTurnMath.foldX(progress: progress, direction: direction, containerWidth: w)
            let flapW = V2MushafBookTurnMath.curlFlapWidth(progress: progress, containerWidth: w)
            let castOpacity = V2MushafBookTurnMath.castShadowOpacity(progress: progress, isLightPaper: isLightPaper)
            let spineOpacity = V2MushafBookTurnMath.spineShadowOpacity(progress: progress, isLightPaper: isLightPaper)

            if direction != .none && flapW > 0.5 && w > 1 && h > 1 {
                let visibleFlapW = min(flapW, max(0, w - foldX))
                let castShadowW = min(max(flapW * 0.72, 18), max(0, foldX))
                let innerShadowW = min(14.0, max(0, w - (foldX + visibleFlapW)))

                ZStack(alignment: .topLeading) {
                    // 1. Cast shadow projected leftward onto the revealed underlying page
                    if castShadowW > 0.5 {
                        LinearGradient(
                            colors: [.clear, Color.black.opacity(castOpacity * 0.35), Color.black.opacity(castOpacity)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: castShadowW, height: h)
                        .offset(x: foldX - castShadowW, y: 0)
                    }

                    // 2. Opaque matte theme-matched curled backface flap with cylindrical paper lighting
                    if visibleFlapW > 0.5 {
                        ZStack {
                            backfaceColor
                            LinearGradient(
                                stops: [
                                    .init(color: Color.black.opacity(isLightPaper ? 0.14 : 0.34), location: 0.0),
                                    .init(color: Color.white.opacity(isLightPaper ? 0.24 : 0.08), location: 0.26),
                                    .init(color: Color.clear, location: 0.62),
                                    .init(color: Color.black.opacity(isLightPaper ? 0.18 : 0.38), location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            HStack(spacing: 0) {
                                Rectangle()
                                    .fill(borderColor.opacity(0.65))
                                    .frame(width: 0.75)
                                Spacer(minLength: 0)
                                Rectangle()
                                    .fill(borderColor.opacity(0.5))
                                    .frame(width: 0.75)
                            }
                        }
                        .frame(width: visibleFlapW, height: h)
                        .offset(x: foldX, y: 0)
                    }

                    // 3. Soft inner crease shadow cast onto the flat remaining portion of the top page
                    if innerShadowW > 0.5 {
                        LinearGradient(
                            colors: [Color.black.opacity(castOpacity * 0.55), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: innerShadowW, height: h)
                        .offset(x: foldX + visibleFlapW, y: 0)
                    }

                    // 4. Arabic right-spine binding gutter shadow along the right edge
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(spineOpacity)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 18, height: h)
                    .offset(x: max(0, w - 18), y: 0)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Live Custom 120fps RTL Book-Page-Turn View

public struct V2MushafBookPageTurnView: View {
    @ObservedObject private var viewModel: V2MushafViewModel
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onToggleCleanMode: () -> Void
    private let onSelectAyah: (V2MushafAyah) -> Void
    private let onLongPressSpine: () -> Void

    @State private var turnState: V2MushafBookTurnState
    @State private var isHorizontalAxisLocked: Bool = false
    @State private var isAxisRejected: Bool = false

    public init(
        viewModel: V2MushafViewModel,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onToggleCleanMode: @escaping () -> Void,
        onSelectAyah: @escaping (V2MushafAyah) -> Void,
        onLongPressSpine: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onToggleCleanMode = onToggleCleanMode
        self.onSelectAyah = onSelectAyah
        self.onLongPressSpine = onLongPressSpine
        self._turnState = State(initialValue: V2MushafBookTurnState(initialPage: viewModel.currentPage))
    }

    private var backfaceColor: Color {
        let hex = V2MushafPageTurnMode.curlBackfaceHex(for: palette)
        if let rgb = AtharTheme.rgbComponents(hex: hex) {
            return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
        }
        return palette.surface
    }

    public var body: some View {
        GeometryReader { geo in
            let containerWidth = max(geo.size.width, 1)

            ZStack {
                palette.canvas

                if turnState.isTurnActive, let targetPage = turnState.targetPage {
                    let topPage = (turnState.direction == .forward) ? turnState.basePage : targetPage
                    let bottomPage = (turnState.direction == .forward) ? targetPage : turnState.basePage

                    // Bottom revealed live page (never blurred, never a divergent snapshot)
                    livePageCanvas(for: bottomPage)
                        .id("book-curl-page-\(bottomPage)")

                    // Top live page clipped cleanly along the moving RTL right-spine fold line
                    livePageCanvas(for: topPage)
                        .id("book-curl-page-\(topPage)")
                        .clipShape(V2MushafCurlRightClipShape(progress: turnState.progress, direction: turnState.direction))

                    // Opaque matte backface flap + realistic fold/cast/spine shadows
                    V2MushafCurlLightingOverlay(
                        progress: turnState.progress,
                        direction: turnState.direction,
                        backfaceColor: backfaceColor,
                        borderColor: palette.border,
                        isLightPaper: palette.isLightPaper
                    )
                } else if turnState.isTurnActive {
                    // Boundary rubber-band feedback on Page 1 (R->L) or Page 604 (L->R)
                    let rubberOffset = (turnState.direction == .forward ? 1.0 : -1.0) * (turnState.progress * containerWidth * 0.35)
                    livePageCanvas(for: turnState.basePage)
                        .id("book-curl-page-\(turnState.basePage)")
                        .offset(x: rubberOffset)
                } else {
                    livePageCanvas(for: viewModel.currentPage)
                        .id("book-curl-page-\(viewModel.currentPage)")
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 10, coordinateSpace: .local)
                    .onChanged { value in
                        handleDragChanged(value, containerWidth: containerWidth)
                    }
                    .onEnded { value in
                        handleDragEnded(value, containerWidth: containerWidth)
                    }
            )
        }
        .onAppear {
            turnState.reset(to: viewModel.currentPage)
            prefetchAdjacent(around: viewModel.currentPage)
        }
        .onChange(of: viewModel.currentPage) { _, newPage in
            if !turnState.isTurnActive {
                turnState.reset(to: newPage)
                prefetchAdjacent(around: newPage)
            }
        }
    }

    private func livePageCanvas(for page: Int) -> some View {
        let clamped = V2QPC1FontCache.clampedPage(page)
        let inWindow = abs(clamped - viewModel.currentPage) <= viewModel.fontCache.prefetchRadius
        return V2MushafPageCanvas(
            viewModel: viewModel,
            pageData: viewModel.pageData(for: clamped),
            palette: palette,
            useArabicIndicDigits: useArabicIndicDigits,
            isActiveOrPrefetchWindow: inWindow,
            onToggleCleanMode: onToggleCleanMode,
            onSelectAyah: onSelectAyah,
            onLongPressSpine: onLongPressSpine
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
    }

    private func handleDragChanged(_ value: DragGesture.Value, containerWidth: CGFloat) {
        if !isHorizontalAxisLocked && !isAxisRejected {
            let ax = abs(value.translation.width)
            let ay = abs(value.translation.height)
            if ax >= 10 && ax > ay * 1.15 {
                isHorizontalAxisLocked = true
            } else if ay >= 10 && ay >= ax {
                isAxisRejected = true
                return
            } else {
                return
            }
        }
        guard !isAxisRejected else { return }

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            if let interruptedCommit = turnState.beginOrUpdateDrag(
                currentPage: viewModel.currentPage,
                translationWidth: value.translation.width,
                containerWidth: containerWidth
            ) {
                if viewModel.currentPage != interruptedCommit {
                    viewModel.goToPage(interruptedCommit)
                }
                prefetchAdjacent(around: interruptedCommit)
            }
        }
    }

    private func handleDragEnded(_ value: DragGesture.Value, containerWidth: CGFloat) {
        let wasRejected = isAxisRejected
        isHorizontalAxisLocked = false
        isAxisRejected = false
        guard !wasRejected, turnState.isTurnActive else { return }

        let expectedToken = turnState.animationToken &+ 1
        withAnimation(.spring(duration: V2MushafBookTurnMath.settleDuration, bounce: 0.0), completionCriteria: .logicallyComplete) {
            _ = turnState.endDrag(
                predictedTranslationWidth: value.predictedEndTranslation.width,
                containerWidth: containerWidth
            )
        } completion: {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                if let committedPage = turnState.completeSettle(token: expectedToken) {
                    if viewModel.currentPage != committedPage {
                        viewModel.goToPage(committedPage)
                    }
                    prefetchAdjacent(around: committedPage)
                }
            }
        }
    }

    private func prefetchAdjacent(around page: Int) {
        let center = V2QPC1FontCache.clampedPage(page)
        viewModel.fontCache.prefetchAsync(around: center)
        viewModel.prefetchAdjacentPagesAsync(around: center)
    }
}
