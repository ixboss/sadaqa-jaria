// ============================================================================
// V2OnboardingStore.swift — 4-Screen <60s Offline Onboarding State Machine:
//   1. welcome   (First Breath + Privacy Trust + Continue/Skip)
//   2. location  (Equal-weight offline GPS + manual city picker + prayer preview)
//   3. dhikr     (Interactive 3-tap "سبحان الله" with .light -> .success haptic)
//   4. reminders (Pre-permission explainer before system notification prompt)
// Persists preferences in UserDefaults and publishes atomic `widget_snapshot.json`.
// ============================================================================

import CoreLocation
import Foundation

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Onboarding Types

public enum V2SpiritualIntent: String, CaseIterable, Codable, Identifiable, Sendable {
    case prayerFocus = "prayer_focus"
    case dailyQuran = "daily_quran"
    case athkarHabit = "athkar_habit"
    case all = "all"

    public var id: String { rawValue }

    public var titleEn: String {
        switch self {
        case .prayerFocus: return "Prayer Focus"
        case .dailyQuran: return "Daily Quran"
        case .athkarHabit: return "Athkar Habit"
        case .all: return "All Essentials"
        }
    }

    public var titleAr: String {
        switch self {
        case .prayerFocus: return "المحافظة على الصلاة"
        case .dailyQuran: return "ورد القرآن اليومي"
        case .athkarHabit: return "أذكار اليوم والليلة"
        case .all: return "الكل معاً"
        }
    }

    public var systemImage: String {
        switch self {
        case .prayerFocus: return "sun.horizon.fill"
        case .dailyQuran: return "book.closed.fill"
        case .athkarHabit: return "hands.sparkles.fill"
        case .all: return "sparkles"
        }
    }
}

public enum V2OnboardingStep: Int, CaseIterable, Comparable, Sendable {
    case welcome = 0
    case location = 1
    case dhikr = 2
    case reminders = 3

    public static func < (lhs: V2OnboardingStep, rhs: V2OnboardingStep) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var title: String {
        switch self {
        case .welcome: return V2L10n.brandNameEn
        case .location: return "Location & Prayer Times"
        case .dhikr: return "A Quiet Moment"
        case .reminders: return "Gentle Reminders"
        }
    }

    public var titleAr: String {
        switch self {
        case .welcome: return V2L10n.brandNameAr
        case .location: return "موقعك ومواقيت الصلاة"
        case .dhikr: return "لحظة ذكر"
        case .reminders: return "تنبيهات لطيفة"
        }
    }
}

public struct V2DhikrPhrase: Equatable, Sendable {
    public let arabic: String
    public let transliteration: String
    public let meaning: String

    public static let subhanAllah = V2DhikrPhrase(
        arabic: "سُبْحَانَ اللَّهِ",
        transliteration: "SubhanAllah",
        meaning: "Glory be to Allah"
    )

    public static let sequence: [V2DhikrPhrase] = [
        subhanAllah,
        subhanAllah,
        subhanAllah
    ]
}

// MARK: - Onboarding Store

@MainActor
public final class V2OnboardingStore: ObservableObject {
    public enum Keys {
        public static let completed = "sadaqa.v2.onboarding.completed"
        public static let intent = "sadaqa.v2.onboarding.intent"
        public static let cityId = "sadaqa.v2.onboarding.city_id"
        public static let method = "sadaqa.v2.onboarding.method"
        public static let arabicIndicDigits = "sadaqa.v2.prefs.arabic_indic_digits"
        public static let notificationsPrimerAccepted = "sadaqa.v2.onboarding.notifications_accepted"
    }

    public static let dhikrTargetCount = 3

    private let core: any CoreAPI
    private let defaults: UserDefaults
    private let publisher: V2WidgetSnapshotPublisher
    private let onHaptic: ((Int) -> Void)?

    @Published public private(set) var currentStep: V2OnboardingStep = .welcome
    @Published public var isCompleted: Bool
    @Published public var selectedIntent: V2SpiritualIntent
    @Published public private(set) var dhikrTapCount: Int = 0
    @Published public private(set) var selectedCity: V2OfflineCity
    @Published public private(set) var selectedMethod: CoreCalculationMethod
    @Published public var useArabicIndicDigits: Bool
    @Published public var notificationsPrimerAccepted: Bool
    @Published public var citySearchQuery: String = ""
    @Published public private(set) var previewTimes: CoreDayPrayerTimes?
    @Published public private(set) var lastPublishedSnapshot: CoreWidgetSnapshot?

    public init(
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        publisher: V2WidgetSnapshotPublisher? = nil,
        now: Date = Date(),
        onHaptic: ((Int) -> Void)? = nil
    ) {
        self.core = core
        self.defaults = defaults
        self.publisher = publisher ?? V2WidgetSnapshotPublisher(core: core)
        self.onHaptic = onHaptic

        self.isCompleted = defaults.bool(forKey: Keys.completed)

        if let rawIntent = defaults.string(forKey: Keys.intent),
           let parsedIntent = V2SpiritualIntent(rawValue: rawIntent) {
            self.selectedIntent = parsedIntent
        } else {
            self.selectedIntent = .all
        }

        let storedCity = V2GPSFixStore.storedCity(defaults: defaults) ?? V2OfflineCityCatalog.cairo
        self.selectedCity = storedCity

        if let rawMethod = defaults.string(forKey: Keys.method),
           let parsedMethod = CoreCalculationMethod(rawValue: rawMethod) {
            self.selectedMethod = parsedMethod
        } else {
            self.selectedMethod = storedCity.defaultMethod
        }

        self.useArabicIndicDigits = defaults.bool(forKey: Keys.arabicIndicDigits)
        self.notificationsPrimerAccepted = defaults.bool(forKey: Keys.notificationsPrimerAccepted)

        refreshPreview(now: now)
    }

    public var currentDhikrPhrase: V2DhikrPhrase {
        let index = min(dhikrTapCount, V2DhikrPhrase.sequence.count - 1)
        return V2DhikrPhrase.sequence[index]
    }

    public var dhikrProgress: Double {
        min(1.0, Double(dhikrTapCount) / Double(Self.dhikrTargetCount))
    }

    public var isDhikrComplete: Bool {
        dhikrTapCount >= Self.dhikrTargetCount
    }

    public var canAdvance: Bool {
        switch currentStep {
        case .welcome, .location, .reminders:
            return true
        case .dhikr:
            return isDhikrComplete
        }
    }

    public var filteredCities: [V2OfflineCity] {
        V2OfflineCityCatalog.search(citySearchQuery, limit: 15)
    }

    public var activePrayerConfig: CorePrayerConfig {
        selectedCity.prayerConfig(methodOverride: selectedMethod)
    }

    // MARK: - Step Actions

    public func selectIntent(_ intent: V2SpiritualIntent) {
        selectedIntent = intent
        defaults.set(intent.rawValue, forKey: Keys.intent)
    }

    public func recordDhikrTap() {
        guard dhikrTapCount < Self.dhikrTargetCount else { return }
        dhikrTapCount += 1
        if let onHaptic {
            onHaptic(dhikrTapCount)
        } else {
            triggerImpactHaptic(isFinal: dhikrTapCount >= Self.dhikrTargetCount)
        }
    }

    @discardableResult
    public func advanceStep() -> Bool {
        guard canAdvance else { return false }
        guard let next = V2OnboardingStep(rawValue: currentStep.rawValue + 1) else {
            return false
        }
        currentStep = next
        return true
    }

    public func previousStep() {
        guard let prev = V2OnboardingStep(rawValue: currentStep.rawValue - 1) else { return }
        currentStep = prev
    }

    public func selectCity(_ city: V2OfflineCity, now: Date = Date()) {
        selectedCity = city
        selectedMethod = city.defaultMethod
        defaults.set(city.id, forKey: Keys.cityId)
        V2GPSFixStore.clear(defaults: defaults) // manual pick drops any stale exact GPS fix
        defaults.set(city.defaultMethod.rawValue, forKey: Keys.method)
        refreshPreview(now: now)
        publishSnapshot(now: now)
    }

    @discardableResult
    public func selectNearestCity(coordinate: CLLocationCoordinate2D, now: Date = Date()) -> V2OfflineCity {
        // Offline Haversine nearest city; exact GPS lat/lon kept for prayer & Qibla math (no reverse geocoding).
        let nearest = V2OfflineCityCatalog.nearestCity(to: coordinate)
        selectCity(nearest.withExactCoordinate(lat: coordinate.latitude, lng: coordinate.longitude), now: now)
        V2GPSFixStore.save(lat: coordinate.latitude, lng: coordinate.longitude, cityId: nearest.id, defaults: defaults)
        return nearest
    }

    public func setMethod(_ method: CoreCalculationMethod, now: Date = Date()) {
        selectedMethod = method
        defaults.set(method.rawValue, forKey: Keys.method)
        refreshPreview(now: now)
        publishSnapshot(now: now)
    }

    public func setUseArabicIndicDigits(_ enabled: Bool, now: Date = Date()) {
        useArabicIndicDigits = enabled
        defaults.set(enabled, forKey: Keys.arabicIndicDigits)
        publishSnapshot(now: now)
    }

    public func setNotificationsPrimerAccepted(_ accepted: Bool) {
        notificationsPrimerAccepted = accepted
        defaults.set(accepted, forKey: Keys.notificationsPrimerAccepted)
    }

    public func refreshPreview(now: Date = Date()) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = selectedCity.timeZone
        let comps = calendar.dateComponents([.year, .month, .day], from: now)
        previewTimes = try? core.computePrayerTimes(
            year: Int32(comps.year ?? 2026),
            month: UInt32(comps.month ?? 1),
            day: UInt32(comps.day ?? 1),
            config: activePrayerConfig
        )
    }

    /// Skips remaining onboarding steps and lands cleanly on Today with offline defaults persisted.
    @discardableResult
    public func skipOnboarding(now: Date = Date()) -> CoreWidgetSnapshot? {
        completeOnboarding(now: now)
    }

    @discardableResult
    public func completeOnboarding(now: Date = Date()) -> CoreWidgetSnapshot? {
        defaults.set(selectedIntent.rawValue, forKey: Keys.intent)
        defaults.set(selectedCity.id, forKey: Keys.cityId)
        defaults.set(selectedMethod.rawValue, forKey: Keys.method)
        defaults.set(useArabicIndicDigits, forKey: Keys.arabicIndicDigits)
        defaults.set(notificationsPrimerAccepted, forKey: Keys.notificationsPrimerAccepted)
        defaults.set(true, forKey: Keys.completed)
        isCompleted = true
        return publishSnapshot(now: now)
    }

    @discardableResult
    public func publishSnapshot(now: Date = Date()) -> CoreWidgetSnapshot? {
        guard let result = try? publisher.publish(
            city: selectedCity,
            config: activePrayerConfig,
            useArabicIndicDigits: useArabicIndicDigits,
            now: now
        ) else {
            return nil
        }
        lastPublishedSnapshot = result.snapshot
        return result.snapshot
    }

    private func triggerImpactHaptic(isFinal: Bool) {
        #if canImport(UIKit)
        if isFinal {
            let notification = UINotificationFeedbackGenerator()
            notification.prepare()
            notification.notificationOccurred(.success)
        } else {
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.prepare()
            impact.impactOccurred()
        }
        #endif
    }
}
