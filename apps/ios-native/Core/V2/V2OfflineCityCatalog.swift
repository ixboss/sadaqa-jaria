// ============================================================================
// V2OfflineCityCatalog.swift — Bundled Offline City & IANA Timezone Catalog
// (zero CLGeocoder, zero network) + Atomic `widget_snapshot.json` Publisher.
// ============================================================================

import CoreLocation
import Foundation

#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Offline City Model

public struct V2OfflineCity: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let nameAr: String
    public let nameEn: String
    public let countryEn: String
    public let lat: Double
    public let lng: Double
    public let timezoneId: String
    public let defaultMethod: CoreCalculationMethod
    public let defaultMadhab: CoreMadhab

    public init(
        id: String,
        nameAr: String,
        nameEn: String,
        countryEn: String,
        lat: Double,
        lng: Double,
        timezoneId: String,
        defaultMethod: CoreCalculationMethod,
        defaultMadhab: CoreMadhab = .shafi
    ) {
        self.id = id
        self.nameAr = nameAr
        self.nameEn = nameEn
        self.countryEn = countryEn
        self.lat = lat
        self.lng = lng
        self.timezoneId = timezoneId
        self.defaultMethod = defaultMethod
        self.defaultMadhab = defaultMadhab
    }

    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    public var timeZone: TimeZone {
        TimeZone(identifier: timezoneId) ?? .current
    }

    /// Clean localized Arabic country name (zero English country leak in Arabic UI).
    public var countryAr: String {
        Self.arabicCountryMap[countryEn] ?? countryEn
    }

    /// Clean localized city & country display (`"القاهرة · مصر"` in AR, `"Cairo · Egypt"` in EN).
    public func localizedLocationTitle(isArabic: Bool) -> String {
        isArabic ? "\(nameAr) · \(countryAr)" : "\(nameEn) · \(countryEn)"
    }

    /// Clean localized location subtitle (suppresses raw English IANA strings like `"Africa/Cairo"` in AR).
    public func localizedLocationSubtitle(isArabic: Bool) -> String {
        isArabic ? "توقيت محلي دون إنترنت" : "\(countryEn) · \(timezoneId)"
    }

    private static let arabicCountryMap: [String: String] = [
        "Egypt": "مصر",
        "Morocco": "المغرب",
        "Algeria": "الجزائر",
        "Tunisia": "تونس",
        "Sudan": "السودان",
        "Saudi Arabia": "السعودية",
        "UAE": "الإمارات",
        "Qatar": "قطر",
        "Kuwait": "الكويت",
        "Oman": "عُمان",
        "Jordan": "الأردن",
        "Palestine": "فلسطين",
        "Lebanon": "لبنان",
        "Iraq": "العراق",
        "Turkey": "تركيا",
        "Pakistan": "باكستان",
        "Malaysia": "ماليزيا",
        "Indonesia": "إندونيسيا",
        "United Kingdom": "المملكة المتحدة",
        "France": "فرنسا",
        "Germany": "ألمانيا",
        "United States": "الولايات المتحدة",
        "Canada": "كندا",
        "Australia": "أستراليا"
    ]

    public func prayerConfig(
        methodOverride: CoreCalculationMethod? = nil,
        madhabOverride: CoreMadhab? = nil
    ) -> CorePrayerConfig {
        CorePrayerConfig(
            lat: lat,
            lng: lng,
            method: methodOverride ?? defaultMethod,
            madhab: madhabOverride ?? defaultMadhab
        )
    }
}

// MARK: - Offline City & IANA Timezone Catalog (Zero Network / Zero CLGeocoder)

public enum V2OfflineCityCatalog {
    public static let cairo = V2OfflineCity(
        id: "eg-cairo",
        nameAr: "القاهرة",
        nameEn: "Cairo",
        countryEn: "Egypt",
        lat: 30.0444,
        lng: 31.2357,
        timezoneId: "Africa/Cairo",
        defaultMethod: .egyptian
    )

    public static let makkah = V2OfflineCity(
        id: "sa-makkah",
        nameAr: "مكة المكرمة",
        nameEn: "Makkah",
        countryEn: "Saudi Arabia",
        lat: 21.4225,
        lng: 39.8262,
        timezoneId: "Asia/Riyadh",
        defaultMethod: .ummAlQura
    )

    public static let cities: [V2OfflineCity] = [
        // Egypt & North Africa
        cairo,
        V2OfflineCity(id: "eg-alexandria", nameAr: "الإسكندرية", nameEn: "Alexandria", countryEn: "Egypt", lat: 31.2001, lng: 29.9187, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-giza", nameAr: "الجيزة", nameEn: "Giza", countryEn: "Egypt", lat: 30.0131, lng: 31.2089, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-luxor", nameAr: "الأقصر", nameEn: "Luxor", countryEn: "Egypt", lat: 25.6872, lng: 32.6396, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "eg-aswan", nameAr: "أسوان", nameEn: "Aswan", countryEn: "Egypt", lat: 24.0889, lng: 32.8998, timezoneId: "Africa/Cairo", defaultMethod: .egyptian),
        V2OfflineCity(id: "ma-casablanca", nameAr: "الدار البيضاء", nameEn: "Casablanca", countryEn: "Morocco", lat: 33.5731, lng: -7.5898, timezoneId: "Africa/Casablanca", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "dz-algiers", nameAr: "الجزائر", nameEn: "Algiers", countryEn: "Algeria", lat: 36.7538, lng: 3.0588, timezoneId: "Africa/Algiers", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "tn-tunis", nameAr: "تونس", nameEn: "Tunis", countryEn: "Tunisia", lat: 36.8065, lng: 10.1815, timezoneId: "Africa/Tunis", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "sd-khartoum", nameAr: "الخرطوم", nameEn: "Khartoum", countryEn: "Sudan", lat: 15.5007, lng: 32.5599, timezoneId: "Africa/Khartoum", defaultMethod: .egyptian),
        // Gulf & Levant
        makkah,
        V2OfflineCity(id: "sa-madinah", nameAr: "المدينة المنورة", nameEn: "Madinah", countryEn: "Saudi Arabia", lat: 24.4672, lng: 39.6111, timezoneId: "Asia/Riyadh", defaultMethod: .ummAlQura),
        V2OfflineCity(id: "sa-riyadh", nameAr: "الرياض", nameEn: "Riyadh", countryEn: "Saudi Arabia", lat: 24.7136, lng: 46.6753, timezoneId: "Asia/Riyadh", defaultMethod: .ummAlQura),
        V2OfflineCity(id: "sa-jeddah", nameAr: "جدة", nameEn: "Jeddah", countryEn: "Saudi Arabia", lat: 21.4858, lng: 39.1925, timezoneId: "Asia/Riyadh", defaultMethod: .ummAlQura),
        V2OfflineCity(id: "ae-dubai", nameAr: "دبي", nameEn: "Dubai", countryEn: "UAE", lat: 25.2048, lng: 55.2708, timezoneId: "Asia/Dubai", defaultMethod: .dubai),
        V2OfflineCity(id: "ae-abudhabi", nameAr: "أبوظبي", nameEn: "Abu Dhabi", countryEn: "UAE", lat: 24.4539, lng: 54.3773, timezoneId: "Asia/Dubai", defaultMethod: .dubai),
        V2OfflineCity(id: "qa-doha", nameAr: "الدوحة", nameEn: "Doha", countryEn: "Qatar", lat: 25.2854, lng: 51.5310, timezoneId: "Asia/Qatar", defaultMethod: .qatar),
        V2OfflineCity(id: "kw-kuwait", nameAr: "الكويت", nameEn: "Kuwait City", countryEn: "Kuwait", lat: 29.3759, lng: 47.9774, timezoneId: "Asia/Kuwait", defaultMethod: .kuwait),
        V2OfflineCity(id: "om-muscat", nameAr: "مسقط", nameEn: "Muscat", countryEn: "Oman", lat: 23.5880, lng: 58.3829, timezoneId: "Asia/Muscat", defaultMethod: .dubai),
        V2OfflineCity(id: "jo-amman", nameAr: "عمّان", nameEn: "Amman", countryEn: "Jordan", lat: 31.9454, lng: 35.9284, timezoneId: "Asia/Amman", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "ps-jerusalem", nameAr: "القدس", nameEn: "Jerusalem", countryEn: "Palestine", lat: 31.7683, lng: 35.2137, timezoneId: "Asia/Jerusalem", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "lb-beirut", nameAr: "بيروت", nameEn: "Beirut", countryEn: "Lebanon", lat: 33.8938, lng: 35.5018, timezoneId: "Asia/Beirut", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "iq-baghdad", nameAr: "بغداد", nameEn: "Baghdad", countryEn: "Iraq", lat: 33.3152, lng: 44.3661, timezoneId: "Asia/Baghdad", defaultMethod: .muslimWorldLeague),
        // Turkey, South & Southeast Asia
        V2OfflineCity(id: "tr-istanbul", nameAr: "إسطنبول", nameEn: "Istanbul", countryEn: "Turkey", lat: 41.0082, lng: 28.9784, timezoneId: "Europe/Istanbul", defaultMethod: .turkey),
        V2OfflineCity(id: "pk-karachi", nameAr: "كراتشي", nameEn: "Karachi", countryEn: "Pakistan", lat: 24.8607, lng: 67.0011, timezoneId: "Asia/Karachi", defaultMethod: .karachi, defaultMadhab: .hanafi),
        V2OfflineCity(id: "pk-lahore", nameAr: "لاهور", nameEn: "Lahore", countryEn: "Pakistan", lat: 31.5204, lng: 74.3587, timezoneId: "Asia/Karachi", defaultMethod: .karachi, defaultMadhab: .hanafi),
        V2OfflineCity(id: "my-kualalumpur", nameAr: "كوالالمبور", nameEn: "Kuala Lumpur", countryEn: "Malaysia", lat: 3.1390, lng: 101.6869, timezoneId: "Asia/Kuala_Lumpur", defaultMethod: .singapore),
        V2OfflineCity(id: "id-jakarta", nameAr: "جاكرتا", nameEn: "Jakarta", countryEn: "Indonesia", lat: -6.2088, lng: 106.8456, timezoneId: "Asia/Jakarta", defaultMethod: .singapore),
        // Europe, Americas, Oceania
        V2OfflineCity(id: "gb-london", nameAr: "لندن", nameEn: "London", countryEn: "United Kingdom", lat: 51.5072, lng: -0.1276, timezoneId: "Europe/London", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "fr-paris", nameAr: "باريس", nameEn: "Paris", countryEn: "France", lat: 48.8566, lng: 2.3522, timezoneId: "Europe/Paris", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "de-berlin", nameAr: "برلين", nameEn: "Berlin", countryEn: "Germany", lat: 52.5200, lng: 13.4050, timezoneId: "Europe/Berlin", defaultMethod: .muslimWorldLeague),
        V2OfflineCity(id: "us-newyork", nameAr: "نيويورك", nameEn: "New York", countryEn: "United States", lat: 40.7128, lng: -74.0060, timezoneId: "America/New_York", defaultMethod: .northAmerica),
        V2OfflineCity(id: "us-chicago", nameAr: "شيكاغو", nameEn: "Chicago", countryEn: "United States", lat: 41.8781, lng: -87.6298, timezoneId: "America/Chicago", defaultMethod: .northAmerica),
        V2OfflineCity(id: "us-losangeles", nameAr: "لوس أنجلوس", nameEn: "Los Angeles", countryEn: "United States", lat: 34.0522, lng: -118.2437, timezoneId: "America/Los_Angeles", defaultMethod: .northAmerica),
        V2OfflineCity(id: "ca-toronto", nameAr: "تورونتو", nameEn: "Toronto", countryEn: "Canada", lat: 43.6532, lng: -79.3832, timezoneId: "America/Toronto", defaultMethod: .northAmerica),
        V2OfflineCity(id: "au-sydney", nameAr: "سيدني", nameEn: "Sydney", countryEn: "Australia", lat: -33.8688, lng: 151.2093, timezoneId: "Australia/Sydney", defaultMethod: .muslimWorldLeague)
    ]

    public static func city(byId id: String) -> V2OfflineCity? {
        cities.first { $0.id == id }
    }

    public static func search(_ query: String, limit: Int = 20) -> [V2OfflineCity] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard limit > 0 else { return [] }
        guard !trimmed.isEmpty else {
            return Array(cities.prefix(limit))
        }
        let folded = trimmed.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let matched = cities.filter { city in
            city.nameEn.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).contains(folded)
                || city.countryEn.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).contains(folded)
                || city.timezoneId.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).contains(folded)
                || city.nameAr.localizedCaseInsensitiveContains(trimmed)
                || city.countryAr.localizedCaseInsensitiveContains(trimmed)
        }
        return Array(matched.prefix(limit))
    }

    public static func nearestCity(to coordinate: CLLocationCoordinate2D) -> V2OfflineCity {
        nearestCity(lat: coordinate.latitude, lng: coordinate.longitude)
    }

    public static func nearestCity(lat: Double, lng: Double) -> V2OfflineCity {
        cities.min { lhs, rhs in
            haversineKm(lat1: lat, lng1: lng, lat2: lhs.lat, lng2: lhs.lng)
                < haversineKm(lat1: lat, lng1: lng, lat2: rhs.lat, lng2: rhs.lng)
        } ?? cairo
    }

    public static func haversineKm(lat1: Double, lng1: Double, lat2: Double, lng2: Double) -> Double {
        let earthRadiusKm = 6371.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLng = (lng2 - lng1) * .pi / 180.0
        let rLat1 = lat1 * .pi / 180.0
        let rLat2 = lat2 * .pi / 180.0
        let sinHalfLat = sin(dLat / 2.0)
        let sinHalfLng = sin(dLng / 2.0)
        let a = sinHalfLat * sinHalfLat + cos(rLat1) * cos(rLat2) * sinHalfLng * sinHalfLng
        let c = 2.0 * atan2(sqrt(a), sqrt(max(0.0, 1.0 - a)))
        return earthRadiusKm * c
    }
}

// MARK: - Atomic Widget Snapshot Publisher

public struct V2WidgetSnapshotPublisher: Sendable {
    public static let schemaVersion: UInt32 = 1

    private let core: any CoreAPI
    private let appGroupIdentifier: String
    private let fileName: String
    private let baseURL: URL?
    private let reloadWidgetsOnPublish: Bool

    public init(
        core: any CoreAPI,
        appGroupIdentifier: String = WidgetSnapshotReader.defaultAppGroupIdentifier,
        fileName: String = WidgetSnapshotReader.defaultFileName,
        baseURL: URL? = nil,
        reloadWidgetsOnPublish: Bool = true
    ) {
        self.core = core
        self.appGroupIdentifier = appGroupIdentifier
        self.fileName = fileName
        self.baseURL = baseURL
        self.reloadWidgetsOnPublish = reloadWidgetsOnPublish
    }

    /// Resolves the target file URL: injectable `baseURL` first (for unsigned Simulator XCTests),
    /// then the shared App Group container, then an Application Support / temp fallback.
    public func resolvedSnapshotURL() -> URL {
        if let baseURL {
            return baseURL.appendingPathComponent(fileName, isDirectory: false)
        }
        if let groupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        ) {
            return groupURL.appendingPathComponent(fileName, isDirectory: false)
        }
        let fallbackDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return fallbackDir
            .appendingPathComponent("SadaqaSharedFallback", isDirectory: true)
            .appendingPathComponent(fileName, isDirectory: false)
    }

    @discardableResult
    public func publish(
        city: V2OfflineCity,
        config: CorePrayerConfig,
        useArabicIndicDigits: Bool,
        now: Date = Date()
    ) throws -> (snapshot: CoreWidgetSnapshot, url: URL) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let comps = calendar.dateComponents([.year, .month, .day], from: now)
        let year = Int32(comps.year ?? 2026)
        let month = UInt32(comps.month ?? 1)
        let day = UInt32(comps.day ?? 1)

        let todayTimes = try core.computePrayerTimes(year: year, month: month, day: day, config: config)
        let hijri = try core.convertToHijri(
            year: year,
            month: UInt8(min(max(Int(month), 1), 12)),
            day: UInt8(min(max(Int(day), 1), 31)),
            offsetDays: 0
        )

        let items: [CoreWidgetPrayerItem] = CorePrayerName.allCases.map { prayer in
            let ts = todayTimes.timestampMs(for: prayer)
            let formatted = DigitFormatter.formatEpochMs12h(
                ts,
                timeZoneIdentifier: city.timezoneId,
                useArabicIndic: useArabicIndicDigits
            )
            return CoreWidgetPrayerItem(name: prayer, atMs: ts, formatted: formatted)
        }

        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let nextItem: CoreWidgetPrayerItem
        if let upcoming = items.first(where: { $0.atMs > nowMs }) {
            nextItem = upcoming
        } else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) {
            let tComps = calendar.dateComponents([.year, .month, .day], from: tomorrow)
            let tomorrowTimes = try core.computePrayerTimes(
                year: Int32(tComps.year ?? Int(year)),
                month: UInt32(tComps.month ?? Int(month)),
                day: UInt32(tComps.day ?? Int(day)),
                config: config
            )
            let fajrFormatted = DigitFormatter.formatEpochMs12h(
                tomorrowTimes.fajr,
                timeZoneIdentifier: city.timezoneId,
                useArabicIndic: useArabicIndicDigits
            )
            nextItem = CoreWidgetPrayerItem(name: .fajr, atMs: tomorrowTimes.fajr, formatted: fajrFormatted)
        } else {
            nextItem = items.first ?? CoreWidgetPrayerItem(name: .fajr, atMs: todayTimes.fajr, formatted: "5:00 AM")
        }

        let hijriLabel = DigitFormatter.format(
            "\(hijri.day) \(hijri.monthNameAr) \(hijri.year)",
            useArabicIndic: useArabicIndicDigits
        )

        let snapshot = CoreWidgetSnapshot(
            schemaVersion: Self.schemaVersion,
            generatedAtMs: nowMs,
            cityName: city.nameAr,
            timezone: city.timezoneId,
            hijriDateLabel: hijriLabel,
            useArabicIndicDigits: useArabicIndicDigits,
            nextPrayer: nextItem.name,
            nextPrayerAtMs: nextItem.atMs,
            nextPrayerFormatted: nextItem.formatted,
            prayers: items
        )

        let targetURL = resolvedSnapshotURL()
        try core.writeWidgetSnapshotAtomic(path: targetURL.path, snapshot: snapshot)

        #if canImport(WidgetKit)
        if reloadWidgetsOnPublish && baseURL == nil {
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif

        return (snapshot, targetURL)
    }
}
