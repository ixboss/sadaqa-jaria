// ============================================================================
// V2MushafScrubberView.swift — Zero-Lag RTL Mushaf Page Scrubber (Pages 1...604)
// - 3pt emerald rail + 14pt gold thumb inside 48pt hit target.
// - Authentic Arabic RTL mapping: right endpoint = page 1, left = page 604.
// - 40pt Fine Mode: lifting finger >=40pt above rail anchors current page/X
//   and moves 1 page per 8pt horizontal travel; re-anchors cleanly on exit.
// - Local `previewPage` only during drag (ZERO Mushaf canvas re-renders);
//   commits ONCE in `.onEnded` with `.sensoryFeedback(.selection, trigger:)`.
// ============================================================================

import SwiftUI

public enum V2MushafScrubberMath {
    public static let minPage: Int = 1
    public static let maxPage: Int = 604
    public static let fineModeLiftThreshold: CGFloat = 40.0
    public static let fineModePointsPerPage: CGFloat = 8.0

    public static func clampedPage(_ page: Int) -> Int {
        min(max(page, minPage), maxPage)
    }

    /// RTL Mushaf mapping: physical right (`x = width`, `t = 1`) -> page 1; physical left (`x = 0`, `t = 0`) -> page 604.
    public static func rtlPage(forX x: CGFloat, width: CGFloat) -> Int {
        guard width > 0 else { return minPage }
        let t = min(max(Double(x / width), 0.0), 1.0)
        return clampedPage(1 + Int(((1.0 - t) * 603.0).rounded()))
    }

    public static func rtlX(forPage page: Int, width: CGFloat) -> CGFloat {
        guard width > 0 else { return 0 }
        let fractionFromRight = Double(clampedPage(page) - 1) / 603.0
        return width * CGFloat(1.0 - fractionFromRight)
    }

    /// Fine Mode: 1 page per 8pt horizontal travel (dragging left increases page in RTL).
    public static func fineModePage(anchorPage: Int, anchorX: CGFloat, currentX: CGFloat) -> Int {
        let deltaPages = Int((Double(anchorX - currentX) / Double(fineModePointsPerPage)).rounded())
        return clampedPage(anchorPage + deltaPages)
    }

    public static func clampedBubbleCenterX(thumbX: CGFloat, railWidth: CGFloat, bubbleWidth: CGFloat) -> CGFloat {
        let half = bubbleWidth * 0.5
        guard railWidth > bubbleWidth else { return railWidth * 0.5 }
        return min(max(thumbX, half), railWidth - half)
    }

    public static func shortSurahName(forPage page: Int, isArabic: Bool) -> String {
        let surah = V2MushafCatalog.surah(forPage: clampedPage(page))
        guard isArabic else { return surah.nameEn }
        let prefix = "سُورَةُ "
        if surah.nameAr.hasPrefix(prefix) {
            return String(surah.nameAr.dropFirst(prefix.count))
        }
        return surah.nameAr
    }

    /// Selection haptics during drag fire ONLY when crossing a Juz boundary (never per-page spam).
    public static func shouldFireJuzSelectionHaptic(previousPage: Int?, newPage: Int) -> Bool {
        guard let prev = previousPage else { return false }
        return V2MushafCatalog.juz(forPage: prev) != V2MushafCatalog.juz(forPage: newPage)
    }
}

public struct V2MushafScrubberView: View {
    private let currentPage: Int
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onCommitPage: (Int) -> Void

    @State private var previewPage: Int? = nil
    @State private var isDragging: Bool = false
    @State private var isFineMode: Bool = false
    @State private var fineAnchorPage: Int = 1
    @State private var fineAnchorX: CGFloat = 0
    @State private var coarseOffsetX: CGFloat = 0
    @State private var juzHapticTrigger: Int = 0
    @State private var commitTrigger: Int = 0

    private let thumbDiameter: CGFloat = 14
    private let railHeight: CGFloat = 3
    private let estimatedBubbleWidth: CGFloat = 148

    @MainActor
    public init(
        currentPage: Int,
        l10n: V2L10n,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onCommitPage: @escaping (Int) -> Void
    ) {
        self.currentPage = V2MushafScrubberMath.clampedPage(currentPage)
        self.l10n = l10n
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onCommitPage = onCommitPage
    }

    private var activeDisplayPage: Int {
        previewPage ?? currentPage
    }

    private func previewCapsuleText(for page: Int) -> String {
        let surahName = V2MushafScrubberMath.shortSurahName(forPage: page, isArabic: l10n.isArabic)
        let pagePart = l10n.isArabic ? "ص \(page)" : "p. \(page)"
        let base = "\(surahName) · \(pagePart)"
        let formatted = DigitFormatter.format(base, useArabicIndic: useArabicIndicDigits)
        if isFineMode {
            return l10n.isArabic ? "دقيق · \(formatted)" : "Fine · \(formatted)"
        }
        return formatted
    }

    public var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let railCenterY = geo.size.height * 0.5
            let rawThumbX = V2MushafScrubberMath.rtlX(forPage: activeDisplayPage, width: width)
            let halfThumb = thumbDiameter * 0.5
            let thumbX = min(max(rawThumbX, halfThumb), max(halfThumb, width - halfThumb))
            let activeFillWidth = max(0, width - thumbX)
            let bubbleCenterX = V2MushafScrubberMath.clampedBubbleCenterX(
                thumbX: thumbX,
                railWidth: width,
                bubbleWidth: estimatedBubbleWidth
            )

            ZStack(alignment: .leading) {
                // Full-width base rail (3pt)
                Capsule()
                    .fill(palette.border)
                    .frame(width: width, height: railHeight)
                    .position(x: width * 0.5, y: railCenterY)

                // Emerald progress fill from physical RIGHT (page 1) leftward to thumb
                Capsule()
                    .fill(palette.emeraldAccent)
                    .frame(width: activeFillWidth, height: railHeight)
                    .position(x: thumbX + (activeFillWidth * 0.5), y: railCenterY)

                // 14pt gold thumb
                Circle()
                    .fill(palette.goldAccent)
                    .frame(width: thumbDiameter, height: thumbDiameter)
                    .overlay(
                        Circle()
                            .strokeBorder(AtharTheme.color(hex: AtharTheme.Hex.darkCanvas), lineWidth: 1.5)
                    )
                    .position(x: thumbX, y: railCenterY)

                // Floating #13241C preview capsule 10pt above thumb (zero animation, clamped)
                if isDragging {
                    Text(previewCapsuleText(for: activeDisplayPage))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AtharTheme.color(hex: AtharTheme.Hex.darkPrimaryInk))
                        .atharMonospacedDigits()
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            AtharTheme.color(hex: AtharTheme.Hex.darkSurface),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isFineMode ? palette.emeraldAccent : palette.goldAccent.opacity(0.65),
                                    lineWidth: 1
                                )
                        )
                        .fixedSize()
                        .position(x: bubbleCenterX, y: railCenterY - halfThumb - 10 - 15)
                        .allowsHitTesting(false)
                        .transaction { $0.animation = nil }
                }
            }
            .frame(width: width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        if !isDragging {
                            isDragging = true
                            isFineMode = false
                            coarseOffsetX = 0
                        }
                        let liftAboveRail = railCenterY - value.location.y
                        if !isFineMode && liftAboveRail >= V2MushafScrubberMath.fineModeLiftThreshold {
                            isFineMode = true
                            fineAnchorPage = previewPage ?? currentPage
                            fineAnchorX = value.location.x
                        } else if isFineMode && liftAboveRail < V2MushafScrubberMath.fineModeLiftThreshold {
                            isFineMode = false
                            let anchoredPage = previewPage ?? currentPage
                            coarseOffsetX = value.location.x - V2MushafScrubberMath.rtlX(forPage: anchoredPage, width: width)
                        }

                        let previousPreview = previewPage ?? currentPage
                        let nextPreview: Int
                        if isFineMode {
                            nextPreview = V2MushafScrubberMath.fineModePage(
                                anchorPage: fineAnchorPage,
                                anchorX: fineAnchorX,
                                currentX: value.location.x
                            )
                        } else {
                            nextPreview = V2MushafScrubberMath.rtlPage(
                                forX: value.location.x - coarseOffsetX,
                                width: width
                            )
                        }
                        if V2MushafScrubberMath.shouldFireJuzSelectionHaptic(previousPage: previousPreview, newPage: nextPreview) {
                            juzHapticTrigger += 1
                        }
                        previewPage = nextPreview
                    }
                    .onEnded { _ in
                        let finalPage = previewPage ?? currentPage
                        isDragging = false
                        isFineMode = false
                        coarseOffsetX = 0
                        previewPage = nil
                        if finalPage != currentPage {
                            commitTrigger += 1
                            onCommitPage(finalPage)
                        }
                    }
            )
        }
        .frame(height: 48)
        .contentShape(Rectangle())
        .environment(\.layoutDirection, .leftToRight)
        .sensoryFeedback(.selection, trigger: juzHapticTrigger)
        .sensoryFeedback(.selection, trigger: commitTrigger)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(l10n.isArabic ? "شريط تصفح صفحات المصحف" : "Mushaf Page Scrubber")
        .accessibilityValue(
            DigitFormatter.format(
                l10n.isArabic
                    ? "\(V2MushafScrubberMath.shortSurahName(forPage: activeDisplayPage, isArabic: true))، صفحة \(activeDisplayPage) من 604"
                    : "\(V2MushafScrubberMath.shortSurahName(forPage: activeDisplayPage, isArabic: false)), Page \(activeDisplayPage) of 604",
                useArabicIndic: useArabicIndicDigits
            )
        )
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                let next = V2MushafScrubberMath.clampedPage(currentPage + 1)
                if next != currentPage {
                    commitTrigger += 1
                    onCommitPage(next)
                }
            case .decrement:
                let prev = V2MushafScrubberMath.clampedPage(currentPage - 1)
                if prev != currentPage {
                    commitTrigger += 1
                    onCommitPage(prev)
                }
            @unknown default:
                break
            }
        }
    }
}
