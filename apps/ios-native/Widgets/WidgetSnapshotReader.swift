// ============================================================================
// WidgetSnapshotReader.swift — Pure-Foundation WidgetKit snapshot reader.
// ZERO SQLite, ZERO GRDB, ZERO Rust, ZERO Adhan imports.
// Reads ONLY the atomic App Group `widget_snapshot.json` written by Rust
// `crates/core` and provides a SwiftUI live `Text(timerInterval:)` countdown.
// ============================================================================

import Foundation
import SwiftUI

public enum WidgetSnapshotPrayerName: String, CaseIterable, Codable, Sendable, Identifiable {
    case fajr
    case sunrise
    case dhuhr
    case asr
    case maghrib
    case isha

    public var id: String { rawValue }

    public var labelAr: String {
        switch self {
        case .fajr: return "الفجر"
        case .sunrise: return "الشروق"
        case .dhuhr: return "الظهر"
        case .asr: return "العصر"
        case .maghrib: return "المغرب"
        case .isha: return "العشاء"
        }
    }

    public var labelEn: String {
        switch self {
        case .fajr: return "Fajr"
        case .sunrise: return "Sunrise"
        case .dhuhr: return "Dhuhr"
        case .asr: return "Asr"
        case .maghrib: return "Maghrib"
        case .isha: return "Isha"
        }
    }
}

/// Exact field-for-field mirror of Rust `crates/core/src/storage_models.rs` `WidgetPrayerItem`.
public struct WidgetSnapshotPrayerItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { name.rawValue }
    public let name: WidgetSnapshotPrayerName
    public let atMs: Int64
    public let formatted: String

    enum CodingKeys: String, CodingKey {
        case name
        case atMs = "at_ms"
        case formatted
    }

    public var date: Date {
        Date(timeIntervalSince1970: TimeInterval(atMs) / 1000.0)
    }

    public init(name: WidgetSnapshotPrayerName, atMs: Int64, formatted: String) {
        self.name = name
        self.atMs = atMs
        self.formatted = formatted
    }
}

/// Exact field-for-field mirror of Rust `crates/core/src/storage_models.rs` `WidgetSnapshot`.
public struct WidgetSnapshotPayload: Codable, Equatable, Sendable {
    public let schemaVersion: UInt32
    public let generatedAtMs: Int64
    public let cityName: String
    public let timezone: String
    public let hijriDateLabel: String
    public let islamicDayName: String?
    public let useArabicIndicDigits: Bool
    public let nextPrayer: WidgetSnapshotPrayerName
    public let nextPrayerAtMs: Int64
    public let nextPrayerFormatted: String
    public let prayers: [WidgetSnapshotPrayerItem]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case generatedAtMs = "generated_at_ms"
        case cityName = "city_name"
        case timezone
        case hijriDateLabel = "hijri_date_label"
        case islamicDayName = "islamic_day_name"
        case useArabicIndicDigits = "use_arabic_indic_digits"
        case nextPrayer = "next_prayer"
        case nextPrayerAtMs = "next_prayer_at_ms"
        case nextPrayerFormatted = "next_prayer_formatted"
        case prayers
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decode(UInt32.self, forKey: .schemaVersion)
        self.generatedAtMs = try c.decode(Int64.self, forKey: .generatedAtMs)
        self.cityName = try c.decode(String.self, forKey: .cityName)
        self.timezone = try c.decode(String.self, forKey: .timezone)
        self.hijriDateLabel = try c.decodeIfPresent(String.self, forKey: .hijriDateLabel) ?? ""
        self.islamicDayName = try c.decodeIfPresent(String.self, forKey: .islamicDayName)
        self.useArabicIndicDigits = try c.decode(Bool.self, forKey: .useArabicIndicDigits)
        self.nextPrayer = try c.decode(WidgetSnapshotPrayerName.self, forKey: .nextPrayer)
        self.nextPrayerAtMs = try c.decode(Int64.self, forKey: .nextPrayerAtMs)
        self.nextPrayerFormatted = try c.decode(String.self, forKey: .nextPrayerFormatted)
        self.prayers = try c.decode([WidgetSnapshotPrayerItem].self, forKey: .prayers)
    }

    public var generatedAtDate: Date {
        Date(timeIntervalSince1970: TimeInterval(generatedAtMs) / 1000.0)
    }

    public var nextPrayerDate: Date {
        Date(timeIntervalSince1970: TimeInterval(nextPrayerAtMs) / 1000.0)
    }

    public init(
        schemaVersion: UInt32,
        generatedAtMs: Int64,
        cityName: String,
        timezone: String,
        hijriDateLabel: String,
        useArabicIndicDigits: Bool,
        nextPrayer: WidgetSnapshotPrayerName,
        nextPrayerAtMs: Int64,
        nextPrayerFormatted: String,
        prayers: [WidgetSnapshotPrayerItem],
        islamicDayName: String? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.generatedAtMs = generatedAtMs
        self.cityName = cityName
        self.timezone = timezone
        self.hijriDateLabel = hijriDateLabel
        self.islamicDayName = islamicDayName
        self.useArabicIndicDigits = useArabicIndicDigits
        self.nextPrayer = nextPrayer
        self.nextPrayerAtMs = nextPrayerAtMs
        self.nextPrayerFormatted = nextPrayerFormatted
        self.prayers = prayers
    }
}

// MARK: - Pure-Foundation Maghrib-Shifted Islamic Weekday Helper

public enum V2IslamicDayName {
    public static let arabicWeekdays: [String] = [
        "الأحد", "الإثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"
    ]

    /// Returns the Arabic weekday flipped to the next Islamic day at Maghrib (not midnight).
    public static func arabicWeekday(
        for date: Date,
        maghribDate: Date?,
        timeZoneIdentifier: String
    ) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        let weekday = cal.component(.weekday, from: date) // 1 = Sun ... 7 = Sat
        let baseIdx = min(max(weekday - 1, 0), 6)
        if let maghribDate, cal.isDate(date, inSameDayAs: maghribDate), date >= maghribDate {
            return arabicWeekdays[(baseIdx + 1) % 7]
        }
        return arabicWeekdays[baseIdx]
    }

    public static func nextArabicWeekday(after current: String) -> String {
        guard let idx = arabicWeekdays.firstIndex(of: current) else { return current }
        return arabicWeekdays[(idx + 1) % 7]
    }
}

public enum WidgetSnapshotReaderError: Error, Equatable, Sendable {
    case appGroupUnavailable(String)
    case fileNotFound(String)
    case decodeFailed(String)
}

public struct WidgetSnapshotReader: Sendable {
    public static let defaultAppGroupIdentifier = "group.app.sadaqa.shared"
    public static let defaultFileName = "widget_snapshot.json"

    private let appGroupIdentifier: String
    private let fileName: String
    private let overrideFileURL: URL?

    public init(
        appGroupIdentifier: String = defaultAppGroupIdentifier,
        fileName: String = defaultFileName,
        overrideFileURL: URL? = nil
    ) {
        self.appGroupIdentifier = appGroupIdentifier
        self.fileName = fileName
        self.overrideFileURL = overrideFileURL
    }

    public func snapshotFileURL() throws -> URL {
        if let overrideFileURL {
            return overrideFileURL
        }
        guard let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        ) else {
            throw WidgetSnapshotReaderError.appGroupUnavailable(appGroupIdentifier)
        }
        return containerURL.appendingPathComponent(fileName, isDirectory: false)
    }

    public func loadSnapshot() throws -> WidgetSnapshotPayload {
        let url = try snapshotFileURL()
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw WidgetSnapshotReaderError.fileNotFound(url.path)
        }
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            return try Self.decode(data: data)
        } catch let err as WidgetSnapshotReaderError {
            throw err
        } catch {
            throw WidgetSnapshotReaderError.decodeFailed(error.localizedDescription)
        }
    }

    public static func decode(data: Data) throws -> WidgetSnapshotPayload {
        do {
            return try JSONDecoder().decode(WidgetSnapshotPayload.self, from: data)
        } catch {
            throw WidgetSnapshotReaderError.decodeFailed(error.localizedDescription)
        }
    }
}

// MARK: - SwiftUI Live Countdown Helper (Zero Timeline Polling)

public struct WidgetPrayerCountdownText: View {
    public let targetDate: Date
    public let referenceDate: Date

    public init(targetDate: Date, referenceDate: Date = Date()) {
        self.targetDate = targetDate
        self.referenceDate = referenceDate
    }

    public var body: some View {
        if targetDate > referenceDate {
            Text(timerInterval: referenceDate...targetDate, countsDown: true)
                .monospacedDigit()
        } else {
            Text("0:00")
                .monospacedDigit()
        }
    }
}
