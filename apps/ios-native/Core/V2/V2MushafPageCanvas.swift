// ============================================================================
// V2MushafPageCanvas.swift — Ayah-grade 15-line Madina Mushaf Renderer:
// 1. `.qpc15Line`: ZERO vertical scroll — GeometryReader fits all 15 lines
//    cleanly between top/bottom safe areas with authentic KFGQPC Uthmani font,
//    ornamental `\u{06DD}` ayah end markers, and emerald & gold Surah banners.
// 2. `.reflowDynamicType`: ScrollView reserved strictly for Dynamic Type reflow.
// 3. Subtle Ayah-grade Clean Mode chrome (Surah top-leading, Juz top-trailing,
//    compact page pill bottom-trailing) + Hifz hide/reveal + zero color Tajweed.
// ============================================================================

import SwiftUI

public enum V2MushafTypography {
    public static let uthmaniPostScriptName = "KFGQPCHAFSUthmanicScript-Regula"
    public static let usesVerticalScrollIn15LineMode: Bool = false
    public static let usesVerticalScrollInReflowMode: Bool = true

    public static func uthmaniFont(size: CGFloat) -> Font {
        .custom(uthmaniPostScriptName, size: size)
    }

    /// Gold rosette hex (`#D4B56A`) for end-of-ayah markers (`\u{06DD}` + Arabic-Indic digits).
    public static let ayahRosetteHex = AtharTheme.Hex.darkGoldAccent

    /// Authentic Quranic ornamental end-of-ayah rosette (`\u{06DD}`) + Arabic-Indic digits (zero space).
    public static func ornamentalAyahMarker(number: UInt32) -> String {
        "\u{06DD}\(DigitFormatter.toArabicIndic("\(number)"))"
    }

    private static let endOfAyahScalar = Unicode.Scalar(0x06DD)!

    /// Normalizes plain `﴿N﴾` markers to ornamental `\u{06DD}N` (zero space) for authentic Uthmani rendering.
    public static func formatOrnamentalLine(_ text: String, fallbackAyahNumber: UInt32? = nil) -> String {
        guard !text.isEmpty else { return text }
        var out = text
        while let open = out.range(of: "﴿"), let close = out.range(of: "﴾", range: open.upperBound..<out.endIndex) {
            let inner = String(out[open.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let digits = DigitFormatter.toArabicIndic(inner)
            out.replaceSubrange(open.lowerBound..<close.upperBound, with: "\u{06DD}\(digits)")
        }
        // Ensure zero space between `\u{06DD}` and following digits, normalizing Western digits to Arabic-Indic.
        out = compactOrnamentalMarkers(out)
        if !out.unicodeScalars.contains(endOfAyahScalar), let num = fallbackAyahNumber, num > 0 {
            out += " \(ornamentalAyahMarker(number: num))"
        }
        return out
    }

    /// Builds ONE `AttributedString` with `UthmanicHafs1Ver18` (`KFGQPCHAFSUthmanicScript-Regula`),
    /// styling every `\u{06DD}<arabic-indic-digits>` rosette sequence in `#D4B56A` (never detached digits).
    public static func attributedAyahText(
        _ rawText: String,
        fallbackAyahNumber: UInt32? = nil,
        fontSize: CGFloat,
        inkColor: Color,
        rosetteColor: Color = AtharTheme.color(hex: ayahRosetteHex)
    ) -> AttributedString {
        let normalized = formatOrnamentalLine(rawText, fallbackAyahNumber: fallbackAyahNumber)
        var attributed = AttributedString(normalized)
        let baseFont = uthmaniFont(size: fontSize)
        attributed.font = baseFont
        attributed.foregroundColor = inkColor

        let scalars = normalized.unicodeScalars
        var cursor = scalars.startIndex
        while cursor < scalars.endIndex {
            if scalars[cursor] == endOfAyahScalar {
                let start = cursor
                var end = scalars.index(after: cursor)
                while end < scalars.endIndex, isArabicIndicDigit(scalars[end]) {
                    end = scalars.index(after: end)
                }
                if let attrRange = Range(start..<end, in: attributed) {
                    attributed[attrRange].foregroundColor = rosetteColor
                    attributed[attrRange].font = baseFont
                }
                cursor = end
            } else {
                cursor = scalars.index(after: cursor)
            }
        }
        return attributed
    }

    /// Clean Arabic VoiceOver label (`الآية <n>`) avoiding raw `\u{06DD}` announcements.
    public static func ayahAccessibilityLabel(ayahNumbers: [UInt32], fallback: UInt32? = nil) -> String {
        let nums = ayahNumbers.isEmpty ? (fallback.map { [$0] } ?? []) : ayahNumbers
        guard let first = nums.first else { return "" }
        if nums.count == 1 { return "الآية \(first)" }
        if let last = nums.last, last != first { return "الآية \(first) إلى \(last)" }
        return "الآية \(first)"
    }

    private static func isArabicIndicDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 0x0660 && scalar.value <= 0x0669
    }

    private static func isAsciiDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 0x0030 && scalar.value <= 0x0039
    }

    private static func isMarkerWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        scalar == " " || scalar == "\u{00A0}" || scalar == "\u{2009}" || scalar == "\u{202F}"
    }

    /// Operates on `unicodeScalars` because `U+06DD` (`ARABIC END OF AYAH`) has Unicode
    /// `Grapheme_Cluster_Break = Prepend` and fuses with the following space or digit into one `Character`.
    private static func compactOrnamentalMarkers(_ text: String) -> String {
        let scalars = text.unicodeScalars
        guard scalars.contains(endOfAyahScalar) else { return text }
        var outScalars = String.UnicodeScalarView()
        outScalars.reserveCapacity(scalars.count)
        var i = scalars.startIndex
        while i < scalars.endIndex {
            let scalar = scalars[i]
            if scalar == endOfAyahScalar {
                outScalars.append(scalar)
                var j = scalars.index(after: i)
                while j < scalars.endIndex && isMarkerWhitespace(scalars[j]) {
                    j = scalars.index(after: j)
                }
                while j < scalars.endIndex {
                    let digit = scalars[j]
                    if isArabicIndicDigit(digit) {
                        outScalars.append(digit)
                    } else if isAsciiDigit(digit), let converted = Unicode.Scalar(0x0660 + (digit.value - 0x0030)) {
                        outScalars.append(converted)
                    } else {
                        break
                    }
                    j = scalars.index(after: j)
                }
                i = j
            } else {
                outScalars.append(scalar)
                i = scalars.index(after: i)
            }
        }
        return String(outScalars)
    }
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

    // MARK: - 15-Line Zero-Vertical-Scroll Madina Canvas

    private var qpc15LineZeroScrollBody: some View {
        GeometryReader { geo in
            let headerHeight: CGFloat = 24
            let footerHeight: CGFloat = 26
            let cardVerticalPad: CGFloat = 10
            let outerVerticalPad: CGFloat = 6
            let usableHeight = max(240, geo.size.height - headerHeight - footerHeight - (cardVerticalPad * 2) - (outerVerticalPad * 2) - 8)
            let lineHeight = usableHeight / 15.0
            let fittedFontSize = min(max(lineHeight * 0.58, 15), 26)
            let resolvedFont: V2QPC1ResolvedFont? = isActiveOrPrefetchWindow
                ? viewModel.fontCache.font(forPage: pageData.pageNumber, size: fittedFontSize)
                : nil

            VStack(spacing: 4) {
                cleanTopHeaderChrome
                    .frame(height: headerHeight)

                VStack(spacing: 0) {
                    ForEach(pageData.lines) { line in
                        lineRow(line, resolvedFont: resolvedFont, lineHeight: lineHeight, fontSize: fittedFontSize)
                            .frame(maxWidth: .infinity)
                            .frame(height: lineHeight)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, cardVerticalPad)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(palette.canvas)
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border.opacity(0.65), lineWidth: 1))
                )
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
                .onTapGesture { onToggleCleanMode() }
                .onLongPressGesture(minimumDuration: 0.35) { onLongPressSpine() }

                cleanBottomPagePill
                    .frame(height: footerHeight)
            }
            .padding(.vertical, outerVerticalPad)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var cleanTopHeaderChrome: some View {
        let surahTitle = pageData.surahNameAr.isEmpty ? V2MushafCatalog.surah(forPage: pageData.pageNumber).nameAr : pageData.surahNameAr
        return HStack {
            Text(surahTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.goldAccent.opacity(0.9))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(DigitFormatter.format("الجزء \(pageData.juz)", useArabicIndic: useArabicIndicDigits))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
                .atharMonospacedDigits()
        }
        .padding(.horizontal, 16)
    }

    private var cleanBottomPagePill: some View {
        HStack {
            Text(DigitFormatter.format("الحزب \(pageData.hizb)", useArabicIndic: useArabicIndicDigits))
                .font(.caption2)
                .foregroundStyle(palette.secondaryInk.opacity(0.8))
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
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func lineRow(_ line: V2MushafLine, resolvedFont: V2QPC1ResolvedFont?, lineHeight: CGFloat, fontSize: CGFloat) -> some View {
        switch line.kind {
        case .surahHeader:
            ornamentalSurahHeaderBanner(title: line.surahTitleAr ?? pageData.surahNameAr)
        case .bismillah:
            Text(line.textQPCHafs.isEmpty ? "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ" : line.textQPCHafs)
                .font(V2MushafTypography.uthmaniFont(size: min(max(fontSize * 0.94, 15), 24)))
                .foregroundStyle(palette.primaryInk)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        case .ayahLine:
            ayahLineView(line, resolvedFont: resolvedFont, fontSize: fontSize)
        case .blank:
            Color.clear
        }
    }

    private func ornamentalSurahHeaderBanner(title: String) -> some View {
        HStack(spacing: 10) {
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
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.goldAccent.opacity(0.55), lineWidth: 1.2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(palette.goldAccent.opacity(0.22), lineWidth: 0.7)
                .padding(2.5)
        )
    }

    private func ayahLineView(_ line: V2MushafLine, resolvedFont: V2QPC1ResolvedFont?, fontSize: CGFloat) -> some View {
        let primaryAyahNum = line.ayahNumbers.first
        let isHidden = primaryAyahNum.map { viewModel.isAyahHiddenByHifz($0) } ?? false
        let useQPCGlyphs = (resolvedFont?.isQPC1GlyphFont == true) && !line.codeV1Glyphs.isEmpty
        let a11yLabel = V2MushafTypography.ayahAccessibilityLabel(ayahNumbers: line.ayahNumbers)

        return ZStack {
            Group {
                if useQPCGlyphs {
                    Text(line.codeV1Glyphs)
                        .font(resolvedFont?.swiftUIFont ?? V2MushafTypography.uthmaniFont(size: fontSize))
                        .foregroundStyle(palette.primaryInk)
                } else {
                    Text(V2MushafTypography.attributedAyahText(
                        line.textQPCHafs,
                        fontSize: fontSize,
                        inkColor: palette.primaryInk
                    ))
                }
            }
            .multilineTextAlignment(.center)
            .lineLimit(1)
            .minimumScaleFactor(0.52)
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
                            .foregroundStyle(palette.primaryInk)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 4)
                    }
                    reflowAyahCard(ayah)
                }
                cleanBottomPagePill.padding(.top, 8).padding(.bottom, 24)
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
                    .background(palette.canvas.opacity(0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }.buttonStyle(.plain)
            } else {
                Text(V2MushafTypography.attributedAyahText(
                    ayah.textQPCHafs,
                    fallbackAyahNumber: ayah.numberInSurah,
                    fontSize: reflowBodySize,
                    inkColor: palette.primaryInk
                ))
                .lineSpacing(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("الآية \(ayah.numberInSurah)")
                .onTapGesture {
                    if viewModel.isHifzMode { viewModel.toggleHifzReveal(for: ayah.ayahNumber) } else { onSelectAyah(ayah) }
                }
            }
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }
}
