// ============================================================================
// CoreTypes.swift — Sendable Swift DTOs mirroring `crates/core/src/ffi_types.rs`
// and `crates/core/src/ffi_storage_types.rs` (UniFFI 0.33.0).
// ============================================================================

import Foundation

public enum CoreAPIError: Error, Equatable, Sendable {
    case storage(String)
    case io(String)
    case json(String)
    case invalidInput(String)
    case notFound(String)
    case timezone(String)
    case unresolvedPrayerTime(String)
    case lockPoisoned
    case ffiUnavailable
}

public enum CoreCalculationMethod: String, CaseIterable, Codable, Sendable {
    case muslimWorldLeague = "muslim_world_league"
    case egyptian
    case karachi
    case ummAlQura = "umm_al_qura"
    case dubai
    case moonsightingCommittee = "moonsighting_committee"
    case northAmerica = "north_america"
    case kuwait
    case qatar
    case singapore
    case tehran
    case turkey
}

public enum CoreMadhab: String, CaseIterable, Codable, Sendable {
    case shafi
    case hanafi
}

public enum CoreHighLatitudeRule: String, CaseIterable, Codable, Sendable {
    case middleOfTheNight = "middle_of_the_night"
    case seventhOfTheNight = "seventh_of_the_night"
    case twilightAngle = "twilight_angle"
}

public enum CorePrayerName: String, CaseIterable, Codable, Sendable, Identifiable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha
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

public struct CorePrayerConfig: Equatable, Sendable {
    public var lat: Double
    public var lng: Double
    public var method: CoreCalculationMethod
    public var madhab: CoreMadhab
    public var highLatitudeRule: CoreHighLatitudeRule
    public var fajrOffsetMin: Int32
    public var sunriseOffsetMin: Int32
    public var dhuhrOffsetMin: Int32
    public var asrOffsetMin: Int32
    public var maghribOffsetMin: Int32
    public var ishaOffsetMin: Int32

    public init(
        lat: Double,
        lng: Double,
        method: CoreCalculationMethod = .egyptian,
        madhab: CoreMadhab = .shafi,
        highLatitudeRule: CoreHighLatitudeRule = .middleOfTheNight,
        fajrOffsetMin: Int32 = 0,
        sunriseOffsetMin: Int32 = 0,
        dhuhrOffsetMin: Int32 = 0,
        asrOffsetMin: Int32 = 0,
        maghribOffsetMin: Int32 = 0,
        ishaOffsetMin: Int32 = 0
    ) {
        self.lat = lat
        self.lng = lng
        self.method = method
        self.madhab = madhab
        self.highLatitudeRule = highLatitudeRule
        self.fajrOffsetMin = fajrOffsetMin
        self.sunriseOffsetMin = sunriseOffsetMin
        self.dhuhrOffsetMin = dhuhrOffsetMin
        self.asrOffsetMin = asrOffsetMin
        self.maghribOffsetMin = maghribOffsetMin
        self.ishaOffsetMin = ishaOffsetMin
    }

    public static let cairoDefault = CorePrayerConfig(lat: 30.0444, lng: 31.2357, method: .egyptian)
    public static let makkahDefault = CorePrayerConfig(lat: 21.4225, lng: 39.8262, method: .ummAlQura)
}

public struct CoreDayPrayerTimes: Equatable, Sendable {
    public let fajr: Int64
    public let sunrise: Int64
    public let dhuhr: Int64
    public let asr: Int64
    public let maghrib: Int64
    public let isha: Int64

    public init(fajr: Int64, sunrise: Int64, dhuhr: Int64, asr: Int64, maghrib: Int64, isha: Int64) {
        self.fajr = fajr
        self.sunrise = sunrise
        self.dhuhr = dhuhr
        self.asr = asr
        self.maghrib = maghrib
        self.isha = isha
    }

    public func timestampMs(for prayer: CorePrayerName) -> Int64 {
        switch prayer {
        case .fajr: return fajr
        case .sunrise: return sunrise
        case .dhuhr: return dhuhr
        case .asr: return asr
        case .maghrib: return maghrib
        case .isha: return isha
        }
    }
}

public struct CoreQiblaResult: Equatable, Sendable {
    public let bearingDegrees: Double
    public let distanceKm: Double

    public init(bearingDegrees: Double, distanceKm: Double) {
        self.bearingDegrees = bearingDegrees
        self.distanceKm = distanceKm
    }
}

public struct CoreHijriDate: Equatable, Sendable {
    public let year: Int32
    public let month: UInt8
    public let day: UInt8
    public let monthNameAr: String

    public init(year: Int32, month: UInt8, day: UInt8, monthNameAr: String) {
        self.year = year
        self.month = month
        self.day = day
        self.monthNameAr = monthNameAr
    }
}

public struct CoreAyahSearchHit: Identifiable, Equatable, Sendable {
    public var id: UInt32 { ayahNumber }
    public let ayahNumber: UInt32
    public let surah: UInt32
    public let numberInSurah: UInt32
    public let page: UInt32
    public let textUthmani: String

    public init(ayahNumber: UInt32, surah: UInt32, numberInSurah: UInt32, page: UInt32, textUthmani: String) {
        self.ayahNumber = ayahNumber
        self.surah = surah
        self.numberInSurah = numberInSurah
        self.page = page
        self.textUthmani = textUthmani
    }
}

public struct CoreAthkarSearchHit: Identifiable, Equatable, Sendable {
    public var id: String { itemId }
    public let itemId: String
    public let categoryId: String
    public let textAr: String
    public let countTarget: UInt32

    public init(itemId: String, categoryId: String, textAr: String, countTarget: UInt32) {
        self.itemId = itemId
        self.categoryId = categoryId
        self.textAr = textAr
        self.countTarget = countTarget
    }
}

public struct CoreCitySearchHit: Identifiable, Equatable, Sendable {
    public var id: Int64 { cityId }
    public let cityId: Int64
    public let nameAr: String
    public let nameEn: String
    public let countryEn: String
    public let lat: Double
    public let lng: Double
    public let timezone: String

    public init(cityId: Int64, nameAr: String, nameEn: String, countryEn: String, lat: Double, lng: Double, timezone: String) {
        self.cityId = cityId
        self.nameAr = nameAr
        self.nameEn = nameEn
        self.countryEn = countryEn
        self.lat = lat
        self.lng = lng
        self.timezone = timezone
    }
}

public struct CoreUserProgress: Equatable, Sendable {
    public let uuid: String
    public let page: UInt32
    public let lineNumber: UInt32
    public let surah: UInt32?
    public let ayahNumber: UInt32?
    public let updatedAt: Int64

    public init(uuid: String, page: UInt32, lineNumber: UInt32, surah: UInt32?, ayahNumber: UInt32?, updatedAt: Int64) {
        self.uuid = uuid
        self.page = page
        self.lineNumber = lineNumber
        self.surah = surah
        self.ayahNumber = ayahNumber
        self.updatedAt = updatedAt
    }
}

public struct CoreBookmarkRecord: Identifiable, Equatable, Sendable {
    public var id: String { uuid }
    public let uuid: String
    public let page: UInt32
    public let lineNumber: UInt32?
    public let ayahNumber: UInt32?
    public let labelAr: String?
    public let createdAt: Int64
    public let updatedAt: Int64
    public let deleted: Bool

    public init(uuid: String, page: UInt32, lineNumber: UInt32?, ayahNumber: UInt32?, labelAr: String?, createdAt: Int64, updatedAt: Int64, deleted: Bool) {
        self.uuid = uuid
        self.page = page
        self.lineNumber = lineNumber
        self.ayahNumber = ayahNumber
        self.labelAr = labelAr
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deleted = deleted
    }
}

public enum CoreSalahName: String, CaseIterable, Codable, Sendable {
    case fajr, dhuhr, asr, maghrib, isha
}

public enum CoreSalahStatus: String, CaseIterable, Codable, Sendable {
    case prayed, late, missed, exempt
}

public struct CoreSalahLogEntry: Identifiable, Equatable, Sendable {
    public var id: String { uuid }
    public let uuid: String
    public let dayKey: String
    public let prayerName: CoreSalahName
    public let status: CoreSalahStatus
    public let loggedAt: Int64
    public let updatedAt: Int64
    public let deleted: Bool

    public init(uuid: String, dayKey: String, prayerName: CoreSalahName, status: CoreSalahStatus, loggedAt: Int64, updatedAt: Int64, deleted: Bool) {
        self.uuid = uuid
        self.dayKey = dayKey
        self.prayerName = prayerName
        self.status = status
        self.loggedAt = loggedAt
        self.updatedAt = updatedAt
        self.deleted = deleted
    }
}

public struct CoreWidgetPrayerItem: Identifiable, Equatable, Codable, Sendable {
    public var id: String { name.rawValue }
    public let name: CorePrayerName
    public let atMs: Int64
    public let formatted: String

    enum CodingKeys: String, CodingKey {
        case name
        case atMs = "at_ms"
        case formatted
    }

    public init(name: CorePrayerName, atMs: Int64, formatted: String) {
        self.name = name
        self.atMs = atMs
        self.formatted = formatted
    }
}

public struct CoreWidgetSnapshot: Equatable, Codable, Sendable {
    public let schemaVersion: UInt32
    public let generatedAtMs: Int64
    public let cityName: String
    public let timezone: String
    public let hijriDateLabel: String
    public let useArabicIndicDigits: Bool
    public let nextPrayer: CorePrayerName
    public let nextPrayerAtMs: Int64
    public let nextPrayerFormatted: String
    public let prayers: [CoreWidgetPrayerItem]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case generatedAtMs = "generated_at_ms"
        case cityName = "city_name"
        case timezone
        case hijriDateLabel = "hijri_date_label"
        case useArabicIndicDigits = "use_arabic_indic_digits"
        case nextPrayer = "next_prayer"
        case nextPrayerAtMs = "next_prayer_at_ms"
        case nextPrayerFormatted = "next_prayer_formatted"
        case prayers
    }

    public init(
        schemaVersion: UInt32,
        generatedAtMs: Int64,
        cityName: String,
        timezone: String,
        hijriDateLabel: String,
        useArabicIndicDigits: Bool,
        nextPrayer: CorePrayerName,
        nextPrayerAtMs: Int64,
        nextPrayerFormatted: String,
        prayers: [CoreWidgetPrayerItem]
    ) {
        self.schemaVersion = schemaVersion
        self.generatedAtMs = generatedAtMs
        self.cityName = cityName
        self.timezone = timezone
        self.hijriDateLabel = hijriDateLabel
        self.useArabicIndicDigits = useArabicIndicDigits
        self.nextPrayer = nextPrayer
        self.nextPrayerAtMs = nextPrayerAtMs
        self.nextPrayerFormatted = nextPrayerFormatted
        self.prayers = prayers
    }
}
