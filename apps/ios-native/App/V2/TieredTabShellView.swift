// ============================================================================
// TieredTabShellView.swift — iOS 18+/26+ Flagship Navigation Shell.
// - iOS 26+: Native SwiftUI `TabView` (4 tabs + `Tab(role: .search)`) with
//   LOCKED RTL tab bar order: Today ("اليوم") on RIGHT, .search circle on LEFT.
// - iOS 18-25: Solid opaque bar + `RefractiveGlass.metal` `layerEffect`
//   critically-damped spring lens matching the locked RTL order.
// ============================================================================

import SwiftUI

public enum AtharShellTab: String, CaseIterable, Hashable, Sendable {
    case today, mushaf, athkar, tools, search

    public static let primaryTabs: [AtharShellTab] = [.today, .mushaf, .athkar, .tools]
    /// Locked bottom bar direction: Today starts on RIGHT, `.search` glass circle is on LEFT.
    public static let lockedTabBarLayoutDirection: LayoutDirection = .rightToLeft
    /// Physical left-to-right visual order matching locked RTL TabView layout.
    public static let visualLeftToRightPrimaryTabs: [AtharShellTab] = [.tools, .athkar, .mushaf, .today]
    public static let isSearchOnLeft: Bool = true

    public var title: String {
        switch self {
        case .today: return "Today"
        case .mushaf: return "Mushaf"
        case .athkar: return "Athkar"
        case .tools: return "Tools"
        case .search: return "Search"
        }
    }

    @MainActor
    public func localizedTitle(_ l10n: V2L10n) -> String {
        switch self {
        case .today: return l10n.t(.tabToday)
        case .mushaf: return l10n.t(.tabMushaf)
        case .athkar: return l10n.t(.tabAthkar)
        case .tools: return l10n.t(.tabTools)
        case .search: return l10n.t(.tabSearch)
        }
    }

    public var systemImage: String {
        switch self {
        case .today: return "sun.horizon.fill"
        case .mushaf: return "book.closed.fill"
        case .athkar: return "hands.sparkles.fill"
        case .tools: return "safari.fill"
        case .search: return "magnifyingglass"
        }
    }
}

// MARK: - Concentric Corner Radii & Adaptive Layout Helpers (iOS 18+ Safe)

public extension AtharTheme {
    /// Explicit iOS 18+-safe concentric inner corner radius (`max(8, outer - padding)`).
    static func concentricInnerRadius(outer: CGFloat, padding: CGFloat, minimum: CGFloat = 8) -> CGFloat {
        max(minimum, outer - padding)
    }
}

public enum V2MushafSpreadMode: Equatable, Sendable {
    case singleCompact
    case singleCentered(maxWidth: CGFloat)
    case twoPageSpread
}

public enum V2AdaptiveLayout {
    public static let twoPageSpreadMinWidth: CGFloat = 840
    public static let singleRegularMaxWidth: CGFloat = 680
    public static let todayAdaptiveMinColumnWidth: CGFloat = 340
    public static let toolsAdaptiveMinColumnWidth: CGFloat = 320

    public static func usesAdaptiveGrid(horizontalSizeClass: UserInterfaceSizeClass?) -> Bool {
        horizontalSizeClass == .regular
    }

    public static func mushafSpreadMode(
        horizontalSizeClass: UserInterfaceSizeClass?,
        containerWidth: CGFloat
    ) -> V2MushafSpreadMode {
        guard horizontalSizeClass == .regular else { return .singleCompact }
        if containerWidth >= twoPageSpreadMinWidth {
            return .twoPageSpread
        }
        return .singleCentered(maxWidth: singleRegularMaxWidth)
    }

    /// RTL 2-page Madina Mushaf spread pairing: odd page on right (leading in RTL), even page on left.
    public static func spreadPagePair(
        for page: Int,
        minPage: Int = V2QPC1FontCache.minPage,
        maxPage: Int = V2QPC1FontCache.maxPage
    ) -> (rightPage: Int, leftPage: Int) {
        let clamped = min(max(page, minPage), maxPage)
        let rightPage = clamped.isMultiple(of: 2) ? max(minPage, clamped - 1) : clamped
        let leftPage = min(maxPage, rightPage + 1)
        return (rightPage, leftPage)
    }
}

public struct TieredTabShellView: View {
    private let core: any CoreAPI
    private let defaults: UserDefaults

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage(V2ThemePreference.storageKey) private var themeRaw: String = V2ThemePreference.system.rawValue

    @StateObject private var l10n: V2L10n
    @StateObject private var onboardingStore: V2OnboardingStore
    @StateObject private var todayViewModel: V2TodayViewModel
    @StateObject private var mushafViewModel: V2MushafViewModel
    @StateObject private var athkarViewModel: V2AthkarViewModel
    @StateObject private var tasbihStore: V2TasbihStore

    @State private var selectedTab: AtharShellTab = .today
    @State private var searchQuery: String = ""
    @State private var showFavoritesSheet: Bool = false
    @State private var showReliabilitySheet: Bool = false
    @State private var showSettingsSheet: Bool = false
    @State private var showQiblaSheet: Bool = false
    @State private var showTasbihSheet: Bool = false
    @State private var showLegacySearchSheet: Bool = false
    @State private var showFullScreenMushaf: Bool = false
    @State private var showOnboardingCover: Bool

    @MainActor
    public init(core: any CoreAPI, defaults: UserDefaults = .standard, showOnboardingIfNeeded: Bool = true) {
        self.core = core
        self.defaults = defaults
        let localization = V2L10n(defaults: defaults)
        let onboarding = V2OnboardingStore(core: core, defaults: defaults)
        let todayVM = V2TodayViewModel(core: core, defaults: defaults)
        let mushafVM = V2MushafViewModel(core: core, userDefaults: defaults) { [weak todayVM] in todayVM?.refresh() }
        let athkarVM = V2AthkarViewModel(core: core, defaults: defaults)
        let tasbih = V2TasbihStore(defaults: defaults)
        _l10n = StateObject(wrappedValue: localization)
        _onboardingStore = StateObject(wrappedValue: onboarding)
        _todayViewModel = StateObject(wrappedValue: todayVM)
        _mushafViewModel = StateObject(wrappedValue: mushafVM)
        _athkarViewModel = StateObject(wrappedValue: athkarVM)
        _tasbihStore = StateObject(wrappedValue: tasbih)
        _showOnboardingCover = State(initialValue: showOnboardingIfNeeded && !onboarding.isCompleted)
    }

    private var themePreference: V2ThemePreference { V2ThemePreference(rawValue: themeRaw) ?? .system }
    private var palette: AtharTheme.Palette { AtharTheme.palette(for: themePreference.preferredColorScheme ?? colorScheme) }

    public var body: some View {
        Group {
            if #available(iOS 26.0, *) { ios26NativeTabShell } else { ios18RefractiveTabShell }
        }
        .sheet(isPresented: $showFavoritesSheet) {
            V2FavoritesSheetView(
                core: core, athkarViewModel: athkarViewModel, ayahNotesStore: mushafViewModel.ayahNotesStore, l10n: l10n, palette: palette,
                useArabicIndicDigits: todayViewModel.useArabicIndicDigits,
                onSelectAyahPage: { page in
                    mushafViewModel.openPrimaryWirdPage(page)
                    selectedTab = .mushaf
                    showFullScreenMushaf = true
                },
                onSelectAthkarCollection: { kind in athkarViewModel.startCollection(kind); selectedTab = .athkar }
            )
        }
        .sheet(isPresented: $showReliabilitySheet) {
            V2ReliabilityCenterView(core: core, todayViewModel: todayViewModel, l10n: l10n, palette: palette)
                .environment(\.layoutDirection, l10n.layoutDirection)
        }
        .sheet(isPresented: $showSettingsSheet) {
            V2SettingsView(core: core, todayViewModel: todayViewModel, l10n: l10n, defaults: defaults, palette: palette) {
                showReliabilitySheet = true
            }
        }
        .sheet(isPresented: $showQiblaSheet) {
            NavigationStack {
                V2QiblaCompassView(
                    core: core, city: todayViewModel.city, l10n: l10n,
                    palette: palette, useArabicIndicDigits: todayViewModel.useArabicIndicDigits
                )
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(l10n.t(.done)) { showQiblaSheet = false }.foregroundStyle(palette.goldAccent)
                    }
                }
            }
            .environment(\.layoutDirection, l10n.layoutDirection)
        }
        .sheet(isPresented: $showTasbihSheet) {
            NavigationStack {
                V2HapticTasbihView(store: tasbihStore, palette: palette, useArabicIndicDigits: todayViewModel.useArabicIndicDigits)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(l10n.t(.done)) { showTasbihSheet = false }.foregroundStyle(palette.goldAccent)
                        }
                    }
            }
            .environment(\.layoutDirection, l10n.layoutDirection)
        }
        .preferredColorScheme(themePreference.preferredColorScheme)
        .fullScreenCover(isPresented: $showFullScreenMushaf) {
            V2MushafPagerView(
                viewModel: mushafViewModel, l10n: l10n, palette: palette,
                useArabicIndicDigits: todayViewModel.useArabicIndicDigits,
                onClose: { showFullScreenMushaf = false }
            )
        }
        .fullScreenCover(isPresented: $showOnboardingCover) {
            V2OnboardingView(store: onboardingStore) {
                todayViewModel.syncFromDefaults()
                showOnboardingCover = false
            }
        }
    }

    // MARK: - iOS 26+ Native System TabView (Locked RTL Bar Order)

    @available(iOS 26.0, *)
    private var ios26NativeTabShell: some View {
        TabView(selection: $selectedTab) {
            Tab(AtharShellTab.today.localizedTitle(l10n), systemImage: AtharShellTab.today.systemImage, value: AtharShellTab.today) {
                todayNavigationContainer { todayBentoContent }
            }
            Tab(AtharShellTab.mushaf.localizedTitle(l10n), systemImage: AtharShellTab.mushaf.systemImage, value: AtharShellTab.mushaf) {
                tabNavigationContainer(title: AtharShellTab.mushaf.localizedTitle(l10n)) {
                    mushafHubContent
                }
            }
            Tab(AtharShellTab.athkar.localizedTitle(l10n), systemImage: AtharShellTab.athkar.systemImage, value: AtharShellTab.athkar) {
                tabNavigationContainer(title: AtharShellTab.athkar.localizedTitle(l10n)) {
                    V2AthkarHubView(viewModel: athkarViewModel, tasbihStore: tasbihStore, palette: palette, useArabicIndicDigits: todayViewModel.useArabicIndicDigits)
                }
            }
            Tab(AtharShellTab.tools.localizedTitle(l10n), systemImage: AtharShellTab.tools.systemImage, value: AtharShellTab.tools) {
                tabNavigationContainer(title: AtharShellTab.tools.localizedTitle(l10n)) { toolsTabContent }
            }
            Tab(value: AtharShellTab.search, role: .search) {
                tabNavigationContainer(title: AtharShellTab.search.localizedTitle(l10n)) { globalSearchContent }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tint(palette.goldAccent)
        .environment(\.layoutDirection, AtharShellTab.lockedTabBarLayoutDirection)
    }

    // MARK: - iOS 18.0-25.x Metal Refractive Glass Lens Fallback (Locked RTL Bar Order)

    private var ios18RefractiveTabShell: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .today:
                    todayNavigationContainer { todayBentoContent }
                case .mushaf:
                    tabNavigationContainer(title: AtharShellTab.mushaf.localizedTitle(l10n)) {
                        mushafHubContent
                    }
                case .athkar:
                    tabNavigationContainer(title: AtharShellTab.athkar.localizedTitle(l10n)) {
                        V2AthkarHubView(viewModel: athkarViewModel, tasbihStore: tasbihStore, palette: palette, useArabicIndicDigits: todayViewModel.useArabicIndicDigits)
                    }
                case .tools:
                    tabNavigationContainer(title: AtharShellTab.tools.localizedTitle(l10n)) { toolsTabContent }
                case .search:
                    tabNavigationContainer(title: AtharShellTab.search.localizedTitle(l10n)) { globalSearchContent }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: (selectedTab == .mushaf && mushafViewModel.isCleanMode) ? 0 : 80)
            }

            if !(selectedTab == .mushaf && mushafViewModel.isCleanMode) {
                RefractiveLensTabBar(
                    selectedTab: $selectedTab, l10n: l10n, palette: palette,
                    reduceMotion: reduceMotion, reduceTransparency: reduceTransparency,
                    onSearchTap: { showLegacySearchSheet = true }
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .sheet(isPresented: $showLegacySearchSheet) {
            NavigationStack {
                globalSearchContent.navigationTitle(AtharShellTab.search.localizedTitle(l10n))
            }
            .environment(\.layoutDirection, l10n.layoutDirection)
        }
    }

    private var todayBentoContent: some View {
        V2TodayBentoView(
            viewModel: todayViewModel, l10n: l10n, palette: palette,
            onSelectTab: { selectedTab = $0 },
            onOpenQibla: { showQiblaSheet = true },
            onOpenTasbih: { showTasbihSheet = true },
            onOpenFavorites: { showFavoritesSheet = true },
            onOpenSettings: { showSettingsSheet = true },
            onOpenPostPrayerAthkar: {
                athkarViewModel.startCollection(.afterPrayer)
                selectedTab = .athkar
            },
            onOpenSurahAlKahf: {
                mushafViewModel.openEphemeralSunnahReading(page: V2JumuahKahfPolicy.alKahfStartPage)
                selectedTab = .mushaf
                showFullScreenMushaf = true
            }
        )
    }

    private func todayNavigationContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
        }
        .environment(\.layoutDirection, l10n.layoutDirection)
    }

    private var mushafHubContent: some View {
        V2MushafHubView(
            core: core, viewModel: mushafViewModel, l10n: l10n, defaults: defaults,
            palette: palette, useArabicIndicDigits: todayViewModel.useArabicIndicDigits
        ) { page in
            mushafViewModel.openPrimaryWirdPage(page)
            showFullScreenMushaf = true
        }
    }

    private var toolsTabContent: some View {
        V2ToolsHubView(
            core: core, todayViewModel: todayViewModel, l10n: l10n, defaults: defaults, palette: palette,
            useArabicIndicDigits: todayViewModel.useArabicIndicDigits,
            onOpenReliability: { showReliabilitySheet = true }
        )
    }

    private var globalSearchContent: some View {
        V2GlobalSearchView(
            core: core, l10n: l10n, palette: palette, query: $searchQuery,
            useArabicIndicDigits: todayViewModel.useArabicIndicDigits,
            onSelectAyahPage: { page in
                mushafViewModel.openPrimaryWirdPage(page); showLegacySearchSheet = false; selectedTab = .mushaf; showFullScreenMushaf = true
            },
            onSelectAthkarHit: { hit in
                athkarViewModel.startCollection(V2AthkarCollectionKind(rawValue: hit.categoryId) ?? .morning)
                showLegacySearchSheet = false; selectedTab = .athkar
            }
        )
    }

    // MARK: - Top Header (Inner content respects active AR/EN language direction)

    private func tabNavigationContainer<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvas.ignoresSafeArea())
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(palette.canvas, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button { showFavoritesSheet = true } label: {
                            Image(systemName: "bookmark.fill")
                                .foregroundStyle(palette.goldAccent)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(l10n.t(.favorites))

                        Button { showReliabilitySheet = true } label: {
                            Image(systemName: "bell.badge.fill")
                                .foregroundStyle(palette.emeraldAccent)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(l10n.t(.reliabilityCenter))

                        Button { showSettingsSheet = true } label: {
                            Image(systemName: "gearshape.fill")
                                .foregroundStyle(palette.primaryInk)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(l10n.t(.settings))
                    }
                }
        }
        .environment(\.layoutDirection, l10n.layoutDirection)
    }
}

// MARK: - iOS 18-25 Metal Refractive Lens Bar (Search Left, Today Right)

private struct RefractiveLensTabBar: View {
    @Binding var selectedTab: AtharShellTab
    @ObservedObject var l10n: V2L10n
    let palette: AtharTheme.Palette
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let onSearchTap: () -> Void

    private let visualTabs = AtharShellTab.visualLeftToRightPrimaryTabs
    private var activeIndex: Int { visualTabs.firstIndex(of: selectedTab) ?? (visualTabs.count - 1) }
    private var springAnimation: Animation? { reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 1.0) }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onSearchTap) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18, weight: .semibold)).foregroundStyle(palette.goldAccent)
                    .frame(width: 56, height: 56)
                    .background(palette.surface, in: Circle())
                    .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(l10n.t(.tabSearch))

            GeometryReader { geo in
                let count = max(visualTabs.count, 1)
                let slotWidth = geo.size.width / CGFloat(count)
                let lensWidth = max(slotWidth - 8, 44)
                let lensHeight = max(geo.size.height - 8, 40)
                let centerX = slotWidth * (CGFloat(activeIndex) + 0.5)
                let centerY = geo.size.height * 0.5

                HStack(spacing: 0) {
                    ForEach(visualTabs, id: \.self) { tab in
                        Button {
                            withAnimation(springAnimation) { selectedTab = tab }
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: tab.systemImage).font(.system(size: 16, weight: .semibold))
                                Text(tab.localizedTitle(l10n)).font(.caption2.weight(.semibold))
                            }
                            .foregroundStyle(selectedTab == tab ? palette.emeraldAccent : palette.secondaryInk)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(palette.surface)
                .modifier(RefractiveLensEffectModifier(
                    enabled: !reduceMotion && !reduceTransparency,
                    lensCenter: CGPoint(x: centerX, y: centerY),
                    lensSize: CGSize(width: lensWidth, height: lensHeight),
                    cornerRadius: lensHeight * 0.5
                ))
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(palette.border, lineWidth: 1))
            }
            .frame(height: 58)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct RefractiveLensEffectModifier: ViewModifier {
    let enabled: Bool
    let lensCenter: CGPoint
    let lensSize: CGSize
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        if enabled {
            content.layerEffect(
                ShaderLibrary.refractiveGlassLens(.float2(lensCenter), .float2(lensSize), .float(cornerRadius), .float(5.0), .float(1.06)),
                maxSampleOffset: CGSize(width: 12, height: 12)
            )
        } else {
            content
        }
    }
}

#Preview("Deep Forest Emerald") { TieredTabShellView(core: MockCoreAPI()).preferredColorScheme(.dark) }
#Preview("Warm Paper") { TieredTabShellView(core: MockCoreAPI()).preferredColorScheme(.light) }
