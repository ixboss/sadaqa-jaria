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
    public var enabledPrayers: Set<CorePrayerName>
    public var selectedClip: V2AdhanClip
    public var preAlertOffsetMinutes: Int
    public var fajrAlarmKitOptIn: Bool
    public var useArabicIndicDigits: Bool

    public static let defaultEnabledPrayers: Set<CorePrayerName> = [
        .fajr, .dhuhr, .asr, .maghrib, .isha
    ]

    public init(
        enabledPrayers: Set<CorePrayerName> = V2AlertPreferences.defaultEnabledPrayers,
        selectedClip: V2AdhanClip = .makkah,
        preAlertOffsetMinutes: Int = 0,
        fajrAlarmKitOptIn: Bool = false,
        useArabicIndicDigits: Bool = false
    ) {
        self.enabledPrayers = enabledPrayers
        self.selectedClip = selectedClip
        self.preAlertOffsetMinutes = min(max(preAlertOffsetMinutes, 0), 60)
        self.fajrAlarmKitOptIn = fajrAlarmKitOptIn
        self.useArabicIndicDigits = useArabicIndicDigits
    }
}

public struct V2ScheduledDayInput: Equatable, Sendable {
    public let dayKey: String
    public let prayerTimes: CoreDayPrayerTimes

    public init(dayKey: String, prayerTimes: CoreDayPrayerTimes) {
        self.dayKey = dayKey
        self.prayerTimes = prayerTimes
    }
}

public enum V2AlertSlotKind: Equatable, Hashable, Codable, Sendable {
    case adhan
    case preAlert(minutes: Int)

    public var identifierSuffix: String {
        switch self {
        case .adhan:
            return "adhan"
        case .preAlert(let minutes):
            return "pre\(minutes)"
        }
    }
}

public struct V2PlannedAlertSlot: Equatable, Identifiable, Sendable {
    public let id: String
    public let dayKey: String
    public let prayer: CorePrayerName
    public let kind: V2AlertSlotKind
    public let fireDate: Date
    public let fireAtMs: Int64
    public let title: String
    public let body: String
    public let soundFileName: String
    public let isFajrAlarmKitCandidate: Bool

    public init(
        id: String,
        dayKey: String,
        prayer: CorePrayerName,
        kind: V2AlertSlotKind,
        fireDate: Date,
        fireAtMs: Int64,
        title: String,
        body: String,
        soundFileName: String,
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
    public static let maxNotificationSlots = 58
    public static let defaultHorizonDays = 15

    public init() {}

    /// Builds a deterministic, nearest-first atomic alert replacement plan strictly
    /// capped at `<=58` upcoming notification slots.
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

        var candidates: [V2PlannedAlertSlot] = []
        var seenIds = Set<String>()

        for day in days {
            for prayer in CorePrayerName.allCases where preferences.enabledPrayers.contains(prayer) {
                let prayerMs = day.prayerTimes.timestampMs(for: prayer)
                let formattedTime = DigitFormatter.formatEpochMs12h(
                    prayerMs,
                    timeZoneIdentifier: timeZoneIdentifier,
                    useArabicIndic: preferences.useArabicIndicDigits
                )

                // Optional pre-alert reminder slot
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
                            candidates.append(
                                V2PlannedAlertSlot(
                                    id: preId,
                                    dayKey: day.dayKey,
                                    prayer: prayer,
                                    kind: .preAlert(minutes: preOffsetMin),
                                    fireDate: Date(timeIntervalSince1970: TimeInterval(preFireMs) / 1000.0),
                                    fireAtMs: preFireMs,
                                    title: title,
                                    body: body,
                                    soundFileName: preferences.selectedClip.fileName,
                                    isFajrAlarmKitCandidate: false
                                )
                            )
                        }
                    }
                }

                // Primary Adhan slot (strictly in the future)
                if prayerMs > nowMs {
                    let adhanId = Self.makeIdentifier(dayKey: day.dayKey, prayer: prayer, kind: .adhan)
                    if seenIds.insert(adhanId).inserted {
                        let title = "\(prayer.labelEn) • \(prayer.labelAr)"
                        let body = "Time for \(prayer.labelEn) (\(formattedTime))"
                        let isFajrAlarm = (prayer == .fajr) && preferences.fajrAlarmKitOptIn
                        candidates.append(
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
                                isFajrAlarmKitCandidate: isFajrAlarm
                            )
                        )
                    }
                }
            }
        }

        // Nearest-first deterministic ordering (tie-break by stable identifier)
        candidates.sort { lhs, rhs in
            if lhs.fireAtMs != rhs.fireAtMs {
                return lhs.fireAtMs < rhs.fireAtMs
            }
            return lhs.id < rhs.id
        }

        let cappedSlots = Array(candidates.prefix(hardCap))
        let coveredDays = Set(cappedSlots.map(\.dayKey)).count
        let nextFajrAlarm = cappedSlots.first(where: \.isFajrAlarmKitCandidate)

        // Atomic replace: remove all previously scheduled `athar.prayer.*` IDs,
        // leaving non-prayer app notifications untouched.
        let identifiersToRemove = existingPendingIdentifiers
            .filter { $0.hasPrefix(Self.identifierPrefix) }
            .sorted()

        return V2AlertSyncPlan(
            slotsToSchedule: cappedSlots,
            identifiersToRemove: identifiersToRemove,
            horizonDaysCovered: coveredDays,
            nextFajrAlarmCandidate: nextFajrAlarm,
            maxSlots: Self.maxNotificationSlots
        )
    }

    /// Generates a deterministic multi-day prayer schedule via `CoreAPI`.
    public static func buildMultiDaySchedule(
        core: any CoreAPI,
        city: V2OfflineCity,
        config: CorePrayerConfig,
        startDate: Date = Date(),
        dayCount: Int = defaultHorizonDays
    ) -> [V2ScheduledDayInput] {
        let clampedDays = min(max(dayCount, 1), 30)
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
                result.append(V2ScheduledDayInput(dayKey: dayKey, prayerTimes: times))
            }
        }
        return result
    }

    public static func makeIdentifier(dayKey: String, prayer: CorePrayerName, kind: V2AlertSlotKind) -> String {
        "\(identifierPrefix)\(dayKey).\(prayer.rawValue).\(kind.identifierSuffix)"
    }
}
