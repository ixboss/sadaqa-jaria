// ============================================================================
// V2MushafScrubberView.swift — 120fps RTL Canvas Ruler Tick Scrubber (1...604)
// - Authentic Arabic RTL mapping: Page 1 far RIGHT -> Page 604 far LEFT.
// - Fixed gold center needle, 7pt/page pitch, tall #A7E8B5 Juz ticks,
//   #D4B56A bookmark diamonds, metadata row (Juz | Page & Surah | Hizb).
// - Dual-gear haptics: light 0.35 page tick / 0.85 Juz tick.
// - Local previewPage during drag (ZERO Mushaf canvas re-renders); commits ONCE
//   on drag end + records undo-jump anchor when jumping >2 pages.
// ============================================================================

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct V2MushafUndoJumpTracker: Equatable, Sendable {
    public static let minJumpDeltaPages: Int = 2
    public private(set) var anchorPage: Int?

    public init(anchorPage: Int? = nil) {
        self.anchorPage = anchorPage.map { V2MushafScrubberMath.clampedPage($0) }
    }

    public mutating func recordJump(from previousPage: Int, to targetPage: Int) {
        let prev = V2MushafScrubberMath.clampedPage(previousPage)
        let next = V2MushafScrubberMath.clampedPage(targetPage)
        if let existing = anchorPage, existing == next {
            anchorPage = nil
            return
        }
        if abs(next - prev) > Self.minJumpDeltaPages {
            if anchorPage == nil {
                anchorPage = prev
            }
        }
    }

    @discardableResult
    public mutating func consumeUndoJump() -> Int? {
        guard let target = anchorPage else { return nil }
        anchorPage = nil
        return target
    }

    public mutating func clear() {
        anchorPage = nil
    }
}

public enum V2MushafRulerHapticGear: Equatable, Sendable {
    case none
    case pageTick(intensity: CGFloat)
    case juzTick(intensity: CGFloat)
}

public enum V2MushafScrubberMath {
    public static let minPage: Int = 1
    public static let maxPage: Int = 604
    public static let fineModeLiftThreshold: CGFloat = 40.0
    public static let fineModePointsPerPage: CGFloat = 8.0
    public static let rulerPitchPointsPerPage: CGFloat = 7.0
    public static let pageTickHapticIntensity: CGFloat = 0.35
    public static let juzTickHapticIntensity: CGFloat = 0.85
    public static let juzTickHex: String = "#A7E8B5"
    public static let bookmarkDiamondHex: String = "#D4B56A"
    public static let juzStartPageSet: Set<Int> = Set(V2MushafCatalog.juzStartPages)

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

    /// 120fps RTL Ruler tick X position: Page 1 far RIGHT (`> centerX`), Page 604 far LEFT (`< centerX`).
    public static func rulerTickX(
        forPage page: Int,
        centerPage: Double,
        centerX: CGFloat,
        pitch: CGFloat = rulerPitchPointsPerPage
    ) -> CGFloat {
        centerX - CGFloat(Double(page) - centerPage) * pitch
    }

    /// Maps RTL ruler drag translation to fractional page: dragging tape right (+dx) brings higher pages (left) under needle.
    public static func rulerFractionalPage(
        anchorPage: Double,
        dragTranslationX: CGFloat,
        pitch: CGFloat = rulerPitchPointsPerPage
    ) -> Double {
        guard pitch > 0 else { return anchorPage }
        let raw = anchorPage + Double(dragTranslationX / pitch)
        return min(max(raw, Double(minPage)), Double(maxPage))
    }

    /// Dual-gear haptics: light 0.35 on page tick crossing, 0.85 on Juz boundary crossing.
    public static func rulerHapticGear(previousPage: Int?, newPage: Int) -> V2MushafRulerHapticGear {
        guard let prev = previousPage, prev != newPage else { return .none }
        if shouldFireJuzSelectionHaptic(previousPage: prev, newPage: newPage) {
            return .juzTick(intensity: juzTickHapticIntensity)
        }
        return .pageTick(intensity: pageTickHapticIntensity)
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
    private let bookmarkedPages: Set<Int>
    private let onPreviewPageChanged: ((Int?) -> Void)?
    private let onCommitPage: (Int) -> Void

    @State private var dragFractionalPage: Double? = nil
    @State private var dragStartPage: Double = 1.0
    @State private var lastHapticPage: Int? = nil
    @State private var isDragging: Bool = false
    @State private var commitTrigger: Int = 0

    @MainActor
    public init(
        currentPage: Int,
        l10n: V2L10n,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        bookmarkedPages: Set<Int> = [],
        onPreviewPageChanged: ((Int?) -> Void)? = nil,
        onCommitPage: @escaping (Int) -> Void
    ) {
        self.currentPage = V2MushafScrubberMath.clampedPage(currentPage)
        self.l10n = l10n
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.bookmarkedPages = bookmarkedPages
        self.onPreviewPageChanged = onPreviewPageChanged
        self.onCommitPage = onCommitPage
    }

    private var activeFractionalPage: Double {
        dragFractionalPage ?? Double(currentPage)
    }

    private var activeDisplayPage: Int {
        V2MushafScrubberMath.clampedPage(Int(activeFractionalPage.rounded()))
    }

    @MainActor
    private func fireDualGearHaptic(for gear: V2MushafRulerHapticGear) {
        #if canImport(UIKit)
        switch gear {
        case .none:
            break
        case .pageTick(let intensity):
            let gen = UIImpactFeedbackGenerator(style: .light)
            gen.impactOccurred(intensity: intensity)
        case .juzTick(let intensity):
            let gen = UIImpactFeedbackGenerator(style: .medium)
            gen.impactOccurred(intensity: intensity)
        }
        #endif
    }

    public var body: some View {
        let meta = V2MushafCatalog.hizbAndQuarter(forPage: activeDisplayPage)
        let shortSurah = V2MushafScrubberMath.shortSurahName(forPage: activeDisplayPage, isArabic: l10n.isArabic)
        let juzLabel = DigitFormatter.format(
            l10n.isArabic ? "الجزء \(meta.juz)" : "Juz \(meta.juz)",
            useArabicIndic: useArabicIndicDigits
        )
        let centerLabel = DigitFormatter.format(
            l10n.isArabic ? "ص \(activeDisplayPage) · \(shortSurah)" : "p. \(activeDisplayPage) · \(shortSurah)",
            useArabicIndic: useArabicIndicDigits
        )
        let hizbLabel = DigitFormatter.format(
            l10n.isArabic ? "الحزب \(meta.hizb)" : "Hizb \(meta.hizb)",
            useArabicIndic: useArabicIndicDigits
        )

        VStack(spacing: 6) {
            // 120fps RTL Canvas Ruler Tick Scrubber (Page 1 far RIGHT -> Page 604 far LEFT)
            Canvas { ctx, size in
                let centerX = size.width * 0.5
                let baselineY = size.height - 6
                let pitch = V2MushafScrubberMath.rulerPitchPointsPerPage
                let centerPage = activeFractionalPage
                let halfVisible = Int(ceil(size.width / (2.0 * pitch))) + 2
                let centerInt = Int(centerPage.rounded())
                let minVisible = max(V2MushafScrubberMath.minPage, centerInt - halfVisible)
                let maxVisible = min(V2MushafScrubberMath.maxPage, centerInt + halfVisible)

                let juzColor = AtharTheme.color(hex: V2MushafScrubberMath.juzTickHex)
                let bookmarkColor = AtharTheme.color(hex: V2MushafScrubberMath.bookmarkDiamondHex)
                let majorColor = palette.secondaryInk.opacity(0.65)
                let minorColor = palette.secondaryInk.opacity(0.32)
                let needleColor = palette.goldAccent

                for page in minVisible...maxVisible {
                    let x = V2MushafScrubberMath.rulerTickX(forPage: page, centerPage: centerPage, centerX: centerX, pitch: pitch)
                    guard x >= -4 && x <= size.width + 4 else { continue }

                    let isJuz = V2MushafScrubberMath.juzStartPageSet.contains(page)
                    let isMajor = (page % 5 == 0)
                    let tickHeight: CGFloat = isJuz ? 24 : (isMajor ? 14 : 8)
                    let tickWidth: CGFloat = isJuz ? 2.0 : (isMajor ? 1.25 : 1.0)
                    let tickRect = CGRect(
                        x: x - (tickWidth * 0.5),
                        y: baselineY - tickHeight,
                        width: tickWidth,
                        height: tickHeight
                    )
                    let tickPath = Path(roundedRect: tickRect, cornerRadius: tickWidth * 0.5)
                    ctx.fill(tickPath, with: .color(isJuz ? juzColor : (isMajor ? majorColor : minorColor)))

                    if bookmarkedPages.contains(page) {
                        let dSize: CGFloat = 5.0
                        let dCenterY = baselineY - tickHeight - 5.5
                        var diamond = Path()
                        diamond.move(to: CGPoint(x: x, y: dCenterY - dSize * 0.5))
                        diamond.addLine(to: CGPoint(x: x + dSize * 0.5, y: dCenterY))
                        diamond.addLine(to: CGPoint(x: x, y: dCenterY + dSize * 0.5))
                        diamond.addLine(to: CGPoint(x: x - dSize * 0.5, y: dCenterY))
                        diamond.closeSubpath()
                        ctx.fill(diamond, with: .color(bookmarkColor))
                    }
                }

                // Fixed Gold Center Needle
                let needleRect = CGRect(x: centerX - 1.25, y: 4, width: 2.5, height: size.height - 6)
                ctx.fill(Path(roundedRect: needleRect, cornerRadius: 1.25), with: .color(needleColor))

                // Needle top diamond indicator
                var cap = Path()
                cap.move(to: CGPoint(x: centerX, y: 1))
                cap.addLine(to: CGPoint(x: centerX + 3.5, y: 5))
                cap.addLine(to: CGPoint(x: centerX - 3.5, y: 5))
                cap.closeSubpath()
                ctx.fill(cap, with: .color(needleColor))
            }
            .frame(height: 40)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        if !isDragging {
                            isDragging = true
                            dragStartPage = Double(currentPage)
                            lastHapticPage = currentPage
                        }
                        let fractional = V2MushafScrubberMath.rulerFractionalPage(
                            anchorPage: dragStartPage,
                            dragTranslationX: value.translation.width
                        )
                        dragFractionalPage = fractional
                        let snapped = V2MushafScrubberMath.clampedPage(Int(fractional.rounded()))
                        let gear = V2MushafScrubberMath.rulerHapticGear(previousPage: lastHapticPage, newPage: snapped)
                        if gear != .none {
                            fireDualGearHaptic(for: gear)
                            lastHapticPage = snapped
                        }
                        onPreviewPageChanged?(snapped)
                    }
                    .onEnded { _ in
                        let finalPage = activeDisplayPage
                        isDragging = false
                        dragFractionalPage = nil
                        lastHapticPage = nil
                        onPreviewPageChanged?(nil)
                        if finalPage != currentPage {
                            commitTrigger += 1
                            onCommitPage(finalPage)
                        }
                    }
            )
            .environment(\.layoutDirection, .leftToRight)

            // Metadata Row: Juz | Page & Surah | Hizb
            HStack(spacing: 6) {
                Text(juzLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.emeraldAccent)
                    .atharMonospacedDigits()
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(centerLabel)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .atharMonospacedDigits()
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(hizbLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                    .atharMonospacedDigits()
                    .lineLimit(1)
            }
            .environment(\.layoutDirection, l10n.layoutDirection)
        }
        .sensoryFeedback(.selection, trigger: commitTrigger)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(l10n.isArabic ? "مسطرة تصفح صفحات المصحف" : "Mushaf Page Ruler Scrubber")
        .accessibilityValue(
            DigitFormatter.format(
                l10n.isArabic
                    ? "\(shortSurah)، صفحة \(activeDisplayPage) من 604، الجزء \(meta.juz)، الحزب \(meta.hizb)"
                    : "\(shortSurah), Page \(activeDisplayPage) of 604, Juz \(meta.juz), Hizb \(meta.hizb)",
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
