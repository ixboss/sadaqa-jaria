// ============================================================================
// V2MushafPageCanvas.swift — Single-page Mushaf renderer supporting:
// 1. Canonical 15-line QPC1 layout (using CoreText CTFont from V2QPC1FontCache,
//    zero QPC1 color Tajweed in V1.0, preserving Uthmani verse markers).
// 2. Accessible Reflow / Dynamic Type layout using pure Unicode text_qpc_hafs.
// 3. Hifz hide/reveal mask per ayah on tap + AtharTheme Dark Emerald / Warm Paper.
// ============================================================================

import SwiftUI

public struct V2MushafPageCanvas: View {
    @ObservedObject private var viewModel: V2MushafViewModel
    private let pageData: V2MushafPageData
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let isActiveOrPrefetchWindow: Bool
    private let onToggleCleanMode: () -> Void
    private let onSelectAyah: (V2MushafAyah) -> Void

    @ScaledMetric(relativeTo: .title3) private var reflowBodySize: CGFloat = 24

    public init(
        viewModel: V2MushafViewModel,
        pageData: V2MushafPageData,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        isActiveOrPrefetchWindow: Bool = true,
        onToggleCleanMode: @escaping () -> Void,
        onSelectAyah: @escaping (V2MushafAyah) -> Void
    ) {
        self.viewModel = viewModel
        self.pageData = pageData
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.isActiveOrPrefetchWindow = isActiveOrPrefetchWindow
        self.onToggleCleanMode = onToggleCleanMode
        self.onSelectAyah = onSelectAyah
    }

    public var body: some View {
        Group {
            switch viewModel.readingMode {
            case .qpc15Line:
                qpc15LineBody
            case .reflowDynamicType:
                reflowDynamicTypeBody
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
        .environment(\.layoutDirection, .rightToLeft)
    }

    // MARK: - 15-Line Canonical QPC1 Mushaf Canvas (Zero Color Tajweed)

    private var qpc15LineBody: some View {
        GeometryReader { geo in
            let verticalPadding: CGFloat = 14
            let footerHeight: CGFloat = 28
            let chromeInset: CGFloat = viewModel.isCleanMode ? 8 : 16
            let usableHeight = max(270, geo.size.height - (verticalPadding * 2) - footerHeight - chromeInset)
            let lineHeight = max(22, usableHeight / 15.0)
            let fontSize = min(max(lineHeight * 0.56, 16), 28)
            let resolvedFont: V2QPC1ResolvedFont? = isActiveOrPrefetchWindow
                ? viewModel.fontCache.font(forPage: pageData.pageNumber, size: fontSize)
                : nil

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        ForEach(pageData.lines) { line in
                            lineRow(line, resolvedFont: resolvedFont, lineHeight: lineHeight)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: lineHeight)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, verticalPadding)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(palette.canvas)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(palette.border.opacity(0.65), lineWidth: 1)
                            )
                    )
                    .padding(.horizontal, 10)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onToggleCleanMode()
                    }

                    pageFooter
                        .frame(height: footerHeight)
                        .padding(.top, 4)
                }
                .frame(minHeight: geo.size.height)
            }
        }
    }

    @ViewBuilder
    private func lineRow(_ line: V2MushafLine, resolvedFont: V2QPC1ResolvedFont?, lineHeight: CGFloat) -> some View {
        switch line.kind {
        case .surahHeader:
            surahHeaderBanner(title: line.surahTitleAr ?? pageData.surahNameAr)
        case .bismillah:
            Text(line.textQPCHafs.isEmpty ? "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ" : line.textQPCHafs)
                .font(.system(size: min(max(lineHeight * 0.52, 16), 24), weight: .regular, design: .serif))
                .foregroundStyle(palette.primaryInk)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        case .ayahLine:
            ayahLineView(line, resolvedFont: resolvedFont)
        case .blank:
            Color.clear
        }
    }

    private func surahHeaderBanner(title: String) -> some View {
        HStack {
            Spacer(minLength: 8)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.goldAccent)
                .lineLimit(1)
            Spacer(minLength: 8)
        }
        .padding(.vertical, 4)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.goldAccent.opacity(0.45), lineWidth: 1)
        )
    }

    private func ayahLineView(_ line: V2MushafLine, resolvedFont: V2QPC1ResolvedFont?) -> some View {
        let primaryAyahNum = line.ayahNumbers.first
        let isHidden = primaryAyahNum.map { viewModel.isAyahHiddenByHifz($0) } ?? false
        let useQPCGlyphs = (resolvedFont?.isQPC1GlyphFont == true) && !line.codeV1Glyphs.isEmpty
        let renderedText = useQPCGlyphs ? line.codeV1Glyphs : line.textQPCHafs
        let matchingAyah = primaryAyahNum.flatMap { num in
            pageData.ayahs.first(where: { $0.ayahNumber == num })
        }

        return ZStack {
            Text(renderedText)
                .font(resolvedFont?.swiftUIFont ?? .title3)
                .foregroundStyle(palette.primaryInk)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .opacity(isHidden ? 0.06 : 1.0)

            if isHidden {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.surface.opacity(0.92))
                    .overlay(
                        HStack(spacing: 6) {
                            Image(systemName: "eye.slash")
                                .font(.caption2)
                            Text("اضغط لإظهار الآية")
                                .font(.caption2.weight(.medium))
                        }
                        .foregroundStyle(palette.goldAccent)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(palette.border, lineWidth: 1)
                    )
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
        .onLongPressGesture(minimumDuration: 0.35) {
            if let ayah = matchingAyah {
                onSelectAyah(ayah)
            }
        }
    }

    // MARK: - Accessible Reflow / Dynamic Type Mode (Pure Unicode text_qpc_hafs)

    private var reflowDynamicTypeBody: some View {
        ScrollView {
            VStack(alignment: .trailing, spacing: 14) {
                ForEach(Array(pageData.ayahs.enumerated()), id: \.element.id) { idx, ayah in
                    let isNewSurah = idx == 0 || pageData.ayahs[idx - 1].surah != ayah.surah
                    if isNewSurah && !ayah.surahNameAr.isEmpty {
                        surahHeaderBanner(title: ayah.surahNameAr)
                            .padding(.top, idx == 0 ? 8 : 12)
                    }
                    if ayah.numberInSurah == 1 && ayah.surah != 1 && ayah.surah != 9 {
                        Text("بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ")
                            .font(.system(size: max(18, reflowBodySize - 2), weight: .regular, design: .serif))
                            .foregroundStyle(palette.primaryInk)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 4)
                    }
                    reflowAyahCard(ayah)
                }

                pageFooter
                    .padding(.top, 8)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 16)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onToggleCleanMode()
        }
    }

    private func reflowAyahCard(_ ayah: V2MushafAyah) -> some View {
        let isHidden = viewModel.isAyahHiddenByHifz(ayah.ayahNumber)
        let isMarked = viewModel.isBookmarked(page: ayah.page, ayahNumber: ayah.ayahNumber)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ayah.attributionAr)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                Spacer()
                if isMarked {
                    Image(systemName: "bookmark.fill")
                        .font(.caption)
                        .foregroundStyle(palette.goldAccent)
                }
                Button {
                    onSelectAyah(ayah)
                } label: {
                    Label("تفسير ومشاركة", systemImage: "text.book.closed")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.emeraldAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.canvas, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if isHidden {
                Button {
                    viewModel.toggleHifzReveal(for: ayah.ayahNumber)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "eye")
                        Text("اضغط لإظهار الآية (وضع الحفظ)")
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(palette.goldAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(palette.canvas.opacity(0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Text(ayah.textQPCHafs)
                    .font(.system(size: reflowBodySize, weight: .regular, design: .serif))
                    .foregroundStyle(palette.primaryInk)
                    .lineSpacing(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onTapGesture {
                        if viewModel.isHifzMode {
                            viewModel.toggleHifzReveal(for: ayah.ayahNumber)
                        } else {
                            onSelectAyah(ayah)
                        }
                    }
            }
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    // MARK: - Page Footer

    private var pageFooter: some View {
        HStack {
            Text(DigitFormatter.format("الجزء \(pageData.juz) • الحزب \(pageData.hizb)", useArabicIndic: useArabicIndicDigits))
                .font(.caption2)
                .foregroundStyle(palette.secondaryInk)
                .atharMonospacedDigits()
            Spacer()
            Text(DigitFormatter.format("\(pageData.pageNumber) / 604", useArabicIndic: useArabicIndicDigits))
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.goldAccent)
                .atharMonospacedDigits()
        }
        .padding(.horizontal, 18)
    }
}
