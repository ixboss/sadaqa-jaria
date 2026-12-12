// ============================================================================
// V2MushafHubView.swift — Ameen-Style Mushaf Entry Hub (`قراءاتي | المصحف`):
// - Segmented control localized via V2L10n (`قراءاتي | المصحف` / `My Reads | Mushaf`).
// - `المصحف`: 114-Surah list (Arabic name, Makki/Madani, ayah count, start page)
//   + trailing 1-30 Juz quick-scrubber rail.
// - `قراءاتي`: Continue Reading hero card, active Khatmah progress card,
//   and recent bookmarks. Tapping any target opens full-screen Mushaf reader.
// ============================================================================

import SwiftUI

public enum V2MushafHubSegment: String, CaseIterable, Identifiable, Sendable {
    case mushaf
    case myReads
    case myNotes
    public var id: String { rawValue }
}

public struct V2MushafHubView: View {
    private let core: any CoreAPI
    @ObservedObject private var viewModel: V2MushafViewModel
    @ObservedObject private var l10n: V2L10n
    private let defaults: UserDefaults
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onOpenPage: (Int) -> Void

    @State private var segment: V2MushafHubSegment = .mushaf
    @State private var surahQuery: String = ""
    @State private var showKhatmahSheet: Bool = false
    @State private var khatmahState: V2KhatmahPlannerState
    @State private var visibleSurahNumbers: Set<Int> = [1]

    @MainActor
    public init(
        core: any CoreAPI,
        viewModel: V2MushafViewModel,
        l10n: V2L10n? = nil,
        defaults: UserDefaults = .standard,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onOpenPage: @escaping (Int) -> Void
    ) {
        self.core = core
        self.viewModel = viewModel
        self.l10n = l10n ?? V2L10n()
        self.defaults = defaults
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onOpenPage = onOpenPage
        _khatmahState = State(initialValue: V2KhatmahPlannerStorage.load(defaults: defaults, core: core))
    }

    nonisolated public static func qiraatiSubtitle(surah: V2SurahMeta, juz: Int, isArabic: Bool, useArabicIndic: Bool) -> String {
        let raw = isArabic ? "الجزء \(juz) · \(surah.nameAr)" : "Juz \(juz) · \(surah.nameEn)"
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    private var filteredSurahs: [V2SurahMeta] {
        let q = surahQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return V2MushafCatalog.surahs }
        return V2MushafCatalog.surahs.filter {
            $0.nameAr.contains(q) || $0.nameEn.localizedCaseInsensitiveContains(q) || "\($0.number)" == q
        }
    }

    private var activeBookmarks: [CoreBookmarkRecord] {
        viewModel.bookmarks.filter { !$0.deleted }
    }

    public var body: some View {
        VStack(spacing: 10) {
            Picker("", selection: $segment) {
                Text(l10n.isArabic ? "المصحف" : "Mushaf").tag(V2MushafHubSegment.mushaf)
                Text(l10n.isArabic ? "قراءاتي" : "My Reads").tag(V2MushafHubSegment.myReads)
                Text(l10n.t(.myNotes)).tag(V2MushafHubSegment.myNotes)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 8)

            switch segment {
            case .mushaf:
                mushafIndexBody
            case .myReads:
                myReadsBody
            case .myNotes:
                V2AyahNotesBrowserView(
                    notesStore: viewModel.ayahNotesStore,
                    l10n: l10n,
                    palette: palette,
                    useArabicIndicDigits: useArabicIndicDigits,
                    onJumpToPage: onOpenPage
                )
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .onAppear {
            khatmahState = V2KhatmahPlannerStorage.load(defaults: defaults, core: core)
            viewModel.reloadAyahNotes()
        }
        .sheet(isPresented: $showKhatmahSheet) {
            NavigationStack {
                V2KhatmahPlannerView(
                    core: core, defaults: defaults, l10n: l10n,
                    palette: palette, useArabicIndicDigits: useArabicIndicDigits
                ) {
                    khatmahState = V2KhatmahPlannerStorage.load(defaults: defaults, core: core)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(l10n.t(.done)) { showKhatmahSheet = false }.foregroundStyle(palette.goldAccent)
                    }
                }
            }
            .environment(\.layoutDirection, l10n.layoutDirection)
        }
    }

    // MARK: - 1. المصحف (114-Surah List + Trailing 1-30 Juz Quick-Scrubber Rail)

    private var activeVisibleJuz: Int {
        V2MushafHubJuzSync.activeJuz(
            visibleSurahNumbers: visibleSurahNumbers,
            filteredSurahs: filteredSurahs
        )
    }

    private var mushafIndexBody: some View {
        ScrollViewReader { scrollProxy in
            HStack(spacing: 0) {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredSurahs) { surah in
                            Button { onOpenPage(surah.startPage) } label: {
                                surahRow(surah)
                            }
                            .buttonStyle(.plain)
                            .id(surah.number)
                            .onAppear { visibleSurahNumbers.insert(surah.number) }
                            .onDisappear { visibleSurahNumbers.remove(surah.number) }
                        }
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 6)
                    .padding(.vertical, 6)
                }

                juzQuickScrubberRail(scrollProxy: scrollProxy)
                    .padding(.trailing, 6)
                    .padding(.vertical, 6)
            }
        }
    }

    private func surahRow(_ surah: V2SurahMeta) -> some View {
        let revLabel = l10n.isArabic
            ? (surah.isMeccan ? "مكية" : "مدنية")
            : (surah.isMeccan ? "Makki" : "Madani")
        let ayahsLabel = l10n.isArabic ? "\(surah.ayahCount) آية" : "\(surah.ayahCount) Ayahs"
        let pageLabel = DigitFormatter.format("\(l10n.t(.pageLabel)) \(surah.startPage)", useArabicIndic: useArabicIndicDigits)

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(palette.canvas)
                    .frame(width: 36, height: 36)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(palette.goldAccent.opacity(0.45), lineWidth: 1))
                Text(DigitFormatter.format("\(surah.number)", useArabicIndic: useArabicIndicDigits))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.goldAccent)
                    .atharMonospacedDigits()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(surah.nameAr)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                Text(DigitFormatter.format("\(revLabel) • \(ayahsLabel)", useArabicIndic: useArabicIndicDigits))
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
                    .atharMonospacedDigits()
            }

            Spacer(minLength: 4)

            Text(pageLabel)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.emeraldAccent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(palette.canvas, in: Capsule())
                .atharMonospacedDigits()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private func juzQuickScrubberRail(scrollProxy: ScrollViewProxy) -> some View {
        let highlightedJuz = activeVisibleJuz
        return VStack(spacing: 4) {
            Text(l10n.t(.mushafJuzLabel))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(palette.goldAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 30)
                .accessibilityIdentifier("v2.mushafHub.juzSpineHeader")

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 3) {
                    ForEach(1...30, id: \.self) { juz in
                        let isActive = (highlightedJuz == juz)
                        Button {
                            let targetSurah = V2MushafHubJuzSync.firstSurahNumber(forJuz: juz)
                            withAnimation(.easeInOut(duration: 0.2)) {
                                scrollProxy.scrollTo(targetSurah, anchor: .top)
                            }
                            onOpenPage(V2MushafCatalog.startPage(forJuz: juz))
                        } label: {
                            Text(DigitFormatter.format("\(juz)", useArabicIndic: useArabicIndicDigits))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(isActive ? palette.activePrayerInk : palette.goldAccent)
                                .frame(width: 26, height: 20)
                                .background(
                                    isActive ? palette.activePrayerHero : palette.surface,
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )
                                .atharMonospacedDigits()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(l10n.isArabic ? "الجزء \(juz)" : "Juz \(juz)")
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(width: 32)
    }

    // MARK: - 2. قراءاتي (Continue Reading Hero, Active Khatmah & Bookmarks)

    private var myReadsBody: some View {
        let currentSurah = V2MushafCatalog.surah(forPage: viewModel.currentPage)
        let currentJuz = V2MushafCatalog.juz(forPage: viewModel.currentPage)
        let khatmah = khatmahState
        let khatmahSnap = V2KhatmahPlannerEngine.evaluate(khatmah)
        let modeSummary = V2KhatmahPlannerEngine.compactModeSummary(
            state: khatmah, snapshot: khatmahSnap,
            isArabic: l10n.isArabic, useArabicIndic: useArabicIndicDigits
        )

        return ScrollView {
            VStack(spacing: 14) {
                // Continue Reading Hero
                Button { onOpenPage(viewModel.currentPage) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(l10n.isArabic ? "متابعة القراءة" : "Continue Reading", systemImage: "book.pages.fill")
                                .font(.caption.weight(.bold))
                            Spacer()
                            Text(DigitFormatter.format("\(l10n.t(.pageLabel)) \(viewModel.currentPage) / 604", useArabicIndic: useArabicIndicDigits))
                                .font(.caption.weight(.bold))
                                .atharMonospacedDigits()
                        }
                        Text(currentSurah.nameAr)
                            .font(.title2.weight(.heavy))
                        Text(Self.qiraatiSubtitle(surah: currentSurah, juz: currentJuz, isArabic: l10n.isArabic, useArabicIndic: useArabicIndicDigits))
                            .font(.caption)
                            .opacity(0.85)
                    }
                    .foregroundStyle(palette.activePrayerInk)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(.plain)

                // Active Khatmah Progress Card (opens interactive 3-mode Khatmah configurator sheet)
                Button { showKhatmahSheet = true } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label(l10n.isArabic ? "ختمة القرآن" : "Active Khatmah", systemImage: "chart.bar.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(palette.goldAccent)
                            Spacer()
                            Text(modeSummary)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.emeraldAccent)
                                .atharMonospacedDigits()
                            Image(systemName: l10n.isArabic ? "chevron.left" : "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.secondaryInk)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.canvas).frame(height: 8)
                                Capsule().fill(palette.emeraldAccent).frame(width: max(12, geo.size.width * khatmah.progressFraction), height: 8)
                            }
                        }
                        .frame(height: 8)
                        HStack {
                            Text(DigitFormatter.format(
                                l10n.isArabic ? "\(khatmah.completedPages) من 604 صفحة" : "\(khatmah.completedPages) of 604 pages",
                                useArabicIndic: useArabicIndicDigits
                            ))
                            Spacer()
                            Text(khatmah.mode.label(isArabic: l10n.isArabic))
                                .foregroundStyle(palette.goldAccent)
                        }
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                        .atharMonospacedDigits()
                    }
                    .padding(16)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                }
                .buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: 18))

                // Recent Bookmarks
                VStack(alignment: .leading, spacing: 10) {
                    Text(l10n.isArabic ? "العلامات المرجعية" : "Recent Bookmarks")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    if activeBookmarks.isEmpty {
                        Text(l10n.t(.emptyAyahsSubtitle))
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ForEach(activeBookmarks) { bm in
                            Button { onOpenPage(Int(bm.page)) } label: {
                                HStack {
                                    Image(systemName: "bookmark.fill").foregroundStyle(palette.goldAccent)
                                    Text(bm.labelAr ?? "\(l10n.t(.pageLabel)) \(bm.page)")
                                        .font(.subheadline.weight(.semibold)).foregroundStyle(palette.primaryInk)
                                    Spacer()
                                    Text(DigitFormatter.format("\(l10n.t(.pageLabel)) \(bm.page)", useArabicIndic: useArabicIndicDigits))
                                        .font(.caption).foregroundStyle(palette.goldAccent).atharMonospacedDigits()
                                }
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
            }
            .padding(16)
        }
    }
}
