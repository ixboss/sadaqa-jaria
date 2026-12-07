// ============================================================================
// V2WidgetTimelineBuilder.swift — Pure-JSON WidgetKit Timeline Builder.
// Shared between `SadaqaJaria` (tests) and `PrayerWidgets` extension.
// ZERO SQLite, ZERO GRDB, ZERO Rust/SadaqaCoreFFI, ZERO Adhan, ZERO ActivityKit.
// ============================================================================

import Foundation
import SwiftUI

#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Safe Countdown Bounds & Digit Propagation Helpers

public enum V2WidgetCountdownRange {
    /// Guarantees `lowerBound <= upperBound` so SwiftUI `Text(timerInterval:countsDown:)`
    /// NEVER traps when a snapshot timestamp is in the past or equal to `start`.
    public static func safeRange(from start: Date, to end: Date) -> ClosedRange<Date> {
        let clampedEnd = end >= start ? end : start
        return start...clampedEnd
    }

    public static func isExpired(at start: Date, target end: Date) -> Bool {
        end <= start
    }
}

public enum V2WidgetDigitStyle {
    public static let westernLocale = Locale(identifier: "en_US_POSIX")
    public static let arabicIndicLocale = Locale(identifier: "ar_EG")

    private static let westernToArabic: [Character: Character] = [
        "0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤",
        "5": "٥", "6": "٦", "7": "٧", "8": "٨", "9": "٩"
    ]

    private static let arabicToWestern: [Character: Character] = [
        "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
        "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
        "۰": "0", "۱": "1", "۲": "2", "۳": "3", "۴": "4",
        "۵": "5", "۶": "6", "۷": "7", "۸": "8", "۹": "9"
    ]

    public static func locale(useArabicIndic: Bool) -> Locale {
        useArabicIndic ? arabicIndicLocale : westernLocale
    }

    public static func formatDigits(_ input: String, useArabicIndic: Bool) -> String {
        if useArabicIndic {
            return String(input.map { westernToArabic[$0] ?? $0 })
        }
        return String(input.map { arabicToWestern[$0] ?? $0 })
    }

    public static func formatEpochMs12h(
        _ epochMs: Int64,
        timeZoneIdentifier: String,
        useArabicIndic: Bool
    ) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = westernLocale
        cal.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        let date = Date(timeIntervalSince1970: TimeInterval(epochMs) / 1000.0)
        let comps = cal.dateComponents([.hour, .minute], from: date)
        let hour24 = ((comps.hour ?? 0) % 24 + 24) % 24
        let minute = min(max(comps.minute ?? 0, 0), 59)
        let isPM = hour24 >= 12
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let raw = String(format: "%d:%02d %@", locale: westernLocale, hour12, minute, isPM ? "PM" : "AM")
        return formatDigits(raw, useArabicIndic: useArabicIndic)
    }
}

// MARK: - Timeline Entry & Plan

public struct V2WidgetTimelineEntry: Equatable, Sendable {
    public let date: Date
    public let cityName: String
    public let timezone: String
    public let hijriDateLabel: String
    public let islamicDayName: String
    public let useArabicIndicDigits: Bool
    public let nextPrayer: WidgetSnapshotPrayerName
    public let nextPrayerDate: Date
    public let nextPrayerFormatted: String
    public let prayers: [WidgetSnapshotPrayerItem]
    public let isPlaceholder: Bool
    public let isStale: Bool

    public init(
        date: Date,
        cityName: String,
        timezone: String,
        hijriDateLabel: String,
        islamicDayName: String = "",
        useArabicIndicDigits: Bool,
        nextPrayer: WidgetSnapshotPrayerName,
        nextPrayerDate: Date,
        nextPrayerFormatted: String,
        prayers: [WidgetSnapshotPrayerItem],
        isPlaceholder: Bool = false,
        isStale: Bool = false
    ) {
        self.date = date
        self.cityName = cityName
        self.timezone = timezone
        self.hijriDateLabel = hijriDateLabel
        self.islamicDayName = islamicDayName.isEmpty
            ? V2IslamicDayName.arabicWeekday(for: date, maghribDate: prayers.first(where: { $0.name == .maghrib })?.date, timeZoneIdentifier: timezone)
            : islamicDayName
        self.useArabicIndicDigits = useArabicIndicDigits
        self.nextPrayer = nextPrayer
        self.nextPrayerDate = nextPrayerDate
        self.nextPrayerFormatted = nextPrayerFormatted
        self.prayers = prayers
        self.isPlaceholder = isPlaceholder
        self.isStale = isStale
    }

    /// Safe non-inverted countdown interval for `Text(timerInterval:countsDown:)`.
    public var countdownRange: ClosedRange<Date> {
        V2WidgetCountdownRange.safeRange(from: date, to: nextPrayerDate)
    }

    public var isCountdownExpired: Bool {
        V2WidgetCountdownRange.isExpired(at: date, target: nextPrayerDate)
    }

    public var displayLocale: Locale {
        V2WidgetDigitStyle.locale(useArabicIndic: useArabicIndicDigits)
    }

    /// Obligatory 5 prayers (excluding sunrise) for compact Home Screen medium rows.
    public var fiveDailyPrayers: [WidgetSnapshotPrayerItem] {
        prayers.filter { $0.name != .sunrise }
    }

    /// True when the entry timestamp is at or past today's Isha prayer (countdown targets Tomorrow's Fajr).
    public var isPostIsha: Bool {
        guard let isha = prayers.first(where: { $0.name == .isha }) else { return false }
        return date >= isha.date
    }

    /// Localized Arabic target prayer label (`"فجر الغد"` post-Isha).
    public var nextPrayerDisplayLabelAr: String {
        isPostIsha ? "فجر الغد" : nextPrayer.labelAr
    }

    /// Localized English target prayer label (`"Tomorrow's Fajr"` post-Isha).
    public var nextPrayerDisplayLabelEn: String {
        isPostIsha ? "Tomorrow's Fajr" : nextPrayer.labelEn
    }

    /// Concise Arabic countdown header: `"فجر الغد"` post-Isha, otherwise `"باقٍ على <prayer>"`.
    public var countdownHeaderLabelAr: String {
        isPostIsha ? "فجر الغد" : "باقٍ على \(nextPrayer.labelAr)"
    }

    /// Index into `fiveDailyPrayers` (0 = Fajr ... 4 = Isha) for the next upcoming prayer today.
    /// Returns `nil` post-Isha so today's already-passed Fajr column is never highlighted.
    public var activePrayerIndex: Int? {
        guard !isPostIsha else { return nil }
        return fiveDailyPrayers.firstIndex(where: { $0.name == nextPrayer })
    }

    public static func placeholder(at now: Date = Date(), useArabicIndicDigits: Bool = false) -> V2WidgetTimelineEntry {
        let tz = "Africa/Cairo"
        let baseMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let nextMs = baseMs + 45 * 60_000
        let samplePrayers: [WidgetSnapshotPrayerItem] = [
            WidgetSnapshotPrayerItem(name: .fajr, atMs: baseMs - 6 * 3_600_000, formatted: V2WidgetDigitStyle.formatDigits("4:45 AM", useArabicIndic: useArabicIndicDigits)),
            WidgetSnapshotPrayerItem(name: .sunrise, atMs: baseMs - 5 * 3_600_000, formatted: V2WidgetDigitStyle.formatDigits("6:10 AM", useArabicIndic: useArabicIndicDigits)),
            WidgetSnapshotPrayerItem(name: .dhuhr, atMs: baseMs - 2 * 3_600_000, formatted: V2WidgetDigitStyle.formatDigits("12:05 PM", useArabicIndic: useArabicIndicDigits)),
            WidgetSnapshotPrayerItem(name: .asr, atMs: nextMs, formatted: V2WidgetDigitStyle.formatDigits("3:30 PM", useArabicIndic: useArabicIndicDigits)),
            WidgetSnapshotPrayerItem(name: .maghrib, atMs: baseMs + 3 * 3_600_000, formatted: V2WidgetDigitStyle.formatDigits("6:05 PM", useArabicIndic: useArabicIndicDigits)),
            WidgetSnapshotPrayerItem(name: .isha, atMs: baseMs + 4 * 3_600_000, formatted: V2WidgetDigitStyle.formatDigits("7:25 PM", useArabicIndic: useArabicIndicDigits))
        ]
        return V2WidgetTimelineEntry(
            date: now,
            cityName: "القاهرة",
            timezone: tz,
            hijriDateLabel: V2WidgetDigitStyle.formatDigits("15 رمضان 1447", useArabicIndic: useArabicIndicDigits),
            useArabicIndicDigits: useArabicIndicDigits,
            nextPrayer: .asr,
            nextPrayerDate: Date(timeIntervalSince1970: TimeInterval(nextMs) / 1000.0),
            nextPrayerFormatted: V2WidgetDigitStyle.formatDigits("3:30 PM", useArabicIndic: useArabicIndicDigits),
            prayers: samplePrayers,
            isPlaceholder: true,
            isStale: false
        )
    }
}

#if canImport(WidgetKit)
extension V2WidgetTimelineEntry: TimelineEntry {}
#endif

public struct V2WidgetTimelinePlan: Equatable, Sendable {
    public let entries: [V2WidgetTimelineEntry]
    public let reloadDate: Date

    public init(entries: [V2WidgetTimelineEntry], reloadDate: Date) {
        self.entries = entries
        self.reloadDate = reloadDate
    }

    #if canImport(WidgetKit)
    public func toWidgetKitTimeline() -> Timeline<V2WidgetTimelineEntry> {
        Timeline(entries: entries, policy: .after(reloadDate))
    }
    #endif
}

// MARK: - Pure-JSON Timeline Builder

public struct V2WidgetTimelineBuilder: Sendable {
    public static let defaultFallbackReloadInterval: TimeInterval = 30 * 60

    private let appGroupIdentifier: String
    private let fileName: String
    private let baseURL: URL?

    public init(
        appGroupIdentifier: String = WidgetSnapshotReader.defaultAppGroupIdentifier,
        fileName: String = WidgetSnapshotReader.defaultFileName,
        baseURL: URL? = nil
    ) {
        self.appGroupIdentifier = appGroupIdentifier
        self.fileName = fileName
        self.baseURL = baseURL
    }

    public func makeReader() -> WidgetSnapshotReader {
        let overrideURL = baseURL?.appendingPathComponent(fileName, isDirectory: false)
        return WidgetSnapshotReader(
            appGroupIdentifier: appGroupIdentifier,
            fileName: fileName,
            overrideFileURL: overrideURL
        )
    }

    public func loadSnapshot() -> WidgetSnapshotPayload? {
        try? makeReader().loadSnapshot()
    }

    public func buildCurrentEntry(now: Date = Date()) -> V2WidgetTimelineEntry {
        guard let payload = loadSnapshot() else {
            return V2WidgetTimelineEntry.placeholder(at: now)
        }
        return buildPlan(from: payload, now: now).entries.first ?? V2WidgetTimelineEntry.placeholder(at: now)
    }

    public func buildTimelinePlan(now: Date = Date()) -> V2WidgetTimelinePlan {
        guard let payload = loadSnapshot() else {
            let fallback = V2WidgetTimelineEntry.placeholder(at: now)
            return V2WidgetTimelinePlan(
                entries: [fallback],
                reloadDate: now.addingTimeInterval(Self.defaultFallbackReloadInterval)
            )
        }
        return buildPlan(from: payload, now: now)
    }

    /// Deterministic pure-function timeline builder from a decoded `WidgetSnapshotPayload`.
    /// Generates one entry at `now` and one entry at each upcoming prayer boundary in the snapshot.
    public func buildPlan(from payload: WidgetSnapshotPayload, now: Date) -> V2WidgetTimelinePlan {
        let arabicDigits = payload.useArabicIndicDigits
        let normalizedPrayers = payload.prayers.map { item in
            let formatted = V2WidgetDigitStyle.formatDigits(item.formatted, useArabicIndic: arabicDigits)
            return WidgetSnapshotPrayerItem(name: item.name, atMs: item.atMs, formatted: formatted)
        }
        let sortedPrayers = normalizedPrayers.sorted { $0.atMs < $1.atMs }
        let hijriLabel = V2WidgetDigitStyle.formatDigits(payload.hijriDateLabel, useArabicIndic: arabicDigits)
        let maghribDate = sortedPrayers.first(where: { $0.name == .maghrib })?.date
        let resolvedDayName: (Date) -> String = { entryDate in
            if let provided = payload.islamicDayName?.trimmingCharacters(in: .whitespacesAndNewlines),
               !provided.isEmpty {
                if let maghribDate, now < maghribDate, entryDate >= maghribDate {
                    return V2IslamicDayName.nextArabicWeekday(after: provided)
                }
                return provided
            }
            return V2IslamicDayName.arabicWeekday(
                for: entryDate,
                maghribDate: maghribDate,
                timeZoneIdentifier: payload.timezone
            )
        }

        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        var upcoming = sortedPrayers.filter { $0.atMs > nowMs }

        // Include payload.nextPrayer if it is later than all items in `prayers` (e.g. tomorrow's Fajr)
        if payload.nextPrayerAtMs > nowMs,
           !upcoming.contains(where: { $0.atMs == payload.nextPrayerAtMs && $0.name == payload.nextPrayer }) {
            let nextFormatted = V2WidgetDigitStyle.formatDigits(payload.nextPrayerFormatted, useArabicIndic: arabicDigits)
            upcoming.append(WidgetSnapshotPrayerItem(name: payload.nextPrayer, atMs: payload.nextPrayerAtMs, formatted: nextFormatted))
            upcoming.sort { $0.atMs < $1.atMs }
        }

        // Stale snapshot (all prayer timestamps are in the past): return safe non-trapping entry
        guard !upcoming.isEmpty else {
            let fallbackNext = sortedPrayers.first ?? WidgetSnapshotPrayerItem(
                name: payload.nextPrayer,
                atMs: payload.nextPrayerAtMs,
                formatted: V2WidgetDigitStyle.formatDigits(payload.nextPrayerFormatted, useArabicIndic: arabicDigits)
            )
            let staleEntry = V2WidgetTimelineEntry(
                date: now,
                cityName: payload.cityName,
                timezone: payload.timezone,
                hijriDateLabel: hijriLabel,
                islamicDayName: resolvedDayName(now),
                useArabicIndicDigits: arabicDigits,
                nextPrayer: fallbackNext.name,
                nextPrayerDate: now,
                nextPrayerFormatted: fallbackNext.formatted,
                prayers: sortedPrayers,
                isPlaceholder: false,
                isStale: true
            )
            return V2WidgetTimelinePlan(
                entries: [staleEntry],
                reloadDate: now.addingTimeInterval(Self.defaultFallbackReloadInterval)
            )
        }

        var entries: [V2WidgetTimelineEntry] = []
        for idx in upcoming.indices {
            let target = upcoming[idx]
            let entryDate: Date = (idx == 0) ? now : upcoming[idx - 1].date
            entries.append(
                V2WidgetTimelineEntry(
                    date: entryDate,
                    cityName: payload.cityName,
                    timezone: payload.timezone,
                    hijriDateLabel: hijriLabel,
                    islamicDayName: resolvedDayName(entryDate),
                    useArabicIndicDigits: arabicDigits,
                    nextPrayer: target.name,
                    nextPrayerDate: target.date,
                    nextPrayerFormatted: target.formatted,
                    prayers: sortedPrayers,
                    isPlaceholder: false,
                    isStale: false
                )
            )
        }

        // Reload right after the last scheduled transition in the snapshot
        let lastTransition = upcoming.last?.date ?? now.addingTimeInterval(Self.defaultFallbackReloadInterval)
        let reloadDate = max(lastTransition, now.addingTimeInterval(60))
        return V2WidgetTimelinePlan(entries: entries, reloadDate: reloadDate)
    }
}
