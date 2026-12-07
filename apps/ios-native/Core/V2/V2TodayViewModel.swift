// ============================================================================
// V2TodayViewModel.swift — Customizable Bento Today ViewModel:
// - Locked Next Prayer Hero anchor invariant (non-removable, always top)
// - Explicit Edit Mode (reorder + show/hide non-anchor Bento modules)
// - Non-judgmental auto-expiring Salah check-in (4-state `salah_log` contract)
// - Atomic `widget_snapshot.json` publisher on city/method/schedule/digit change
// ============================================================================

import Foundation

// MARK: - Bento Module & Layout Contract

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
        case .quickActions: return "Quick Athkar, Qibla & Tasbih"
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
    /// Locked top anchor identifier. Always pinned at index 0 and never removable.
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

    public mutating func setVisible(_ module: V2BentoModuleKind, visible: Bool) {
        if visible { hiddenModules.remove(module) } else { hiddenModules.insert(module) }
    }

    public mutating func move(from sourceIndex: Int, to destinationIndex: Int) {
        guard orderedModules.indices.contains(sourceIndex) else { return }
        let clampedDest = min(max(destinationIndex, 0), orderedModules.count - 1)
        guard sourceIndex != clampedDest else { return }
        let item = orderedModules.remove(at: sourceIndex)
        orderedModules.insert(item, at: clampedDest)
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

// MARK: - Auto-Expiring Salah Check-In & Daily Inspiration

public struct V2SalahCheckInPrompt: Equatable, Sendable {
    public let dayKey: String
    public let prayer: CoreSalahName
    public let prayerAtMs: Int64
    public let expiresAtMs: Int64

    public var prayerLabelEn: String { prayer.rawValue.capitalized }
    public var prayerLabelAr: String {
        switch prayer {
        case .fajr: return "الفجر"
        case .dhuhr: return "الظهر"
        case .asr: return "العصر"
        case .maghrib: return "المغرب"
        case .isha: return "العشاء"
        }
    }
}

public struct V2DailyInspirationItem: Equatable, Sendable {
    public let kind: String
    public let textAr: String
    public let textEn: String
    public let source: String

    public static let catalog: [V2DailyInspirationItem] = [
        V2DailyInspirationItem(kind: "Verse", textAr: "أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ", textEn: "Verily, in the remembrance of Allah do hearts find rest.", source: "Surah Ar-Ra'd 13:28"),
        V2DailyInspirationItem(kind: "Hadith", textAr: "أَحَبُّ الأَعْمَالِ إِلَى اللَّهِ أَدْوَمُهَا وَإِنْ قَلَّ", textEn: "The most beloved deeds to Allah are those done consistently, even if small.", source: "Sahih al-Bukhari & Muslim"),
        V2DailyInspirationItem(kind: "Dua", textAr: "اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ وَشُكْرِكَ وَحُسْنِ عِبَادَتِكَ", textEn: "O Allah, help me to remember You, thank You, and worship You well.", source: "Sunan Abi Dawud")
    ]

    public static func forDate(_ date: Date, timeZone: TimeZone) -> V2DailyInspirationItem {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let dayOfYear = cal.ordinality(of: .day, in: .year, for: date) ?? 1
        return catalog[abs(dayOfYear - 1) % catalog.count]
    }
}

// MARK: - Today Bento ViewModel

@MainActor
public final class V2TodayViewModel: ObservableObject {
    public enum Keys {
        public static let bentoLayout = "sadaqa.v2.bento.layout"
        public static let madhab = "sadaqa.v2.onboarding.madhab"
    }

    /// Non-judgmental auto-expiry window for Salah check-in (default 90 minutes).
    public static let defaultCheckInExpiryMinutes: Int = 90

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
    @Published public private(set) var nextPrayerName: CorePrayerName = .fajr
    @Published public private(set) var nextPrayerAtMs: Int64 = 0
    @Published public private(set) var hijriDate: CoreHijriDate?
    @Published public private(set) var readingProgress: CoreUserProgress?
    @Published public private(set) var todaySalahEntries: [CoreSalahLogEntry] = []
    @Published public private(set) var activeSalahCheckIn: V2SalahCheckInPrompt?
    @Published public private(set) var dailyInspiration: V2DailyInspirationItem
    @Published public private(set) var lastPublishedSnapshot: CoreWidgetSnapshot?

    private var dismissedPromptKeys: Set<String> = []

    public init(
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        publisher: V2WidgetSnapshotPublisher? = nil,
        checkInExpiryMinutes: Int = defaultCheckInExpiryMinutes,
        now: Date = Date()
    ) {
        self.core = core
        self.defaults = defaults
        self.publisher = publisher ?? V2WidgetSnapshotPublisher(core: core)
        self.checkInExpiryMinutes = max(1, checkInExpiryMinutes)

        let storedCity = defaults.string(forKey: V2OnboardingStore.Keys.cityId)
            .flatMap(V2OfflineCityCatalog.city(byId:)) ?? V2OfflineCityCatalog.cairo
        self.city = storedCity

        if let rawMethod = defaults.string(forKey: V2OnboardingStore.Keys.method),
           let parsedMethod = CoreCalculationMethod(rawValue: rawMethod) {
            self.method = parsedMethod
        } else {
            self.method = storedCity.defaultMethod
        }
        self.madhab = defaults.string(forKey: Keys.madhab).flatMap(CoreMadhab.init(rawValue:)) ?? storedCity.defaultMadhab

        self.useArabicIndicDigits = defaults.bool(forKey: V2OnboardingStore.Keys.arabicIndicDigits)
        self.layout = Self.loadLayout(from: defaults)
        self.dailyInspiration = V2DailyInspirationItem.forDate(now, timeZone: storedCity.timeZone)

        refresh(now: now, publishSnapshot: true)
    }

    public var isAnchorLocked: Bool { layout.isAnchorLocked }

    public var activeConfig: CorePrayerConfig {
        city.prayerConfig(methodOverride: method, madhabOverride: madhab)
    }

    public var nextPrayerDate: Date {
        Date(timeIntervalSince1970: TimeInterval(nextPrayerAtMs) / 1000.0)
    }

    public var nextPrayerFormatted: String {
        DigitFormatter.formatEpochMs12h(
            nextPrayerAtMs,
            timeZoneIdentifier: city.timezoneId,
            useArabicIndic: useArabicIndicDigits
        )
    }

    public var hijriLabelFormatted: String {
        guard let hijri = hijriDate else { return "" }
        return DigitFormatter.format(
            "\(hijri.day) \(hijri.monthNameAr) \(hijri.year)",
            useArabicIndic: useArabicIndicDigits
        )
    }

    // MARK: - Explicit Edit Mode Mutations

    public func toggleEditMode() { isEditMode.toggle() }
    public func setModuleVisible(_ module: V2BentoModuleKind, visible: Bool) { layout.setVisible(module, visible: visible); persistLayout() }
    public func moveModule(from sourceIndex: Int, to destinationIndex: Int) { layout.move(from: sourceIndex, to: destinationIndex); persistLayout() }
    public func moveModuleUp(_ module: V2BentoModuleKind) { layout.moveUp(module); persistLayout() }
    public func moveModuleDown(_ module: V2BentoModuleKind) { layout.moveDown(module); persistLayout() }
    public func resetLayout() { layout = V2BentoLayoutConfig(); persistLayout() }

    // MARK: - City, Method, Digit Style & Atomic Snapshot Sync

    public func updateCity(_ newCity: V2OfflineCity, now: Date = Date()) {
        city = newCity
        method = newCity.defaultMethod
        defaults.set(newCity.id, forKey: V2OnboardingStore.Keys.cityId)
        defaults.set(newCity.defaultMethod.rawValue, forKey: V2OnboardingStore.Keys.method)
        refresh(now: now, publishSnapshot: true)
    }

    public func updateMethod(_ newMethod: CoreCalculationMethod, now: Date = Date()) {
        method = newMethod
        defaults.set(newMethod.rawValue, forKey: V2OnboardingStore.Keys.method)
        refresh(now: now, publishSnapshot: true)
    }

    public func updateMadhab(_ newMadhab: CoreMadhab, now: Date = Date()) {
        madhab = newMadhab
        defaults.set(newMadhab.rawValue, forKey: Keys.madhab)
        refresh(now: now, publishSnapshot: true)
    }

    public func resyncAdhanAlerts(
        service: V2AdhanNotificationService? = nil,
        now: Date = Date()
    ) async {
        let notifService = service ?? V2AdhanNotificationService(defaults: defaults)
        var prefs = notifService.loadPreferences()
        prefs.useArabicIndicDigits = useArabicIndicDigits
        _ = await notifService.syncSchedule(
            core: core, city: city, config: activeConfig, preferences: prefs, now: now, requestFajrAlarmAuthIfNeeded: false
        )
    }

    public func setUseArabicIndicDigits(_ enabled: Bool, now: Date = Date()) {
        useArabicIndicDigits = enabled
        defaults.set(enabled, forKey: V2OnboardingStore.Keys.arabicIndicDigits)
        publishWidgetSnapshot(now: now)
    }

    public func syncFromDefaults(now: Date = Date()) {
        let latestCity = defaults.string(forKey: V2OnboardingStore.Keys.cityId)
            .flatMap(V2OfflineCityCatalog.city(byId:)) ?? city
        let latestMethod = defaults.string(forKey: V2OnboardingStore.Keys.method)
            .flatMap(CoreCalculationMethod.init(rawValue:)) ?? latestCity.defaultMethod
        let latestMadhab = defaults.string(forKey: Keys.madhab)
            .flatMap(CoreMadhab.init(rawValue:)) ?? latestCity.defaultMadhab
        let latestDigits = defaults.bool(forKey: V2OnboardingStore.Keys.arabicIndicDigits)
        city = latestCity; method = latestMethod; madhab = latestMadhab; useArabicIndicDigits = latestDigits
        refresh(now: now, publishSnapshot: true)
    }

    public func refresh(now: Date = Date(), publishSnapshot: Bool = false) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = city.timeZone
        let comps = cal.dateComponents([.year, .month, .day], from: now)
        let year = Int32(comps.year ?? 2026)
        let month = UInt32(comps.month ?? 1)
        let day = UInt32(comps.day ?? 1)
        let hijriOffset = Int8(V2HijriCalendarHelper.clampOffset(defaults.integer(forKey: V2HijriCalendarHelper.offsetStorageKey)))

        prayerTimes = try? core.computePrayerTimes(year: year, month: month, day: day, config: activeConfig)
        hijriDate = try? core.convertToHijri(
            year: year, month: UInt8(min(max(Int(month), 1), 12)), day: UInt8(min(max(Int(day), 1), 31)), offsetDays: hijriOffset
        )
        readingProgress = try? core.getReadingProgress()
        dailyInspiration = V2DailyInspirationItem.forDate(now, timeZone: city.timeZone)

        resolveNextPrayer(now: now, calendar: cal)

        let dayKey = Self.dayKey(for: now, timeZone: city.timeZone)
        todaySalahEntries = (try? core.getSalahLog(forDay: dayKey)) ?? []
        activeSalahCheckIn = evaluateActiveSalahCheckIn(now: now, dayKey: dayKey)

        if publishSnapshot {
            publishWidgetSnapshot(now: now)
        }
    }

    // MARK: - Non-Judgmental Auto-Expiring Salah Check-In

    public func logSalahCheckIn(_ status: CoreSalahStatus, now: Date = Date()) {
        guard let prompt = activeSalahCheckIn else { return }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let entry = CoreSalahLogEntry(
            uuid: "salah-\(prompt.dayKey)-\(prompt.prayer.rawValue)",
            dayKey: prompt.dayKey,
            prayerName: prompt.prayer,
            status: status,
            loggedAt: nowMs,
            updatedAt: nowMs,
            deleted: false
        )
        try? core.logSalahState(entry)
        todaySalahEntries = (try? core.getSalahLog(forDay: prompt.dayKey)) ?? todaySalahEntries
        activeSalahCheckIn = evaluateActiveSalahCheckIn(now: now, dayKey: prompt.dayKey)
    }

    public func dismissActiveSalahCheckIn() {
        guard let prompt = activeSalahCheckIn else { return }
        dismissedPromptKeys.insert("\(prompt.dayKey)-\(prompt.prayer.rawValue)")
        activeSalahCheckIn = nil
    }

    public func evaluateActiveSalahCheckIn(now: Date, dayKey: String) -> V2SalahCheckInPrompt? {
        guard let times = prayerTimes else { return nil }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let windowMs = Int64(checkInExpiryMinutes) * 60_000

        let obligatorySchedule: [(CoreSalahName, Int64, Int64?)] = [
            (.fajr, times.fajr, times.sunrise),
            (.dhuhr, times.dhuhr, times.asr),
            (.asr, times.asr, times.maghrib),
            (.maghrib, times.maghrib, times.isha),
            (.isha, times.isha, nil)
        ]

        // Find the most recently started obligatory prayer
        guard let current = obligatorySchedule.last(where: { nowMs >= $0.1 }) else {
            return nil
        }

        let (prayer, startedAtMs, nextBoundaryMs) = current
        let hardExpiryMs: Int64
        if let nextBoundaryMs {
            hardExpiryMs = min(startedAtMs + windowMs, nextBoundaryMs)
        } else {
            hardExpiryMs = startedAtMs + windowMs
        }

        guard nowMs < hardExpiryMs else { return nil }

        let promptKey = "\(dayKey)-\(prayer.rawValue)"
        if dismissedPromptKeys.contains(promptKey) { return nil }
        if todaySalahEntries.contains(where: { $0.prayerName == prayer && !$0.deleted }) {
            return nil
        }

        return V2SalahCheckInPrompt(
            dayKey: dayKey,
            prayer: prayer,
            prayerAtMs: startedAtMs,
            expiresAtMs: hardExpiryMs
        )
    }

    // MARK: - Helpers

    @discardableResult
    public func publishWidgetSnapshot(now: Date = Date()) -> CoreWidgetSnapshot? {
        guard let result = try? publisher.publish(
            city: city,
            config: activeConfig,
            useArabicIndicDigits: useArabicIndicDigits,
            now: now
        ) else {
            return nil
        }
        lastPublishedSnapshot = result.snapshot
        return result.snapshot
    }

    private func resolveNextPrayer(now: Date, calendar: Calendar) {
        guard let times = prayerTimes else { return }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        if let upcoming = CorePrayerName.allCases.first(where: { times.timestampMs(for: $0) > nowMs }) {
            nextPrayerName = upcoming
            nextPrayerAtMs = times.timestampMs(for: upcoming)
            return
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) {
            let comps = calendar.dateComponents([.year, .month, .day], from: tomorrow)
            if let tomorrowTimes = try? core.computePrayerTimes(
                year: Int32(comps.year ?? 2026),
                month: UInt32(comps.month ?? 1),
                day: UInt32(comps.day ?? 1),
                config: activeConfig
            ) {
                nextPrayerName = .fajr
                nextPrayerAtMs = tomorrowTimes.fajr
                return
            }
        }
        nextPrayerName = .fajr
        nextPrayerAtMs = times.fajr
    }

    private func persistLayout() {
        if let encoded = try? JSONEncoder().encode(layout) {
            defaults.set(encoded, forKey: Keys.bentoLayout)
        }
    }

    private static func loadLayout(from defaults: UserDefaults) -> V2BentoLayoutConfig {
        guard let data = defaults.data(forKey: Keys.bentoLayout),
              let decoded = try? JSONDecoder().decode(V2BentoLayoutConfig.self, from: data) else {
            return V2BentoLayoutConfig()
        }
        return V2BentoLayoutConfig(
            orderedModules: decoded.orderedModules,
            hiddenModules: decoded.hiddenModules
        )
    }

    public static func dayKey(for date: Date, timeZone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", locale: DigitFormatter.posixLocale, c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }
}
