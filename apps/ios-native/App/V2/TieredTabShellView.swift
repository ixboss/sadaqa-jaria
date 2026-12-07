// ============================================================================
// TieredTabShellView.swift — iOS 18+/26+ Flagship Navigation Shell.
// - iOS 26+: Native SwiftUI `TabView` (4 tabs + `Tab(role: .search)`).
//   NEVER replaces the system Liquid Glass tab bar on iOS 26+.
// - iOS 18-25: Solid opaque bar + `RefractiveGlass.metal` `layerEffect`
//   critically-damped spring lens (`dampingFraction: 1.0`, `bounce = 0`),
//   honoring `accessibilityReduceMotion` and `accessibilityReduceTransparency`.
// ============================================================================

import SwiftUI

public enum AtharShellTab: String, CaseIterable, Hashable, Sendable {
    case today
    case mushaf
    case athkar
    case tools
    case search

    public static let primaryTabs: [AtharShellTab] = [.today, .mushaf, .athkar, .tools]

    public var title: String {
        switch self {
        case .today: return "Today"
        case .mushaf: return "Mushaf"
        case .athkar: return "Athkar"
        case .tools: return "Tools"
        case .search: return "Search"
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

public struct TieredTabShellView: View {
    private let core: any CoreAPI
    private let defaults: UserDefaults

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage(V2ThemePreference.storageKey) private var themeRaw: String = V2ThemePreference.system.rawValue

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
    @State private var showLegacySearchSheet: Bool = false
    @State private var showOnboardingCover: Bool

    @MainActor
    public init(core: any CoreAPI, defaults: UserDefaults = .standard, showOnboardingIfNeeded: Bool = true) {
        self.core = core
        self.defaults = defaults
        let onboarding = V2OnboardingStore(core: core, defaults: defaults)
        let todayVM = V2TodayViewModel(core: core, defaults: defaults)
        let mushafVM = V2MushafViewModel(core: core) { [weak todayVM] in
            todayVM?.refresh()
        }
        let athkarVM = V2AthkarViewModel(core: core, defaults: defaults)
        let tasbih = V2TasbihStore(defaults: defaults)
        _onboardingStore = StateObject(wrappedValue: onboarding)
        _todayViewModel = StateObject(wrappedValue: todayVM)
        _mushafViewModel = StateObject(wrappedValue: mushafVM)
        _athkarViewModel = StateObject(wrappedValue: athkarVM)
        _tasbihStore = StateObject(wrappedValue: tasbih)
        _showOnboardingCover = State(initialValue: showOnboardingIfNeeded && !onboarding.isCompleted)
    }

    private var themePreference: V2ThemePreference {
        V2ThemePreference(rawValue: themeRaw) ?? .system
    }

    private var palette: AtharTheme.Palette {
        AtharTheme.palette(for: themePreference.preferredColorScheme ?? colorScheme)
    }

    public var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                ios26NativeTabShell
            } else {
                ios18RefractiveTabShell
            }
        }
        .sheet(isPresented: $showFavoritesSheet) {
            FavoritesSheetView(core: core, palette: palette, useArabicIndicDigits: todayViewModel.useArabicIndicDigits)
        }
        .sheet(isPresented: $showReliabilitySheet) {
            V2ReliabilityCenterView(
                core: core,
                todayViewModel: todayViewModel,
                palette: palette
            )
        }
        .sheet(isPresented: $showSettingsSheet) {
            V2SettingsView(
                core: core,
                todayViewModel: todayViewModel,
                defaults: defaults,
                palette: palette,
                onOpenReliability: { showReliabilitySheet = true }
            )
        }
        .preferredColorScheme(themePreference.preferredColorScheme)
        .fullScreenCover(isPresented: $showOnboardingCover) {
            V2OnboardingView(store: onboardingStore) {
                todayViewModel.syncFromDefaults()
                showOnboardingCover = false
            }
        }
    }

    // MARK: - iOS 26+ Native System TabView (Zero Custom Dock)

    @available(iOS 26.0, *)
    private var ios26NativeTabShell: some View {
        TabView(selection: $selectedTab) {
            Tab(AtharShellTab.today.title, systemImage: AtharShellTab.today.systemImage, value: AtharShellTab.today) {
                tabNavigationContainer(title: "Today") {
                    V2TodayBentoView(viewModel: todayViewModel, palette: palette) { tab in
                        selectedTab = tab
                    }
                }
            }

            Tab(AtharShellTab.mushaf.title, systemImage: AtharShellTab.mushaf.systemImage, value: AtharShellTab.mushaf) {
                tabNavigationContainer(title: "Mushaf") {
                    V2MushafPagerView(
                        viewModel: mushafViewModel,
                        palette: palette,
                        useArabicIndicDigits: todayViewModel.useArabicIndicDigits
                    )
                }
            }

            Tab(AtharShellTab.athkar.title, systemImage: AtharShellTab.athkar.systemImage, value: AtharShellTab.athkar) {
                tabNavigationContainer(title: "Athkar") {
                    V2AthkarHubView(
                        viewModel: athkarViewModel,
                        tasbihStore: tasbihStore,
                        palette: palette,
                        useArabicIndicDigits: todayViewModel.useArabicIndicDigits
                    )
                }
            }

            Tab(AtharShellTab.tools.title, systemImage: AtharShellTab.tools.systemImage, value: AtharShellTab.tools) {
                tabNavigationContainer(title: "Tools") {
                    toolsTabContent
                }
            }

            Tab(value: AtharShellTab.search, role: .search) {
                tabNavigationContainer(title: "Search") {
                    globalSearchContent
                }
            }
        }
        .tint(palette.goldAccent)
    }

    // MARK: - iOS 18.0-25.x Metal Refractive Glass Lens Fallback

    private var ios18RefractiveTabShell: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .today:
                    tabNavigationContainer(title: "Today") {
                        V2TodayBentoView(viewModel: todayViewModel, palette: palette) { tab in
                            selectedTab = tab
                        }
                    }
                case .mushaf:
                    tabNavigationContainer(title: "Mushaf") {
                        V2MushafPagerView(
                            viewModel: mushafViewModel,
                            palette: palette,
                            useArabicIndicDigits: todayViewModel.useArabicIndicDigits
                        )
                    }
                case .athkar:
                    tabNavigationContainer(title: "Athkar") {
                        V2AthkarHubView(
                            viewModel: athkarViewModel,
                            tasbihStore: tasbihStore,
                            palette: palette,
                            useArabicIndicDigits: todayViewModel.useArabicIndicDigits
                        )
                    }
                case .tools:
                    tabNavigationContainer(title: "Tools") {
                        toolsTabContent
                    }
                case .search:
                    tabNavigationContainer(title: "Search") {
                        globalSearchContent
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: (selectedTab == .mushaf && mushafViewModel.isCleanMode) ? 0 : 80)
            }

            if !(selectedTab == .mushaf && mushafViewModel.isCleanMode) {
                RefractiveLensTabBar(
                    selectedTab: $selectedTab,
                    palette: palette,
                    reduceMotion: reduceMotion,
                    reduceTransparency: reduceTransparency,
                    onSearchTap: { showLegacySearchSheet = true }
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .sheet(isPresented: $showLegacySearchSheet) {
            NavigationStack {
                globalSearchContent
                    .navigationTitle("Search")
            }
        }
    }

    private var toolsTabContent: some View {
        V2ToolsHubView(
            core: core,
            todayViewModel: todayViewModel,
            defaults: defaults,
            palette: palette,
            useArabicIndicDigits: todayViewModel.useArabicIndicDigits,
            onOpenReliability: { showReliabilitySheet = true }
        )
    }

    private var globalSearchContent: some View {
        V2GlobalSearchView(
            core: core,
            palette: palette,
            query: $searchQuery,
            useArabicIndicDigits: todayViewModel.useArabicIndicDigits,
            onSelectAyahPage: { page in
                mushafViewModel.goToPage(page)
                showLegacySearchSheet = false
                selectedTab = .mushaf
            },
            onSelectAthkarHit: { hit in
                let kind = V2AthkarCollectionKind(rawValue: hit.categoryId) ?? .morning
                athkarViewModel.startCollection(kind)
                showLegacySearchSheet = false
                selectedTab = .athkar
            }
        )
    }

    // MARK: - Top Header (Favorites & Settings live here, never in bottom bar)

    private func tabNavigationContainer<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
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
                        Button {
                            showFavoritesSheet = true
                        } label: {
                            Image(systemName: "bookmark.fill")
                                .foregroundStyle(palette.goldAccent)
                        }
                        .accessibilityLabel("Favorites")

                        Button {
                            showReliabilitySheet = true
                        } label: {
                            Image(systemName: "bell.badge.fill")
                                .foregroundStyle(palette.emeraldAccent)
                        }
                        .accessibilityLabel("Reliability Center")

                        Button {
                            showSettingsSheet = true
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .foregroundStyle(palette.primaryInk)
                        }
                        .accessibilityLabel("Settings")
                    }
                }
        }
    }
}

// MARK: - iOS 18-25 Metal Refractive Lens Bar

private struct RefractiveLensTabBar: View {
    @Binding var selectedTab: AtharShellTab
    let palette: AtharTheme.Palette
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let onSearchTap: () -> Void

    private let tabs = AtharShellTab.primaryTabs

    private var activeIndex: Int {
        tabs.firstIndex(of: selectedTab) ?? 0
    }

    private var springAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 1.0)
    }

    var body: some View {
        HStack(spacing: 10) {
            GeometryReader { geo in
                let count = max(tabs.count, 1)
                let slotWidth = geo.size.width / CGFloat(count)
                let lensWidth = max(slotWidth - 8, 44)
                let lensHeight = max(geo.size.height - 8, 40)
                let centerX = slotWidth * (CGFloat(activeIndex) + 0.5)
                let centerY = geo.size.height * 0.5

                HStack(spacing: 0) {
                    ForEach(tabs, id: \.self) { tab in
                        Button {
                            withAnimation(springAnimation) {
                                selectedTab = tab
                            }
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: tab.systemImage)
                                    .font(.system(size: 16, weight: .semibold))
                                Text(tab.title)
                                    .font(.caption2.weight(.semibold))
                            }
                            .foregroundStyle(selectedTab == tab ? palette.emeraldAccent : palette.secondaryInk)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(palette.surface)
                .modifier(
                    RefractiveLensEffectModifier(
                        enabled: !reduceMotion && !reduceTransparency,
                        lensCenter: CGPoint(x: centerX, y: centerY),
                        lensSize: CGSize(width: lensWidth, height: lensHeight),
                        cornerRadius: lensHeight * 0.5
                    )
                )
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(palette.border, lineWidth: 1)
                )
            }
            .frame(height: 58)

            Button(action: onSearchTap) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.goldAccent)
                    .frame(width: 56, height: 56)
                    .background(palette.surface, in: Circle())
                    .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Search")
        }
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
                ShaderLibrary.refractiveGlassLens(
                    .float2(lensCenter),
                    .float2(lensSize),
                    .float(cornerRadius),
                    .float(5.0),
                    .float(1.06)
                ),
                maxSampleOffset: CGSize(width: 12, height: 12)
            )
        } else {
            content
        }
    }
}

#Preview("Deep Forest Emerald") {
    TieredTabShellView(core: MockCoreAPI())
        .preferredColorScheme(.dark)
}

#Preview("Warm Paper") {
    TieredTabShellView(core: MockCoreAPI())
        .preferredColorScheme(.light)
}
