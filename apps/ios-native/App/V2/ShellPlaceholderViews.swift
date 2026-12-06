// ============================================================================
// ShellPlaceholderViews.swift — Placeholder screens and header sheets wired to
// `CoreAPI` for `TieredTabShellView` (Today, Mushaf, Athkar, Tools, Search,
// Favorites, Settings).
// ============================================================================

import SwiftUI

struct TodayPlaceholderView: View {
    let core: any CoreAPI
    let palette: AtharTheme.Palette
    let useArabicIndicDigits: Bool

    private var prayerTimes: CoreDayPrayerTimes? {
        try? core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)
    }

    private var hijriDate: CoreHijriDate? {
        try? core.convertToHijri(year: 2026, month: 3, day: 15, offsetDays: 0)
    }

    private var progress: CoreUserProgress? {
        try? core.getReadingProgress()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Next Prayer • Asr")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if let hijriDate {
                            Text(DigitFormatter.format("\(hijriDate.day) \(hijriDate.monthNameAr) \(hijriDate.year)", useArabicIndic: useArabicIndicDigits))
                                .font(.caption.weight(.medium))
                                .atharMonospacedDigits()
                        }
                    }
                    Text(DigitFormatter.formatEpochMs12h(prayerTimes?.asr ?? 0, timeZoneIdentifier: "Africa/Cairo", useArabicIndic: useArabicIndicDigits))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .atharMonospacedDigits()
                    Text("Cairo • Egyptian General Authority")
                        .font(.caption)
                }
                .foregroundStyle(palette.activePrayerInk)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Continue Reading")
                        .font(.headline)
                        .foregroundStyle(palette.primaryInk)
                    Text(DigitFormatter.format("Page \(progress?.page ?? 1) • Line \(progress?.lineNumber ?? 1)", useArabicIndic: useArabicIndicDigits))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        .atharMonospacedDigits()
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(16)
        }
    }
}

struct MushafPlaceholderView: View {
    let core: any CoreAPI
    let palette: AtharTheme.Palette
    let useArabicIndicDigits: Bool

    var body: some View {
        let progress = try? core.getReadingProgress()
        VStack(spacing: 12) {
            Text("القرآن الكريم")
                .font(.title2.weight(.bold))
                .foregroundStyle(palette.primaryInk)
            Text(DigitFormatter.format("Page \(progress?.page ?? 1)", useArabicIndic: useArabicIndicDigits))
                .font(.subheadline)
                .foregroundStyle(palette.goldAccent)
                .atharMonospacedDigits()
        }
        .padding()
    }
}

struct AthkarPlaceholderView: View {
    let core: any CoreAPI
    let palette: AtharTheme.Palette
    let useArabicIndicDigits: Bool

    var body: some View {
        let items = (try? core.searchAthkar(query: "morning", limit: 10)) ?? []
        List(items) { item in
            VStack(alignment: .leading, spacing: 6) {
                Text(item.textAr)
                    .font(.body)
                    .foregroundStyle(palette.primaryInk)
                Text(DigitFormatter.format("Count: \(item.countTarget)", useArabicIndic: useArabicIndicDigits))
                    .font(.caption)
                    .foregroundStyle(palette.goldAccent)
                    .atharMonospacedDigits()
            }
            .listRowBackground(palette.surface)
        }
        .scrollContentBackground(.hidden)
    }
}

struct ToolsPlaceholderView: View {
    let core: any CoreAPI
    let palette: AtharTheme.Palette
    let useArabicIndicDigits: Bool

    var body: some View {
        let qibla = try? core.computeQibla(lat: 30.0444, lng: 31.2357)
        VStack(spacing: 12) {
            Text("Qibla Bearing")
                .font(.headline)
                .foregroundStyle(palette.primaryInk)
            Text(DigitFormatter.format(String(format: "%.1f° • %.0f km", qibla?.bearingDegrees ?? 0, qibla?.distanceKm ?? 0), useArabicIndic: useArabicIndicDigits))
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.goldAccent)
                .atharMonospacedDigits()
        }
        .padding(20)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding()
    }
}

struct SearchPlaceholderView: View {
    let core: any CoreAPI
    let palette: AtharTheme.Palette
    @Binding var query: String
    let useArabicIndicDigits: Bool

    var body: some View {
        let ayahs = (try? core.searchAyahs(query: query, limit: 10)) ?? []
        let athkar = (try? core.searchAthkar(query: query, limit: 10)) ?? []
        List {
            if !ayahs.isEmpty {
                Section("Ayahs") {
                    ForEach(ayahs) { hit in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(hit.textUthmani).foregroundStyle(palette.primaryInk)
                            Text(DigitFormatter.format("Surah \(hit.surah):\(hit.numberInSurah) • Page \(hit.page)", useArabicIndic: useArabicIndicDigits))
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                                .atharMonospacedDigits()
                        }
                        .listRowBackground(palette.surface)
                    }
                }
            }
            if !athkar.isEmpty {
                Section("Athkar") {
                    ForEach(athkar) { hit in
                        Text(hit.textAr)
                            .foregroundStyle(palette.primaryInk)
                            .listRowBackground(palette.surface)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .searchable(text: $query, prompt: "Search Quran, Athkar, Cities")
    }
}

struct FavoritesSheetView: View {
    let core: any CoreAPI
    let palette: AtharTheme.Palette
    let useArabicIndicDigits: Bool

    var body: some View {
        let bookmarks = (try? core.listBookmarks()) ?? []
        NavigationStack {
            List(bookmarks) { bm in
                VStack(alignment: .leading, spacing: 4) {
                    Text(bm.labelAr ?? "Bookmark")
                        .foregroundStyle(palette.primaryInk)
                    Text(DigitFormatter.format("Page \(bm.page)", useArabicIndic: useArabicIndicDigits))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                        .atharMonospacedDigits()
                }
                .listRowBackground(palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(palette.canvas)
            .navigationTitle("Favorites")
        }
    }
}

struct SettingsSheetView: View {
    let palette: AtharTheme.Palette
    @Binding var useArabicIndicDigits: Bool

    var body: some View {
        NavigationStack {
            Form {
                Toggle("Arabic-Indic Numerals (١٢٣)", isOn: $useArabicIndicDigits)
            }
            .scrollContentBackground(.hidden)
            .background(palette.canvas)
            .navigationTitle("Settings")
        }
    }
}
