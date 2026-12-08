// ============================================================================
// V2MushafPageCanvas.swift — Ayah-grade 15-Line Madina Mushaf Renderer:
// 1. `.qpc15Line`: ZERO vertical scroll — width+height fitted 15 lines with
//    safe horizontal margins (zero edge clipping across all iPhone widths) and
//    AAT-enclosed gold (#D4B56A) ornamental rosettes.
// 2. Ceremonial opening pages (p. 1 Al-Fatihah & p. 2 Al-Baqarah 1-5):
//    vertically centered text block inside a subtle geometric gold-hairline
//    (#D4B56A) frame instead of top-aligning over empty void.
// 3. `.reflowDynamicType`: ScrollView reserved strictly for Dynamic Type reflow.
// ============================================================================

import SwiftUI

// MARK: - Mushaf Light/Dark High-Contrast Ink, Rosette & Reading Theme Tokens

public extension AtharTheme.Hex {
    /// Deep charcoal ink on Light `#F7F4EC` paper (>= 15:1 WCAG AAA).
    static let lightMushafInk = "#1E1A14"
    /// Warm off-white Quran ink on Dark `#0C1813` / OLED canvas to reduce halation.
    static let darkMushafInk = "#F2EFE9"
    /// OLED Pitch black canvas for night reading.
    static let oledCanvas = "#000000"
    static let oledSurface = "#0E1411"
    static let oledBorder = "#1E2A24"
    /// Warm Sepia parchment canvas.
    static let sepiaCanvas = "#F4ECD8"
    static let sepiaSurface = "#EAE0C8"
    static let sepiaBorder = "#D4C6A8"
    static let sepiaSecondaryInk = "#5B4D3D"
}

/// Reader-specific Mushaf themes selectable live from the Bottom Reading Settings sheet.
public enum V2MushafReadingTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case emeraldDark = "emerald_dark"
    case oledPitch = "oled_pitch"
    case warmPaper = "warm_paper"
    case sepia = "sepia"

    public static let storageKey = "sadaqa.v2.mushaf.readingTheme"

    public var id: String { rawValue }

    public var titleAr: String {
        switch self {
        case .emeraldDark: return "زمردي داكن"
        case .oledPitch: return "أسود OLED"
        case .warmPaper: return "ورق دافئ"
        case .sepia: return "سيبيا"
        }
    }

    public var titleEn: String {
        switch self {
        case .emeraldDark: return "Emerald Dark"
        case .oledPitch: return "OLED Pitch"
        case .warmPaper: return "Warm Paper"
        case .sepia: return "Sepia"
        }
    }

    public var swatchHex: String {
        switch self {
        case .emeraldDark: return AtharTheme.Hex.darkCanvas
        case .oledPitch: return AtharTheme.Hex.oledCanvas
        case .warmPaper: return AtharTheme.Hex.lightCanvas
        case .sepia: return AtharTheme.Hex.sepiaCanvas
        }
    }

    public var isDark: Bool {
        self == .emeraldDark || self == .oledPitch
    }

    public var palette: AtharTheme.Palette {
        switch self {
        case .emeraldDark:
            return AtharTheme.dark
        case .oledPitch:
            return AtharTheme.Palette(
                canvasHex: AtharTheme.Hex.oledCanvas,
                surfaceHex: AtharTheme.Hex.oledSurface,
                activePrayerHeroHex: AtharTheme.Hex.darkActivePrayerHero,
                activePrayerInkHex: AtharTheme.Hex.darkActivePrayerInk,
                emeraldAccentHex: AtharTheme.Hex.darkActivePrayerHero,
                goldAccentHex: AtharTheme.Hex.darkGoldAccent,
                primaryInkHex: AtharTheme.Hex.darkPrimaryInk,
                secondaryInkHex: AtharTheme.Hex.darkSecondaryInk,
                borderHex: AtharTheme.Hex.oledBorder
            )
        case .warmPaper:
            return AtharTheme.light
        case .sepia:
            return AtharTheme.Palette(
                canvasHex: AtharTheme.Hex.sepiaCanvas,
                surfaceHex: AtharTheme.Hex.sepiaSurface,
                activePrayerHeroHex: AtharTheme.Hex.lightActivePrayerHero,
                activePrayerInkHex: AtharTheme.Hex.lightActivePrayerInk,
                emeraldAccentHex: AtharTheme.Hex.lightEmeraldAccent,
                goldAccentHex: AtharTheme.Hex.lightGoldAccent,
                primaryInkHex: AtharTheme.Hex.lightMushafInk,
                secondaryInkHex: AtharTheme.Hex.sepiaSecondaryInk,
                borderHex: AtharTheme.Hex.sepiaBorder
            )
        }
    }

    public static func resolved(rawValue: String, fallbackPalette: AtharTheme.Palette) -> V2MushafReadingTheme {
        if let explicit = V2MushafReadingTheme(rawValue: rawValue) {
            return explicit
        }
        return fallbackPalette.isLightPaper ? .warmPaper : .emeraldDark
    }
}

public extension AtharTheme.Palette {
    var isLightPaper: Bool {
        canvasHex.caseInsensitiveCompare(AtharTheme.Hex.lightCanvas) == .orderedSame
            || canvasHex.caseInsensitiveCompare(AtharTheme.Hex.sepiaCanvas) == .orderedSame
    }

    /// Quran script ink: `#1E1A14` in Light/Sepia Mode, warm off-white `#F2EFE9` in Dark/OLED Mode.
    var mushafInkHex: String {
        isLightPaper ? AtharTheme.Hex.lightMushafInk : AtharTheme.Hex.darkMushafInk
    }

    var mushafInk: Color { AtharTheme.color(hex: mushafInkHex) }

    /// Verse rosette color: Dark Antique Gold `#85651E` (>=4.8:1) on Light/Sepia, `#D4B56A` on Dark/OLED.
    var mushafRosetteHex: String {
        isLightPaper ? AtharTheme.Hex.lightGoldAccent : AtharTheme.Hex.darkGoldAccent
    }

    var mushafRosette: Color { AtharTheme.color(hex: mushafRosetteHex) }
}

public struct V2MushafPageCanvas: View {
    @ObservedObject private var viewModel: V2MushafViewModel
    private let pageData: V2MushafPageData
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let isActiveOrPrefetchWindow: Bool
    private let onToggleCleanMode: () -> Void
    private let onSelectAyah: (V2MushafAyah) -> Void
    private let onLongPressSpine: () -> Void

    @ScaledMetric(relativeTo: .title3) private var reflowBodySize: CGFloat = 24

    public init(
        viewModel: V2MushafViewModel,
        pageData: V2MushafPageData,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        isActiveOrPrefetchWindow: Bool = true,
        onToggleCleanMode: @escaping () -> Void,
        onSelectAyah: @escaping (V2MushafAyah) -> Void,
        onLongPressSpine: @escaping () -> Void = {}
    ) {
        self.viewModel = viewModel
        self.pageData = pageData
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.isActiveOrPrefetchWindow = isActiveOrPrefetchWindow
        self.onToggleCleanMode = onToggleCleanMode
        self.onSelectAyah = onSelectAyah
        self.onLongPressSpine = onLongPressSpine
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
            let lineHeight = usableHeight / 15.0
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
                            lineRow(line, typesetPage: typesetPage)
                                .frame(maxWidth: .infinity)
                                .frame(height: lineHeight)
                        }
                    }
                    .padding(.horizontal, safeHorizontalMargin)
                    .contentShape(Rectangle())
                    .onTapGesture { onToggleCleanMode() }
                    .onLongPressGesture(minimumDuration: 0.35) { onLongPressSpine() }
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
                    lineRow(line, typesetPage: typesetPage)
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
        .onLongPressGesture(minimumDuration: 0.35) { onLongPressSpine() }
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
        return HStack {
            Text(surahTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.goldAccent)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(DigitFormatter.format("الجزء \(pageData.juz)", useArabicIndic: useArabicIndicDigits))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
                .atharMonospacedDigits()
        }
        .padding(.horizontal, horizontalMargin)
    }

    private func cleanBottomPagePill(horizontalMargin: CGFloat = 12) -> some View {
        HStack {
            Text(DigitFormatter.format("الحزب \(pageData.hizb)", useArabicIndic: useArabicIndicDigits))
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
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
    private func lineRow(_ line: V2MushafLine, typesetPage: MushafTypesetPage) -> some View {
        switch line.kind {
        case .surahHeader:
            ornamentalSurahHeaderBanner(title: line.surahTitleAr ?? pageData.surahNameAr)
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

    private func ornamentalSurahHeaderBanner(title: String) -> some View {
        let outerRadius: CGFloat = 12
        let innerRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: 3)
        return HStack(spacing: 10) {
            Image(systemName: "diamond.fill").font(.system(size: 7)).foregroundStyle(palette.goldAccent)
            Spacer(minLength: 4)
            Text(title)
                .font(V2MushafTypography.uthmaniFont(size: 16).weight(.bold))
                .foregroundStyle(palette.goldAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            Image(systemName: "diamond.fill").font(.system(size: 7)).foregroundStyle(palette.goldAccent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 3)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                .strokeBorder(palette.goldAccent.opacity(0.55), lineWidth: 1.2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                .strokeBorder(palette.goldAccent.opacity(0.24), lineWidth: 0.7)
                .padding(3)
        )
    }

    private func ayahLineView(_ line: V2MushafLine, typesetPage: MushafTypesetPage) -> some View {
        let primaryAyahNum = line.ayahNumbers.first
        let isHidden = primaryAyahNum.map { viewModel.isAyahHiddenByHifz($0) } ?? false
        let a11yLabel = V2MushafTypography.ayahAccessibilityLabel(ayahNumbers: line.ayahNumbers)

        return ZStack {
            Group {
                #if canImport(UIKit)
                if let layoutLine = typesetPage.lines[line.lineNumber] {
                    MushafCTLineView(typesetLine: layoutLine)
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
                #else
                Text(V2MushafTypography.attributedAyahText(
                    line.textQPCHafs,
                    fontSize: typesetPage.uniformFontSize,
                    inkColor: palette.mushafInk,
                    rosetteColor: palette.mushafRosette
                ))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)
                #endif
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
        .onLongPressGesture(minimumDuration: 0.35) { onLongPressSpine() }
    }

    private func reflowAyahCard(_ ayah: V2MushafAyah) -> some View {
        let isHidden = viewModel.isAyahHiddenByHifz(ayah.ayahNumber)
        let isMarked = viewModel.isBookmarked(page: ayah.page, ayahNumber: ayah.ayahNumber)
        let outerRadius: CGFloat = 18
        let cardPadding: CGFloat = 14
        let innerRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: cardPadding)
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
        .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: outerRadius, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }
}
