// ============================================================================
// V2SettingsView.swift — Full Production Settings Screen in AtharTheme.
// - Location: current city + offline V2OfflineCityCatalog picker (100% offline)
// - Prayer Calculation: Method + Asr Madhab (Shafi/Hanafi) with live resync
// - Display: Theme (System/Dark/Light), live AR/EN Language, 123/١٢٣ numerals
// - Shortcuts: Reliability Center, .sadaqa v1 Backup, Sources & Licenses
// ============================================================================

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public enum V2LegalURLs {
    public static let privacyPolicy = URL(string: "https://ixboss.github.io/sadaqa-jaria/privacy.html")!
    public static let support = URL(string: "https://ixboss.github.io/sadaqa-jaria/support.html")!
}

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

public struct V2SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    private let core: any CoreAPI
    @ObservedObject private var todayViewModel: V2TodayViewModel
    @ObservedObject private var l10n: V2L10n
    private let defaults: UserDefaults
    private let palette: AtharTheme.Palette
    private let onOpenReliability: () -> Void

    @AppStorage(V2ThemePreference.storageKey) private var themeRaw: String = V2ThemePreference.system.rawValue
    @AppStorage(V2MushafPageTurnMode.storageKey) private var pageTurnModeRaw: String = V2MushafPageTurnMode.horizontalSlide.rawValue
    @State private var showCityPicker: Bool = false
    @State private var diagnosticCopied: Bool = false
    @State private var alertPreferences: V2AlertPreferences
    @StateObject private var gpsLocator = V2GPSCityLocator()

    private func txt(_ ar: String, _ en: String) -> String { l10n.isArabic ? ar : en }

    @MainActor
    public init(
        core: any CoreAPI,
        todayViewModel: V2TodayViewModel,
        l10n: V2L10n? = nil,
        defaults: UserDefaults = .standard,
        palette: AtharTheme.Palette,
        onOpenReliability: @escaping () -> Void
    ) {
        self.core = core
        self.todayViewModel = todayViewModel
        self.l10n = l10n ?? V2L10n(defaults: defaults)
        self.defaults = defaults
        self.palette = palette
        self.onOpenReliability = onOpenReliability
        let notifService = V2AdhanNotificationService(defaults: defaults)
        _alertPreferences = State(initialValue: notifService.loadPreferences())
    }

    private var themeBinding: Binding<V2ThemePreference> {
        Binding(
            get: { V2ThemePreference(rawValue: themeRaw) ?? .system },
            set: { themeRaw = $0.rawValue }
        )
    }

    private var pageTurnModeBinding: Binding<V2MushafPageTurnMode> {
        Binding(
            get: { V2MushafPageTurnMode(rawValue: pageTurnModeRaw) ?? .horizontalSlide },
            set: { pageTurnModeRaw = $0.rawValue }
        )
    }

    private var languageBinding: Binding<V2AppLanguagePreference> {
        Binding(
            get: { l10n.language },
            set: { l10n.setLanguage($0) }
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

    private func updateAlertPreferences(_ mutate: (inout V2AlertPreferences) -> Void) {
        let service = V2AdhanNotificationService(defaults: defaults)
        var latest = service.loadPreferences()
        mutate(&latest)
        latest.useArabicIndicDigits = todayViewModel.useArabicIndicDigits
        alertPreferences = latest
        service.savePreferences(latest)
        Task { await todayViewModel.resyncAdhanAlerts(service: service) }
    }

    private var preAdhanBinding: Binding<Int> {
        Binding(
            get: {
                let current = alertPreferences.preAdhanMinutes
                return V2AlertPreferences.supportedPreAdhanOffsets.contains(current) ? current : 0
            },
            set: { newOffset in
                updateAlertPreferences { $0.preAdhanMinutes = newOffset }
            }
        )
    }

    private var fridayAlKahfBinding: Binding<Bool> {
        Binding(
            get: { alertPreferences.fridayAlKahfEnabled },
            set: { enabled in
                updateAlertPreferences { $0.fridayAlKahfEnabled = enabled }
            }
        )
    }

    private var sunnahMonThuBinding: Binding<Bool> {
        Binding(
            get: { alertPreferences.sunnahMonThuEnabled },
            set: { enabled in
                updateAlertPreferences { $0.sunnahMonThuEnabled = enabled }
            }
        )
    }

    private var whiteDaysBinding: Binding<Bool> {
        Binding(
            get: { alertPreferences.whiteDaysEnabled },
            set: { enabled in
                updateAlertPreferences { $0.whiteDaysEnabled = enabled }
            }
        )
    }

    public var body: some View {
        NavigationStack {
            List {
                locationSection
                calculationSection
                religiousRemindersSection
                displaySection
                shortcutsSection
                privacySupportAndDiagnosticsSection
            }
            .onAppear {
                alertPreferences = V2AdhanNotificationService(defaults: defaults).loadPreferences()
            }
            .scrollContentBackground(.hidden)
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle(l10n.t(.settings))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.t(.done)) { dismiss() }
                        .foregroundStyle(palette.goldAccent)
                }
            }
            .sheet(isPresented: $showCityPicker) {
                V2OfflineCityPickerSheet(
                    selectedCity: todayViewModel.city,
                    l10n: l10n,
                    palette: palette
                ) { chosen in
                    todayViewModel.updateCity(chosen)
                    Task { await todayViewModel.resyncAdhanAlerts() }
                }
            }
        }
        .environment(\.layoutDirection, l10n.layoutDirection)
    }

    // MARK: - Sections

    private var locationSection: some View {
        Section(l10n.t(.locationOffline)) {
            Button {
                showCityPicker = true
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(todayViewModel.city.localizedLocationTitle(isArabic: l10n.isArabic))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        Text(todayViewModel.city.localizedLocationSubtitle(isArabic: l10n.isArabic))
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    Spacer()
                    Text(l10n.t(.change))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                }
            }
            .listRowBackground(palette.surface)

            Button {
                gpsLocator.requestCurrentCity { coord in
                    todayViewModel.updateCityFromGPS(coordinate: coord)
                    Task { await todayViewModel.resyncAdhanAlerts() }
                }
            } label: {
                HStack(spacing: 10) {
                    if gpsLocator.isLocating {
                        ProgressView()
                            .controlSize(.small)
                            .tint(palette.emeraldAccent)
                    } else {
                        Image(systemName: "location.fill")
                            .foregroundStyle(palette.emeraldAccent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(txt(
                            gpsLocator.isLocating ? "جارٍ تحديد موقعك محلياً..." : "تحديث الموقع عبر GPS (دون إنترنت)",
                            gpsLocator.isLocating ? "Locating offline..." : "Refresh Location via GPS (Offline)"
                        ))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.emeraldAccent)
                        if let note = gpsLocator.statusNote {
                            Text(note)
                                .font(.caption2)
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }
                    Spacer()
                }
            }
            .disabled(gpsLocator.isLocating)
            .listRowBackground(palette.surface)
        }
    }

    private var calculationSection: some View {
        Section(l10n.t(.prayerCalculation)) {
            Picker(l10n.t(.calculationMethod), selection: methodBinding) {
                ForEach(CoreCalculationMethod.allCases, id: \.self) { method in
                    Text(l10n.methodLabel(method)).tag(method)
                }
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)

            Picker(l10n.t(.asrMadhab), selection: madhabBinding) {
                Text(l10n.t(.madhabStandard)).tag(CoreMadhab.shafi)
                Text(l10n.t(.madhabHanafi)).tag(CoreMadhab.hanafi)
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)
        }
    }

    private var religiousRemindersSection: some View {
        let arabicDigits = todayViewModel.useArabicIndicDigits
        return Section(l10n.t(.religiousRemindersSection)) {
            Picker(l10n.t(.preAdhanReminder), selection: preAdhanBinding) {
                ForEach(V2AlertPreferences.supportedPreAdhanOffsets, id: \.self) { minutes in
                    Text(l10n.preAdhanOptionLabel(minutes: minutes, useArabicIndic: arabicDigits))
                        .tag(minutes)
                }
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)

            Toggle(isOn: fridayAlKahfBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t(.fridayAlKahfReminder))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Text(DigitFormatter.format(l10n.t(.fridayAlKahfSubtitle), useArabicIndic: arabicDigits))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .tint(palette.emeraldAccent)
            .listRowBackground(palette.surface)

            Toggle(isOn: sunnahMonThuBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t(.sunnahMonThuReminder))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Text(DigitFormatter.format(l10n.t(.sunnahMonThuSubtitle), useArabicIndic: arabicDigits))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .tint(palette.emeraldAccent)
            .listRowBackground(palette.surface)

            Toggle(isOn: whiteDaysBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(DigitFormatter.format(l10n.t(.whiteDaysReminder), useArabicIndic: arabicDigits))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Text(DigitFormatter.format(l10n.t(.whiteDaysSubtitle), useArabicIndic: arabicDigits))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .tint(palette.emeraldAccent)
            .listRowBackground(palette.surface)
        }
    }

    private var displaySection: some View {
        Section(l10n.t(.displayAndNumerals)) {
            Picker(l10n.t(.themeLabel), selection: themeBinding) {
                ForEach(V2ThemePreference.allCases) { pref in
                    Text(l10n.themeTitle(pref)).tag(pref)
                }
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)

            Picker(l10n.t(.appLanguage), selection: languageBinding) {
                ForEach(V2AppLanguagePreference.allCases) { lang in
                    Text(lang.title).tag(lang)
                }
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)

            Toggle(isOn: arabicDigitsBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t(.arabicIndicNumerals))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                    Text(l10n.t(.arabicIndicSubtitle))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .tint(palette.emeraldAccent)
            .listRowBackground(palette.surface)

            Picker(l10n.t(.mushafPageTurnSection), selection: pageTurnModeBinding) {
                ForEach(V2MushafPageTurnMode.allCases) { mode in
                    Text(l10n.isArabic ? mode.titleAr : mode.titleEn).tag(mode)
                }
            }
            .foregroundStyle(palette.primaryInk)
            .tint(palette.goldAccent)
            .listRowBackground(palette.surface)
        }
    }

    private var shortcutsSection: some View {
        Section(l10n.t(.alertsBackupAttribution)) {
            Button {
                dismiss()
                onOpenReliability()
            } label: {
                Label(l10n.t(.adhanReliabilityCenter), systemImage: "bell.badge.fill")
                    .foregroundStyle(palette.emeraldAccent)
            }
            .listRowBackground(palette.surface)

            NavigationLink {
                V2BackupManagerView(core: core, defaults: defaults, l10n: l10n, palette: palette) {
                    todayViewModel.syncFromDefaults()
                    Task { await todayViewModel.resyncAdhanAlerts() }
                }
            } label: {
                Label(l10n.t(.backupAndRestore), systemImage: "externaldrive.badge.checkmark")
                    .foregroundStyle(palette.goldAccent)
            }
            .listRowBackground(palette.surface)

            NavigationLink {
                V2SourcesAndLicensesView(l10n: l10n, palette: palette)
            } label: {
                Label(l10n.t(.sourcesAndLicenses), systemImage: "doc.text.fill")
                    .foregroundStyle(palette.primaryInk)
            }
            .listRowBackground(palette.surface)
        }
    }

    private var privacySupportAndDiagnosticsSection: some View {
        Section(txt("عن مَثَاب والخصوصية", "About Mathab & Privacy")) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t(.brandName))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text(l10n.t(.brandTagline))
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()
                Text("v\(V2ReleaseTrain.marketingVersion)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                    .atharMonospacedDigits()
            }
            .listRowBackground(palette.surface)

            Link(destination: V2LegalURLs.privacyPolicy) {
                Label(txt("سياسة الخصوصية", "Privacy Policy"), systemImage: "hand.raised.fill")
                    .foregroundStyle(palette.emeraldAccent)
            }
            .listRowBackground(palette.surface)

            Link(destination: V2LegalURLs.support) {
                Label(txt("الدعم والمساعدة", "Support"), systemImage: "questionmark.circle.fill")
                    .foregroundStyle(palette.primaryInk)
            }
            .listRowBackground(palette.surface)

            Button {
                let snapshot = V2DiagnosticSnapshot.current(
                    defaults: defaults,
                    localeIdentifier: l10n.appLanguage
                ).sanitizedJSONString()
                #if canImport(UIKit)
                UIPasteboard.general.string = snapshot
                #endif
                diagnosticCopied = true
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label(
                            txt("نسخ لقطة التشخيص", "Copy Diagnostic Snapshot"),
                            systemImage: "doc.on.clipboard"
                        )
                        .foregroundStyle(palette.goldAccent)
                        Spacer()
                        if diagnosticCopied {
                            Text(txt("تم النسخ", "Copied"))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.emeraldAccent)
                        }
                    }
                    Text(txt(
                        "معلومات تقنية فقط (الإصدار والنظام) — بدون أي بيانات شخصية أو موقع جغرافي.",
                        "Technical metadata only (version & OS) — zero PII, zero GPS, zero user data."
                    ))
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
                }
            }
            .listRowBackground(palette.surface)
        }
    }
}

// MARK: - Offline City Picker Sheet (100% Offline)

private struct V2OfflineCityPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let selectedCity: V2OfflineCity
    @ObservedObject var l10n: V2L10n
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
                            Text(city.localizedLocationTitle(isArabic: l10n.isArabic))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.primaryInk)
                            Text(city.localizedLocationSubtitle(isArabic: l10n.isArabic))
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
            .searchable(text: $query, prompt: l10n.t(.searchCityOffline))
            .navigationTitle(l10n.t(.selectCity))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.t(.cancel)) { dismiss() }
                        .foregroundStyle(palette.goldAccent)
                }
            }
        }
        .environment(\.layoutDirection, l10n.layoutDirection)
    }
}
