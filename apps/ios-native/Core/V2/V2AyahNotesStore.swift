// ============================================================================
// V2AyahNotesStore.swift — 100% Offline Personal Ayah Tadabbur Notes Store,
// Reusable Note Editor Sheet, and "My Notes" Browser List.
// - Zero network / zero iCloud calls; UserDefaults JSON persistence matching
//   V2PersonalDuasStore and Mushaf ayah highlights.
// - Backup-ready Codable/Sendable V2AyahNote model for `.sadaqa` v1 export.
// ============================================================================

import Combine
import Foundation
import SwiftUI

// MARK: - V2AyahNote Model

public struct V2AyahNote: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let surahNumber: Int
    public let ayahNumber: Int
    public var pageNumber: Int
    public var text: String
    public let createdAt: Int64
    public var updatedAt: Int64

    public static func key(surah: Int, ayah: Int) -> String {
        "\(surah):\(ayah)"
    }

    public init(
        id: String? = nil,
        surahNumber: Int,
        ayahNumber: Int,
        pageNumber: Int,
        text: String,
        createdAt: Int64,
        updatedAt: Int64
    ) {
        let clampedSurah = min(max(surahNumber, 1), 114)
        let clampedAyah = max(ayahNumber, 1)
        let clampedPage = min(max(pageNumber, V2QPC1FontCache.minPage), V2QPC1FontCache.maxPage)
        self.id = id ?? Self.key(surah: clampedSurah, ayah: clampedAyah)
        self.surahNumber = clampedSurah
        self.ayahNumber = clampedAyah
        self.pageNumber = clampedPage
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - Offline Persistent Store (UserDefaults + JSON)

@MainActor
public final class V2AyahNotesStore: ObservableObject {
    nonisolated public static let storageKey = "sadaqa.v2.mushaf.ayahNotes.v1"

    private let defaults: UserDefaults
    @Published public private(set) var notes: [V2AyahNote]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.notes = Self.loadAll(from: defaults)
    }

    /// All saved Tadabbur notes sorted by `updatedAt` descending (tie-break by canonical `id` ascending).
    public var allNotes: [V2AyahNote] { notes }

    /// Reloads persisted notes from UserDefaults (e.g., after `.sadaqa` v1 backup restore).
    public func reload() {
        notes = Self.loadAll(from: defaults)
    }

    /// Inserts or updates a personal Tadabbur note for `(surah, ayah)`.
    /// Trimming whitespace-only text deletes any existing note or skips creating an empty one.
    @discardableResult
    public func upsert(
        surah: Int,
        ayah: Int,
        page: Int,
        text: String,
        now: Date = Date()
    ) -> V2AyahNote? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            delete(surah: surah, ayah: ayah)
            return nil
        }

        let clampedSurah = min(max(surah, 1), 114)
        let clampedAyah = max(ayah, 1)
        let clampedPage = min(max(page, V2QPC1FontCache.minPage), V2QPC1FontCache.maxPage)
        let noteKey = V2AyahNote.key(surah: clampedSurah, ayah: clampedAyah)
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)

        let saved: V2AyahNote
        if let existingIndex = notes.firstIndex(where: { $0.id == noteKey }) {
            let existing = notes[existingIndex]
            saved = V2AyahNote(
                id: noteKey,
                surahNumber: clampedSurah,
                ayahNumber: clampedAyah,
                pageNumber: clampedPage,
                text: trimmed,
                createdAt: existing.createdAt,
                updatedAt: nowMs
            )
            notes[existingIndex] = saved
        } else {
            saved = V2AyahNote(
                id: noteKey,
                surahNumber: clampedSurah,
                ayahNumber: clampedAyah,
                pageNumber: clampedPage,
                text: trimmed,
                createdAt: nowMs,
                updatedAt: nowMs
            )
            notes.append(saved)
        }

        notes = Self.sortedNotes(notes)
        Self.saveAll(notes, to: defaults)
        return saved
    }

    public func delete(surah: Int, ayah: Int) {
        delete(id: V2AyahNote.key(surah: surah, ayah: ayah))
    }

    public func delete(id: String) {
        let before = notes.count
        notes.removeAll { $0.id == id }
        guard notes.count != before else { return }
        Self.saveAll(notes, to: defaults)
    }

    public func note(for surah: Int, ayah: Int) -> V2AyahNote? {
        let key = V2AyahNote.key(surah: surah, ayah: ayah)
        return notes.first { $0.id == key }
    }

    public func notes(onPage page: Int) -> [V2AyahNote] {
        notes.filter { $0.pageNumber == page }
    }

    // MARK: - Nonisolated Persistence Helpers (Backup Service Compatible)

    nonisolated public static func sortedNotes(_ items: [V2AyahNote]) -> [V2AyahNote] {
        items.sorted { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.id < rhs.id
        }
    }

    nonisolated public static func loadAll(from defaults: UserDefaults = .standard) -> [V2AyahNote] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([V2AyahNote].self, from: data) else {
            return []
        }
        let cleaned = decoded.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return sortedNotes(cleaned)
    }

    nonisolated public static func saveAll(_ notes: [V2AyahNote], to defaults: UserDefaults = .standard) {
        let cleaned = sortedNotes(notes.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        if let data = try? JSONEncoder().encode(cleaned) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

// MARK: - Compact Tadabbur Note Editor Sheet

public struct V2AyahNoteEditorSheet: View {
    private let note: V2AyahNote
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onSave: (String) -> Void
    private let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draftText: String

    @MainActor
    public init(
        note: V2AyahNote,
        l10n: V2L10n,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onSave: @escaping (String) -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.note = note
        self.l10n = l10n
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onSave = onSave
        self.onDelete = onDelete
        _draftText = State(initialValue: note.text)
    }

    private var surahMeta: V2SurahMeta {
        V2MushafCatalog.surah(number: note.surahNumber)
    }

    private var ayahReferenceLabel: String {
        let raw = l10n.isArabic
            ? "\(surahMeta.nameAr) · آية \(note.ayahNumber) · \(l10n.t(.pageLabel)) \(note.pageNumber)"
            : "\(surahMeta.nameEn) \(note.surahNumber):\(note.ayahNumber) · \(l10n.t(.pageLabel)) \(note.pageNumber)"
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndicDigits)
    }

    public var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "note.text")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                    Text(ayahReferenceLabel)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.goldAccent)
                        .atharMonospacedDigits()
                    Spacer()
                }

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $draftText)
                        .font(.body)
                        .foregroundStyle(palette.primaryInk)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 140)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))

                    if draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(l10n.t(.notePlaceholder))
                            .font(.subheadline)
                            .foregroundStyle(palette.secondaryInk)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }

                HStack(spacing: 10) {
                    Button(role: .destructive) {
                        onDelete()
                        dismiss()
                    } label: {
                        Label(l10n.t(.deleteNote), systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.red.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onSave(draftText)
                        dismiss()
                    } label: {
                        Label(l10n.t(.saveNote), systemImage: "checkmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.activePrayerInk)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle(l10n.t(.editNote))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(l10n.t(.cancel)) { dismiss() }
                        .foregroundStyle(palette.secondaryInk)
                }
            }
        }
        .preferredColorScheme(palette.isLightPaper ? .light : .dark)
        .environment(\.colorScheme, palette.isLightPaper ? .light : .dark)
        .environment(\.layoutDirection, l10n.layoutDirection)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Reusable "My Notes" Browser List (Mushaf Hub & Favorites Sheet)

public struct V2AyahNotesBrowserView: View {
    @ObservedObject private var notesStore: V2AyahNotesStore
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onJumpToPage: (Int) -> Void

    @State private var editingNote: V2AyahNote?

    @MainActor
    public init(
        notesStore: V2AyahNotesStore,
        l10n: V2L10n,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onJumpToPage: @escaping (Int) -> Void
    ) {
        self.notesStore = notesStore
        self.l10n = l10n
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onJumpToPage = onJumpToPage
    }

    public var body: some View {
        Group {
            if notesStore.allNotes.isEmpty {
                emptyNotesState
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(notesStore.allNotes) { note in
                            noteRowCard(note)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .onAppear { notesStore.reload() }
        .sheet(item: $editingNote) { note in
            V2AyahNoteEditorSheet(
                note: note,
                l10n: l10n,
                palette: palette,
                useArabicIndicDigits: useArabicIndicDigits,
                onSave: { updatedText in
                    _ = notesStore.upsert(
                        surah: note.surahNumber,
                        ayah: note.ayahNumber,
                        page: note.pageNumber,
                        text: updatedText
                    )
                },
                onDelete: {
                    notesStore.delete(id: note.id)
                }
            )
        }
    }

    private func noteRowCard(_ note: V2AyahNote) -> some View {
        let surah = V2MushafCatalog.surah(number: note.surahNumber)
        let titleRaw = l10n.isArabic
            ? "\(surah.nameAr) · آية \(note.ayahNumber)"
            : "\(surah.nameEn) \(note.surahNumber):\(note.ayahNumber)"
        let title = DigitFormatter.format(titleRaw, useArabicIndic: useArabicIndicDigits)
        let pageLabel = DigitFormatter.format(
            "\(l10n.t(.pageLabel)) \(note.pageNumber)",
            useArabicIndic: useArabicIndicDigits
        )
        let dateLabel = l10n.gregorianShortDate(
            for: Date(timeIntervalSince1970: Double(note.updatedAt) / 1000.0),
            timeZone: .current,
            useArabicIndic: useArabicIndicDigits
        )

        return VStack(alignment: .leading, spacing: 8) {
            Button { onJumpToPage(note.pageNumber) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "note.text")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.goldAccent)
                        Text(title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                            .lineLimit(1)
                            .atharMonospacedDigits()
                        Spacer(minLength: 4)
                        Text(pageLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.emeraldAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.canvas, in: Capsule())
                            .atharMonospacedDigits()
                    }

                    Text(note.text)
                        .font(.subheadline)
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 12) {
                Text(dateLabel)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
                    .atharMonospacedDigits()
                Spacer()
                Button {
                    editingNote = note
                } label: {
                    Label(l10n.t(.editNote), systemImage: "pencil")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.canvas, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    notesStore.delete(id: note.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 26, height: 26)
                        .background(palette.canvas, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.t(.deleteNote))
            }
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private var emptyNotesState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "note.text")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(palette.goldAccent)
                .padding(18)
                .background(palette.surface, in: Circle())
                .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
            Text(l10n.t(.emptyNotesTitle))
                .font(.headline)
                .foregroundStyle(palette.primaryInk)
            Text(l10n.t(.emptyNotesSubtitle))
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
