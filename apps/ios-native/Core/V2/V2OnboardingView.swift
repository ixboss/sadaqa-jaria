// ============================================================================
// V2OnboardingView.swift — Hybrid <60s Onboarding UI:
// Step 1: Athkari Intent selector
// Step 2: 3-Tap Haptic Dhikr sensory moment
// Step 3: Ameen Live Location (zero CLGeocoder) / Offline City Picker +
//         Live Prayer Times Preview (12h Western + 123/١٢٣ toggle) +
//         Contextual Notification Primer.
// ============================================================================

import CoreLocation
import SwiftUI
import UserNotifications

// MARK: - One-Shot Offline Coordinate Locator (Zero CLGeocoder)

@MainActor
private final class V2OneShotLocationFetcher: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var isLocating = false
    @Published var statusNote: String?
    private var onCoordinate: ((CLLocationCoordinate2D) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func requestCurrentCity(onCoordinate: @escaping (CLLocationCoordinate2D) -> Void) {
        self.onCoordinate = onCoordinate
        isLocating = true
        statusNote = nil
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        default:
            isLocating = false
            statusNote = "Location off — pick any offline city below."
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.isLocating else { return }
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                manager.requestLocation()
            } else if status != .notDetermined {
                self.isLocating = false
                self.statusNote = "Location unavailable — select an offline city."
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coord = locations.first?.coordinate else { return }
        Task { @MainActor in
            self.isLocating = false
            self.onCoordinate?(coord)
            self.onCoordinate = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.isLocating = false
            self.statusNote = "Could not read GPS — choose an offline city below."
        }
    }
}

// MARK: - Hybrid Onboarding View

public struct V2OnboardingView: View {
    @ObservedObject private var store: V2OnboardingStore
    private let onComplete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var locator = V2OneShotLocationFetcher()

    public init(store: V2OnboardingStore, onComplete: @escaping () -> Void) {
        self.store = store
        self.onComplete = onComplete
    }

    private var palette: AtharTheme.Palette {
        AtharTheme.palette(for: colorScheme)
    }

    public var body: some View {
        VStack(spacing: 0) {
            stepHeader
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

            ScrollView {
                VStack(spacing: 20) {
                    switch store.currentStep {
                    case .intent:
                        intentStepView
                    case .dhikr:
                        dhikrStepView
                    case .locationPreview:
                        locationPreviewStepView
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }

            footerControls
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
        }
        .background(palette.canvas.ignoresSafeArea())
    }

    // MARK: - Header Progress

    private var stepHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ForEach(V2OnboardingStep.allCases, id: \.rawValue) { step in
                    Capsule()
                        .fill(step <= store.currentStep ? palette.emeraldAccent : palette.border)
                        .frame(height: 5)
                }
            }
            HStack {
                Text(store.currentStep.title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(DigitFormatter.format("\(store.currentStep.rawValue + 1)/3", useArabicIndic: store.useArabicIndicDigits))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                    .atharMonospacedDigits()
            }
        }
    }

    // MARK: - Step 1: Athkari Intent

    private var intentStepView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What brings you to Athar today?")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)

            ForEach(V2SpiritualIntent.allCases) { intent in
                let isSelected = store.selectedIntent == intent
                Button {
                    store.selectIntent(intent)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: intent.systemImage)
                            .font(.title3)
                            .foregroundStyle(isSelected ? palette.activePrayerInk : palette.goldAccent)
                            .frame(width: 40, height: 40)
                            .background(
                                isSelected ? palette.activePrayerHero : palette.canvas,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(intent.titleEn)
                                .font(.headline)
                                .foregroundStyle(palette.primaryInk)
                            Text(intent.titleAr)
                                .font(.subheadline)
                                .foregroundStyle(palette.secondaryInk)
                        }
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? palette.emeraldAccent : palette.border)
                    }
                    .padding(14)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isSelected ? palette.emeraldAccent : palette.border, lineWidth: isSelected ? 1.5 : 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Step 2: 3-Tap Haptic Dhikr

    private var dhikrStepView: some View {
        VStack(spacing: 22) {
            Text("Begin with three calm breaths of remembrance.")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)
                .multilineTextAlignment(.center)

            Button {
                store.recordDhikrTap()
            } label: {
                VStack(spacing: 10) {
                    Text(store.currentDhikrPhrase.arabic)
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(store.isDhikrComplete ? palette.activePrayerInk : palette.primaryInk)
                    Text(store.currentDhikrPhrase.transliteration)
                        .font(.headline)
                        .foregroundStyle(store.isDhikrComplete ? palette.activePrayerInk : palette.goldAccent)
                    Text(store.currentDhikrPhrase.meaning)
                        .font(.caption)
                        .foregroundStyle(store.isDhikrComplete ? palette.activePrayerInk.opacity(0.8) : palette.secondaryInk)
                }
                .frame(width: 220, height: 220)
                .background(
                    store.isDhikrComplete ? palette.activePrayerHero : palette.surface,
                    in: Circle()
                )
                .overlay(
                    Circle()
                        .strokeBorder(store.isDhikrComplete ? palette.activePrayerHero : palette.goldAccent, lineWidth: 2)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tap for Dhikr")

            HStack(spacing: 10) {
                ForEach(0..<V2OnboardingStore.dhikrTargetCount, id: \.self) { idx in
                    Circle()
                        .fill(idx < store.dhikrTapCount ? palette.emeraldAccent : palette.border)
                        .frame(width: 10, height: 10)
                }
            }

            Text(
                store.isDhikrComplete
                    ? "MashaAllah — ready to continue."
                    : DigitFormatter.format("Tap \(V2OnboardingStore.dhikrTargetCount - store.dhikrTapCount) more time(s)", useArabicIndic: store.useArabicIndicDigits)
            )
            .font(.footnote.weight(.medium))
            .foregroundStyle(palette.secondaryInk)
            .atharMonospacedDigits()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    // MARK: - Step 3: Live Location / Offline City & Prayer Preview

    private var locationPreviewStepView: some View {
        VStack(alignment: .leading, spacing: 14) {
            livePrayerPreviewCard

            HStack(spacing: 10) {
                Button {
                    locator.requestCurrentCity { coord in
                        store.selectNearestCity(coordinate: coord)
                    }
                } label: {
                    Label(locator.isLocating ? "Locating..." : "Use GPS Offline", systemImage: "location.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.activePrayerInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.setUseArabicIndicDigits(!store.useArabicIndicDigits)
                } label: {
                    Text(store.useArabicIndicDigits ? "١٢٣" : "123")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.goldAccent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Toggle Numeral Script")
            }

            if let note = locator.statusNote {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            }

            TextField("Search offline cities (Cairo, Makkah, London...)", text: $store.citySearchQuery)
                .textFieldStyle(.plain)
                .padding(12)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border))
                .foregroundStyle(palette.primaryInk)

            VStack(spacing: 6) {
                ForEach(store.filteredCities.prefix(5)) { city in
                    let isSelected = city.id == store.selectedCity.id
                    Button {
                        store.selectCity(city)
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
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(palette.emeraldAccent)
                            }
                        }
                        .padding(10)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            notificationPrimerCard
        }
    }

    private var livePrayerPreviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(store.selectedCity.nameEn) • \(store.selectedCity.nameAr)")
                        .font(.headline)
                        .foregroundStyle(palette.activePrayerInk)
                    Text(store.selectedCity.timezoneId)
                        .font(.caption)
                        .foregroundStyle(palette.activePrayerInk.opacity(0.75))
                }
                Spacer()
                Text(store.selectedMethod.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.activePrayerInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(palette.activePrayerInk.opacity(0.12), in: Capsule())
            }

            if let times = store.previewTimes {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(CorePrayerName.allCases) { prayer in
                        VStack(spacing: 2) {
                            Text(prayer.labelEn)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(palette.activePrayerInk.opacity(0.75))
                            Text(
                                DigitFormatter.formatEpochMs12h(
                                    times.timestampMs(for: prayer),
                                    timeZoneIdentifier: store.selectedCity.timezoneId,
                                    useArabicIndic: store.useArabicIndicDigits
                                )
                            )
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.activePrayerInk)
                            .atharMonospacedDigits()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(palette.activePrayerInk.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
        }
        .padding(14)
        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var notificationPrimerCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.badge.fill")
                .foregroundStyle(palette.goldAccent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Prayer Reminders")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text("Gentle local alerts before Adhan. Never tracked.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            }
            Spacer()
            Button(store.notificationsPrimerAccepted ? "Enabled" : "Allow") {
                store.setNotificationsPrimerAccepted(true)
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.goldAccent)
        }
        .padding(12)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border))
    }

    // MARK: - Footer

    private var footerControls: some View {
        HStack(spacing: 12) {
            if store.currentStep != .intent {
                Button("Back") {
                    store.previousStep()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            Button {
                if store.currentStep == .locationPreview {
                    store.completeOnboarding()
                    onComplete()
                } else {
                    store.advanceStep()
                }
            } label: {
                Text(store.currentStep == .locationPreview ? "Enter Athar" : "Continue")
                    .font(.headline)
                    .foregroundStyle(palette.activePrayerInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(
                        store.canAdvance ? palette.activePrayerHero : palette.border,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!store.canAdvance)
        }
    }
}
