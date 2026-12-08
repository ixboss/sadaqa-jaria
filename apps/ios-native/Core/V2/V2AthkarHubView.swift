// ============================================================================
// V2AthkarHubView.swift — Wave 2.0c Athkar Hub.
// Displays inline Athkar search filter, time-of-day hero cards (Morning/Evening/
// Sleep/After-Prayer), Haptic Tasbih, Personal Duas (`أذكاري الخاصة`),
// 99 Asma Al-Husna (`أسماء الله الحسنى`), Ruqyah, and the 7 canonical Hisnul
// Muslim categories localized via V2L10n in AtharTheme tokens.
// ============================================================================

import SwiftUI

public struct V2AthkarHubView: View {
    @ObservedObject private var viewModel: V2AthkarViewModel
    @ObservedObject private var tasbihStore: V2TasbihStore
    @StateObject private var personalDuasStore: V2PersonalDuasStore
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode
    @State private var searchQuery: String = ""
    @State private var showTasbihSheet: Bool = false
    @State private var showPersonalDuasSheet: Bool = false
    @State private var showAsmaSheet: Bool = false

    @MainActor
    public init(
        viewModel: V2AthkarViewModel,
        tasbihStore: V2TasbihStore,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        personalDuasStore: V2PersonalDuasStore? = nil
    ) {
        self.viewModel = viewModel
        self.tasbihStore = tasbihStore
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        _personalDuasStore = StateObject(wrappedValue: personalDuasStore ?? V2PersonalDuasStore())
    }

    private var language: V2AppLanguagePreference { V2AppLanguagePreference(rawValue: appLanguageCode) ?? .arabic }
    private var isArabic: Bool { language == .arabic }
    private func label(_ ar: String, _ en: String) -> String { isArabic ? ar : en }

    private var recommendedKind: V2AthkarCollectionKind {
        viewModel.recommendedCollection()
    }

    private var trimmedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredDailyCollections: [V2AthkarCollectionKind] {
        guard !trimmedQuery.isEmpty else { return V2AthkarCollectionKind.dailyHeroCollections }
        let q = trimmedQuery.lowercased()
        return V2AthkarCollectionKind.dailyHeroCollections.filter {
            $0.titleAr.lowercased().contains(q) || $0.titleEn.lowercased().contains(q)
        }
    }

    private var filteredHisnulGroups: [V2HisnulGroup] {
        guard !trimmedQuery.isEmpty else { return viewModel.hisnulGroups }
        let q = trimmedQuery.lowercased()
        return viewModel.hisnulGroups.filter { group in
            group.nameAr.lowercased().contains(q)
                || group.nameEn.lowercased().contains(q)
                || group.items.contains { $0.textAr.lowercased().contains(q) || $0.titleAr.lowercased().contains(q) }
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                inlineSearchBar
                if !trimmedQuery.isEmpty {
                    inlineSearchHitsSection
                }
                if !filteredDailyCollections.isEmpty {
                    dailyHeroSection
                }
                if trimmedQuery.isEmpty {
                    personalAndAsmaRow
                    tasbihAndRuqyahSection
                }
                if !filteredHisnulGroups.isEmpty {
                    hisnulMuslimSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, V2TodaySpacing.tabBarBreathingInset)
        }
        .safeAreaPadding(.bottom, 28)
        .background(palette.canvas.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
        .sheet(item: $viewModel.activeSession) { _ in
            NavigationStack { V2AthkarReaderView(viewModel: viewModel, palette: palette, useArabicIndicDigits: useArabicIndicDigits) }
        }
        .sheet(isPresented: $showTasbihSheet) {
            NavigationStack { V2HapticTasbihView(store: tasbihStore, palette: palette, useArabicIndicDigits: useArabicIndicDigits) }
        }
        .sheet(isPresented: $showPersonalDuasSheet) {
            V2PersonalDuasSheetView(store: personalDuasStore, palette: palette, useArabicIndicDigits: useArabicIndicDigits) { items, idx in
                viewModel.openSession(id: "personal.duas", titleAr: "أذكاري الخاصة", titleEn: "Personal Duas", items: items)
                if items.indices.contains(idx) { viewModel.currentIndex = idx }
            }
        }
        .sheet(isPresented: $showAsmaSheet) {
            V2AsmaAlHusnaSheetView(palette: palette, useArabicIndicDigits: useArabicIndicDigits)
        }
    }

    // MARK: - Inline Athkar Search Filter

    private var inlineSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)
            TextField(label("ابحث في الأذكار وحصن المسلم...", "Filter Athkar & Hisnul Muslim..."), text: $searchQuery)
                .font(.subheadline)
                .foregroundStyle(palette.primaryInk)
            if !searchQuery.isEmpty {
                Button { searchQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(palette.secondaryInk)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var inlineSearchHitsSection: some View {
        let hits = viewModel.searchCoreAthkar(query: trimmedQuery, limit: 8)
        if !hits.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(label("نتائج الأذكار", "Matching Athkar"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.goldAccent)
                ForEach(hits, id: \.itemId) { hit in
                    Button {
                        let item = V2AthkarItem(
                            id: hit.itemId, categoryId: hit.categoryId,
                            titleAr: hit.categoryId.isEmpty ? "ذكر" : hit.categoryId, titleEn: "Search Result",
                            textAr: hit.textAr, transliteration: "", translationEn: "",
                            sourceAr: "حصن المسلم", sourceEn: "Hisnul Muslim", countTarget: max(1, Int(hit.countTarget))
                        )
                        viewModel.openSession(id: "search.\(hit.itemId)", titleAr: item.titleAr, titleEn: item.titleEn, items: [item])
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(hit.categoryId.isEmpty ? "ذكر" : hit.categoryId).font(.caption2.weight(.bold)).foregroundStyle(palette.goldAccent)
                            Text(hit.textAr).font(.subheadline).foregroundStyle(palette.primaryInk).lineLimit(2)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Daily Hero Cards (Morning / Evening / Sleep / After-Prayer)

    private var dailyHeroSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(V2L10n.text(.dailyAthkarTitle, language: language))
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(isArabic ? recommendedKind.titleAr : recommendedKind.titleEn)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(filteredDailyCollections) { kind in
                    dailyHeroCard(for: kind)
                }
            }
        }
    }

    private func dailySubtitle(for kind: V2AthkarCollectionKind) -> String {
        guard isArabic else { return kind.subtitleEn }
        switch kind {
        case .morning: return "من الفجر حتى الظهر"
        case .evening: return "من العصر حتى المغرب"
        case .sleep: return "تحصين قبل النوم"
        case .afterPrayer: return "أذكار دبر الصلوات"
        case .ruqyah: return "التحصين بالقرآن والسنة"
        }
    }

    private var isCircadianNight: Bool {
        V2CircadianNightPolicy.isNightWindow(defaults: .standard, fallbackKind: recommendedKind)
    }

    private func dailyHeroCard(for kind: V2AthkarCollectionKind) -> some View {
        let isHighlighted = kind == recommendedKind
        let activeSurface = AtharTheme.activeSurface(for: palette, isNightWindow: isCircadianNight)
        let progress = viewModel.collectionProgress(for: kind)
        let itemCount = viewModel.items(for: kind).count
        let percent = V2AthkarHubBadgePolicy.progressPercent(progress: progress)
        let isDone = V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: progress, itemCount: itemCount)
        let showPercentBadge = V2AthkarHubBadgePolicy.shouldShowProgressBadge(progress: progress)

        return Button {
            viewModel.startCollection(kind)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isHighlighted ? activeSurface.foreground : palette.goldAccent)
                    Spacer()
                    if isDone {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(isHighlighted ? activeSurface.foreground : palette.emeraldAccent)
                    } else if isHighlighted {
                        Text(label("الآن", "Now"))
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(activeSurface.badgeBackground, in: Capsule())
                            .foregroundStyle(activeSurface.badgeForeground)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(isArabic ? kind.titleAr : kind.titleEn)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(isHighlighted ? activeSurface.foreground : palette.primaryInk)
                        .lineLimit(1)
                    Text(dailySubtitle(for: kind))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isHighlighted ? activeSurface.foreground.opacity(0.84) : palette.secondaryInk)
                        .lineLimit(1)
                }

                HStack {
                    Text(viewModel.formattedNumber(itemCount, useArabicIndic: useArabicIndicDigits) + label(" ذكر", " dhikr"))
                        .font(.caption2.weight(.medium))
                        .atharMonospacedDigits()
                        .foregroundStyle(isHighlighted ? activeSurface.foreground.opacity(0.78) : palette.secondaryInk)
                    Spacer()
                    if showPercentBadge {
                        Text(viewModel.formattedNumber(percent, useArabicIndic: useArabicIndicDigits) + "%")
                            .font(.caption2.weight(.bold))
                            .atharMonospacedDigits()
                            .foregroundStyle(isHighlighted ? activeSurface.foreground : palette.emeraldAccent)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isHighlighted ? activeSurface.background : palette.surface,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        isHighlighted ? activeSurface.border : palette.border,
                        lineWidth: isHighlighted && activeSurface.isNightSoftened ? 1.25 : 1
                    )
            )
            .shadow(
                color: isHighlighted && activeSurface.isNightSoftened ? activeSurface.border.opacity(0.24) : .clear,
                radius: 8, x: 0, y: 2
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Personal Duas & 99 Asma Al-Husna Row

    private var personalAndAsmaRow: some View {
        HStack(spacing: 12) {
            featureMiniCard(
                icon: "text.badge.plus", accent: palette.goldAccent,
                badge: viewModel.formattedNumber(personalDuasStore.duas.count, useArabicIndic: useArabicIndicDigits),
                title: label("أذكاري الخاصة", "Personal Duas"),
                subtitle: label("أدعيتك المخصصة", "Custom & countable")
            ) { showPersonalDuasSheet = true }

            featureMiniCard(
                icon: "sparkles", accent: palette.emeraldAccent,
                badge: viewModel.formattedNumber(99, useArabicIndic: useArabicIndicDigits),
                title: label("أسماء الله الحسنى", "99 Names of Allah"),
                subtitle: label("دون اتصال بالإنترنت", "Offline with meanings")
            ) { showAsmaSheet = true }
        }
    }

    private func featureMiniCard(icon: String, accent: Color, badge: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(accent)
                    Spacer()
                    Text(badge).font(.caption2.weight(.bold)).atharMonospacedDigits().foregroundStyle(accent)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(palette.canvas, in: Capsule())
                }
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk).lineLimit(1)
                Text(subtitle).font(.caption2).foregroundStyle(palette.secondaryInk).lineLimit(1)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Haptic Tasbih Launcher & Ruqyah Entry

    private var tasbihAndRuqyahSection: some View {
        VStack(spacing: 12) {
            Button { showTasbihSheet = true } label: {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(palette.emeraldAccent.opacity(0.16)).frame(width: 44, height: 44)
                        Image(systemName: "hand.tap.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(palette.emeraldAccent)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(label("التسبيح الإلكتروني", "Haptic Tasbih"))
                            .font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk)
                        Text("\(isArabic ? tasbihStore.activePhraseAr : tasbihStore.activePhraseEn) • \(label("اليوم:", "Today:")) \(tasbihStore.formatted(tasbihStore.todayTotal, useArabicIndic: useArabicIndicDigits))")
                            .font(.caption).atharMonospacedDigits().foregroundStyle(palette.secondaryInk).lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: isArabic ? "chevron.left" : "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(palette.goldAccent)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button { viewModel.startCollection(.ruqyah) } label: {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(palette.goldAccent.opacity(0.16)).frame(width: 44, height: 44)
                        Image(systemName: V2AthkarCollectionKind.ruqyah.systemImage).font(.system(size: 18, weight: .semibold)).foregroundStyle(palette.goldAccent)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(label("الرقية الشرعية", "Ruqyah")).font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk)
                        Text(label("التحصين بالقرآن والسنة النبوية", V2AthkarCollectionKind.ruqyah.subtitleEn)).font(.caption).foregroundStyle(palette.secondaryInk)
                    }
                    Spacer()
                    Image(systemName: isArabic ? "chevron.left" : "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(palette.goldAccent)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Hisnul Muslim (Strictly 7 Canonical Grouped Categories)

    private var hisnulMuslimSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(label("حصن المسلم", "Hisnul Muslim"))
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(viewModel.formattedNumber(filteredHisnulGroups.count, useArabicIndic: useArabicIndicDigits) + label(" أبواب", " groups"))
                    .font(.caption.weight(.semibold))
                    .atharMonospacedDigits()
                    .foregroundStyle(palette.goldAccent)
            }

            VStack(spacing: 10) {
                ForEach(filteredHisnulGroups) { group in
                    hisnulGroupRow(group)
                }
            }
        }
    }

    private func hisnulGroupRow(_ group: V2HisnulGroup) -> some View {
        let completedCount = group.items.filter { viewModel.isItemCompleted($0) }.count
        let groupProgress = group.items.isEmpty ? 0.0 : Double(completedCount) / Double(group.items.count)
        let isDone = V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: groupProgress, itemCount: group.items.count)

        return Button {
            viewModel.startHisnulGroup(group)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: group.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.goldAccent)
                    .frame(width: 34, height: 34)
                    .background(palette.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(isArabic ? group.nameAr : group.nameEn)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Text(isArabic
                         ? "\(viewModel.formattedNumber(group.items.count, useArabicIndic: useArabicIndicDigits)) ذكر · حصن المسلم"
                         : "\(viewModel.formattedNumber(group.items.count, useArabicIndic: useArabicIndicDigits)) supplications")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()

                Text(viewModel.formattedNumber(group.items.count, useArabicIndic: useArabicIndicDigits))
                    .font(.caption.weight(.bold))
                    .atharMonospacedDigits()
                    .foregroundStyle(isDone ? palette.emeraldAccent : palette.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(palette.canvas, in: Capsule())

                Image(systemName: isDone ? "checkmark.circle.fill" : (isArabic ? "chevron.left" : "chevron.right"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isDone ? palette.emeraldAccent : palette.secondaryInk)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
