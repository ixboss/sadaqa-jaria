// ============================================================================
// V2AdhanAlertPlanner.swift — Pure, injectable <=58-slot nearest-first atomic
// Adhan alert planner for iOS 18+/26+.
// - Strictly <=58 upcoming slots (safely under Apple's 64-notification cap).
// - Deterministic `athar.prayer.*` identifier scheme with atomic diff/replace.
// - Unified 12h `h:mm AM/PM` Western default + 123 / Arabic-Indic digit toggle.
// ============================================================================

import Foundation

// MARK: - Bundled Offline Adhan Clips (<=29s iOS UNNotificationSound Cap)

public enum V2AdhanClip: String, CaseIterable, Codable, Identifiable, Sendable {
    case makkah = "makkah_adhan"
    case madinah = "madinah_adhan"
    case aqsa = "aqsa_adhan"

    public static let maxAllowedDurationSeconds: Double = 29.0

    public var id: String { rawValue }

    public var fileName: String { "\(rawValue).caf" }

    public var titleEn: String {
        switch self {
        case .makkah: return "Makkah Adhan"
        case .madinah: return "Madinah Adhan"
        case .aqsa: return "Al-Aqsa Adhan"
        }
    }

    public var titleAr: String {
        switch self {
        case .makkah: return "أذان مكة"
        case .madinah: return "أذان المدينة"
        case .aqsa: return "أذان الأقصى"
        }
    }

    public var subtitleEn: String {
        switch self {
        case .makkah: return "Offline CAF • Masjid al-Haram style"
        case .madinah: return "Offline CAF • Al-Masjid an-Nabawi style"
        case .aqsa: return "Offline CAF • Al-Aqsa Sanctuary style"
        }
    }

    /// Declared bundled clip duration in seconds (strictly <=29s for UNNotificationSound).
    public var durationSeconds: Double {
        switch self {
        case .makkah: return 2.0
        case .madinah: return 2.0
        case .aqsa: return 2.0
        }
    }

    public var isWithinNotificationDurationLimit: Bool {
        durationSeconds > 0 && durationSeconds <= Self.maxAllowedDurationSeconds
    }

    /// Resolves the bundled `.caf` URL from either bundle root or `Resources/Sounds`.
    public func bundledURL(in bundle: Bundle = .main) -> URL? {
        if let rootURL = bundle.url(forResource: rawValue, withExtension: "caf") {
            return rootURL
        }
        return bundle.url(forResource: rawValue, withExtension: "caf", subdirectory: "Resources/Sounds")
    }
}

// MARK: - Alert Preferences & Input Models

public struct V2AlertPreferences: Codable, Equatable, Sendable {
    public static let supportedPreAdhanOffsets: [Int] = [0, 5, 10, 15]

    public var enabledPrayers: Set<CorePrayerName>
    public var selectedClip: V2AdhanClip
    public var preAlertOffsetMinutes: Int
    public var fajrAlarmKitOptIn: Bool
    public var useArabicIndicDigits: Bool
    public var fridayAlKahfEnabled: Bool
    public var sunnahMonThuEnabled: Bool
    public var whiteDaysEnabled: Bool

    /// Convenience alias for `preAlertOffsetMinutes` (0 = Off, 5, 10, 15).
    public var preAdhanMinutes: Int {
        get { preAlertOffsetMinutes }
        set { preAlertOffsetMinutes = min(max(newValue, 0), 60) }
    }

    public static let defaultEnabledPrayers: Set<CorePrayerName> = [
        .fajr, .dhuhr, .asr, .maghrib, .isha
    ]

    public init(
        enabledPrayers: Set<CorePrayerName> = V2AlertPreferences.defaultEnabledPrayers,
        selectedClip: V2AdhanClip = .makkah,
        preAlertOffsetMinutes: Int = 0,
        fajrAlarmKitOptIn: Bool = false,
        useArabicIndicDigits: Bool = false,
        fridayAlKahfEnabled: Bool = false,
        sunnahMonThuEnabled: Bool = false,
        whiteDaysEnabled: Bool = false
    ) {
        self.enabledPrayers = enabledPrayers
        self.selectedClip = selectedClip
        self.preAlertOffsetMinutes = min(max(preAlertOffsetMinutes, 0), 60)
        self.fajrAlarmKitOptIn = fajrAlarmKitOptIn
        self.useArabicIndicDigits = useArabicIndicDigits
        self.fridayAlKahfEnabled = fridayAlKahfEnabled
        self.sunnahMonThuEnabled = sunnahMonThuEnabled
        self.whiteDaysEnabled = whiteDaysEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case enabledPrayers
        case selectedClip
        case preAlertOffsetMinutes
        case preAdhanMinutes
        case fajrAlarmKitOptIn
        case useArabicIndicDigits
        case fridayAlKahfEnabled
        case sunnahMonThuEnabled
        case whiteDaysEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.enabledPrayers = try container.decodeIfPresent(Set<CorePrayerName>.self, forKey: .enabledPrayers)
            ?? Self.defaultEnabledPrayers
        self.selectedClip = try container.decodeIfPresent(V2AdhanClip.self, forKey: .selectedClip) ?? .makkah
        let rawOffset = try container.decodeIfPresent(Int.self, forKey: .preAlertOffsetMinutes)
            ?? container.decodeIfPresent(Int.self, forKey: .preAdhanMinutes)
            ?? 0
        self.preAlertOffsetMinutes = min(max(rawOffset, 0), 60)
        self.fajrAlarmKitOptIn = try container.decodeIfPresent(Bool.self, forKey: .fajrAlarmKitOptIn) ?? false
        self.useArabicIndicDigits = try container.decodeIfPresent(Bool.self, forKey: .useArabicIndicDigits) ?? false
        self.fridayAlKahfEnabled = try container.decodeIfPresent(Bool.self, forKey: .fridayAlKahfEnabled) ?? false
        self.sunnahMonThuEnabled = try container.decodeIfPresent(Bool.self, forKey: .sunnahMonThuEnabled) ?? false
        self.whiteDaysEnabled = try container.decodeIfPresent(Bool.self, forKey: .whiteDaysEnabled) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(enabledPrayers, forKey: .enabledPrayers)
        try container.encode(selectedClip, forKey: .selectedClip)
        try container.encode(preAlertOffsetMinutes, forKey: .preAlertOffsetMinutes)
        try container.encode(fajrAlarmKitOptIn, forKey: .fajrAlarmKitOptIn)
        try container.encode(useArabicIndicDigits, forKey: .useArabicIndicDigits)
        try container.encode(fridayAlKahfEnabled, forKey: .fridayAlKahfEnabled)
        try container.encode(sunnahMonThuEnabled, forKey: .sunnahMonThuEnabled)
        try container.encode(whiteDaysEnabled, forKey: .whiteDaysEnabled)
    }
}

public struct V2ScheduledDayInput: Equatable, Sendable {
    public let dayKey: String
    public let prayerTimes: CoreDayPrayerTimes
    public let hijriDate: CoreHijriDate?

    public init(
        dayKey: String,
        prayerTimes: CoreDayPrayerTimes,
        hijriDate: CoreHijriDate? = nil
    ) {
        self.dayKey = dayKey
        self.prayerTimes = prayerTimes
        self.hijriDate = hijriDate
    }
}

public enum V2AlertSlotKind: Equatable, Hashable, Codable, Sendable {
    case adhan
    case preAlert(minutes: Int)
    case fridayAlKahf
    case sunnahMonThu
    case whiteDays

    public var identifierSuffix: String {
        switch self {
        case .adhan:
            return "adhan"
        case .preAlert(let minutes):
            return "pre\(minutes)"
        case .fridayAlKahf:
            return "friday_alkahf"
        case .sunnahMonThu:
            return "sunnah_mon_thu"
        case .whiteDays:
            return "white_days"
        }
    }

    public var isCoreAdhan: Bool {
        self == .adhan
    }
}

public struct V2PlannedAlertSlot: Equatable, Identifiable, Sendable {
    public let id: String
    public let dayKey: String
    public let prayer: CorePrayerName?
    public let kind: V2AlertSlotKind
    public let fireDate: Date
    public let fireAtMs: Int64
    public let title: String
    public let body: String
    public let soundFileName: String?
    public let isTimeSensitive: Bool
    public let isFajrAlarmKitCandidate: Bool

    public init(
        id: String,
        dayKey: String,
        prayer: CorePrayerName?,
        kind: V2AlertSlotKind,
        fireDate: Date,
        fireAtMs: Int64,
        title: String,
        body: String,
        soundFileName: String?,
        isTimeSensitive: Bool = true,
        isFajrAlarmKitCandidate: Bool
    ) {
        self.id = id
        self.dayKey = dayKey
        self.prayer = prayer
        self.kind = kind
        self.fireDate = fireDate
        self.fireAtMs = fireAtMs
        self.title = title
        self.body = body
        self.soundFileName = soundFileName
        self.isTimeSensitive = isTimeSensitive
        self.isFajrAlarmKitCandidate = isFajrAlarmKitCandidate
    }
}

public struct V2AlertSyncPlan: Equatable, Sendable {
    public let slotsToSchedule: [V2PlannedAlertSlot]
    public let identifiersToRemove: [String]
    public let horizonDaysCovered: Int
    public let nextFajrAlarmCandidate: V2PlannedAlertSlot?
    public let maxSlots: Int

    public init(
        slotsToSchedule: [V2PlannedAlertSlot],
        identifiersToRemove: [String],
        horizonDaysCovered: Int,
        nextFajrAlarmCandidate: V2PlannedAlertSlot?,
        maxSlots: Int
    ) {
        self.slotsToSchedule = slotsToSchedule
        self.identifiersToRemove = identifiersToRemove
        self.horizonDaysCovered = horizonDaysCovered
        self.nextFajrAlarmCandidate = nextFajrAlarmCandidate
        self.maxSlots = maxSlots
    }
}

// MARK: - Pure <=58-Slot Nearest-First Atomic Alert Planner

public struct V2AdhanAlertPlanner: Sendable {
    public static let identifierPrefix = "athar.prayer."
    public static let reminderIdentifierPrefix = "athar.reminder."
    public static let managedIdentifierPrefixes: [String] = [identifierPrefix, reminderIdentifierPrefix]
    public static let maxNotificationSlots = 58
    public static let defaultHorizonDays = 15
    /// Minimum fraction of the slot budget strictly reserved for core Adhan alerts
    /// before optional reminders are allocated (35/58 = 7 full days of 5 prayers).
    public static let coreAdhanReserveRatio: Double = 0.60

    public init() {}

    public static func isManagedIdentifier(_ identifier: String) -> Bool {
        managedIdentifierPrefixes.contains { identifier.hasPrefix($0) }
    }

    /// Builds a deterministic, priority-budgeted, nearest-first atomic alert replacement
    /// plan strictly capped at `<=58` upcoming notification slots.
    /// Core Adhan prayer slots ALWAYS reserve priority slots first; enabled optional
    /// reminders (Pre-Adhan, Friday Al-Kahf, Mon/Thu fasting, White Days) fill remaining
    /// slots nearest-first, and any unused budget returns to additional core Adhan slots.
    public func plan(
        days: [V2ScheduledDayInput],
        preferences: V2AlertPreferences,
        timeZoneIdentifier: String,
        existingPendingIdentifiers: [String] = [],
        now: Date = Date(),
        maxSlots: Int = V2AdhanAlertPlanner.maxNotificationSlots
    ) -> V2AlertSyncPlan {
        let hardCap = min(max(maxSlots, 0), Self.maxNotificationSlots)
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let preOffsetMin = min(max(preferences.preAlertOffsetMinutes, 0), 60)

        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = DigitFormatter.posixLocale
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current

        var coreAdhanCandidates: [V2PlannedAlertSlot] = []
        var optionalCandidates: [V2PlannedAlertSlot] = []
        var seenIds = Set<String>()

        for day in days {
            for prayer in CorePrayerName.allCases where preferences.enabledPrayers.contains(prayer) {
                let prayerMs = day.prayerTimes.timestampMs(for: prayer)
                let formattedTime = DigitFormatter.formatEpochMs12h(
                    prayerMs,
                    timeZoneIdentifier: timeZoneIdentifier,
                    useArabicIndic: preferences.useArabicIndicDigits
                )

                // Optional Pre-Adhan reminder slot (standard default sound, Time Sensitive)
                if preOffsetMin > 0 {
                    let preFireMs = prayerMs - Int64(preOffsetMin) * 60_000
                    if preFireMs > nowMs {
                        let preId = Self.makeIdentifier(
                            dayKey: day.dayKey,
                            prayer: prayer,
                            kind: .preAlert(minutes: preOffsetMin)
                        )
                        if seenIds.insert(preId).inserted {
                            let offsetStr = DigitFormatter.format(
                                "\(preOffsetMin)",
                                useArabicIndic: preferences.useArabicIndicDigits
                            )
                            let title = "\(prayer.labelEn) in \(offsetStr) min • \(prayer.labelAr)"
                            let body = "\(prayer.labelEn) begins at \(formattedTime)"
                            optionalCandidates.append(
                                V2PlannedAlertSlot(
                                    id: preId,
                                    dayKey: day.dayKey,
                                    prayer: prayer,
                                    kind: .preAlert(minutes: preOffsetMin),
                                    fireDate: Date(timeIntervalSince1970: TimeInterval(preFireMs) / 1000.0),
                                    fireAtMs: preFireMs,
                                    title: title,
                                    body: body,
                                    soundFileName: nil,
                                    isTimeSensitive: true,
                                    isFajrAlarmKitCandidate: false
                                )
                            )
                        }
                    }
                }

                // Primary Adhan slot (strictly in the future, bundled <=29s CAF, Time Sensitive)
                if prayerMs > nowMs {
                    let adhanId = Self.makeIdentifier(dayKey: day.dayKey, prayer: prayer, kind: .adhan)
                    if seenIds.insert(adhanId).inserted {
                        let title = "\(prayer.labelEn) • \(prayer.labelAr)"
                        let body = "Time for \(prayer.labelEn) (\(formattedTime))"
                        let isFajrAlarm = (prayer == .fajr) && preferences.fajrAlarmKitOptIn
                        coreAdhanCandidates.append(
                            V2PlannedAlertSlot(
                                id: adhanId,
                                dayKey: day.dayKey,
                                prayer: prayer,
                                kind: .adhan,
                                fireDate: Date(timeIntervalSince1970: TimeInterval(prayerMs) / 1000.0),
                                fireAtMs: prayerMs,
                                title: title,
                                body: body,
                                soundFileName: preferences.selectedClip.fileName,
                                isTimeSensitive: true,
                                isFajrAlarmKitCandidate: isFajrAlarm
                            )
                        )
                    }
                }
            }

            // Optional Religious Reminders (standard default notification sound, non-Adhan)
            if preferences.fridayAlKahfEnabled || preferences.sunnahMonThuEnabled || preferences.whiteDaysEnabled,
               let dayParts = Self.parseDayKey(day.dayKey) {
                // 1. Friday Surah Al-Kahf (Friday 09:00 local)
                if preferences.fridayAlKahfEnabled,
                   let fireDate = Self.localDate(year: dayParts.year, month: dayParts.month, day: dayParts.day, hour: 9, minute: 0, calendar: calendar),
                   calendar.component(.weekday, from: fireDate) == 6 {
                    let fireMs = Int64(fireDate.timeIntervalSince1970 * 1000.0)
                    if fireMs > nowMs {
                        let remId = Self.makeReminderIdentifier(dayKey: day.dayKey, kind: .fridayAlKahf)
                        if seenIds.insert(remId).inserted {
                            optionalCandidates.append(
                                V2PlannedAlertSlot(
                                    id: remId,
                                    dayKey: day.dayKey,
                                    prayer: nil,
                                    kind: .fridayAlKahf,
                                    fireDate: fireDate,
                                    fireAtMs: fireMs,
                                    title: "سورة الكهف • Surah Al-Kahf",
                                    body: "لا تنسَ قراءة سورة الكهف اليوم • Reminder to read Surah Al-Kahf this Friday",
                                    soundFileName: nil,
                                    isTimeSensitive: false,
                                    isFajrAlarmKitCandidate: false
                                )
                            )
                        }
                    }
                }

                // 2. Monday & Thursday Sunnah Fasting (evening before: Sun & Wed at 20:00 local)
                if preferences.sunnahMonThuEnabled,
                   let fireDate = Self.localDate(year: dayParts.year, month: dayParts.month, day: dayParts.day, hour: 20, minute: 0, calendar: calendar) {
                    let weekday = calendar.component(.weekday, from: fireDate)
                    if weekday == 1 || weekday == 4 {
                        let fireMs = Int64(fireDate.timeIntervalSince1970 * 1000.0)
                        if fireMs > nowMs {
                            let remId = Self.makeReminderIdentifier(dayKey: day.dayKey, kind: .sunnahMonThu)
                            if seenIds.insert(remId).inserted {
                                let isMondayTomorrow = (weekday == 1)
                                let title = isMondayTomorrow
                                    ? "صيام الإثنين • Monday Sunnah Fast"
                                    : "صيام الخميس • Thursday Sunnah Fast"
                                let body = isMondayTomorrow
                                    ? "غداً الإثنين — تذكير بسنة الصيام • Tomorrow is Monday — Sunnah fasting reminder"
                                    : "غداً الخميس — تذكير بسنة الصيام • Tomorrow is Thursday — Sunnah fasting reminder"
                                optionalCandidates.append(
                                    V2PlannedAlertSlot(
                                        id: remId,
                                        dayKey: day.dayKey,
                                        prayer: nil,
                                        kind: .sunnahMonThu,
                                        fireDate: fireDate,
                                        fireAtMs: fireMs,
                                        title: title,
                                        body: body,
                                        soundFileName: nil,
                                        isTimeSensitive: false,
                                        isFajrAlarmKitCandidate: false
                                    )
                                )
                            }
                        }
                    }
                }

                // 3. White Days Fasting (20:00 local on Hijri days 12, 13, 14 -> fasting 13, 14, 15 Hijri)
                if preferences.whiteDaysEnabled,
                   let hijri = day.hijriDate,
                   (12...14).contains(hijri.day),
                   let fireDate = Self.localDate(year: dayParts.year, month: dayParts.month, day: dayParts.day, hour: 20, minute: 0, calendar: calendar) {
                    let fireMs = Int64(fireDate.timeIntervalSince1970 * 1000.0)
                    if fireMs > nowMs {
                        let remId = Self.makeReminderIdentifier(dayKey: day.dayKey, kind: .whiteDays)
                        if seenIds.insert(remId).inserted {
                            let fastingDay = Int(hijri.day) + 1
                            let dayNumStr = DigitFormatter.format(
                                "\(fastingDay)",
                                useArabicIndic: preferences.useArabicIndicDigits
                            )
                            let title = "صيام الأيام البيض (\(dayNumStr) \(hijri.monthNameAr)) • White Days Fast"
                            let body = "غداً \(dayNumStr) \(hijri.monthNameAr) — تذكير بصيام الأيام البيض • Tomorrow is \(dayNumStr) Hijri — White Days fasting reminder"
                            optionalCandidates.append(
                                V2PlannedAlertSlot(
                                    id: remId,
                                    dayKey: day.dayKey,
                                    prayer: nil,
                                    kind: .whiteDays,
                                    fireDate: fireDate,
                                    fireAtMs: fireMs,
                                    title: title,
                                    body: body,
                                    soundFileName: nil,
                                    isTimeSensitive: false,
                                    isFajrAlarmKitCandidate: false
                                )
                            )
                        }
                    }
                }
            }
        }

        // Nearest-first deterministic ordering within each priority tier
        let order: (V2PlannedAlertSlot, V2PlannedAlertSlot) -> Bool = { lhs, rhs in
            if lhs.fireAtMs != rhs.fireAtMs {
                return lhs.fireAtMs < rhs.fireAtMs
            }
            return lhs.id < rhs.id
        }
        coreAdhanCandidates.sort(by: order)
        optionalCandidates.sort(by: order)

        // Priority-budgeted allocation strictly <= hardCap (<=58):
        // 1. Reserve core Adhan slots first (at least 60% floor = 35/58 slots = 7 full days of 5 prayers).
        // 2. Fill remaining budget nearest-first with optional reminders.
        // 3. Return any unused slots back to additional core Adhan slots.
        let coreReserveFloor = optionalCandidates.isEmpty
            ? hardCap
            : min(hardCap, Int(ceil(Double(hardCap) * Self.coreAdhanReserveRatio)))
        let reservedCore = Array(coreAdhanCandidates.prefix(coreReserveFloor))
        let remainingAfterCoreFloor = max(0, hardCap - reservedCore.count)
        let chosenOptional = Array(optionalCandidates.prefix(remainingAfterCoreFloor))
        let remainingForCoreOverflow = max(0, hardCap - reservedCore.count - chosenOptional.count)
        let overflowCore = remainingForCoreOverflow > 0
            ? Array(coreAdhanCandidates.dropFirst(reservedCore.count).prefix(remainingForCoreOverflow))
            : []

        var cappedSlots = reservedCore + overflowCore + chosenOptional
        cappedSlots.sort(by: order)

        let coveredDays = Set(cappedSlots.map(\.dayKey)).count
        let nextFajrAlarm = cappedSlots.first(where: \.isFajrAlarmKitCandidate)

        // Atomic replace: remove all previously scheduled `athar.prayer.*` and `athar.reminder.*` IDs,
        // leaving unrelated app notifications untouched.
        let identifiersToRemove = existingPendingIdentifiers
            .filter { Self.isManagedIdentifier($0) }
            .sorted()

        return V2AlertSyncPlan(
            slotsToSchedule: cappedSlots,
            identifiersToRemove: identifiersToRemove,
            horizonDaysCovered: coveredDays,
            nextFajrAlarmCandidate: nextFajrAlarm,
            maxSlots: Self.maxNotificationSlots
        )
    }

    /// Generates a deterministic multi-day prayer schedule (with Hijri dates honoring +/-2 offset) via `CoreAPI`.
    public static func buildMultiDaySchedule(
        core: any CoreAPI,
        city: V2OfflineCity,
        config: CorePrayerConfig,
        startDate: Date = Date(),
        dayCount: Int = defaultHorizonDays,
        hijriOffsetDays: Int = 0
    ) -> [V2ScheduledDayInput] {
        let clampedDays = min(max(dayCount, 1), 30)
        let clampedHijriOffset = V2HijriCalendarHelper.clampOffset(hijriOffsetDays)
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = DigitFormatter.posixLocale
        calendar.timeZone = city.timeZone

        var result: [V2ScheduledDayInput] = []
        result.reserveCapacity(clampedDays)

        for offset in 0..<clampedDays {
            guard let date = calendar.date(byAdding: .day, value: offset, to: startDate) else { continue }
            let comps = calendar.dateComponents([.year, .month, .day], from: date)
            guard let year = comps.year, let month = comps.month, let day = comps.day else { continue }
            if let times = try? core.computePrayerTimes(
                year: Int32(year),
                month: UInt32(month),
                day: UInt32(day),
                config: config
            ) {
                let dayKey = String(
                    format: "%04d-%02d-%02d",
                    locale: DigitFormatter.posixLocale,
                    year,
                    month,
                    day
                )
                let hijri = try? core.convertToHijri(
                    year: Int32(year),
                    month: UInt8(month),
                    day: UInt8(day),
                    offsetDays: clampedHijriOffset
                )
                result.append(V2ScheduledDayInput(dayKey: dayKey, prayerTimes: times, hijriDate: hijri))
            }
        }
        return result
    }

    public static func makeIdentifier(dayKey: String, prayer: CorePrayerName, kind: V2AlertSlotKind) -> String {
        "\(identifierPrefix)\(dayKey).\(prayer.rawValue).\(kind.identifierSuffix)"
    }

    public static func makeReminderIdentifier(dayKey: String, kind: V2AlertSlotKind) -> String {
        "\(reminderIdentifierPrefix)\(dayKey).\(kind.identifierSuffix)"
    }

    private static func parseDayKey(_ dayKey: String) -> (year: Int, month: Int, day: Int)? {
        let parts = dayKey.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        return (year, month, day)
    }

    private static func localDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int,
        calendar: Calendar
    ) -> Date? {
        var comps = DateComponents()
        comps.calendar = calendar
        comps.timeZone = calendar.timeZone
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return calendar.date(from: comps)
    }
}
