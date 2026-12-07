// ============================================================================
// V2ToolsHubAndSearchView.swift — Phase 1 Slice 1.8b Tools Hub & Global FTS5
// Search view. Links Qibla, Hijri Calendar, Zakat, Khatmah, Reliability Center,
// `.sadaqa` v1 Backup, and Sources & Licenses; queries offline Quran & Athkar
// FTS5 via CoreAPI with jump-to-page and jump-to-dhikr callbacks.
// ============================================================================

import SwiftUI

// MARK: - 1. Global Offline FTS5 Search Engine & View

public struct V2GlobalSearchResults: Equatable, Sendable {
    public let query: String
    public let hits: [CoreSearchHitRecord]
    public let ayahs: [CoreAyahSearchHit]
    public let athkar: [CoreAthkarSearchHit]

    public var isEmpty: Bool { ayahs.isEmpty && athkar.isEmpty }
    public var totalCount: Int { ayahs.count + athkar.count }
}

public enum V2GlobalSearchEngine {
    public static func search(
        core: any CoreAPI,
        query: String,
        limitPerSection: UInt32 = 15
    ) -> V2GlobalSearchResults {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else {
            return V2GlobalSearchResults(query: "", hits: [], ayahs: [], athkar: [])
        }
        let hits = (try? core.searchContentFts(query: normalized, limit: limitPerSection * 2)) ?? []
        var ayahs: [CoreAyahSearchHit] = []
        var athkar: [CoreAthkarSearchHit] = []
        for hit in hits {
            if hit.kind == "ayah", let page = hit.page, let surah = hit.surah, let ayah = hit.ayah {
                ayahs.append(CoreAyahSearchHit(
                    ayahNumber: UInt32(hit.id) ?? ayah,
                    surah: surah,
                    numberInSurah: ayah,
                    page: page,
                    textUthmani: hit.snippet
                ))
            } else if hit.kind == "athkar" {
                athkar.append(CoreAthkarSearchHit(
                    itemId: hit.id,
                    categoryId: hit.categoryId ?? hit.title,
                    textAr: hit.snippet,
                    countTarget: 1
                ))
            }
        }
        return V2GlobalSearchResults(
            query: normalized,
            hits: hits,
            ayahs: Array(ayahs.prefix(Int(limitPerSection))),
            athkar: Array(athkar.prefix(Int(limitPerSection)))
        )
    }
}

public struct V2GlobalSearchView: View {
    private let core: any CoreAPI
    private let palette: AtharTheme.Palette
    @Binding private var query: String
    private let useArabicIndicDigits: Bool
    private let onSelectAyahPage: (Int) -> Void
    private let onSelectAthkarHit: (CoreAthkarSearchHit) -> Void

    public init(
        core: any CoreAPI,
        palette: AtharTheme.Palette,
        query: Binding<String>,
        useArabicIndicDigits: Bool,
        onSelectAyahPage: @escaping (Int) -> Void,
        onSelectAthkarHit: @escaping (CoreAthkarSearchHit) -> Void
    ) {
        self.core = core
        self.palette = palette
        _query = query
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onSelectAyahPage = onSelectAyahPage
        self.onSelectAthkarHit = onSelectAthkarHit
    }

    private var results: V2GlobalSearchResults {
        V2GlobalSearchEngine.search(core: core, query: query)
    }

    public var body: some View {
        List {
            if results.query.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Offline FTS5 Search")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text("Search Quran ayahs and Hisnul Muslim Athkar instantly with zero network calls.")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .listRowBackground(palette.surface)
                }
            } else if results.isEmpty {
                Section {
                    Text("No matches for \"\(results.query)\"")
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        .listRowBackground(palette.surface)
                }
            } else {
                if !results.ayahs.isEmpty {
                    Section("Quran Ayahs (\(DigitFormatter.format("\(results.ayahs.count)", useArabicIndic: useArabicIndicDigits)))") {
                        ForEach(results.ayahs) { hit in
                            Button {
                                onSelectAyahPage(Int(hit.page))
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(hit.textUthmani)
                                        .font(.body)
                                        .foregroundStyle(palette.primaryInk)
                                        .multilineTextAlignment(.trailing)
                                        .frame(maxWidth: .infinity, alignment: .trailing)
                                    Text(DigitFormatter.format("Surah \(hit.surah):\(hit.numberInSurah) • Page \(hit.page)", useArabicIndic: useArabicIndicDigits))
                                        .font(.caption2.weight(.semibold))
                                        .atharMonospacedDigits()
                                        .foregroundStyle(palette.goldAccent)
                                }
                            }
                            .listRowBackground(palette.surface)
                        }
                    }
                }

                if !results.athkar.isEmpty {
                    Section("Athkar (\(DigitFormatter.format("\(results.athkar.count)", useArabicIndic: useArabicIndicDigits)))") {
                        ForEach(results.athkar) { hit in
                            Button {
                                onSelectAthkarHit(hit)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(hit.textAr)
                                        .font(.body)
                                        .foregroundStyle(palette.primaryInk)
                                        .multilineTextAlignment(.trailing)
                                        .frame(maxWidth: .infinity, alignment: .trailing)
                                    Text(DigitFormatter.format("\(hit.categoryId) • Count \(hit.countTarget)", useArabicIndic: useArabicIndicDigits))
                                        .font(.caption2.weight(.semibold))
                                        .atharMonospacedDigits()
                                        .foregroundStyle(palette.emeraldAccent)
                                }
                            }
                            .listRowBackground(palette.surface)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(palette.canvas.ignoresSafeArea())
        .searchable(text: $query, prompt: "Search Quran & Athkar")
    }
}

// MARK: - 2. Tools Hub View

public struct V2ToolsHubView: View {
    private let core: any CoreAPI
    @ObservedObject private var todayViewModel: V2TodayViewModel
    private let defaults: UserDefaults
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onOpenReliability: () -> Void

    public init(
        core: any CoreAPI,
        todayViewModel: V2TodayViewModel,
        defaults: UserDefaults = .standard,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onOpenReliability: @escaping () -> Void
    ) {
        self.core = core
        self.todayViewModel = todayViewModel
        self.defaults = defaults
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onOpenReliability = onOpenReliability
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                NavigationLink {
                    V2QiblaCompassView(
                        core: core,
                        city: todayViewModel.city,
                        palette: palette,
                        useArabicIndicDigits: useArabicIndicDigits
                    )
                } label: {
                    toolRow(icon: "safari.fill", title: "Offline Qibla Compass", subtitle: "Kaaba bearing & distance • \(todayViewModel.city.nameEn)", accent: palette.emeraldAccent)
                }
                .buttonStyle(.plain)

                NavigationLink {
                    V2HijriCalendarView(
                        core: core,
                        defaults: defaults,
                        maghribTimestampMs: todayViewModel.prayerTimes?.maghrib,
                        timeZone: todayViewModel.city.timeZone,
                        palette: palette,
                        useArabicIndicDigits: useArabicIndicDigits
                    )
                } label: {
                    toolRow(icon: "calendar", title: "Hijri Calendar", subtitle: "±2 day moon-sighting offset & Maghrib rollover", accent: palette.goldAccent)
                }
                .buttonStyle(.plain)

                NavigationLink {
                    V2ZakatCalculatorView(palette: palette, useArabicIndicDigits: useArabicIndicDigits)
                } label: {
                    toolRow(icon: "scale.3d", title: "Zakat Calculator", subtitle: "85g Gold / 595g Silver nisab & 2.5% calculation", accent: palette.emeraldAccent)
                }
                .buttonStyle(.plain)

                NavigationLink {
                    V2KhatmahPlannerView(
                        core: core,
                        defaults: defaults,
                        palette: palette,
                        useArabicIndicDigits: useArabicIndicDigits
                    ) {
                        todayViewModel.refresh()
                    }
                } label: {
                    toolRow(icon: "book.pages.fill", title: "Khatmah Planner", subtitle: "604-page daily & per-prayer plan synced with Wird", accent: palette.goldAccent)
                }
                .buttonStyle(.plain)

                Button(action: onOpenReliability) {
                    toolRow(icon: "bell.badge.fill", title: "Adhan Reliability Center", subtitle: "58-slot queue, Time Sensitive & Fajr AlarmKit", accent: palette.emeraldAccent)
                }
                .buttonStyle(.plain)

                NavigationLink {
                    V2BackupManagerView(core: core, defaults: defaults, palette: palette) {
                        todayViewModel.syncFromDefaults()
                    }
                } label: {
                    toolRow(icon: "externaldrive.badge.checkmark", title: ".sadaqa v1 Backup", subtitle: "Data-only SHA-256 export & transactional restore", accent: palette.goldAccent)
                }
                .buttonStyle(.plain)

                NavigationLink {
                    V2SourcesAndLicensesView(palette: palette)
                } label: {
                    toolRow(icon: "doc.text.fill", title: "Sources & Licenses", subtitle: "KFGQPC QPC1, Al-Muyassar, Tanzil, Hisnul Muslim", accent: palette.secondaryInk)
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
    }

    private func toolRow(icon: String, title: String, subtitle: String, accent: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 40, height: 40)
                .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }
}
