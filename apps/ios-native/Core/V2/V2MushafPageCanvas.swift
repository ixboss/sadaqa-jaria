// ============================================================================
// V2MushafPageCanvas.swift — 15-Line QPC1 Medina Mushaf Renderer:
// 1. `.qpc15Line`: ZERO vertical scroll — per-page QPC1 CTFont (`QPC1Fonts/`)
//    rendered via CoreText with explicit RTL direction and uniform per-page
//    width+height scaling (zero edge clipping across all iPhone widths).
// 2. Ceremonial opening pages (p. 1 Al-Fatihah & p. 2 Al-Baqarah 1-5):
//    vertically centered text block inside a geometric gold-hairline frame.
// 3. `.reflowDynamicType`: ScrollView reserved strictly for Unicode Dynamic Type.
// ============================================================================

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct V2MushafPageCanvas: View {
    @ObservedObject private var viewModel: V2MushafViewModel
    @ObservedObject private var audioPlayer: V2QuranAudioPlayer
    private let pageData: V2MushafPageData
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let isActiveOrPrefetchWindow: Bool
    private let onToggleCleanMode: () -> Void
    private let onSelectAyah: (V2MushafAyah) -> Void
    private let onLongPressSpine: () -> Void

    @ScaledMetric(relativeTo: .title3) private var reflowBodySize: CGFloat = 24

    @MainActor
    public init(
        viewModel: V2MushafViewModel, pageData: V2MushafPageData, palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool, isActiveOrPrefetchWindow: Bool = true,
        audioPlayer: V2QuranAudioPlayer? = nil,
        onToggleCleanMode: @escaping () -> Void, onSelectAyah: @escaping (V2MushafAyah) -> Void,
        onLongPressSpine: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel; self.audioPlayer = audioPlayer ?? .shared; self.pageData = pageData; self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits; self.isActiveOrPrefetchWindow = isActiveOrPrefetchWindow
        self.onToggleCleanMode = onToggleCleanMode; self.onSelectAyah = onSelectAyah; self.onLongPressSpine = onLongPressSpine
    }

    public var body: some View {
        Group {
            switch viewModel.readingMode {
            case .qpc15Line: qpc15LineZeroScrollBody
            case .reflowDynamicType: reflowDynamicTypeBody
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
        .environment(\.layoutDirection, .rightToLeft)
    }

    // MARK: - 15-Line Full-Bleed Zero-Vertical-Scroll Madina Canvas & Ceremonial p1-2 Frame

    nonisolated public static let surahBannerHeightRatio: CGFloat = 0.78
    nonisolated public static let surahBannerMinimumClearancePt: CGFloat = 4.0

    /// Canonical 1/15th row slot height for standard 15-line pages.
    nonisolated public static func standardSlotHeight(forContainerHeight height: CGFloat) -> CGFloat {
        max(240, height - 24 - 26 - 8 - 8) / 15.0
    }

    /// Strict 1/15th row-slot height bound (`<= slotHeight * 0.78`) for Surah header banners so
    /// Line 14/15 banners (e.g. Page 76) never clip preceding Quran descenders or the page footer.
    nonisolated public static func surahBannerHeight(forSlotHeight slotHeight: CGFloat) -> CGFloat {
        max(0, (slotHeight * surahBannerHeightRatio).rounded(.down))
    }

    /// Top-down inset inside the 1/15th slot: lower-centered on Line 15 and `>= 4pt` whenever
    /// preceded by a Quran line (`lineNumber > 1`) for guaranteed descender clearance.
    nonisolated public static func surahBannerTopInset(forSlotHeight slotHeight: CGFloat, lineNumber: Int) -> CGFloat {
        let slack = max(0, slotHeight - surahBannerHeight(forSlotHeight: slotHeight))
        if lineNumber == 15 { return min(slack, max(surahBannerMinimumClearancePt, slack * 0.68)) }
        if lineNumber > 1 { return min(slack, max(surahBannerMinimumClearancePt, slack * 0.5)) }
        return slack * 0.5
    }

    /// Top-down banner `(minY, maxY)` inside the 15-line body (`0 ... 15 * slotHeight`).
    nonisolated public static func surahBannerVerticalFrame(lineNumber: Int, slotHeight: CGFloat) -> (minY: CGFloat, maxY: CGFloat) {
        let clamped = max(1, lineNumber)
        let top = CGFloat(clamped - 1) * slotHeight + surahBannerTopInset(forSlotHeight: slotHeight, lineNumber: clamped)
        return (minY: top, maxY: top + surahBannerHeight(forSlotHeight: slotHeight))
    }

    /// Full-bleed Ayah-scale font sizing fitted to 10-12pt horizontal margins (zero kashida, 15 canonical lines).
    nonisolated public static func fullBleedFontSize(containerSize: CGSize, isCeremonial: Bool) -> CGFloat {
        let safeW = max(containerSize.width, 320)
        let safeH = max(containerSize.height, 480)
        let horizontalMargin = V2MushafLayoutMetrics.horizontalSafeMargin(forWidth: safeW)
        if isCeremonial {
            let usableHeight = max(240, safeH - 24 - 26 - 24 - 12 - 8)
            let lineHeight = min(usableHeight / 10.2, 50)
            let heightDriven = min(max(lineHeight * 0.58, 18), 27)
            let usableWidth = max(220, safeW - (horizontalMargin * 2) - 32)
            let widthDriven = min(max(usableWidth / 13.8, 18), 27)
            return min(heightDriven, widthDriven)
        }
        let usableHeight = max(240, safeH - 24 - 26 - 12 - 8)
        let lineHeight = usableHeight / 15.0
        let heightDriven = min(max(lineHeight * 0.64, 15.5), 28.0)
        let usableLineWidth = max(240, safeW - (horizontalMargin * 2))
        let widthDriven = min(max(usableLineWidth / 15.4, 16.5), 28.0)
        return min(heightDriven, widthDriven)
    }

    private var qpc15LineZeroScrollBody: some View {
        GeometryReader { geo in
            let isCeremonial = V2MushafLayoutMetrics.isCeremonialPage(pageData.pageNumber)
            let headerHeight: CGFloat = 24
            let footerHeight: CGFloat = 26
            let outerVerticalPad: CGFloat = 4
            let safeHorizontalMargin = V2MushafLayoutMetrics.horizontalSafeMargin(forWidth: geo.size.width)
            let usableHeight = max(240, geo.size.height - headerHeight - footerHeight - (outerVerticalPad * 2) - 8)
            let fittedFontSize = Self.fullBleedFontSize(containerSize: geo.size, isCeremonial: isCeremonial)
            let resolvedFont: V2QPC1ResolvedFont? = isActiveOrPrefetchWindow
                ? viewModel.fontCache.font(forPage: pageData.pageNumber, size: fittedFontSize)
                : nil
            let lineHeight = Self.standardSlotHeight(forContainerHeight: geo.size.height)
            let standardTargetWidth = max(160, geo.size.width - (safeHorizontalMargin * 2))
            let ceremonialNonBlank = pageData.lines.filter { $0.kind != .blank }
            let ceremonialDisplayLines = ceremonialNonBlank.isEmpty ? pageData.lines : ceremonialNonBlank
            let ceremonialRowHeight = min(max(usableHeight / CGFloat(max(ceremonialDisplayLines.count + 2, 10)), 34), 48)
            let ceremonialTargetWidth = max(160, geo.size.width - (safeHorizontalMargin * 2) - 32)
            let typesetPage = MushafTypesetter.shared.typesetPage(
                pageData,
                targetWidth: isCeremonial ? ceremonialTargetWidth : standardTargetWidth,
                slotHeight: isCeremonial ? ceremonialRowHeight : lineHeight,
                inkHex: palette.mushafInkHex,
                rosetteHex: palette.mushafRosetteHex,
                resolvedQPCFont: resolvedFont
            )

            VStack(spacing: 4) {
                cleanTopHeaderChrome(horizontalMargin: safeHorizontalMargin)
                    .frame(height: headerHeight)

                if isCeremonial {
                    ceremonialOpeningPlate(
                        displayLines: ceremonialDisplayLines,
                        rowHeight: ceremonialRowHeight,
                        typesetPage: typesetPage,
                        safeHorizontalMargin: safeHorizontalMargin
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(pageData.lines) { line in
                            lineRow(line, typesetPage: typesetPage, slotHeight: lineHeight)
                                .frame(maxWidth: .infinity)
                                .frame(height: lineHeight)
                        }
                    }
                    .padding(.horizontal, safeHorizontalMargin)
                    .contentShape(Rectangle())
                    .onTapGesture { onToggleCleanMode() }
                }

                cleanBottomPagePill(horizontalMargin: safeHorizontalMargin)
                    .frame(height: footerHeight)
            }
            .padding(.vertical, outerVerticalPad)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func ceremonialOpeningPlate(
        displayLines: [V2MushafLine],
        rowHeight: CGFloat,
        typesetPage: MushafTypesetPage,
        safeHorizontalMargin: CGFloat
    ) -> some View {
        let goldHairline = palette.mushafRosette
        let outerRadius: CGFloat = 20
        let insetPadding: CGFloat = 5
        let innerRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: insetPadding)

        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 4) {
                ForEach(displayLines) { line in
                    lineRow(line, typesetPage: typesetPage, slotHeight: rowHeight)
                        .frame(maxWidth: .infinity)
                        .frame(height: rowHeight)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
            .background(
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                    .fill(palette.canvas)
            )
            .overlay(
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                    .strokeBorder(goldHairline.opacity(0.68), lineWidth: 1.0)
            )
            .overlay(
                RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                    .strokeBorder(goldHairline.opacity(0.35), lineWidth: 0.75)
                    .padding(insetPadding)
            )
            .overlay(ceremonialCornerOrnaments(color: goldHairline))
            .padding(.horizontal, safeHorizontalMargin)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { onToggleCleanMode() }
    }

    private func ceremonialCornerOrnaments(color: Color) -> some View {
        VStack {
            HStack {
                Image(systemName: "diamond.fill").font(.system(size: 5))
                Spacer()
                Image(systemName: "diamond.fill").font(.system(size: 5))
            }
            Spacer()
            HStack {
                Image(systemName: "diamond.fill").font(.system(size: 5))
                Spacer()
                Image(systemName: "diamond.fill").font(.system(size: 5))
            }
        }
        .foregroundStyle(color.opacity(0.68))
        .padding(10)
        .allowsHitTesting(false)
    }

    private func cleanTopHeaderChrome(horizontalMargin: CGFloat = 12) -> some View {
        let surahTitle = pageData.surahNameAr.isEmpty ? V2MushafCatalog.surah(forPage: pageData.pageNumber).nameAr : pageData.surahNameAr
        let hasSajdah = V2MushafCatalog.pageContainsSajdah(pageData)
        let pageNotesCount = viewModel.ayahNotes(onPage: pageData.pageNumber).count
        return HStack(spacing: 6) {
            Text(surahTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.goldAccent)
                .lineLimit(1)
            Spacer(minLength: 8)
            if pageNotesCount > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "note.text")
                        .font(.system(size: 9, weight: .bold))
                    Text(DigitFormatter.format("\(pageNotesCount)", useArabicIndic: useArabicIndicDigits))
                        .font(.system(size: 10, weight: .bold))
                        .atharMonospacedDigits()
                }
                .foregroundStyle(palette.goldAccent)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(palette.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(palette.goldAccent.opacity(0.45), lineWidth: 0.8))
                .accessibilityLabel("ملاحظات تدبّر: \(pageNotesCount)")
            }
            if hasSajdah {
                HStack(spacing: 3) {
                    Text("۩")
                        .font(.caption2.weight(.bold))
                    Text("سجدة")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(palette.goldAccent)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(palette.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(palette.goldAccent.opacity(0.45), lineWidth: 0.8))
                .accessibilityLabel("سجدة تلاوة")
            }
            Text(DigitFormatter.format("الجزء \(pageData.juz)", useArabicIndic: useArabicIndicDigits))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
                .atharMonospacedDigits()
        }
        .padding(.horizontal, horizontalMargin)
    }

    private func cleanBottomPagePill(horizontalMargin: CGFloat = 12) -> some View {
        let hizbQuarterText = V2MushafCatalog.formattedHizbQuarterLabel(
            forPage: pageData.pageNumber,
            overrideHizb: pageData.hizb,
            isArabic: true,
            useArabicIndicDigits: useArabicIndicDigits
        )
        return HStack {
            Text(hizbQuarterText)
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .atharMonospacedDigits()
            Spacer()
            Text(DigitFormatter.format("\(pageData.pageNumber)", useArabicIndic: useArabicIndicDigits))
                .font(.caption2.weight(.bold))
                .foregroundStyle(palette.goldAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(palette.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(palette.goldAccent.opacity(0.35), lineWidth: 1))
                .atharMonospacedDigits()
        }
        .padding(.horizontal, horizontalMargin)
    }

    @ViewBuilder
    private func lineRow(_ line: V2MushafLine, typesetPage: MushafTypesetPage, slotHeight: CGFloat) -> some View {
        switch line.kind {
        case .surahHeader:
            ornamentalSurahHeaderBanner(title: line.surahTitleAr ?? pageData.surahNameAr, slotHeight: slotHeight, lineNumber: line.lineNumber)
        case .bismillah:
            Text(line.textQPCHafs.isEmpty ? "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ" : line.textQPCHafs)
                .font(V2MushafTypography.uthmaniFont(size: min(max(typesetPage.uniformFontSize * 0.96, 15), 25)))
                .foregroundStyle(palette.mushafInk)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)
        case .ayahLine:
            ayahLineView(line, typesetPage: typesetPage)
        case .blank:
            Color.clear
        }
    }

    private func ornamentalSurahHeaderBanner(title: String, slotHeight: CGFloat? = nil, lineNumber: Int? = nil) -> some View {
        let boundedHeight = slotHeight.map(Self.surahBannerHeight(forSlotHeight:))
        let topInset: CGFloat = slotHeight.map { Self.surahBannerTopInset(forSlotHeight: $0, lineNumber: lineNumber ?? 1) } ?? 0
        let outerRadius: CGFloat = boundedHeight.map { min(11, $0 * 0.34) } ?? 12
        let innerInset: CGFloat = boundedHeight.map { $0 < 26 ? 2.0 : 2.5 } ?? 3.0
        let innerRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: innerInset)
        let titleFontSize: CGFloat = boundedHeight.map { min(14.5, max(10.5, $0 * 0.45)) } ?? 16
        let diamondSize: CGFloat = boundedHeight.map { $0 < 26 ? 5.5 : 6.5 } ?? 7.0
        let banner = HStack(spacing: 10) {
            Image(systemName: "diamond.fill").font(.system(size: diamondSize)).foregroundStyle(palette.goldAccent)
            Spacer(minLength: 4)
            Text(title)
                .font(V2MushafTypography.uthmaniFont(size: titleFontSize).weight(.bold))
                .foregroundStyle(palette.goldAccent)
                .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            Image(systemName: "diamond.fill").font(.system(size: diamondSize)).foregroundStyle(palette.goldAccent)
        }
        .padding(.horizontal, 14).padding(.vertical, boundedHeight == nil ? 3 : 1)
        .frame(maxWidth: .infinity).frame(height: boundedHeight)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: outerRadius, style: .continuous).strokeBorder(palette.goldAccent.opacity(0.55), lineWidth: 1.2))
        .overlay(RoundedRectangle(cornerRadius: innerRadius, style: .continuous).strokeBorder(palette.goldAccent.opacity(0.24), lineWidth: 0.7).padding(innerInset))
        .clipped()
        return Group {
            if let slotHeight {
                banner.padding(.top, topInset).frame(maxWidth: .infinity, minHeight: slotHeight, maxHeight: slotHeight, alignment: .top)
            } else {
                banner
            }
        }
    }

    private func ayahLineView(_ line: V2MushafLine, typesetPage: MushafTypesetPage) -> some View {
        let primaryAyahNum = line.ayahNumbers.first
        let primaryAyah = primaryAyahNum.flatMap { num in
            pageData.ayahs.first(where: { $0.ayahNumber == num })
        }
        let isHidden = primaryAyahNum.map { viewModel.isAyahHiddenByHifz($0) } ?? false
        let lineAyahInts = line.ayahNumbers.map(Int.init)
        let layoutLine = typesetPage.lines[line.lineNumber]
        let lineHighlights = Self.buildLineHighlights(
            for: layoutLine?.ayahSpans ?? [],
            activeAyahNumber: audioPlayer.activeAyah.map { Int($0.ayahNumber) },
            selectedAyahNumber: viewModel.selectedAyahForSheet.map { Int($0.ayahNumber) },
            savedHighlightHex: { ayahNum in viewModel.highlightHex(for: UInt32(max(0, ayahNum))) },
            palette: palette
        )
        let a11yLabel = V2MushafTypography.ayahAccessibilityLabel(ayahNumbers: line.ayahNumbers)

        return ZStack {
            Group {
                if let layoutLine {
                    MushafCTLineCanvasView(typesetLine: layoutLine, highlights: lineHighlights)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text(V2MushafTypography.attributedAyahText(
                        line.textQPCHafs,
                        fontSize: typesetPage.uniformFontSize,
                        inkColor: palette.mushafInk,
                        rosetteColor: palette.mushafRosette
                    ))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .opacity(isHidden ? 0.06 : 1.0)
            .accessibilityLabel(a11yLabel.isEmpty ? line.textQPCHafs : a11yLabel)

            if isHidden {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.surface.opacity(0.92))
                    .overlay(
                        HStack(spacing: 6) {
                            Image(systemName: "eye.slash").font(.caption2)
                            Text("اضغط لإظهار الآية").font(.caption2.weight(.medium))
                        }.foregroundStyle(palette.goldAccent)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                    .padding(.vertical, 2)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let num = primaryAyahNum, viewModel.isHifzMode {
                viewModel.toggleHifzReveal(for: num)
            } else {
                onToggleCleanMode()
            }
        }
        .mushafAyahLongPress(minimumDuration: 0.22, allowableMovement: 12) { locationX, rowWidth in
            let resolvedNum: Int?
            if let layoutLine, !layoutLine.ayahSpans.isEmpty {
                resolvedNum = Self.resolveAyahNumber(
                    in: layoutLine.ayahSpans,
                    touchX: locationX,
                    rowWidth: rowWidth,
                    layoutWidth: typesetPage.targetWidth
                )
            } else {
                resolvedNum = Self.resolveAyahNumber(
                    in: lineAyahInts,
                    touchX: locationX,
                    rowWidth: rowWidth
                )
            }
            let resolvedAyah = resolvedNum.flatMap { num in
                pageData.ayahs.first(where: { Int($0.ayahNumber) == num })
            } ?? primaryAyah
            guard let ayah = resolvedAyah else { return }
            #if canImport(UIKit)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            #endif
            onSelectAyah(ayah)
        }
    }

    /// Builds CoreText-aligned highlight rects from a line's exact `MushafAyahVisualSpan` bounds.
    nonisolated public static func buildLineHighlights(
        for spans: [MushafAyahVisualSpan],
        activeAyahNumber: Int?,
        selectedAyahNumber: Int?,
        savedHighlightHex: (Int) -> String?,
        palette: AtharTheme.Palette
    ) -> [MushafLineHighlight] {
        guard !spans.isEmpty else { return [] }
        var result: [MushafLineHighlight] = []
        for span in spans {
            if let hex = savedHighlightHex(span.ayahNumber) {
                result.append(MushafLineHighlight(
                    ayahNumber: span.ayahNumber,
                    minX: span.minX,
                    maxX: span.maxX,
                    hex: hex,
                    alpha: 0.22
                ))
            }
        }
        if let activeAyahNumber {
            for span in spans where span.ayahNumber == activeAyahNumber {
                result.append(MushafLineHighlight(
                    ayahNumber: span.ayahNumber,
                    minX: span.minX,
                    maxX: span.maxX,
                    hex: palette.emeraldAccentHex,
                    alpha: 0.22
                ))
            }
        } else if let selectedAyahNumber {
            for span in spans where span.ayahNumber == selectedAyahNumber {
                result.append(MushafLineHighlight(
                    ayahNumber: span.ayahNumber,
                    minX: span.minX,
                    maxX: span.maxX,
                    hex: palette.goldAccentHex,
                    alpha: 0.20
                ))
            }
        }
        return result
    }

    /// Maps a horizontal touch coordinate (`touchX` in `0...rowWidth`, physical LTR UIKit coordinates)
    /// directly onto the line's CoreText `MushafAyahVisualSpan` bounds (same physical LTR X axis).
    nonisolated public static func resolveAyahNumber(
        in spans: [MushafAyahVisualSpan],
        touchX: CGFloat,
        rowWidth: CGFloat,
        layoutWidth: CGFloat? = nil
    ) -> Int? {
        guard !spans.isEmpty else { return nil }
        if spans.count == 1 { return spans[0].ayahNumber }
        guard rowWidth > 0 else { return spans[0].ayahNumber }
        let clampedX = min(max(touchX, 0), rowWidth)
        let targetW = layoutWidth ?? rowWidth
        let mappedX = (targetW > 0 && abs(rowWidth - targetW) > 0.5)
            ? (clampedX / rowWidth) * targetW
            : clampedX
        if let direct = spans.first(where: { mappedX >= $0.minX && mappedX <= $0.maxX }) {
            return direct.ayahNumber
        }
        var bestAyah = spans[0].ayahNumber
        var bestDist = CGFloat.greatestFiniteMagnitude
        for span in spans {
            let dist: CGFloat
            if mappedX < span.minX {
                dist = span.minX - mappedX
            } else if mappedX > span.maxX {
                dist = mappedX - span.maxX
            } else {
                dist = 0
            }
            if dist < bestDist {
                bestDist = dist
                bestAyah = span.ayahNumber
            }
        }
        return bestAyah
    }

    /// Fallback equal-partition mapper when `MushafTypesetLine` spans are unavailable.
    nonisolated public static func resolveAyahNumber(
        in ayahNumbers: [Int],
        touchX: CGFloat,
        rowWidth: CGFloat
    ) -> Int? {
        guard !ayahNumbers.isEmpty else { return nil }
        if ayahNumbers.count == 1 || rowWidth <= 0 {
            return ayahNumbers[0]
        }
        let clampedX = min(max(touchX, 0), rowWidth)
        let rtlFraction = (rowWidth - clampedX) / rowWidth
        let index = min(Int(rtlFraction * CGFloat(ayahNumbers.count)), ayahNumbers.count - 1)
        return ayahNumbers[max(0, index)]
    }

    // MARK: - Accessible Reflow / Dynamic Type Mode (ScrollView ONLY here)

    private var reflowDynamicTypeBody: some View {
        ScrollView {
            VStack(alignment: .trailing, spacing: 14) {
                ForEach(Array(pageData.ayahs.enumerated()), id: \.element.id) { idx, ayah in
                    let isNewSurah = idx == 0 || pageData.ayahs[idx - 1].surah != ayah.surah
                    if isNewSurah && !ayah.surahNameAr.isEmpty {
                        ornamentalSurahHeaderBanner(title: ayah.surahNameAr).padding(.top, idx == 0 ? 8 : 12)
                    }
                    if ayah.numberInSurah == 1 && ayah.surah != 1 && ayah.surah != 9 {
                        Text("بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ")
                            .font(V2MushafTypography.uthmaniFont(size: max(18, reflowBodySize - 2)))
                            .foregroundStyle(palette.mushafInk)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 4)
                    }
                    reflowAyahCard(ayah)
                }
                cleanBottomPagePill(horizontalMargin: 0).padding(.top, 8).padding(.bottom, 24)
            }
            .padding(.horizontal, 16)
        }
        .contentShape(Rectangle())
        .onTapGesture { onToggleCleanMode() }
    }

    private func reflowAyahCard(_ ayah: V2MushafAyah) -> some View {
        let isHidden = viewModel.isAyahHiddenByHifz(ayah.ayahNumber)
        let isMarked = viewModel.isBookmarked(page: ayah.page, ayahNumber: ayah.ayahNumber)
        let isPlayingAyah = audioPlayer.activeAyah?.ayahNumber == ayah.ayahNumber
        let isSelected = viewModel.selectedAyahForSheet?.ayahNumber == ayah.ayahNumber
        let savedHighlightHex = viewModel.highlightHex(for: ayah.ayahNumber)
        let outerRadius: CGFloat = 18
        let cardPadding: CGFloat = 14
        let innerRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: cardPadding)
        let cardOverlayTint: Color? = isPlayingAyah
            ? palette.emeraldAccent.opacity(0.18)
            : (isSelected ? palette.goldAccent.opacity(0.16) : savedHighlightHex.map { AtharTheme.color(hex: $0).opacity(0.18) })
        let borderColor: Color = isPlayingAyah
            ? palette.emeraldAccent.opacity(0.80)
            : (isSelected ? palette.goldAccent.opacity(0.75) : (savedHighlightHex.map { AtharTheme.color(hex: $0).opacity(0.55) } ?? palette.border))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ayah.attributionAr).font(.caption.weight(.semibold)).foregroundStyle(palette.goldAccent)
                Spacer()
                if isMarked { Image(systemName: "bookmark.fill").font(.caption).foregroundStyle(palette.goldAccent) }
                Button { onSelectAyah(ayah) } label: {
                    Label("تفسير ومشاركة", systemImage: "text.book.closed")
                        .font(.caption2.weight(.semibold)).foregroundStyle(palette.emeraldAccent)
                        .padding(.horizontal, 8).padding(.vertical, 4).background(palette.canvas, in: Capsule())
                }.buttonStyle(.plain)
            }
            if isHidden {
                Button { viewModel.toggleHifzReveal(for: ayah.ayahNumber) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "eye")
                        Text("اضغط لإظهار الآية (وضع الحفظ)").font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(palette.goldAccent).frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(palette.canvas.opacity(0.8), in: RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
                }.buttonStyle(.plain)
            } else {
                Text(V2MushafTypography.attributedAyahText(
                    ayah.textQPCHafs,
                    fallbackAyahNumber: ayah.numberInSurah,
                    fontSize: reflowBodySize,
                    inkColor: palette.mushafInk,
                    rosetteColor: palette.mushafRosette
                ))
                .lineSpacing(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("الآية \(ayah.numberInSurah)")
                .onTapGesture {
                    if viewModel.isHifzMode { viewModel.toggleHifzReveal(for: ayah.ayahNumber) } else { onSelectAyah(ayah) }
                }
            }
        }
        .padding(cardPadding)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous).fill(palette.surface)
                if let cardOverlayTint {
                    RoundedRectangle(cornerRadius: outerRadius, style: .continuous).fill(cardOverlayTint)
                }
            }
        )
        .overlay(RoundedRectangle(cornerRadius: outerRadius, style: .continuous).strokeBorder(borderColor, lineWidth: isSelected ? 1.5 : 1))
        .mushafAyahLongPress(minimumDuration: 0.22, allowableMovement: 12) { _, _ in
            #if canImport(UIKit)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            #endif
            onSelectAyah(ayah)
        }
    }
}

#if canImport(UIKit)
/// UIKit-backed long-press gesture recognizer (iOS 18+) that reliably fires across
/// `.bookCurl`, `.horizontalSlide`, and `.fastFade` without being swallowed by
/// SwiftUI `DragGesture` or `UIPageViewController`, while yielding immediately to
/// horizontal page-turn drags exceeding `allowableMovement`.
private struct MushafAyahLongPressGesture: UIGestureRecognizerRepresentable {
    let minimumDuration: TimeInterval
    let allowableMovement: CGFloat
    let onBegan: (_ locationX: CGFloat, _ viewWidth: CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = minimumDuration
        recognizer.allowableMovement = allowableMovement
        recognizer.cancelsTouchesInView = true
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.minimumPressDuration = minimumDuration
        recognizer.allowableMovement = allowableMovement
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        guard recognizer.state == .began else { return }
        if let view = recognizer.view {
            onBegan(recognizer.location(in: view).x, view.bounds.width)
        } else {
            onBegan(0, 0)
        }
    }
}
#endif

private extension View {
    @ViewBuilder
    func mushafAyahLongPress(
        minimumDuration: TimeInterval = 0.22,
        allowableMovement: CGFloat = 12,
        onTrigger: @escaping (_ locationX: CGFloat, _ rowWidth: CGFloat) -> Void
    ) -> some View {
        #if canImport(UIKit)
        self.gesture(
            MushafAyahLongPressGesture(
                minimumDuration: minimumDuration,
                allowableMovement: allowableMovement,
                onBegan: onTrigger
            )
        )
        #else
        self.onLongPressGesture(minimumDuration: minimumDuration) {
            onTrigger(0, 0)
        }
        #endif
    }
}
