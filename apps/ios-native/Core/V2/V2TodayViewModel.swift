// ============================================================================
// V2TodayViewModel.swift — Gravity-Responsive Bento Today ViewModel:
// - Gravity priority (.critical <=30m vs .restful >30m) + 90s grace guard
// - Smart Time-of-Day context pill, Maghrib-rolled Hijri, Qibla glance, Midnight
// - Daily Inspiration 3-tab selector (Ayah | Hadith | Dua) + Ramadan Countdown
// - Explicit Edit Mode (locked Next Prayer anchor) + 4-state Salah Check-In
// - Atomic `widget_snapshot.json` publisher on city/method/schedule/digit change
// ============================================================================

import CoreLocation
import Foundation

public enum V2TodayGravityMode: String, Equatable, Sendable {
    case critical // <= 30 min to next prayer
    case restful  // > 30 min to next prayer
}

public enum V2InspirationTab: String, CaseIterable, Identifiable, Sendable {
    case ayah, hadith, dua
    public var id: String { rawValue }
    public var next: V2InspirationTab { self == .ayah ? .hadith : (self == .hadith ? .dua : .ayah) }
}

public struct V2RamadanCountdown: Equatable, Sendable {
    public let isRamadanNow: Bool
    public let daysRemaining: Int
    public let monthsRemaining: Int
    public let remainingDaysAfterMonths: Int
    public let progressFraction: Double

    public static func from(hijri: CoreHijriDate?) -> V2RamadanCountdown {
        guard let h = hijri else {
            return V2RamadanCountdown(isRamadanNow: false, daysRemaining: 0, monthsRemaining: 0, remainingDaysAfterMonths: 0, progressFraction: 0)
        }
        if h.month == 9 {
            return V2RamadanCountdown(isRamadanNow: true, daysRemaining: 0, monthsRemaining: 0, remainingDaysAfterMonths: 0, progressFraction: min(max(Double(h.day) / 30.0, 0.03), 1.0))
        }
        let monthDiff = (9 - Int(h.month) + 12) % 12
        let totalDays = max(1, min(354, max(0, 30 - Int(h.day)) + max(0, monthDiff - 1) * 30))
        return V2RamadanCountdown(
            isRamadanNow: false, daysRemaining: totalDays, monthsRemaining: totalDays / 30,
            remainingDaysAfterMonths: totalDays % 30, progressFraction: min(max(1.0 - (Double(totalDays) / 354.0), 0.04), 0.98)
        )
    }
}

public struct V2TimeOfDayContext: Equatable, Sendable {
    public let label: String
    public let systemImage: String
    public let suggestedTab: AtharShellTab?
}

public struct V2PrayerGridItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let timestampMs: Int64
    public let systemImage: String
}

public struct V2AsymmetricPrayerCell: Identifiable, Equatable, Sendable {
    public let id: String
    public let prayer: CorePrayerName
    public let label: String
    public let timestampMs: Int64
    public let systemImage: String
    public let hasActiveReminder: Bool
}

public struct V2AsymmetricPrayerGrid: Equatable, Sendable {
    public let hero: V2AsymmetricPrayerCell
    public let nextBoundary: V2AsymmetricPrayerCell
    public let remainingFour: [V2AsymmetricPrayerCell]
    public let heroProgress: Double

    public var allSixPrayers: [CorePrayerName] {
        [hero.prayer, nextBoundary.prayer] + remainingFour.map(\.prayer)
    }
}

public struct V2UnifiedContextPill: Equatable, Sendable {
    public let label: String
    public let systemImage: String
    public let suggestedTab: AtharShellTab?
    public let isAlKahfAction: Bool
}

public enum V2BentoModuleKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case continueReadingWird = "continue_reading_wird"
    case salahCheckIn = "salah_check_in"
    case dailyInspiration = "daily_inspiration"
    case quickActions = "quick_actions"
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .continueReadingWird: return "Continue Reading & Wird"
        case .salahCheckIn: return "Salah Check-In"
        case .dailyInspiration: return "Daily Verse, Hadith & Dua"
        case .quickActions: return "Ramadan & Quick Actions"
        }
    }

    public var systemImage: String {
        switch self {
        case .continueReadingWird: return "book.fill"
        case .salahCheckIn: return "checkmark.seal.fill"
        case .dailyInspiration: return "quote.opening"
        case .quickActions: return "square.grid.2x2.fill"
        }
    }
}

public struct V2BentoLayoutConfig: Codable, Equatable, Sendable {
    public static let lockedAnchorId = "next_prayer_hero"
    public var orderedModules: [V2BentoModuleKind]
    public var hiddenModules: Set<V2BentoModuleKind>

    public init(orderedModules: [V2BentoModuleKind] = V2BentoModuleKind.allCases, hiddenModules: Set<V2BentoModuleKind> = []) {
        self.orderedModules = Self.normalizedOrder(orderedModules)
        self.hiddenModules = hiddenModules
    }

    public var isAnchorLocked: Bool { true }
    public var visibleModules: [V2BentoModuleKind] { orderedModules.filter { !hiddenModules.contains($0) } }
    public func isVisible(_ module: V2BentoModuleKind) -> Bool { !hiddenModules.contains(module) }
    public func canHide(identifier: String) -> Bool { identifier != Self.lockedAnchorId }
    public mutating func setVisible(_ module: V2BentoModuleKind, visible: Bool) { if visible { hiddenModules.remove(module) } else { hiddenModules.insert(module) } }

    public mutating func move(from sourceIndex: Int, to destinationIndex: Int) {
        guard orderedModules.indices.contains(sourceIndex) else { return }
        let clamped = min(max(destinationIndex, 0), orderedModules.count - 1)
        guard sourceIndex != clamped else { return }
        orderedModules.insert(orderedModules.remove(at: sourceIndex), at: clamped)
    }

    public mutating func moveUp(_ module: V2BentoModuleKind) {
        guard let idx = orderedModules.firstIndex(of: module), idx > 0 else { return }
        move(from: idx, to: idx - 1)
    }

    public mutating func moveDown(_ module: V2BentoModuleKind) {
        guard let idx = orderedModules.firstIndex(of: module), idx + 1 < orderedModules.count else { return }
        move(from: idx, to: idx + 1)
    }

    private static func normalizedOrder(_ input: [V2BentoModuleKind]) -> [V2BentoModuleKind] {
        var result: [V2BentoModuleKind] = []
        for item in input where !result.contains(item) { result.append(item) }
        for missing in V2BentoModuleKind.allCases where !result.contains(missing) { result.append(missing) }
        return result
    }
}

public struct V2SalahCheckInPrompt: Equatable, Sendable {
    public let dayKey: String
    public let prayer: CoreSalahName
    public let prayerAtMs: Int64
    public let expiresAtMs: Int64
    public var prayerLabelEn: String { prayer.rawValue.capitalized }
    public var prayerLabelAr: String {
        switch prayer {
        case .fajr: return "الفجر"; case .dhuhr: return "الظهر"; case .asr: return "العصر"
        case .maghrib: return "المغرب"; case .isha: return "العشاء"
        }
    }
}

public struct V2DailyInspirationItem: Equatable, Sendable {
    public let tab: V2InspirationTab
    public let kind: String
    public let textAr: String
    public let textEn: String
    public let source: String

    public static let catalog: [V2DailyInspirationItem] = [
        V2DailyInspirationItem(tab: .ayah, kind: "Verse", textAr: "أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ", textEn: "Verily, in the remembrance of Allah do hearts find rest.", source: "سورة الرعد ١٣:٢٨"),
        V2DailyInspirationItem(tab: .hadith, kind: "Hadith", textAr: "أَحَبُّ الأَعْمَالِ إِلَى اللَّهِ أَدْوَمُهَا وَإِنْ قَلَّ", textEn: "The most beloved deeds to Allah are those done consistently, even if small.", source: "متفق عليه"),
        V2DailyInspirationItem(tab: .dua, kind: "Dua", textAr: "اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ وَشُكْرِكَ وَحُسْنِ عِبَادَتِكَ", textEn: "O Allah, help me to remember You, thank You, and worship You well.", source: "سنن أبي داود")
    ]

    public static func forTab(_ tab: V2InspirationTab) -> V2DailyInspirationItem {
        catalog.first(where: { $0.tab == tab }) ?? catalog[0]
    }

    public static func forDate(_ date: Date, timeZone: TimeZone) -> V2DailyInspirationItem {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let dayOfYear = cal.ordinality(of: .day, in: .year, for: date) ?? 1
        return catalog[abs(dayOfYear - 1) % catalog.count]
    }
}

@MainActor
public final class V2TodayViewModel: ObservableObject {
    public enum Keys {
        public static let bentoLayout = "sadaqa.v2.bento.layout"
        public static let madhab = "sadaqa.v2.onboarding.madhab"
    }

    public static let defaultCheckInExpiryMinutes: Int = 90
    public static let criticalThresholdSeconds: TimeInterval = 30 * 60
    public static let gravityGraceWindowSeconds: TimeInterval = 90

    private let core: any CoreAPI
    private let defaults: UserDefaults
    private let publisher: V2WidgetSnapshotPublisher
    private let checkInExpiryMinutes: Int

    @Published public private(set) var city: V2OfflineCity
    @Published public private(set) var method: CoreCalculationMethod
    @Published public private(set) var madhab: CoreMadhab
    @Published public var useArabicIndicDigits: Bool
    @Published public var isEditMode: Bool = false
    @Published public private(set) var layout: V2BentoLayoutConfig
    @Published public private(set) var prayerTimes: CoreDayPrayerTimes?
    @Published public private(set) var midnightTimestampMs: Int64 = 0
    @Published public private(set) var lastThirdOfNightMs: Int64 = 0
    @Published public private(set) var isNightWindow: Bool = false
    @Published public private(set) var isPostIsha: Bool = false
    @Published public private(set) var isJumuahKahfWindow: Bool = false
    @Published public private(set) var nextPrayerName: CorePrayerName = .fajr
    @Published public private(set) var nextPrayerAtMs: Int64 = 0
    @Published public private(set) var hijriDate: CoreHijriDate?
    @Published public private(set) var isHijriMaghribRolled: Bool = false
    @Published public private(set) var qiblaBearingDegrees: Double = 136.0
    @Published public private(set) var readingProgress: CoreUserProgress?
    @Published public private(set) var todaySalahEntries: [CoreSalahLogEntry] = []
    @Published public private(set) var activeSalahCheckIn: V2SalahCheckInPrompt?
    @Published public private(set) var heroSalahCheckInState: V2HeroSalahCheckInState = .hidden
    @Published public private(set) var dailyInspiration: V2DailyInspirationItem
    @Published public var selectedInspirationTab: V2InspirationTab = .ayah
    @Published public private(set) var gravityMode: V2TodayGravityMode = .restful
    @Published public private(set) var lastGravityEvaluatedAt: Date?
    @Published public private(set) var lastRefreshedAt: Date
    @Published public private(set) var lastPublishedSnapshot: CoreWidgetSnapshot?
    @Published public private(set) var enabledAlertPrayers: Set<CorePrayerName> = V2AlertPreferences.defaultEnabledPrayers

    private var dismissedPromptKeys: Set<String> = []

    public init(
        core: any CoreAPI, defaults: UserDefaults = .standard,
        publisher: V2WidgetSnapshotPublisher? = nil, checkInExpiryMinutes: Int = defaultCheckInExpiryMinutes, now: Date = Date()
    ) {
        self.core = core; self.defaults = defaults
        self.publisher = publisher ?? V2WidgetSnapshotPublisher(core: core)
        self.checkInExpiryMinutes = max(1, checkInExpiryMinutes)
        let storedCity = V2GPSFixStore.storedCity(defaults: defaults) ?? V2OfflineCityCatalog.cairo
        self.city = storedCity
        self.method = defaults.string(forKey: V2OnboardingStore.Keys.method).flatMap(CoreCalculationMethod.init(rawValue:)) ?? storedCity.defaultMethod
        self.madhab = defaults.string(forKey: Keys.madhab).flatMap(CoreMadhab.init(rawValue:)) ?? storedCity.defaultMadhab
        self.useArabicIndicDigits = defaults.bool(forKey: V2OnboardingStore.Keys.arabicIndicDigits)
        self.layout = Self.loadLayout(from: defaults)
        self.dailyInspiration = V2DailyInspirationItem.forDate(now, timeZone: storedCity.timeZone)
        self.lastRefreshedAt = now
        refresh(now: now, publishSnapshot: true)
        evaluateGravityMode(now: now, force: true)
    }

    public var isAnchorLocked: Bool { layout.isAnchorLocked }
    /// Wave 2.6A: Top-left Qibla Bento card stays permanently in live compass mode.
    public var qiblaCardMode: V2QiblaCardMode { .compass }
    /// Non-nil ONLY during an unlogged post-prayer window when Salah Check-In is visible (drives thumb-zone capsule).
    public var thumbZoneSalahCapsulePrompt: V2SalahCheckInPrompt? {
        guard layout.isVisible(.salahCheckIn), case .prompt(let prompt) = heroSalahCheckInState else { return nil }
        return prompt
    }
    public var activeConfig: CorePrayerConfig { city.prayerConfig(methodOverride: method, madhabOverride: madhab) }
    public var nextPrayerDate: Date { Date(timeIntervalSince1970: TimeInterval(nextPrayerAtMs) / 1000.0) }
    public var currentInspirationItem: V2DailyInspirationItem { V2DailyInspirationItem.forTab(selectedInspirationTab) }
    public var ramadanCountdown: V2RamadanCountdown { V2RamadanCountdown.from(hijri: hijriDate) }
    public var nextPrayerFormatted: String { DigitFormatter.formatEpochMs12h(nextPrayerAtMs, timeZoneIdentifier: city.timezoneId, useArabicIndic: useArabicIndicDigits) }

    public var hijriLabelFormatted: String {
        guard let h = hijriDate else { return "" }
        return DigitFormatter.format("\(h.day) \(h.monthNameAr) \(h.year)", useArabicIndic: useArabicIndicDigits)
    }

    public func hijriLocalizedLabel(_ l10n: V2L10n) -> String {
        guard let h = hijriDate else { return "" }
        return DigitFormatter.format("\(h.day) \(l10n.hijriMonthName(month: h.month, fallbackAr: h.monthNameAr)) \(h.year)", useArabicIndic: useArabicIndicDigits)
    }

    public func evaluateGravityMode(now: Date = Date(), force: Bool = false) {
        if !force, let last = lastGravityEvaluatedAt, now.timeIntervalSince(last) < Self.gravityGraceWindowSeconds { return }
        let remaining = nextPrayerDate.timeIntervalSince(now)
        gravityMode = (remaining >= 0 && remaining <= Self.criticalThresholdSeconds) ? .critical : .restful
        lastGravityEvaluatedAt = now
    }

    public func handleSceneActive(now: Date = Date()) { refresh(now: now, publishSnapshot: false); evaluateGravityMode(now: now, force: false) }
    public func selectInspirationTab(_ tab: V2InspirationTab) { selectedInspirationTab = tab }
    public func cycleInspirationTab() { selectedInspirationTab = selectedInspirationTab.next }

    public func timeOfDayContext(l10n: V2L10n, now: Date? = nil) -> V2TimeOfDayContext {
        let ref = now ?? lastRefreshedAt
        guard let t = prayerTimes else {
            return V2TimeOfDayContext(label: l10n.isArabic ? "أذكار الصباح · الآن" : "Morning Athkar · Now", systemImage: "sun.horizon.fill", suggestedTab: .athkar)
        }
        let nowMs = Int64(ref.timeIntervalSince1970 * 1000.0)
        if nowMs >= t.fajr && nowMs < t.sunrise {
            return V2TimeOfDayContext(label: l10n.isArabic ? "أذكار الصباح · الآن" : "Morning Athkar · Now", systemImage: "sunrise.fill", suggestedTab: .athkar)
        }
        if nowMs >= t.sunrise && nowMs < t.dhuhr {
            let mins = max(1, Int((nowMs - t.sunrise) / 60_000))
            let num = DigitFormatter.format("\(mins)", useArabicIndic: useArabicIndicDigits)
            let lbl = l10n.isArabic ? (mins >= 15 ? "مضى على الشروق \(num) دقيقة · وقت الضحى" : "مضى على الشروق \(num) دقيقة")
                : (mins >= 15 ? "\(num)m since Sunrise · Duha Time" : "\(num)m since Sunrise")
            return V2TimeOfDayContext(label: lbl, systemImage: "sun.max.fill", suggestedTab: nil)
        }
        if nowMs >= t.asr && nowMs < t.maghrib {
            return V2TimeOfDayContext(label: l10n.isArabic ? "أذكار المساء · الآن" : "Evening Athkar · Now", systemImage: "sunset.fill", suggestedTab: .athkar)
        }
        if nowMs >= t.dhuhr && nowMs < t.asr {
            return V2TimeOfDayContext(label: l10n.isArabic ? "وقت الظهر · حافظ على وردك" : "Dhuhr Window · Keep your Wird", systemImage: "book.closed.fill", suggestedTab: .mushaf)
        }
        return V2TimeOfDayContext(label: l10n.isArabic ? "أذكار النوم · قيام الليل" : "Sleep Athkar · Night Prayer", systemImage: "moon.stars.fill", suggestedTab: .athkar)
    }

    public func horizonStripPrayers(l10n: V2L10n) -> [V2PrayerGridItem] {
        guard let times = prayerTimes else { return [] }
        let obligatory: [CorePrayerName] = [.fajr, .dhuhr, .asr, .maghrib, .isha]
        return obligatory.map {
            V2PrayerGridItem(id: $0.rawValue, label: l10n.prayerName($0), timestampMs: times.timestampMs(for: $0), systemImage: Self.skyIcon(for: $0))
        }
    }

    public func remainingPrayerTiles(l10n: V2L10n) -> [V2PrayerGridItem] {
        guard let times = prayerTimes else { return [] }
        var items = CorePrayerName.allCases.filter { $0 != nextPrayerName }.map {
            V2PrayerGridItem(id: $0.rawValue, label: l10n.prayerName($0), timestampMs: times.timestampMs(for: $0), systemImage: Self.skyIcon(for: $0))
        }
        items.append(V2PrayerGridItem(id: "midnight", label: l10n.t(.midnight), timestampMs: midnightTimestampMs, systemImage: "moon.fill"))
        return items
    }

    /// Wave 2.4B 6-Prayer Asymmetric Bento Grid (ALWAYS includes Sunrise / الشروق):
    /// - Row A: Active/Upcoming Prayer (2 cols) + Immediate Next Boundary (1 col)
    /// - Row B: Remaining 4 prayers in equal 1x cells with reminder alert dot state.
    public func asymmetricSixPrayerGrid(l10n: V2L10n, now: Date? = nil) -> V2AsymmetricPrayerGrid? {
        guard let times = prayerTimes else { return nil }
        let ref = now ?? lastRefreshedAt
        let nowMs = Int64(ref.timeIntervalSince1970 * 1000.0)
        let cycle: [CorePrayerName] = [.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha]
        let heroPrayer = nextPrayerName
        let heroIdx = cycle.firstIndex(of: heroPrayer) ?? 0
        let nextBoundaryPrayer = cycle[(heroIdx + 1) % cycle.count]
        let prevPrayer = cycle[(heroIdx - 1 + cycle.count) % cycle.count]

        let heroMs = nextPrayerAtMs > 0 ? nextPrayerAtMs : times.timestampMs(for: heroPrayer)
        var nextBoundaryMs = times.timestampMs(for: nextBoundaryPrayer)
        if isPostIsha && nextBoundaryPrayer == .sunrise {
            nextBoundaryMs += 86_400_000
        }

        var prevMs = times.timestampMs(for: prevPrayer)
        if prevMs >= heroMs {
            prevMs -= 86_400_000
        }
        let span = max(Int64(60_000), heroMs - prevMs)
        let rawProgress = Double(nowMs - prevMs) / Double(span)
        let heroProgress = min(max(rawProgress, 0.04), 1.0)

        let heroCell = V2AsymmetricPrayerCell(
            id: heroPrayer.rawValue,
            prayer: heroPrayer,
            label: isPostIsha ? l10n.t(.tomorrowsFajr) : l10n.prayerName(heroPrayer),
            timestampMs: heroMs,
            systemImage: Self.skyIcon(for: heroPrayer),
            hasActiveReminder: enabledAlertPrayers.contains(heroPrayer)
        )
        let nextBoundaryCell = V2AsymmetricPrayerCell(
            id: nextBoundaryPrayer.rawValue,
            prayer: nextBoundaryPrayer,
            label: l10n.prayerName(nextBoundaryPrayer),
            timestampMs: nextBoundaryMs,
            systemImage: Self.skyIcon(for: nextBoundaryPrayer),
            hasActiveReminder: enabledAlertPrayers.contains(nextBoundaryPrayer)
        )
        let remainingFour = cycle
            .filter { $0 != heroPrayer && $0 != nextBoundaryPrayer }
            .map { prayer in
                V2AsymmetricPrayerCell(
                    id: prayer.rawValue,
                    prayer: prayer,
                    label: l10n.prayerName(prayer),
                    timestampMs: times.timestampMs(for: prayer),
                    systemImage: Self.skyIcon(for: prayer),
                    hasActiveReminder: enabledAlertPrayers.contains(prayer)
                )
            }

        return V2AsymmetricPrayerGrid(
            hero: heroCell,
            nextBoundary: nextBoundaryCell,
            remainingFour: remainingFour,
            heroProgress: heroProgress
        )
    }

    /// Unified offline contextual micro-pill inside Row 1's Date tile:
    /// Priority: (1) Jumu'ah Surah Al-Kahf -> (2) Last Third of Night -> (3) Ramadan Countdown.
    public func unifiedContextPill(l10n: V2L10n, now: Date? = nil) -> V2UnifiedContextPill {
        if isJumuahKahfWindow {
            return V2UnifiedContextPill(
                label: l10n.t(.surahAlKahfJumuah),
                systemImage: "sparkles",
                suggestedTab: .mushaf,
                isAlKahfAction: true
            )
        }
        if isNightWindow, lastThirdOfNightMs > 0 {
            let formatted = DigitFormatter.formatEpochMs12h(
                lastThirdOfNightMs,
                timeZoneIdentifier: city.timezoneId,
                useArabicIndic: useArabicIndicDigits
            )
            return V2UnifiedContextPill(
                label: "\(l10n.t(.lastThirdOfNight)) · \(formatted)",
                systemImage: "moon.stars.fill",
                suggestedTab: .athkar,
                isAlKahfAction: false
            )
        }
        let rc = ramadanCountdown
        let badge = V2TodayBentoView.formattedRamadanBadge(
            rc,
            isArabic: l10n.isArabic,
            ramadanMubarakText: l10n.t(.ramadanMubarak),
            monthsUnit: l10n.t(.monthsRemaining),
            daysUnit: l10n.t(.daysRemaining),
            useArabicIndic: useArabicIndicDigits
        )
        let label = rc.isRamadanNow
            ? badge
            : (l10n.isArabic ? "رمضان · \(badge)" : "Ramadan · \(badge)")
        return V2UnifiedContextPill(
            label: label,
            systemImage: "moon.stars.fill",
            suggestedTab: nil,
            isAlKahfAction: false
        )
    }

    public static func skyIcon(for prayer: CorePrayerName) -> String {
        switch prayer {
        case .fajr: return "sun.horizon.fill"; case .sunrise: return "sunrise.fill"
        case .dhuhr: return "sun.max.fill"; case .asr: return "sun.min.fill"
        case .maghrib: return "sunset.fill"; case .isha: return "moon.stars.fill"
        }
    }

    public func toggleEditMode() { isEditMode.toggle() }
    public func setModuleVisible(_ module: V2BentoModuleKind, visible: Bool) { layout.setVisible(module, visible: visible); persistLayout() }
    public func moveModule(from sourceIndex: Int, to destinationIndex: Int) { layout.move(from: sourceIndex, to: destinationIndex); persistLayout() }
    public func moveModuleUp(_ module: V2BentoModuleKind) { layout.moveUp(module); persistLayout() }
    public func moveModuleDown(_ module: V2BentoModuleKind) { layout.moveDown(module); persistLayout() }
    public func resetLayout() { layout = V2BentoLayoutConfig(); persistLayout() }

    public func updateCity(_ newCity: V2OfflineCity, now: Date = Date()) {
        city = newCity; method = newCity.defaultMethod
        defaults.set(newCity.id, forKey: V2OnboardingStore.Keys.cityId)
        V2GPSFixStore.clear(defaults: defaults)
        defaults.set(newCity.defaultMethod.rawValue, forKey: V2OnboardingStore.Keys.method)
        refresh(now: now, publishSnapshot: true)
    }

    /// 1-tap offline Haversine GPS city refresh (zero reverse geocoding); keeps exact GPS coordinate for prayer & Qibla math.
    @discardableResult
    public func updateCityFromGPS(coordinate: CLLocationCoordinate2D, now: Date = Date()) -> V2OfflineCity {
        let nearest = V2OfflineCityCatalog.nearestCity(to: coordinate)
        let exactCity = nearest.withExactCoordinate(lat: coordinate.latitude, lng: coordinate.longitude)
        city = exactCity; method = nearest.defaultMethod
        defaults.set(nearest.id, forKey: V2OnboardingStore.Keys.cityId)
        defaults.set(nearest.defaultMethod.rawValue, forKey: V2OnboardingStore.Keys.method)
        V2GPSFixStore.save(lat: coordinate.latitude, lng: coordinate.longitude, cityId: nearest.id, defaults: defaults)
        refresh(now: now, publishSnapshot: true)
        return exactCity
    }

    public func updateMethod(_ newMethod: CoreCalculationMethod, now: Date = Date()) {
        method = newMethod; defaults.set(newMethod.rawValue, forKey: V2OnboardingStore.Keys.method); refresh(now: now, publishSnapshot: true)
    }

    public func updateMadhab(_ newMadhab: CoreMadhab, now: Date = Date()) {
        madhab = newMadhab; defaults.set(newMadhab.rawValue, forKey: Keys.madhab); refresh(now: now, publishSnapshot: true)
    }

    public func resyncAdhanAlerts(service: V2AdhanNotificationService? = nil, now: Date = Date()) async {
        let notifService = service ?? V2AdhanNotificationService(defaults: defaults)
        var prefs = notifService.loadPreferences(); prefs.useArabicIndicDigits = useArabicIndicDigits
        _ = await notifService.syncSchedule(core: core, city: city, config: activeConfig, preferences: prefs, now: now, requestFajrAlarmAuthIfNeeded: false)
    }

    public func setUseArabicIndicDigits(_ enabled: Bool, now: Date = Date()) {
        useArabicIndicDigits = enabled; defaults.set(enabled, forKey: V2OnboardingStore.Keys.arabicIndicDigits); publishWidgetSnapshot(now: now)
    }

    public func syncFromDefaults(now: Date = Date()) {
        let c = V2GPSFixStore.storedCity(defaults: defaults) ?? city
        city = c
        method = defaults.string(forKey: V2OnboardingStore.Keys.method).flatMap(CoreCalculationMethod.init(rawValue:)) ?? c.defaultMethod
        madhab = defaults.string(forKey: Keys.madhab).flatMap(CoreMadhab.init(rawValue:)) ?? c.defaultMadhab
        useArabicIndicDigits = defaults.bool(forKey: V2OnboardingStore.Keys.arabicIndicDigits)
        refresh(now: now, publishSnapshot: true)
    }

    public func refresh(now: Date = Date(), publishSnapshot: Bool = false) {
        lastRefreshedAt = now
        var cal = Calendar(identifier: .gregorian); cal.timeZone = city.timeZone
        let c = cal.dateComponents([.year, .month, .day], from: now)
        let hijriOffset = defaults.integer(forKey: V2HijriCalendarHelper.offsetStorageKey)
        prayerTimes = try? core.computePrayerTimes(year: Int32(c.year ?? 2026), month: UInt32(c.month ?? 1), day: UInt32(c.day ?? 1), config: activeConfig)
        if let res = try? V2HijriCalendarHelper.resolve(core: core, now: now, maghribTimestampMs: prayerTimes?.maghrib, offsetDays: hijriOffset, rolloverAtMaghrib: true, timeZone: city.timeZone) {
            hijriDate = res.hijri; isHijriMaghribRolled = res.isAfterMaghribRollover
        }
        if let q = try? core.computeQibla(lat: city.lat, lng: city.lng) { qiblaBearingDegrees = q.bearingDegrees }
        readingProgress = try? core.getReadingProgress()
        dailyInspiration = V2DailyInspirationItem.forDate(now, timeZone: city.timeZone)
        resolveNextPrayerAndMidnight(now: now, calendar: cal)
        isJumuahKahfWindow = V2JumuahKahfPolicy.isJumuahKahfWindow(now: now, prayerTimes: prayerTimes, timeZone: city.timeZone)
        let dayKey = Self.dayKey(for: now, timeZone: city.timeZone)
        todaySalahEntries = (try? core.getSalahLog(forDay: dayKey)) ?? []
        enabledAlertPrayers = V2AdhanNotificationService(defaults: defaults).loadPreferences().enabledPrayers
        syncHeroSalahState(now: now, dayKey: dayKey)
        if publishSnapshot { publishWidgetSnapshot(now: now) }
    }

    public func logSalahCheckIn(_ status: CoreSalahStatus, now: Date = Date()) {
        guard let prompt = activeSalahCheckIn else { return }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        try? core.logSalahState(CoreSalahLogEntry(uuid: "salah-\(prompt.dayKey)-\(prompt.prayer.rawValue)", dayKey: prompt.dayKey, prayerName: prompt.prayer, status: status, loggedAt: nowMs, updatedAt: nowMs, deleted: false))
        todaySalahEntries = (try? core.getSalahLog(forDay: prompt.dayKey)) ?? todaySalahEntries
        syncHeroSalahState(now: now, dayKey: prompt.dayKey)
    }

    public func dismissActiveSalahCheckIn() {
        guard let prompt = activeSalahCheckIn else { return }
        dismissedPromptKeys.insert("\(prompt.dayKey)-\(prompt.prayer.rawValue)")
        activeSalahCheckIn = nil
        heroSalahCheckInState = .hidden
    }

    public func evaluateActiveSalahCheckIn(now: Date, dayKey: String) -> V2SalahCheckInPrompt? {
        let state = V2HeroSalahWindowEvaluator.evaluate(
            now: now, dayKey: dayKey, prayerTimes: prayerTimes,
            todayEntries: todaySalahEntries, dismissedPromptKeys: dismissedPromptKeys,
            checkInExpiryMinutes: checkInExpiryMinutes
        )
        if case .prompt(let prompt) = state { return prompt }
        return nil
    }

    private func syncHeroSalahState(now: Date, dayKey: String) {
        let state = V2HeroSalahWindowEvaluator.evaluate(
            now: now, dayKey: dayKey, prayerTimes: prayerTimes,
            todayEntries: todaySalahEntries, dismissedPromptKeys: dismissedPromptKeys,
            checkInExpiryMinutes: checkInExpiryMinutes
        )
        heroSalahCheckInState = state
        if case .prompt(let prompt) = state { activeSalahCheckIn = prompt } else { activeSalahCheckIn = nil }
    }

    @discardableResult
    public func publishWidgetSnapshot(now: Date = Date()) -> CoreWidgetSnapshot? {
        guard let res = try? publisher.publish(city: city, config: activeConfig, useArabicIndicDigits: useArabicIndicDigits, now: now) else { return nil }
        lastPublishedSnapshot = res.snapshot; return res.snapshot
    }

    private func resolveNextPrayerAndMidnight(now: Date, calendar: Calendar) {
        guard let times = prayerTimes else { return }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        var tomorrowFajrMs = times.fajr + 86_400_000
        if let tmrw = calendar.date(byAdding: .day, value: 1, to: now) {
            let c = calendar.dateComponents([.year, .month, .day], from: tmrw)
            if let t = try? core.computePrayerTimes(year: Int32(c.year ?? 2026), month: UInt32(c.month ?? 1), day: UInt32(c.day ?? 1), config: activeConfig) { tomorrowFajrMs = t.fajr }
        }
        var nightStartMs = times.maghrib, nightEndMs = tomorrowFajrMs
        if nowMs < times.fajr {
            nightStartMs = times.maghrib - 86_400_000; nightEndMs = times.fajr
            if let yest = calendar.date(byAdding: .day, value: -1, to: now) {
                let c = calendar.dateComponents([.year, .month, .day], from: yest)
                if let y = try? core.computePrayerTimes(year: Int32(c.year ?? 2026), month: UInt32(c.month ?? 1), day: UInt32(c.day ?? 1), config: activeConfig) { nightStartMs = y.maghrib }
            }
        }
        midnightTimestampMs = V2NightPrayerMath.midnightMs(maghribMs: nightStartMs, nextFajrMs: nightEndMs)
        lastThirdOfNightMs = V2NightPrayerMath.lastThirdOfNightMs(maghribMs: nightStartMs, nextFajrMs: nightEndMs)
        isPostIsha = nowMs >= times.isha
        isNightWindow = V2CircadianNightPolicy.isNightWindow(now: now, prayerTimes: times)
        V2CircadianNightPolicy.storePrayerBounds(fajrMs: times.fajr, ishaMs: times.isha, defaults: defaults)
        if let upcoming = CorePrayerName.allCases.first(where: { times.timestampMs(for: $0) > nowMs }) {
            nextPrayerName = upcoming; nextPrayerAtMs = times.timestampMs(for: upcoming)
        } else {
            nextPrayerName = .fajr; nextPrayerAtMs = tomorrowFajrMs
        }
    }

    private func persistLayout() { if let data = try? JSONEncoder().encode(layout) { defaults.set(data, forKey: Keys.bentoLayout) } }

    private static func loadLayout(from defaults: UserDefaults) -> V2BentoLayoutConfig {
        guard let data = defaults.data(forKey: Keys.bentoLayout), let d = try? JSONDecoder().decode(V2BentoLayoutConfig.self, from: data) else { return V2BentoLayoutConfig() }
        return V2BentoLayoutConfig(orderedModules: d.orderedModules, hiddenModules: d.hiddenModules)
    }

    public static func dayKey(for date: Date, timeZone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", locale: DigitFormatter.posixLocale, c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }
}
