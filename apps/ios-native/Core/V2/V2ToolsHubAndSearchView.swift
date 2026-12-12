// ============================================================================
// V2ToolsHubAndSearchView.swift — Offline Tools Hub, Enriched Global FTS5
// Search (300ms debounce, quick chips, gold-highlighted snippets), and
// Segmented Favorites Sheet (`الآيات | الأذكار`).
// ============================================================================

import SwiftUI

// MARK: - 1. Global Offline FTS5 Search Engine & View

public struct V2GlobalSearchResults: Equatable, Sendable {
    public let query: String
    public let surahs: [V2SurahMeta]
    public let hits: [CoreSearchHitRecord]
    public let ayahs: [CoreAyahSearchHit]
    public let athkar: [CoreAthkarSearchHit]
    public var isEmpty: Bool { surahs.isEmpty && ayahs.isEmpty && athkar.isEmpty }
    public var totalCount: Int { surahs.count + ayahs.count + athkar.count }
}

public enum V2GlobalSearchEngine {
    public static let debounceMilliseconds: UInt64 = 300
    public static let quickSearchChips: [String] = ["آية الكرسي", "سورة الكهف", "الصبر", "أذكار الصباح", "دعاء السفر"]

    public static func sanitizeQuery(_ raw: String) -> String {
        let disallowed = CharacterSet(charactersIn: "\"*^():{}[]\\;")
        let cleaned = raw.unicodeScalars.map { disallowed.contains($0) ? " " : String($0) }.joined()
        return cleaned.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    public static func normalizeArabicForMatching(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x0610...0x061A).contains(v) || (0x064B...0x065F).contains(v) || v == 0x0670 || (0x06D6...0x06ED).contains(v) || v == 0x0640 {
                continue
            }
            switch scalar {
            case "ٱ", "أ", "إ", "آ": out.append("ا")
            case "ة": out.append("ه")
            case "ى": out.append("ي")
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func matchSurahs(query: String, limit: Int = 5) -> [V2SurahMeta] {
        let norm = normalizeArabicForMatching(DigitFormatter.toWestern(query))
        guard !norm.isEmpty else { return [] }
        let stripped = norm
            .replacingOccurrences(of: "سوره ", with: "")
            .replacingOccurrences(of: "surah ", with: "")
            .replacingOccurrences(of: "sura ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stripped.isEmpty else { return [] }
        let matches = V2MushafCatalog.surahs.filter { surah in
            let nameNorm = normalizeArabicForMatching(surah.nameAr)
            let shortNorm = nameNorm.replacingOccurrences(of: "سوره ", with: "")
            return nameNorm.contains(norm) || shortNorm.contains(stripped) || surah.nameEn.lowercased().contains(stripped) || "\(surah.number)" == stripped
        }
        return Array(matches.prefix(limit))
    }

    public static func search(core: any CoreAPI, query: String, limitPerSection: UInt32 = 15) -> V2GlobalSearchResults {
        let normalized = sanitizeQuery(query)
        guard !normalized.isEmpty else { return V2GlobalSearchResults(query: "", surahs: [], hits: [], ayahs: [], athkar: []) }
        let surahs = matchSurahs(query: normalized, limit: 5)
        let hits = (try? core.searchContentFts(query: normalized, limit: limitPerSection * 2)) ?? []
        var ayahs: [CoreAyahSearchHit] = []
        var athkar: [CoreAthkarSearchHit] = []
        for hit in hits {
            if hit.kind == "ayah", let page = hit.page, let surah = hit.surah, let ayah = hit.ayah {
                ayahs.append(CoreAyahSearchHit(ayahNumber: UInt32(hit.id) ?? ayah, surah: surah, numberInSurah: ayah, page: page, textUthmani: hit.snippet))
            } else if hit.kind == "athkar" {
                athkar.append(CoreAthkarSearchHit(itemId: hit.id, categoryId: hit.categoryId ?? hit.title, textAr: hit.snippet, countTarget: 1))
            }
        }
        return V2GlobalSearchResults(query: normalized, surahs: surahs, hits: hits, ayahs: Array(ayahs.prefix(Int(limitPerSection))), athkar: Array(athkar.prefix(Int(limitPerSection))))
    }

    public static func highlightedSnippet(_ text: String, query: String, highlightColor: Color) -> AttributedString {
        var attributed = AttributedString(text)
        let tokens = sanitizeQuery(query).split(separator: " ").map(String.init).filter { $0.count >= 2 }
        for token in tokens {
            var start = attributed.startIndex
            while start < attributed.endIndex,
                  let range = attributed[start..<attributed.endIndex].range(of: token, options: [.caseInsensitive, .diacriticInsensitive]) {
                attributed[range].foregroundColor = highlightColor
                attributed[range].font = .body.weight(.bold)
                start = range.upperBound
            }
        }
        return attributed
    }
}

public struct V2GlobalSearchView: View {
    private let core: any CoreAPI
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    @Binding private var query: String
    private let useArabicIndicDigits: Bool
    private let onSelectAyahPage: (Int) -> Void
    private let onSelectAthkarHit: (CoreAthkarSearchHit) -> Void
    @State private var debouncedQuery: String = ""

    @MainActor
    public init(
        core: any CoreAPI, l10n: V2L10n? = nil, palette: AtharTheme.Palette, query: Binding<String>,
        useArabicIndicDigits: Bool, onSelectAyahPage: @escaping (Int) -> Void, onSelectAthkarHit: @escaping (CoreAthkarSearchHit) -> Void
    ) {
        self.core = core; self.l10n = l10n ?? V2L10n(); self.palette = palette; _query = query
        self.useArabicIndicDigits = useArabicIndicDigits; self.onSelectAyahPage = onSelectAyahPage; self.onSelectAthkarHit = onSelectAthkarHit
    }

    private var results: V2GlobalSearchResults { V2GlobalSearchEngine.search(core: core, query: debouncedQuery) }

    public var body: some View {
        List {
            quickChipsSection
            if results.query.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l10n.t(.offlineFtsTitle)).font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk)
                        Text(l10n.t(.offlineFtsSubtitle)).font(.caption).foregroundStyle(palette.secondaryInk)
                    }.listRowBackground(palette.surface)
                }
            } else if results.isEmpty {
                Section {
                    Text("\(l10n.t(.noMatchesPrefix)) \"\(results.query)\"")
                        .font(.subheadline).foregroundStyle(palette.secondaryInk).listRowBackground(palette.surface)
                }
            } else {
                if !results.surahs.isEmpty {
                    Section("\(l10n.t(.surahsSection)) (\(DigitFormatter.format("\(results.surahs.count)", useArabicIndic: useArabicIndicDigits)))") {
                        ForEach(results.surahs) { surah in
                            Button { onSelectAyahPage(surah.startPage) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "book.closed.fill").foregroundStyle(palette.goldAccent)
                                    Text(DigitFormatter.format(
                                        l10n.isArabic ? "\(surah.nameAr) · \(l10n.t(.pageLabel)) \(surah.startPage)" : "\(surah.nameEn) · \(l10n.t(.pageLabel)) \(surah.startPage)",
                                        useArabicIndic: useArabicIndicDigits
                                    ))
                                    .font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk).atharMonospacedDigits()
                                    Spacer()
                                    Image(systemName: l10n.isArabic ? "chevron.left" : "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(palette.secondaryInk)
                                }
                            }.listRowBackground(palette.surface)
                        }
                    }
                }
                if !results.ayahs.isEmpty {
                    Section("\(l10n.t(.quranAyahs)) (\(DigitFormatter.format("\(results.ayahs.count)", useArabicIndic: useArabicIndicDigits)))") {
                        ForEach(results.ayahs) { hit in
                            Button { onSelectAyahPage(Int(hit.page)) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(V2GlobalSearchEngine.highlightedSnippet(hit.textUthmani, query: results.query, highlightColor: palette.goldAccent))
                                        .font(.body).foregroundStyle(palette.primaryInk)
                                        .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                                    Text(DigitFormatter.format("\(l10n.t(.surahLabel)) \(hit.surah):\(hit.numberInSurah) • \(l10n.t(.pageLabel)) \(hit.page)", useArabicIndic: useArabicIndicDigits))
                                        .font(.caption2.weight(.semibold)).atharMonospacedDigits().foregroundStyle(palette.goldAccent)
                                }
                            }.listRowBackground(palette.surface)
                        }
                    }
                }
                if !results.athkar.isEmpty {
                    Section("\(l10n.t(.athkarSection)) (\(DigitFormatter.format("\(results.athkar.count)", useArabicIndic: useArabicIndicDigits)))") {
                        ForEach(results.athkar) { hit in
                            Button { onSelectAthkarHit(hit) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(V2GlobalSearchEngine.highlightedSnippet(hit.textAr, query: results.query, highlightColor: palette.goldAccent))
                                        .font(.body).foregroundStyle(palette.primaryInk)
                                        .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                                    Text(DigitFormatter.format("\(hit.categoryId) • \(l10n.t(.countLabel)) \(hit.countTarget)", useArabicIndic: useArabicIndicDigits))
                                        .font(.caption2.weight(.semibold)).atharMonospacedDigits().foregroundStyle(palette.emeraldAccent)
                                }
                            }.listRowBackground(palette.surface)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.canvas.ignoresSafeArea())
        .searchable(text: $query, prompt: l10n.t(.searchPrompt))
        .task(id: query) {
            let cleaned = V2GlobalSearchEngine.sanitizeQuery(query)
            if cleaned.isEmpty { debouncedQuery = ""; return }
            try? await Task.sleep(nanoseconds: V2GlobalSearchEngine.debounceMilliseconds * 1_000_000)
            guard !Task.isCancelled else { return }
            debouncedQuery = cleaned
        }
    }

    private var quickChipsSection: some View {
        Section(l10n.t(.quickSearches)) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(V2GlobalSearchEngine.quickSearchChips, id: \.self) { chip in
                        let isSelected = debouncedQuery == chip
                        Button {
                            query = chip
                            debouncedQuery = V2GlobalSearchEngine.sanitizeQuery(chip)
                        } label: {
                            Text(chip)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isSelected ? palette.activePrayerInk : palette.goldAccent)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(isSelected ? palette.activePrayerHero : palette.canvas, in: Capsule())
                                .overlay(Capsule().strokeBorder(isSelected ? palette.activePrayerHero : palette.border, lineWidth: 1))
                        }.buttonStyle(.plain)
                    }
                }.padding(.vertical, 4)
            }.listRowBackground(palette.surface)
        }
    }
}

// MARK: - 2. Segmented Favorites Sheet (الآيات | الأذكار | ملاحظاتي)

public enum V2FavoritesSegment: String, CaseIterable, Identifiable, Sendable {
    case ayahs, athkar, notes
    public var id: String { rawValue }
}

public struct V2FavoritesSheetView: View {
    @Environment(\.dismiss) private var dismiss

    private let core: any CoreAPI
    @ObservedObject private var athkarViewModel: V2AthkarViewModel
    @ObservedObject private var ayahNotesStore: V2AyahNotesStore
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onSelectAyahPage: (Int) -> Void
    private let onSelectAthkarCollection: (V2AthkarCollectionKind) -> Void
    @State private var segment: V2FavoritesSegment = .ayahs

    @MainActor
    public init(
        core: any CoreAPI, athkarViewModel: V2AthkarViewModel, ayahNotesStore: V2AyahNotesStore? = nil, l10n: V2L10n, palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool, onSelectAyahPage: @escaping (Int) -> Void, onSelectAthkarCollection: @escaping (V2AthkarCollectionKind) -> Void
    ) {
        self.core = core; self.athkarViewModel = athkarViewModel; self.ayahNotesStore = ayahNotesStore ?? V2AyahNotesStore()
        self.l10n = l10n; self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits; self.onSelectAyahPage = onSelectAyahPage; self.onSelectAthkarCollection = onSelectAthkarCollection
    }

    private var savedBookmarks: [CoreBookmarkRecord] { ((try? core.listBookmarks()) ?? []).filter { !$0.deleted } }

    private var favoriteAthkarEntries: [(V2AthkarCollectionKind, V2AthkarItem)] {
        let favIds = athkarViewModel.favoriteItemIds
        guard !favIds.isEmpty else { return [] }
        var seen: Set<String> = []
        var matches: [(V2AthkarCollectionKind, V2AthkarItem)] = []
        for kind in V2AthkarCollectionKind.allCases {
            for item in athkarViewModel.items(for: kind) where favIds.contains(item.id) && seen.insert(item.id).inserted {
                matches.append((kind, item))
            }
        }
        return matches
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("", selection: $segment) {
                    Text(l10n.t(.favoritesAyahs)).tag(V2FavoritesSegment.ayahs)
                    Text(l10n.t(.favoritesAthkar)).tag(V2FavoritesSegment.athkar)
                    Text(l10n.t(.myNotes)).tag(V2FavoritesSegment.notes)
                }
                .pickerStyle(.segmented).padding(.horizontal, 16).padding(.top, 8)
                switch segment {
                case .ayahs: ayahsContent
                case .athkar: athkarContent
                case .notes:
                    V2AyahNotesBrowserView(
                        notesStore: ayahNotesStore,
                        l10n: l10n,
                        palette: palette,
                        useArabicIndicDigits: useArabicIndicDigits,
                        onJumpToPage: { page in
                            dismiss()
                            onSelectAyahPage(page)
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle(l10n.t(.favorites)).navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.canvas, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Text(l10n.t(.done))
                            .foregroundStyle(palette.goldAccent)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }
            }
        }
        .environment(\.layoutDirection, l10n.layoutDirection)
    }

    @ViewBuilder
    private var ayahsContent: some View {
        if savedBookmarks.isEmpty {
            emptyState(icon: "bookmark.slash", title: l10n.t(.emptyAyahsTitle), subtitle: l10n.t(.emptyAyahsSubtitle))
        } else {
            List(savedBookmarks) { bm in
                Button { dismiss(); onSelectAyahPage(Int(bm.page)) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(bm.labelAr ?? "\(l10n.t(.pageLabel)) \(bm.page)").font(.subheadline.weight(.semibold)).foregroundStyle(palette.primaryInk)
                            Text(DigitFormatter.format("\(l10n.t(.pageLabel)) \(bm.page)", useArabicIndic: useArabicIndicDigits))
                                .font(.caption).foregroundStyle(palette.goldAccent).atharMonospacedDigits()
                        }
                        Spacer()
                        Image(systemName: "bookmark.fill").foregroundStyle(palette.goldAccent)
                    }
                }.listRowBackground(palette.surface)
            }.scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    private var athkarContent: some View {
        if favoriteAthkarEntries.isEmpty {
            emptyState(icon: "heart.slash", title: l10n.t(.emptyAthkarTitle), subtitle: l10n.t(.emptyAthkarSubtitle))
        } else {
            List(favoriteAthkarEntries, id: \.1.id) { kind, item in
                Button { dismiss(); onSelectAthkarCollection(kind) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.textAr).font(.subheadline).foregroundStyle(palette.primaryInk).lineLimit(3)
                        Text(DigitFormatter.format("\(l10n.t(.countLabel)) \(item.countTarget)", useArabicIndic: useArabicIndicDigits))
                            .font(.caption2.weight(.semibold)).foregroundStyle(palette.emeraldAccent).atharMonospacedDigits()
                    }
                }.listRowBackground(palette.surface)
            }.scrollContentBackground(.hidden)
        }
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: icon).font(.system(size: 36, weight: .semibold)).foregroundStyle(palette.goldAccent)
                .padding(18).background(palette.surface, in: Circle()).overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
            Text(title).font(.headline).foregroundStyle(palette.primaryInk)
            Text(subtitle).font(.caption).foregroundStyle(palette.secondaryInk).multilineTextAlignment(.center).padding(.horizontal, 32)
            Spacer()
        }
    }
}

// MARK: - 3. Tools Hub View

public struct V2ToolsHubView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let core: any CoreAPI
    @ObservedObject private var todayViewModel: V2TodayViewModel
    @ObservedObject private var l10n: V2L10n
    private let defaults: UserDefaults
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onOpenReliability: () -> Void

    @MainActor
    public init(
        core: any CoreAPI, todayViewModel: V2TodayViewModel, l10n: V2L10n? = nil, defaults: UserDefaults = .standard,
        palette: AtharTheme.Palette, useArabicIndicDigits: Bool, onOpenReliability: @escaping () -> Void
    ) {
        self.core = core; self.todayViewModel = todayViewModel; self.l10n = l10n ?? V2L10n(); self.defaults = defaults
        self.palette = palette; self.useArabicIndicDigits = useArabicIndicDigits; self.onOpenReliability = onOpenReliability
    }

    public var body: some View {
        ScrollView {
            Group {
                if V2AdaptiveLayout.usesAdaptiveGrid(horizontalSizeClass: horizontalSizeClass) {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: V2AdaptiveLayout.toolsAdaptiveMinColumnWidth), spacing: 12)],
                        spacing: 12
                    ) {
                        toolsCards
                    }
                } else {
                    VStack(spacing: 12) {
                        toolsCards
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, V2TodaySpacing.tabBarBreathingInset)
        }
        .background(palette.canvas.ignoresSafeArea())
    }

    @ViewBuilder
    private var toolsCards: some View {
        NavigationLink { V2QiblaCompassView(core: core, city: todayViewModel.city, l10n: l10n, palette: palette, useArabicIndicDigits: useArabicIndicDigits) } label: {
            toolRow(icon: "safari.fill", title: l10n.t(.toolQiblaTitle), subtitle: "\(l10n.t(.toolQiblaSubtitle)) • \(l10n.cityName(todayViewModel.city))", accent: palette.emeraldAccent)
        }.buttonStyle(.plain)

        NavigationLink { V2HijriCalendarView(core: core, defaults: defaults, l10n: l10n, maghribTimestampMs: todayViewModel.prayerTimes?.maghrib, timeZone: todayViewModel.city.timeZone, palette: palette, useArabicIndicDigits: useArabicIndicDigits) } label: {
            toolRow(icon: "calendar", title: l10n.t(.toolHijriTitle), subtitle: l10n.t(.toolHijriSubtitle), accent: palette.goldAccent)
        }.buttonStyle(.plain)

        NavigationLink { V2ZakatCalculatorView(l10n: l10n, palette: palette, useArabicIndicDigits: useArabicIndicDigits) } label: {
            toolRow(icon: "scale.3d", title: l10n.t(.toolZakatTitle), subtitle: l10n.t(.toolZakatSubtitle), accent: palette.emeraldAccent)
        }.buttonStyle(.plain)

        NavigationLink { V2KhatmahPlannerView(core: core, defaults: defaults, l10n: l10n, palette: palette, useArabicIndicDigits: useArabicIndicDigits) { todayViewModel.refresh() } } label: {
            toolRow(icon: "book.pages.fill", title: l10n.t(.toolKhatmahTitle), subtitle: l10n.t(.toolKhatmahSubtitle), accent: palette.goldAccent)
        }.buttonStyle(.plain)

        Button(action: onOpenReliability) {
            toolRow(icon: "bell.badge.fill", title: l10n.t(.toolReliabilityTitle), subtitle: l10n.t(.toolReliabilitySubtitle), accent: palette.emeraldAccent)
        }.buttonStyle(.plain)

        NavigationLink { V2BackupManagerView(core: core, defaults: defaults, l10n: l10n, palette: palette) { todayViewModel.syncFromDefaults() } } label: {
            toolRow(icon: "externaldrive.badge.checkmark", title: l10n.t(.toolBackupTitle), subtitle: l10n.t(.toolBackupSubtitle), accent: palette.goldAccent)
        }.buttonStyle(.plain)

        NavigationLink { V2SourcesAndLicensesView(l10n: l10n, palette: palette) } label: {
            toolRow(icon: "doc.text.fill", title: l10n.t(.toolSourcesTitle), subtitle: l10n.t(.toolSourcesSubtitle), accent: palette.secondaryInk)
        }.buttonStyle(.plain)
    }

    private func toolRow(icon: String, title: String, subtitle: String, accent: Color) -> some View {
        let outerRadius: CGFloat = 18
        let cardPadding: CGFloat = 14
        let iconRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: cardPadding)

        return HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(accent)
                .frame(width: 40, height: 40).background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: iconRadius, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk)
                Text(subtitle).font(.caption).foregroundStyle(palette.secondaryInk)
            }
            Spacer()
            Image(systemName: l10n.isArabic ? "chevron.left" : "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(palette.secondaryInk)
        }
        .padding(cardPadding).frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: outerRadius, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }
}
