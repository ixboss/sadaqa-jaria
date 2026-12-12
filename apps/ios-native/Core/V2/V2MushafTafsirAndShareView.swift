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
                Text("مَثَاب · Mathab")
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

public struct V2AyahHighlightSwatch: Identifiable, Equatable, Sendable {
    public var id: String { hex }
    public let hex: String
    public let nameAr: String
    public let nameEn: String
}

public struct V2MushafTafsirAndShareView: View {
    public static let highlightSwatches: [V2AyahHighlightSwatch] = [
        .init(hex: "#D4AF37", nameAr: "ذهبي", nameEn: "Gold"),
        .init(hex: "#2E8B57", nameAr: "زمردي", nameEn: "Emerald"),
        .init(hex: "#3B82F6", nameAr: "سماوي", nameEn: "Sky"),
        .init(hex: "#E11D48", nameAr: "وردي", nameEn: "Rose"),
        .init(hex: "#D97706", nameAr: "كهرماني", nameEn: "Amber")
    ]

    private let ayah: V2MushafAyah
    private let tafsir: V2AyahTafsirEntry
    private let isBookmarked: Bool
    private let highlightHex: String?
    private let existingNote: V2AyahNote?
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onToggleBookmark: () -> Void
    private let onSelectHighlight: ((String?) -> Void)?
    private let onSaveNote: ((String) -> Void)?
    private let onDeleteNote: (() -> Void)?
    private let onPlayAyah: (() -> Void)?
    private let onPlayContinuous: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var includeTranslationInCard: Bool = true
    @State private var isTafsirExpanded: Bool = false
    @State private var isTranslationExpanded: Bool = false
    @State private var isShareCardExpanded: Bool = false
    @State private var didCopyAyah: Bool = false
    @State private var isNoteEditorExpanded: Bool = false
    @State private var noteDraft: String
    @State private var savedNoteText: String

    @MainActor
    public init(
        ayah: V2MushafAyah,
        tafsir: V2AyahTafsirEntry,
        isBookmarked: Bool,
        highlightHex: String? = nil,
        existingNote: V2AyahNote? = nil,
        l10n: V2L10n? = nil,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onToggleBookmark: @escaping () -> Void,
        onSelectHighlight: ((String?) -> Void)? = nil,
        onSaveNote: ((String) -> Void)? = nil,
        onDeleteNote: (() -> Void)? = nil,
        onPlayAyah: (() -> Void)? = nil,
        onPlayContinuous: (() -> Void)? = nil
    ) {
        self.ayah = ayah; self.tafsir = tafsir; self.isBookmarked = isBookmarked
        self.highlightHex = highlightHex; self.existingNote = existingNote
        self.l10n = l10n ?? V2L10n()
        self.palette = palette; self.useArabicIndicDigits = useArabicIndicDigits
        self.onToggleBookmark = onToggleBookmark; self.onSelectHighlight = onSelectHighlight
        self.onSaveNote = onSaveNote; self.onDeleteNote = onDeleteNote
        self.onPlayAyah = onPlayAyah; self.onPlayContinuous = onPlayContinuous
        let initialNote = existingNote?.text ?? ""
        _noteDraft = State(initialValue: initialNote)
        _savedNoteText = State(initialValue: initialNote)
    }

    private func txt(_ ar: String, _ en: String) -> String { l10n.isArabic ? ar : en }

    private var cleanAyahUnicode: String { V2AyahShareCardPayload.stripPUACodepoints(ayah.textQPCHafs) }

    private var sharePayload: V2AyahShareCardPayload {
        V2AyahShareCardPayload.make(
            ayah: ayah,
            tafsir: tafsir,
            includeTranslation: includeTranslationInCard
        )
    }

    private var headerTitle: String {
        DigitFormatter.format(l10n.isArabic ? ayah.attributionAr : ayah.attributionEn, useArabicIndic: useArabicIndicDigits)
    }

    public var body: some View {
        VStack(spacing: 0) {
            actionSheetHeader
            Divider().overlay(palette.border.opacity(0.6))
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ayahPreviewCard
                    highlightSwatchRow
                    bookmarkToggleRow
                    tadabburNoteSection
                    recitationSection
                    expandableCard(
                        icon: "text.book.closed", title: tafsir.tafsirSourceAr,
                        badge: txt("دون إنترنت", "Offline"), isExpanded: $isTafsirExpanded
                    ) {
                        Text(tafsir.tafsirMuyassarAr)
                            .font(.body).foregroundStyle(palette.primaryInk)
                            .multilineTextAlignment(.trailing).lineSpacing(6)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .environment(\.layoutDirection, .rightToLeft)
                    }
                    expandableCard(
                        icon: "globe", title: tafsir.translationSourceEn,
                        badge: nil, isExpanded: $isTranslationExpanded
                    ) {
                        Text(tafsir.translationEn)
                            .font(.subheadline).foregroundStyle(palette.primaryInk)
                            .lineSpacing(5).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    sharingSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .preferredColorScheme(palette.isLightPaper ? .light : .dark)
        .environment(\.colorScheme, palette.isLightPaper ? .light : .dark)
        .environment(\.layoutDirection, l10n.layoutDirection)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - (a) Surah + Ayah Header & Close Button

    private var actionSheetHeader: some View {
        let isSajdah = V2MushafCatalog.isSajdahAyah(ayah)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(headerTitle).font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk).lineLimit(1)
                HStack(spacing: 6) {
                    Text(DigitFormatter.format(l10n.isArabic ? "صفحة \(ayah.page)" : "Page \(ayah.page)", useArabicIndic: useArabicIndicDigits))
                        .font(.caption2.weight(.medium)).foregroundStyle(palette.secondaryInk)
                    if isSajdah {
                        HStack(spacing: 3) {
                            Text("۩")
                                .font(.caption2.weight(.bold))
                            Text(l10n.t(.mushafSajdahTilawah))
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(palette.goldAccent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(palette.surface, in: Capsule())
                        .overlay(Capsule().strokeBorder(palette.goldAccent.opacity(0.5), lineWidth: 0.9))
                    }
                }
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(palette.secondaryInk)
                    .frame(width: 30, height: 30).background(palette.surface, in: Circle())
                    .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(l10n.t(.done))
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
    }

    private var ayahPreviewCard: some View {
        Text(cleanAyahUnicode)
            .font(.system(size: 21, weight: .regular, design: .serif)).foregroundStyle(palette.primaryInk)
            .multilineTextAlignment(.trailing).lineSpacing(7)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .environment(\.layoutDirection, .rightToLeft)
            .padding(14)
            .background(ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.surface)
                if let hex = highlightHex, !hex.isEmpty {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(AtharTheme.color(hex: hex).opacity(0.16))
                }
            })
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    // MARK: - (f) Highlight Color Swatch Row

    private var highlightSwatchRow: some View {
        HStack(spacing: 10) {
            Text(txt("تمييز", "Highlight")).font(.caption.weight(.semibold)).foregroundStyle(palette.secondaryInk)
            Spacer()
            ForEach(Self.highlightSwatches) { swatch in
                let isSelected = highlightHex?.caseInsensitiveCompare(swatch.hex) == .orderedSame
                Button { onSelectHighlight?(isSelected ? nil : swatch.hex) } label: {
                    Circle().fill(AtharTheme.color(hex: swatch.hex)).frame(width: 24, height: 24)
                        .overlay(Circle().strokeBorder(isSelected ? palette.primaryInk : palette.border, lineWidth: isSelected ? 2.2 : 1))
                        .overlay {
                            if isSelected {
                                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.isArabic ? swatch.nameAr : swatch.nameEn)
            }
            Button { onSelectHighlight?(nil) } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 20))
                    .foregroundStyle(highlightHex == nil ? palette.secondaryInk.opacity(0.45) : palette.secondaryInk)
            }
            .buttonStyle(.plain).disabled(highlightHex == nil)
            .accessibilityLabel(txt("إزالة التمييز", "Clear Highlight"))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    // MARK: - (b) Bookmarks Toggle Row

    private var bookmarkToggleRow: some View {
        Button(action: onToggleBookmark) {
            HStack(spacing: 12) {
                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(palette.goldAccent)
                    .frame(width: 28, height: 28).background(palette.canvas, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(isBookmarked ? txt("إزالة العلامة المرجعية", "Remove Bookmark") : txt("حفظ في العلامات المرجعية", "Bookmark Ayah"))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(palette.primaryInk)
                Spacer()
                if isBookmarked {
                    Text(txt("محفوظة", "Saved")).font(.caption2.weight(.semibold)).foregroundStyle(palette.goldAccent)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - (b2) Offline Personal Tadabbur Note Section

    private var tadabburNoteSection: some View {
        let hasSavedNote = !savedNoteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if !isNoteEditorExpanded {
                        noteDraft = savedNoteText
                    }
                    isNoteEditorExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: hasSavedNote ? "note.text" : "square.and.pencil")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                        .frame(width: 28, height: 28)
                        .background(palette.canvas, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.t(.tadabburNote))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        if hasSavedNote && !isNoteEditorExpanded {
                            Text(savedNoteText)
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer()
                    Text(hasSavedNote ? l10n.t(.editNote) : l10n.t(.addNote))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                    Image(systemName: isNoteEditorExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .buttonStyle(.plain)

            if isNoteEditorExpanded {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $noteDraft)
                        .font(.subheadline)
                        .foregroundStyle(palette.primaryInk)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(minHeight: 88)
                        .background(palette.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(palette.border, lineWidth: 1))

                    if noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(l10n.t(.notePlaceholder))
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }

                HStack(spacing: 10) {
                    if hasSavedNote {
                        Button(role: .destructive) {
                            savedNoteText = ""
                            noteDraft = ""
                            onDeleteNote?()
                            withAnimation(.easeInOut(duration: 0.2)) { isNoteEditorExpanded = false }
                        } label: {
                            Label(l10n.t(.deleteNote), systemImage: "trash")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(palette.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.red.opacity(0.35), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        let trimmed = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty {
                            savedNoteText = ""
                            noteDraft = ""
                            onDeleteNote?()
                        } else {
                            savedNoteText = trimmed
                            noteDraft = trimmed
                            onSaveNote?(trimmed)
                        }
                        withAnimation(.easeInOut(duration: 0.2)) { isNoteEditorExpanded = false }
                    } label: {
                        Label(l10n.t(.saveNote), systemImage: "checkmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.activePrayerInk)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    // MARK: - (c) Recitation Section (callbacks wired in Slice 2)

    private var recitationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(txt("التلاوة", "Recitation")).font(.caption.weight(.bold)).foregroundStyle(palette.secondaryInk).padding(.horizontal, 4)
            HStack(spacing: 10) {
                actionPillButton(title: txt("تشغيل الآية", "Play Ayah"), icon: "play.fill", tint: palette.primaryInk, disabled: onPlayAyah == nil) {
                    onPlayAyah?()
                }
                actionPillButton(title: txt("تشغيل مستمر", "Play Continuous"), icon: "play.circle.fill", tint: palette.emeraldAccent, disabled: onPlayContinuous == nil) {
                    onPlayContinuous?()
                }
            }
        }
    }

    // MARK: - (d) Offline Tafsir & EN Translation Expandable Card Helper

    private func expandableCard<Content: View>(
        icon: String, title: String, badge: String?, isExpanded: Binding<Bool>, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.wrappedValue.toggle() } } label: {
                HStack(spacing: 8) {
                    Image(systemName: icon).font(.subheadline.weight(.semibold)).foregroundStyle(palette.goldAccent)
                    Text(title).font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk).lineLimit(1)
                    if let badge {
                        Text(badge).font(.caption2.weight(.semibold)).foregroundStyle(palette.emeraldAccent)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(palette.canvas, in: Capsule())
                    }
                    Spacer()
                    Image(systemName: isExpanded.wrappedValue ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold)).foregroundStyle(palette.secondaryInk)
                }
            }
            .buttonStyle(.plain)
            if isExpanded.wrappedValue { content() }
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    // MARK: - (e) Sharing Section (Copy Ayah Text + Clean Share Card)

    private var sharingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(txt("المشاركة والنسخ", "Sharing")).font(.caption.weight(.bold)).foregroundStyle(palette.secondaryInk).padding(.horizontal, 4)
            HStack(spacing: 10) {
                actionPillButton(
                    title: didCopyAyah ? txt("تم النسخ", "Copied") : txt("نسخ الآية", "Copy Ayah"),
                    icon: didCopyAyah ? "checkmark.circle.fill" : "doc.on.doc",
                    tint: didCopyAyah ? palette.emeraldAccent : palette.primaryInk,
                    disabled: false, action: copyAyahToPasteboard
                )
                actionPillButton(
                    title: txt("بطاقة المشاركة", "Share Card"), icon: "photo.on.rectangle",
                    tint: palette.goldAccent, disabled: false
                ) { withAnimation(.easeInOut(duration: 0.2)) { isShareCardExpanded.toggle() } }
            }
            if isShareCardExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(txt("تضمين الترجمة الإنجليزية", "Include EN Translation"))
                            .font(.caption.weight(.semibold)).foregroundStyle(palette.secondaryInk)
                        Spacer()
                        Toggle(txt("الترجمة الإنجليزية", "EN Translation"), isOn: $includeTranslationInCard)
                            .labelsHidden().tint(palette.emeraldAccent)
                    }
                    V2AyahShareCardView(payload: sharePayload, palette: palette)
                }
                .padding(12)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
            }
            V2GhaythShareButton(content: {
                V2GhaythShareCardContent.ayah(sharePayload, categoryLabel: txt("القرآن الكريم", "Holy Quran"))
            }) {
                Label(txt("مشاركة البطاقة", "Share Clean Card"), systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(palette.activePrayerInk)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func actionPillButton(
        title: String, icon: String, tint: Color, disabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(disabled ? palette.secondaryInk : tint)
                .frame(maxWidth: .infinity).padding(.vertical, 10)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain).disabled(disabled).opacity(disabled ? 0.55 : 1)
    }

    private func copyAyahToPasteboard() {
        let formatted = "\(cleanAyahUnicode)\n— \(ayah.attributionAr)"
        #if canImport(UIKit)
        UIPasteboard.general.string = formatted
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        didCopyAyah = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { didCopyAyah = false }
    }
}
