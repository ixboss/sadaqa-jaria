// ============================================================================
// V2OfflineCityCatalog.swift — Bundled Offline City & IANA Timezone Catalog
// (zero CLGeocoder, zero network; entries in V2OfflineCityCatalogData.swift) + Atomic `widget_snapshot.json` Publisher.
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
        "Australia": "أستراليا",
        "Libya": "ليبيا",
        "Syria": "سوريا",
        "Yemen": "اليمن",
        "Bahrain": "البحرين",
        "Bangladesh": "بنغلاديش",
        "Singapore": "سنغافورة"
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

    public static func city(byId id: String) -> V2OfflineCity? {
        cities.first { $0.id == id }
    }

    public static func search(_ query: String, limit: Int = 20) -> [V2OfflineCity] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard limit > 0 else { return [] }
        guard !trimmed.isEmpty else {
            return Array(cities.prefix(limit))
        }
        let needle = foldSearch(trimmed)
        let matched = cities.filter { city in
            let fields = [city.nameEn, city.countryEn, city.timezoneId, city.nameAr, city.countryAr] + (searchAliases[city.id] ?? [])
            return fields.contains { foldSearch($0).contains(needle) }
        }
        return Array(matched.prefix(limit))
    }

    /// Case/diacritic-insensitive + Arabic-normalized fold (أ إ آ ٱ→ا, ة→ه, ى→ي, tashkeel stripped).
    static func foldSearch(_ text: String) -> String {
        let arabicMap: [Character: Character] = ["أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا", "ة": "ه", "ى": "ي"]
        let base = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var out = ""
        for scalar in base.unicodeScalars where !(0x064B...0x065F).contains(scalar.value) && scalar.value != 0x0640 {
            let ch = Character(scalar)
            out.append(arabicMap[ch] ?? ch)
        }
        return out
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
