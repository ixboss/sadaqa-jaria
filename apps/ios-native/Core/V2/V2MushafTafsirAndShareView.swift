// ============================================================================
// V2MushafTafsirAndShareView.swift — Offline Ayah Action Sheet:
// - Displays Unicode text_qpc_hafs, offline Tafsir Al-Muyassar (AR), and
//   open-license EN translation (zero network calls).
// - Bookmark toggle + Clean Share Card preview & SwiftUI ImageRenderer export
//   using Unicode text_qpc_hafs + Surah:Ayah attribution (zero PUA glyphs).
// ============================================================================

import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Unicode-Only Share Card Contract (Zero PUA Invariant)

public struct V2AyahShareCardPayload: Equatable, Sendable {
    public let arabicTextUnicode: String
    public let translationEn: String?
    public let attributionEn: String
    public let attributionAr: String
    public let surah: UInt32
    public let numberInSurah: UInt32

    public static func containsPUACodepoints(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0xE000...0xF8FF).contains(v)
                || (0xF0000...0xFFFFD).contains(v)
                || (0x100000...0x10FFFD).contains(v) {
                return true
            }
        }
        return false
    }

    public static func stripPUACodepoints(_ text: String) -> String {
        let filtered = text.unicodeScalars.filter { scalar in
            let v = scalar.value
            return !(0xE000...0xF8FF).contains(v)
                && !(0xF0000...0xFFFFD).contains(v)
                && !(0x100000...0x10FFFD).contains(v)
        }
        return String(String.UnicodeScalarView(filtered))
    }

    /// Builds a clean Share Card payload strictly from Unicode `text_qpc_hafs`
    /// and never from PUA `code_v1` glyph strings.
    public static func make(
        ayah: V2MushafAyah,
        tafsir: V2AyahTafsirEntry?,
        includeTranslation: Bool = true
    ) -> V2AyahShareCardPayload {
        let cleanArabic = stripPUACodepoints(ayah.textQPCHafs)
        let cleanTranslation = includeTranslation ? tafsir.map { stripPUACodepoints($0.translationEn) } : nil
        return V2AyahShareCardPayload(
            arabicTextUnicode: cleanArabic,
            translationEn: cleanTranslation,
            attributionEn: ayah.attributionEn,
            attributionAr: ayah.attributionAr,
            surah: ayah.surah,
            numberInSurah: ayah.numberInSurah
        )
    }

    public var plainTextShareString: String {
        if let translationEn, !translationEn.isEmpty {
            return "\(arabicTextUnicode)\n\n\"\(translationEn)\"\n— \(attributionEn)"
        }
        return "\(arabicTextUnicode)\n— \(attributionEn)"
    }
}

// MARK: - Clean Share Card View & ImageRenderer

public struct V2AyahShareCardView: View {
    public let payload: V2AyahShareCardPayload
    public let palette: AtharTheme.Palette

    public init(payload: V2AyahShareCardPayload, palette: AtharTheme.Palette) {
        self.payload = payload
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .center, spacing: 14) {
            Text(payload.attributionAr)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.goldAccent)

            Text(payload.arabicTextUnicode)
                .font(.system(size: 22, weight: .regular, design: .serif))
                .foregroundStyle(palette.primaryInk)
                .multilineTextAlignment(.center)
                .lineSpacing(8)
                .environment(\.layoutDirection, .rightToLeft)

            if let translation = payload.translationEn, !translation.isEmpty {
                Text(translation)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            Divider()
                .overlay(palette.border)

            HStack {
                Text(payload.attributionEn)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                Spacer()
                Text("Ghayth • غَيْث")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(palette.goldAccent.opacity(0.5), lineWidth: 1.2)
        )
    }
}

@MainActor
public enum V2AyahShareCardRenderer {
    #if canImport(UIKit)
    public static func renderUIImage(
        payload: V2AyahShareCardPayload,
        palette: AtharTheme.Palette,
        width: CGFloat = 360,
        scale: CGFloat = 2.0
    ) -> UIImage? {
        let card = V2AyahShareCardView(payload: payload, palette: palette)
            .frame(width: width)
            .padding(16)
            .background(palette.canvas)
        let renderer = ImageRenderer(content: card)
        renderer.scale = scale
        return renderer.uiImage
    }
    #endif
}

// MARK: - Ayah Action Sheet (Offline Tafsir Al-Muyassar + EN Translation + Share Card)

public struct V2MushafTafsirAndShareView: View {
    private let ayah: V2MushafAyah
    private let tafsir: V2AyahTafsirEntry
    private let isBookmarked: Bool
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onToggleBookmark: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var includeTranslationInCard: Bool = true
    @State private var renderedStatusMessage: String?

    @MainActor
    public init(
        ayah: V2MushafAyah,
        tafsir: V2AyahTafsirEntry,
        isBookmarked: Bool,
        l10n: V2L10n? = nil,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onToggleBookmark: @escaping () -> Void
    ) {
        self.ayah = ayah
        self.tafsir = tafsir
        self.isBookmarked = isBookmarked
        self.l10n = l10n ?? V2L10n()
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onToggleBookmark = onToggleBookmark
    }

    private func txt(_ ar: String, _ en: String) -> String { l10n.isArabic ? ar : en }

    private var sharePayload: V2AyahShareCardPayload {
        V2AyahShareCardPayload.make(
            ayah: ayah,
            tafsir: tafsir,
            includeTranslation: includeTranslationInCard
        )
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ayahHeaderCard
                    tafsirMuyassarCard
                    englishTranslationCard
                    shareCardSection
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle(DigitFormatter.format(l10n.isArabic ? ayah.attributionAr : ayah.attributionEn, useArabicIndic: useArabicIndicDigits))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onToggleBookmark) {
                        Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                            .foregroundStyle(palette.goldAccent)
                    }
                    .accessibilityLabel(isBookmarked ? txt("إزالة العلامة المرجعية", "Remove Bookmark") : txt("حفظ الآية", "Bookmark Ayah"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.t(.done)) { dismiss() }
                        .foregroundStyle(palette.emeraldAccent)
                }
            }
        }
        .environment(\.layoutDirection, l10n.layoutDirection)
    }

    private var ayahHeaderCard: some View {
        VStack(alignment: .trailing, spacing: 8) {
            Text(ayah.attributionAr)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.goldAccent)
                .frame(maxWidth: .infinity, alignment: .trailing)

            Text(V2AyahShareCardPayload.stripPUACodepoints(ayah.textQPCHafs))
                .font(.system(size: 24, weight: .regular, design: .serif))
                .foregroundStyle(palette.primaryInk)
                .multilineTextAlignment(.trailing)
                .lineSpacing(8)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .environment(\.layoutDirection, .rightToLeft)
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    private var tafsirMuyassarCard: some View {
        VStack(alignment: .trailing, spacing: 8) {
            HStack {
                Text(txt("دون إنترنت", "Offline"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.emeraldAccent)
                Spacer()
                Text(tafsir.tafsirSourceAr)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.goldAccent)
            }

            Text(tafsir.tafsirMuyassarAr)
                .font(.body)
                .foregroundStyle(palette.primaryInk)
                .multilineTextAlignment(.trailing)
                .lineSpacing(6)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .environment(\.layoutDirection, .rightToLeft)
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    private var englishTranslationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tafsir.translationSourceEn)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.goldAccent)

            Text(tafsir.translationEn)
                .font(.subheadline)
                .foregroundStyle(palette.primaryInk)
                .lineSpacing(5)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    private var shareCardSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(txt("بطاقة المشاركة", "Share Card"))
                    .font(.headline)
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Toggle(txt("الترجمة الإنجليزية", "EN Translation"), isOn: $includeTranslationInCard)
                    .labelsHidden()
                    .tint(palette.emeraldAccent)
            }

            V2AyahShareCardView(payload: sharePayload, palette: palette)

            HStack(spacing: 12) {
                ShareLink(item: sharePayload.plainTextShareString) {
                    Label(txt("مشاركة النص", "Share Text"), systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.activePrayerInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                #if canImport(UIKit)
                Button {
                    if let image = V2AyahShareCardRenderer.renderUIImage(payload: sharePayload, palette: palette) {
                        let w = Int(image.size.width)
                        let h = Int(image.size.height)
                        renderedStatusMessage = DigitFormatter.format(
                            txt("تم إنشاء البطاقة (\(w)×\(h))", "Card rendered (\(w)×\(h)pt)"),
                            useArabicIndic: useArabicIndicDigits
                        )
                    } else {
                        renderedStatusMessage = txt("تعذّر إنشاء البطاقة", "Unable to render card")
                    }
                } label: {
                    Label(txt("حفظ كصورة", "Render Card"), systemImage: "photo")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(palette.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                #endif
            }

            if let renderedStatusMessage {
                Text(renderedStatusMessage)
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
            }
        }
    }
}
