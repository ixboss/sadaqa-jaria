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
    public static let commitDistanceFraction: CGFloat = 0.32
    public static let commitPredictedFraction: CGFloat = 0.45
    public static let maxRubberBandProgress: CGFloat = 0.08
    public static let maxFlapWidthRatio: CGFloat = 0.22
    public static let maxFlapWidthPt: CGFloat = 88.0
    public static let settleDuration: Double = 0.30
    public static let minCurlRadiusPt: CGFloat = 28.0
    public static let maxCurlRadiusPt: CGFloat = 46.0
    public static let foldOvershootRadiusFactor: CGFloat = 1.25
    public static let minDragDistancePt: CGFloat = 12.0
    public static let maxCurlSampleOffsetPt: CGFloat = 280.0

    /// Caps SwiftUI `layerEffect` `maxSampleOffset` so Metal allocates a bounded backing texture
    /// instead of a full-viewport padded render target.
    nonisolated public static func boundedSampleOffset(for viewSize: CGSize) -> CGSize {
        CGSize(
            width: min(max(viewSize.width, 0), maxCurlSampleOffsetPt),
            height: min(max(viewSize.height, 0), maxCurlSampleOffsetPt)
        )
    }

    private nonisolated static func smoothstep(_ edge0: CGFloat, _ edge1: CGFloat, _ x: CGFloat) -> CGFloat {
        guard edge1 > edge0 else { return x >= edge1 ? 1.0 : 0.0 }
        let t = min(max((x - edge0) / (edge1 - edge0), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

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

    /// Responsive cylindrical paper-curl radius scaled to the active Mushaf viewport width.
    nonisolated public static func curlRadius(forWidth containerWidth: CGFloat) -> CGFloat {
        let raw = max(containerWidth, 1) * 0.11
        return min(max(raw, minCurlRadiusPt), maxCurlRadiusPt)
    }

    /// Computes the 2D `(dragStart, dragCurrent)` endpoints passed to `MushafPageCurl.metal`
    /// so both forward (`0 -> W + overshoot`) and backward (`W + overshoot -> 0`) turns bend
    /// diagonally in 2D following the finger while settling cleanly with zero visual pop.
    nonisolated public static func curlEndpoints(
        progress: CGFloat,
        direction: V2MushafBookTurnDirection,
        viewSize: CGSize,
        dragStartY: CGFloat,
        dragDeltaY: CGFloat,
        curlRadius: CGFloat
    ) -> (dragStart: CGPoint, dragCurrent: CGPoint) {
        let w = max(viewSize.width, 1)
        let h = max(viewSize.height, 1)
        let r = min(max(curlRadius, 8), min(w, h) * 0.24)
        let maxFoldX = w + r * foldOvershootRadiusFactor
        let p = min(max(progress, 0), 1)
        let clampedStartY = min(max(dragStartY, 0), h)

        let foldX: CGFloat
        switch direction {
        case .forward:
            foldX = p * maxFoldX
        case .backward:
            foldX = (1.0 - p) * maxFoldX
        case .none:
            return (CGPoint(x: 0, y: clampedStartY), CGPoint(x: 0, y: clampedStartY))
        }

        let curY = min(max(clampedStartY + dragDeltaY, 0), h)
        let startY: CGFloat = (direction == .backward) ? (curY + dragDeltaY) : clampedStartY
        let start = CGPoint(x: 0, y: startY)
        let current = CGPoint(x: foldX, y: curY)
        return (start, current)
    }

    /// Deterministic Swift mirror of `MushafPageCurl.metal`'s 2D fold-normal clamp anchored to
    /// the RTL right spine (`x = viewSize.width`) so the right spine never detaches.
    nonisolated public static func clampedFoldDirection(
        dragStart: CGPoint,
        dragCurrent: CGPoint,
        viewSize: CGSize,
        curlRadius: CGFloat
    ) -> CGVector {
        let w = max(viewSize.width, 1)
        let h = max(viewSize.height, 1)
        let dx = dragCurrent.x - dragStart.x
        let dy = dragCurrent.y - dragStart.y
        let dragLen = hypot(dx, dy)
        guard dragLen >= 1.0, dx > 0.5 else {
            return CGVector(dx: 1.0, dy: 0.0)
        }
        let r = min(max(curlRadius, 8), min(w, h) * 0.24)
        let maxFoldX = w + r * foldOvershootRadiusFactor
        let foldX = min(max(dx, 0), maxFoldX)
        let foldY = min(max(dragCurrent.y, 0), h)
        let spineClearance = max(w - foldX, 0)
        let angleRamp = smoothstep(0.0, max(w * 0.18, 48.0), foldX)
        let spineRelease = smoothstep(0.0, max(w * 0.20, 56.0), spineClearance)
        let rawAngle = atan2(dy, foldX + r * 0.5)
        let dampedAngle = min(max(rawAngle * angleRamp * spineRelease, -0.78), 0.78)
        let dampedSlope = tan(dampedAngle)
        let maxNegSlope = min(1.05, spineClearance / max(h - foldY, 24.0))
        let maxPosSlope = min(1.05, spineClearance / max(foldY, 24.0))
        let slope = min(max(dampedSlope, -maxNegSlope), maxPosSlope)
        let norm = max(hypot(1.0, slope), 0.0001)
        return CGVector(dx: 1.0 / norm, dy: slope / norm)
    }
}

// MARK: - Interruptible Rapid-Flip State Machine (Zero Gesture Lockout)

public struct V2MushafBookTurnState: Equatable, Sendable {
    public private(set) var direction: V2MushafBookTurnDirection = .none
    public private(set) var basePage: Int
    public private(set) var targetPage: Int? = nil
    public private(set) var progress: CGFloat = 0
    public private(set) var dragStartY: CGFloat = 0
    public private(set) var dragDeltaY: CGFloat = 0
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
        dragDeltaY = 0
        isSettling = false
        settlingWillCommit = false
        return committed
    }

    /// Starts or updates an interactive 2D drag. Returns any previously settling page that
    /// was immediately committed when interrupted by this rapid follow-up gesture.
    @discardableResult
    public mutating func beginOrUpdateDrag(
        currentPage: Int,
        translationWidth dx: CGFloat,
        containerWidth: CGFloat,
        startY: CGFloat? = nil,
        translationHeight dy: CGFloat = 0,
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
            if let startY {
                dragStartY = startY
            }
        }

        dragDeltaY = dy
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
        dragDeltaY = 0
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
        dragDeltaY = 0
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
        dragDeltaY = 0
        isSettling = false
        settlingWillCommit = false
    }
}

// MARK: - 120fps Animatable Metal 2D Cylindrical Page-Curl Modifier

private struct V2MushafMetalCurlModifier: ViewModifier, Animatable {
    var progress: CGFloat
    var dragDeltaY: CGFloat
    let dragStartY: CGFloat
    let direction: V2MushafBookTurnDirection
    let viewSize: CGSize
    let curlRadius: CGFloat
    let backfaceColor: Color
    let spineShadowStrength: Double
    let isEnabled: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(progress, dragDeltaY) }
        set {
            progress = newValue.first
            dragDeltaY = newValue.second
        }
    }

    func body(content: Content) -> some View {
        let endpoints = V2MushafBookTurnMath.curlEndpoints(
            progress: progress,
            direction: direction,
            viewSize: viewSize,
            dragStartY: dragStartY,
            dragDeltaY: dragDeltaY,
            curlRadius: curlRadius
        )
        content.layerEffect(
            ShaderLibrary.mushafPageCurl(
                .float2(viewSize),
                .float2(endpoints.dragStart),
                .float2(endpoints.dragCurrent),
                .float(curlRadius),
                .color(backfaceColor),
                .float(spineShadowStrength)
            ),
            maxSampleOffset: V2MushafBookTurnMath.boundedSampleOffset(for: viewSize),
            isEnabled: isEnabled
        )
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
            let isCurlActive = turnState.isTurnActive && turnState.targetPage != nil
            let curlRadius = V2MushafBookTurnMath.curlRadius(forWidth: containerWidth)
            let spineShadowStrength = palette.isLightPaper ? 0.28 : 0.48

            let activeBasePage = turnState.isTurnActive ? turnState.basePage : viewModel.currentPage
            let topPage: Int = {
                guard isCurlActive, let target = turnState.targetPage else { return activeBasePage }
                return (turnState.direction == .forward) ? turnState.basePage : target
            }()
            let bottomPage: Int? = {
                guard isCurlActive, let target = turnState.targetPage else { return nil }
                return (turnState.direction == .forward) ? target : turnState.basePage
            }()
            let rubberOffset: CGFloat = (turnState.isTurnActive && turnState.targetPage == nil)
                ? (turnState.direction == .forward ? 1.0 : -1.0) * (turnState.progress * containerWidth * 0.35)
                : 0

            ZStack {
                palette.canvas

                // Bottom revealed live page (mounted only while turning; zero idle cost)
                if let bottomPage {
                    livePageCanvas(for: bottomPage)
                        .id("book-curl-bottom-\(bottomPage)")
                }

                // Stable top live page: single structural identity across idle/drag/settle;
                // Metal curl shader toggled cleanly via isEnabled (0 GPU shader cost when idle).
                livePageCanvas(for: topPage)
                    .id("book-curl-page-\(topPage)")
                    .offset(x: rubberOffset)
                    .modifier(
                        V2MushafMetalCurlModifier(
                            progress: turnState.progress,
                            dragDeltaY: turnState.dragDeltaY,
                            dragStartY: turnState.dragStartY,
                            direction: turnState.direction,
                            viewSize: geo.size,
                            curlRadius: curlRadius,
                            backfaceColor: backfaceColor,
                            spineShadowStrength: spineShadowStrength,
                            isEnabled: isCurlActive
                        )
                    )
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: V2MushafBookTurnMath.minDragDistancePt, coordinateSpace: .local)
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
            // Engage on horizontal or natural diagonal corner-lift drags; reject steep vertical drags.
            if ax >= 10 && ax >= ay * 0.65 {
                isHorizontalAxisLocked = true
            } else if ay >= 12 && ay > ax * 1.6 {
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
                containerWidth: containerWidth,
                startY: value.startLocation.y,
                translationHeight: value.translation.height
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
