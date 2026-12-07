// ============================================================================
// V2SettingsView.swift — Full Production Settings Screen in AtharTheme.
// - Location: current city + offline V2OfflineCityCatalog picker (100% offline)
// - Prayer Calculation: Method + Asr Madhab (Shafi/Hanafi) with live resync
// - Display: Theme (System/Dark/Light), Language (AR/EN), 123/١٢٣ numerals
// - Shortcuts: Reliability Center, .sadaqa v1 Backup, Sources & Licenses
// ============================================================================

import SwiftUI

public enum V2ThemePreference: String, CaseIterable, Identifiable, Sendable {
    case system
    case dark
    case light

    public static let storageKey = "sadaqa.v2.prefs.theme"
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: return "System"
        case .dark: return "Dark Emerald"
        case .light: return "Warm Paper"
        }
    }

    public var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

public enum V2AppLanguagePreference: String, CaseIterable, Identifiable, Sendable {
    case arabic = "ar"
    case english = "en"

    public static let storageKey = "sadaqa.v2.prefs.language"
    public var id: String { rawValue }

    public var title: String {
        self == .arabic ? "العربية" : "English"
    }
}

public struct V2SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    private let core: any CoreAPI
    @ObservedObject private var todayViewModel: V2TodayViewModel
    private let defaults: UserDefaults
    private let palette: AtharTheme.Palette
    private let onOpenReliability: () -> Void

    @AppStorage(V2ThemePreference.storageKey) private var themeRaw: String = V2ThemePreference.system.rawValue
    @AppStorage(V2AppLanguagePreference.storageKey) private var languageRaw: String = V2AppLanguagePreference.arabic.rawValue
    @State private var showCityPicker: Bool = false

    public init(
        core: any CoreAPI,
        todayViewModel: V2TodayViewModel,
        defaults: UserDefaults = .standard,
        palette: AtharTheme.Palette,
        onOpenReliability: @escaping () -> Void
    ) {
        self.core = core
        self.todayViewModel = todayViewModel
        self.defaults = defaults
        self.palette = palette
        self.onOpenReliability = onOpenReliability
    }

    private var themeBinding: Binding<V2ThemePreference> {
        Binding(
            get: { V2ThemePreference(rawValue: themeRaw) ?? .system },
            set: { themeRaw = $0.rawValue }
        )
    }

    private var languageBinding: Binding<V2AppLanguagePreference> {
        Binding(
            get: { V2AppLanguagePreference(rawValue: languageRaw) ?? .arabic },
            set: { languageRaw = $0.rawValue }
        )
    }

    private var methodBinding: Binding<CoreCalculationMethod> {
        Binding(
            get: { todayViewModel.method },
            set: { newMethod in
                todayViewModel.updateMethod(newMethod)
                Task { await todayViewModel.resyncAdhanAlerts() }
            }
        )
    }

    private var madhabBinding: Binding<CoreMadhab> {
        Binding(
            get: { todayViewModel.madhab },
            set: { newMadhab in
                todayViewModel.updateMadhab(newMadhab)
                Task { await todayViewModel.resyncAdhanAlerts() }
            }
        )
    }

    private var arabicDigitsBinding: Binding<Bool> {
        Binding(
            get: { todayViewModel.useArabicIndicDigits },
            set: { enabled in
                todayViewModel.setUseArabicIndicDigits(enabled)
                Task { await todayViewModel.resyncAdhanAlerts() }
            }
        )
    }

    public var body: some View {
        NavigationStack {
            List {
                locationSection
                calculationSection
                displaySection
                shortcutsSection
            }
            .scrollContentBackground(.hidden)
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(palette.goldAccent)
                }
            }
            .sheet(isPresented: $showCityPicker) {
                V2OfflineCityPickerSheet(
                    selectedCity: todayViewModel.city,
                    palette: palette
                ) { chosen in
                    todayViewModel.updateCity(chosen)
                    Task { await todayViewModel.resyncAdhanAlerts() }
                }
            }
        }
    }

    // MARK: - Sections

    private var locationSection: some View {
        Section("Location (Offline)") {
            Button {
                showCityPicker = true
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(todayViewModel.city.nameEn) • \(todayViewModel.city.nameAr)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        Text("\(todayViewModel.city.countryEn) • \(todayViewModel.city.timezoneId)")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    Spacer()
                    Text("Change")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                }
            }
            .listRowBackground(palette.surface)
        }
    }

    private var calculationSection: some View {
        Section("Prayer Calculation") {
            Picker("Calculation Method", selection: methodBinding) {
                ForEach(CoreCalculationMethod.allCases, id: \.self) { method in
                    Text(Self.methodLabel(method)).tag(method)
                }
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)

            Picker("Asr Madhab", selection: madhabBinding) {
                Text("Standard (Shafi / Maliki / Hanbali)").tag(CoreMadhab.shafi)
                Text("Hanafi").tag(CoreMadhab.hanafi)
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)
        }
    }

    private var displaySection: some View {
        Section("Display & Numerals") {
            Picker("Theme", selection: themeBinding) {
                ForEach(V2ThemePreference.allCases) { pref in
                    Text(pref.title).tag(pref)
                }
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)

            Picker("App Language", selection: languageBinding) {
                ForEach(V2AppLanguagePreference.allCases) { lang in
                    Text(lang.title).tag(lang)
                }
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)

            Toggle(isOn: arabicDigitsBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Arabic-Indic Numerals (١٢٣)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Text("Default Western 123; syncs to Home & Lock Screen widgets.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .tint(palette.emeraldAccent)
            .listRowBackground(palette.surface)
        }
    }

    private var shortcutsSection: some View {
        Section("Alerts, Backup & Attribution") {
            Button {
                dismiss()
                onOpenReliability()
            } label: {
                Label("Adhan Reliability Center", systemImage: "bell.badge.fill")
                    .foregroundStyle(palette.emeraldAccent)
            }
            .listRowBackground(palette.surface)

            NavigationLink {
                V2BackupManagerView(core: core, defaults: defaults, palette: palette) {
                    todayViewModel.syncFromDefaults()
                    Task { await todayViewModel.resyncAdhanAlerts() }
                }
            } label: {
                Label(".sadaqa v1 Backup & Restore", systemImage: "externaldrive.badge.checkmark")
                    .foregroundStyle(palette.goldAccent)
            }
            .listRowBackground(palette.surface)

            NavigationLink {
                V2SourcesAndLicensesView(palette: palette)
            } label: {
                Label("Sources & Licenses", systemImage: "doc.text.fill")
                    .foregroundStyle(palette.primaryInk)
            }
            .listRowBackground(palette.surface)
        }
    }

    private static func methodLabel(_ method: CoreCalculationMethod) -> String {
        switch method {
        case .egyptian: return "Egyptian General Authority"
        case .ummAlQura: return "Umm Al-Qura (Makkah)"
        case .muslimWorldLeague: return "Muslim World League (MWL)"
        case .northAmerica: return "ISNA (North America)"
        case .karachi: return "University of Karachi"
        case .dubai: return "Dubai"
        case .kuwait: return "Kuwait"
        case .qatar: return "Qatar"
        case .singapore: return "Singapore"
        case .turkey: return "Diyanet (Turkey)"
        case .tehran: return "Tehran"
        case .moonsightingCommittee: return "Moonsighting Committee"
        }
    }
}

// MARK: - Offline City Picker Sheet (100% Offline)

private struct V2OfflineCityPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let selectedCity: V2OfflineCity
    let palette: AtharTheme.Palette
    let onSelect: (V2OfflineCity) -> Void

    @State private var query: String = ""

    private var filteredCities: [V2OfflineCity] {
        V2OfflineCityCatalog.search(query)
    }

    var body: some View {
        NavigationStack {
            List(filteredCities) { city in
                Button {
                    onSelect(city)
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(city.nameEn) • \(city.nameAr)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.primaryInk)
                            Text("\(city.countryEn) • \(city.timezoneId)")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                        Spacer()
                        if city.id == selectedCity.id {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(palette.emeraldAccent)
                        }
                    }
                }
                .listRowBackground(palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(palette.canvas.ignoresSafeArea())
            .searchable(text: $query, prompt: "Search city (offline)")
            .navigationTitle("Select City")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(palette.goldAccent)
                }
            }
        }
    }
}
