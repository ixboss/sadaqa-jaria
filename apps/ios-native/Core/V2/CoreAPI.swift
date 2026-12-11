// ============================================================================
// CoreAPI.swift — Strictly synchronous (`throws`) iOS V2 Core contract.
// Mirrors `crates/core/src/ffi.rs` (UniFFI 0.33.0) with zero `async` boundary
// traps, an offline `MockCoreAPI` for SwiftUI Previews & XCTest, and a thin
// `RustCoreAPI` adapter guarded by `#if canImport(sadaqa_coreFFI)`.
// ============================================================================

import Foundation

#if canImport(sadaqa_coreFFI)
import sadaqa_coreFFI
#endif

// MARK: - CoreAPI Protocol (Sync + Throws)

public protocol CoreAPI: Sendable {
    func computePrayerTimes(year: Int32, month: UInt32, day: UInt32, config: CorePrayerConfig) throws -> CoreDayPrayerTimes
    func computeQibla(lat: Double, lng: Double) throws -> CoreQiblaResult
    func convertToHijri(year: Int32, month: UInt8, day: UInt8, offsetDays: Int8) throws -> CoreHijriDate
    func getMushafPage(page: UInt32) throws -> CoreMushafPageRecord
    func getAyahTafsir(surah: UInt32, ayah: UInt32) throws -> CoreAyahTafsirRecord
    func listAthkarGroups() throws -> [CoreAthkarGroupRecord]
    func listAthkarByCategory(categoryKey: String) throws -> [CoreAthkarItemRecord]
    func searchContentFts(query: String, limit: UInt32) throws -> [CoreSearchHitRecord]
    func searchAyahs(query: String, limit: UInt32) throws -> [CoreAyahSearchHit]
    func searchAthkar(query: String, limit: UInt32) throws -> [CoreAthkarSearchHit]
    func searchCities(query: String, limit: UInt32) throws -> [CoreCitySearchHit]
    func getReadingProgress() throws -> CoreUserProgress?
    func saveReadingProgress(_ progress: CoreUserProgress) throws
    func upsertBookmark(_ bookmark: CoreBookmarkRecord) throws
    func listBookmarks() throws -> [CoreBookmarkRecord]
    func logSalahState(_ entry: CoreSalahLogEntry) throws
    func getSalahLog(forDay dayKey: String) throws -> [CoreSalahLogEntry]
    func writeWidgetSnapshotAtomic(path: String, snapshot: CoreWidgetSnapshot) throws
}

// MARK: - MockCoreAPI (Offline Previews & Unit Tests)

public final class MockCoreAPI: CoreAPI, @unchecked Sendable {
    private let lock = NSLock()
    private var progress: CoreUserProgress?
    private var bookmarks: [String: CoreBookmarkRecord]
    private var salahLogs: [String: [CoreSalahLogEntry]]

    public static let sampleAyahs: [CoreAyahSearchHit] = [
        CoreAyahSearchHit(ayahNumber: 1, surah: 1, numberInSurah: 1, page: 1, textUthmani: "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ"),
        CoreAyahSearchHit(ayahNumber: 2, surah: 1, numberInSurah: 2, page: 1, textUthmani: "ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ"),
        CoreAyahSearchHit(ayahNumber: 7, surah: 1, numberInSurah: 7, page: 1, textUthmani: "صِرَٰطَ ٱلَّذِينَ أَنْعَمْتَ عَلَيْهِمْ"),
        CoreAyahSearchHit(ayahNumber: 9, surah: 2, numberInSurah: 2, page: 2, textUthmani: "ذَٰلِكَ ٱلْكِتَـٰبُ لَا رَيْبَ ۛ فِيهِ ۛ هُدًى لِّلْمُتَّقِينَ"),
        CoreAyahSearchHit(ayahNumber: 262, surah: 2, numberInSurah: 255, page: 42, textUthmani: "ٱللَّهُ لَآ إِلَـٰهَ إِلَّا هُوَ ٱلْحَىُّ ٱلْقَيُّومُ")
    ]

    public static let sampleAthkar: [CoreAthkarSearchHit] = [
        CoreAthkarSearchHit(itemId: "morning-kursi", categoryId: "morning", textAr: "اللَّهُ لَا إِلَهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ", countTarget: 1),
        CoreAthkarSearchHit(itemId: "morning-istighfar", categoryId: "morning", textAr: "اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ خَلَقْتَنِي وَأَنَا عَبْدُكَ", countTarget: 1),
        CoreAthkarSearchHit(itemId: "morning-tasbih", categoryId: "morning", textAr: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", countTarget: 100)
    ]

    public static let sampleCities: [CoreCitySearchHit] = [
        CoreCitySearchHit(cityId: 1, nameAr: "القاهرة", nameEn: "Cairo", countryEn: "Egypt", lat: 30.0444, lng: 31.2357, timezone: "Africa/Cairo"),
        CoreCitySearchHit(cityId: 2, nameAr: "مكة المكرمة", nameEn: "Makkah", countryEn: "Saudi Arabia", lat: 21.4225, lng: 39.8262, timezone: "Asia/Riyadh")
    ]

    public init(
        initialProgress: CoreUserProgress? = CoreUserProgress(
            uuid: "mock-progress-01",
            page: 2,
            lineNumber: 1,
            surah: 2,
            ayahNumber: 9,
            updatedAt: 1_743_465_600_000
        )
    ) {
        self.progress = initialProgress
        self.bookmarks = [
            "mock-bm-01": CoreBookmarkRecord(
                uuid: "mock-bm-01",
                page: 1,
                lineNumber: 1,
                ayahNumber: 1,
                labelAr: "سورة الفاتحة",
                createdAt: 1_743_465_600_000,
                updatedAt: 1_743_465_600_000,
                deleted: false
            )
        ]
        self.salahLogs = [:]
    }

    public func computePrayerTimes(year: Int32, month: UInt32, day: UInt32, config: CorePrayerConfig) throws -> CoreDayPrayerTimes {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        guard let dayStart = cal.date(from: DateComponents(year: Int(year), month: Int(month), day: Int(day))) else {
            throw CoreAPIError.invalidInput("invalid date \(year)-\(month)-\(day)")
        }
        let baseMs = Int64(dayStart.timeIntervalSince1970 * 1000)
        let isMakkah = abs(config.lat - 21.4225) < 1.0 && abs(config.lng - 39.8262) < 1.0
        let mins: (Int64, Int64, Int64, Int64, Int64, Int64) = isMakkah
            ? (165, 240, 565, 765, 925, 1015)
            : (190, 275, 600, 805, 965, 1045)
        return CoreDayPrayerTimes(
            fajr: baseMs + (mins.0 + Int64(config.fajrOffsetMin)) * 60_000,
            sunrise: baseMs + (mins.1 + Int64(config.sunriseOffsetMin)) * 60_000,
            dhuhr: baseMs + (mins.2 + Int64(config.dhuhrOffsetMin)) * 60_000,
            asr: baseMs + (mins.3 + Int64(config.asrOffsetMin)) * 60_000,
            maghrib: baseMs + (mins.4 + Int64(config.maghribOffsetMin)) * 60_000,
            isha: baseMs + (mins.5 + Int64(config.ishaOffsetMin)) * 60_000
        )
    }

    public func computeQibla(lat: Double, lng: Double) throws -> CoreQiblaResult {
        guard (-90.0...90.0).contains(lat), (-180.0...180.0).contains(lng) else {
            throw CoreAPIError.invalidInput("coordinates out of range")
        }
        if abs(lat - 30.0444) < 1.0 && abs(lng - 31.2357) < 1.0 {
            return CoreQiblaResult(bearingDegrees: 136.14, distanceKm: 1286.4)
        }
        return CoreQiblaResult(bearingDegrees: 0.0, distanceKm: 0.0)
    }

    public func convertToHijri(year: Int32, month: UInt8, day: UInt8, offsetDays: Int8) throws -> CoreHijriDate {
        guard (1...12).contains(month), (1...31).contains(day) else {
            throw CoreAPIError.invalidInput("invalid gregorian date")
        }
        let adjustedDay = max(1, min(30, Int(day) + Int(offsetDays)))
        return CoreHijriDate(year: 1447, month: 9, day: UInt8(adjustedDay), monthNameAr: "رمضان")
    }

    public func getMushafPage(page: UInt32) throws -> CoreMushafPageRecord {
        guard (1...604).contains(page) else { throw CoreAPIError.invalidInput("page out of range 1..604: \(page)") }
        let matched = Self.sampleAyahs.filter { $0.page == page }
        let ayahs = (matched.isEmpty ? [Self.sampleAyahs[0]] : matched).map {
            CoreMushafAyahRecord(ayahNumber: $0.ayahNumber, surah: $0.surah, numberInSurah: $0.numberInSurah, surahNameAr: $0.surah == 1 ? "سورة الفاتحة" : "سورة البقرة", surahNameEn: $0.surah == 1 ? "Al-Fatihah" : "Al-Baqarah", page: page, juz: 1, textQpcHafs: $0.textUthmani, textNorm: $0.textUthmani)
        }
        let lines = ayahs.enumerated().map { idx, a in
            CoreMushafLineRecord(lineNumber: UInt32(idx + 1), kind: "text", surah: a.surah, ayahNumber: a.ayahNumber, codeV1: "", textQpcHafs: a.textQpcHafs)
        }
        return CoreMushafPageRecord(pageNumber: page, juz: 1, hizb: 1, surahHeaders: page == 1 ? ["سورة الفاتحة"] : [], lines: lines, ayahs: ayahs)
    }

    public func getAyahTafsir(surah: UInt32, ayah: UInt32) throws -> CoreAyahTafsirRecord {
        guard (1...114).contains(surah), ayah >= 1 else { throw CoreAPIError.invalidInput("invalid surah:ayah \(surah):\(ayah)") }
        if surah == 1 && ayah == 1 {
            return CoreAyahTafsirRecord(ayahNumber: 1, surah: 1, numberInSurah: 1, tafsirMuyassarAr: "أبتدئ قراءة القرآن باسم الله مستعيناً به، الرحمن ذو الرحمة العامة، الرحيم بالمؤمنين.", translationEn: "In the name of Allah, the Entirely Merciful, the Especially Merciful.")
        }
        if surah == 2 && ayah == 255 {
            return CoreAyahTafsirRecord(ayahNumber: 262, surah: 2, numberInSurah: 255, tafsirMuyassarAr: "الله الذي لا يستحق الألوهية والعبودية إلا هو، الحي القيوم.", translationEn: "Allah - there is no deity except Him, the Ever-Living, the Sustainer of [all] existence.")
        }
        return CoreAyahTafsirRecord(ayahNumber: ayah, surah: surah, numberInSurah: ayah, tafsirMuyassarAr: "تفسير ميسر للآية \(surah):\(ayah)", translationEn: "Saheeh International translation for \(surah):\(ayah) — Allah is Most Merciful.")
    }

    public func listAthkarGroups() throws -> [CoreAthkarGroupRecord] {
        [
            CoreAthkarGroupRecord(groupId: "morning_evening", nameAr: "أذكار الصباح والمساء", nameEn: "Morning & Evening", icon: "sun", sortOrder: 1, categoryCount: 1, itemCount: 3),
            CoreAthkarGroupRecord(groupId: "prayer_mosque", nameAr: "الصلاة والمسجد", nameEn: "Prayer & Mosque", icon: "mosque", sortOrder: 2, categoryCount: 1, itemCount: 1),
            CoreAthkarGroupRecord(groupId: "sleep_waking", nameAr: "النوم والاستيقاظ", nameEn: "Sleep & Waking", icon: "moon", sortOrder: 3, categoryCount: 1, itemCount: 1),
            CoreAthkarGroupRecord(groupId: "daily_home", nameAr: "الحياة اليومية والمنزل", nameEn: "Daily Life & Home", icon: "home", sortOrder: 4, categoryCount: 1, itemCount: 1),
            CoreAthkarGroupRecord(groupId: "distress_ruqyah", nameAr: "الكرب والرقية", nameEn: "Distress & Ruqyah", icon: "shield", sortOrder: 5, categoryCount: 1, itemCount: 1),
            CoreAthkarGroupRecord(groupId: "travel_weather", nameAr: "السفر والمطر", nameEn: "Travel & Weather", icon: "compass", sortOrder: 6, categoryCount: 1, itemCount: 1),
            CoreAthkarGroupRecord(groupId: "praise_istighfar", nameAr: "التسبيح والاستغفار", nameEn: "Praise & Istighfar", icon: "sparkles", sortOrder: 7, categoryCount: 1, itemCount: 1)
        ]
    }

    public func listAthkarByCategory(categoryKey: String) throws -> [CoreAthkarItemRecord] {
        let key = categoryKey.lowercased()
        if key == "sleep" || key == "sleep_waking" {
            return [
                CoreAthkarItemRecord(itemId: "sleep-bismika", categoryId: "sleep", categoryNameAr: "أذكار النوم", groupId: "sleep_waking", sortOrder: 0, textAr: "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا", countTarget: 1, sourceAr: "صحيح البخاري", fadlAr: nil),
                CoreAthkarItemRecord(itemId: "sleep-qini", categoryId: "sleep", categoryNameAr: "أذكار النوم", groupId: "sleep_waking", sortOrder: 1, textAr: "اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ", countTarget: 3, sourceAr: "أبو داود والترمذي", fadlAr: nil)
            ]
        }
        return Self.sampleAthkar.enumerated().map { idx, item in
            CoreAthkarItemRecord(itemId: item.itemId, categoryId: key, categoryNameAr: "أذكار الصباح والمساء", groupId: "morning_evening", sortOrder: UInt32(idx), textAr: item.textAr, countTarget: item.countTarget, sourceAr: "مسلم", fadlAr: nil)
        }
    }

    public func searchContentFts(query: String, limit: UInt32) throws -> [CoreSearchHitRecord] {
        let ayahHits = try searchAyahs(query: query, limit: limit).map {
            CoreSearchHitRecord(kind: "ayah", id: "\($0.ayahNumber)", title: "\($0.surah):\($0.numberInSurah)", snippet: $0.textUthmani, page: $0.page, surah: $0.surah, ayah: $0.numberInSurah, categoryId: nil)
        }
        let athkarHits = try searchAthkar(query: query, limit: limit).map {
            CoreSearchHitRecord(kind: "athkar", id: $0.itemId, title: $0.categoryId, snippet: $0.textAr, page: nil, surah: nil, ayah: nil, categoryId: $0.categoryId)
        }
        return Array((ayahHits + athkarHits).prefix(Int(limit)))
    }

    public func searchAyahs(query: String, limit: UInt32) throws -> [CoreAyahSearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, limit > 0 else { return [] }
        let matched = Self.sampleAyahs.filter {
            $0.textUthmani.localizedCaseInsensitiveContains(trimmed)
                || trimmed.contains("\($0.surah)")
                || (trimmed.localizedCaseInsensitiveContains("fatih") && $0.surah == 1)
                || (trimmed.localizedCaseInsensitiveContains("baqara") && $0.surah == 2)
        }
        return Array(matched.prefix(Int(limit)))
    }

    public func searchAthkar(query: String, limit: UInt32) throws -> [CoreAthkarSearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, limit > 0 else { return [] }
        let matched = Self.sampleAthkar.filter {
            $0.textAr.localizedCaseInsensitiveContains(trimmed)
                || $0.categoryId.localizedCaseInsensitiveContains(trimmed)
                || $0.itemId.localizedCaseInsensitiveContains(trimmed)
        }
        return Array(matched.prefix(Int(limit)))
    }

    public func searchCities(query: String, limit: UInt32) throws -> [CoreCitySearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, limit > 0 else { return [] }
        let matched = Self.sampleCities.filter {
            $0.nameEn.localizedCaseInsensitiveContains(trimmed)
                || $0.nameAr.localizedCaseInsensitiveContains(trimmed)
                || $0.countryEn.localizedCaseInsensitiveContains(trimmed)
        }
        return Array(matched.prefix(Int(limit)))
    }

    public func getReadingProgress() throws -> CoreUserProgress? {
        lock.withLock { progress }
    }

    public func saveReadingProgress(_ progress: CoreUserProgress) throws {
        lock.withLock { self.progress = progress }
    }

    public func upsertBookmark(_ bookmark: CoreBookmarkRecord) throws {
        lock.withLock { bookmarks[bookmark.uuid] = bookmark }
    }

    public func listBookmarks() throws -> [CoreBookmarkRecord] {
        lock.withLock {
            bookmarks.values
                .filter { !$0.deleted }
                .sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    public func logSalahState(_ entry: CoreSalahLogEntry) throws {
        lock.withLock {
            var list = salahLogs[entry.dayKey, default: []]
            list.removeAll { $0.uuid == entry.uuid }
            list.append(entry)
            salahLogs[entry.dayKey] = list
        }
    }

    public func getSalahLog(forDay dayKey: String) throws -> [CoreSalahLogEntry] {
        lock.withLock {
            (salahLogs[dayKey] ?? []).filter { !$0.deleted }
        }
    }

    public func writeWidgetSnapshotAtomic(path: String, snapshot: CoreWidgetSnapshot) throws {
        let url = URL(fileURLWithPath: path)
        let data = try JSONEncoder().encode(snapshot)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}

// MARK: - RustCoreAPI Adapter (Guarded by #if canImport(sadaqa_coreFFI))

public final class RustCoreAPI: CoreAPI, @unchecked Sendable {
    public let contentDbPath: String

    #if canImport(sadaqa_coreFFI)
    private let core: SadaqaCore

    public init(contentDbPath: String, userDbPath: String) throws {
        self.contentDbPath = contentDbPath
        self.core = try SadaqaCore.open(contentDbPath: contentDbPath, userDbPath: userDbPath)
    }
    #else
    public init(contentDbPath: String, userDbPath: String) throws {
        self.contentDbPath = contentDbPath
        throw CoreAPIError.ffiUnavailable
    }
    #endif

    public func computePrayerTimes(year: Int32, month: UInt32, day: UInt32, config: CorePrayerConfig) throws -> CoreDayPrayerTimes {
        #if canImport(sadaqa_coreFFI)
        let res = try core.computePrayerTimes(year: year, month: month, day: day, config: config.toFfi())
        return CoreDayPrayerTimes(fajr: res.fajr, sunrise: res.sunrise, dhuhr: res.dhuhr, asr: res.asr, maghrib: res.maghrib, isha: res.isha)
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func computeQibla(lat: Double, lng: Double) throws -> CoreQiblaResult {
        #if canImport(sadaqa_coreFFI)
        let res = try core.computeQibla(lat: lat, lng: lng)
        return CoreQiblaResult(bearingDegrees: res.bearingDegrees, distanceKm: res.distanceKm)
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func convertToHijri(year: Int32, month: UInt8, day: UInt8, offsetDays: Int8) throws -> CoreHijriDate {
        #if canImport(sadaqa_coreFFI)
        let res = try core.convertToHijri(year: year, month: month, day: day, offsetDays: offsetDays)
        return CoreHijriDate(year: res.year, month: res.month, day: res.day, monthNameAr: res.monthNameAr)
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func getMushafPage(page: UInt32) throws -> CoreMushafPageRecord {
        #if canImport(sadaqa_coreFFI)
        return CoreMushafPageRecord.fromFfi(try core.getMushafPage(page: page))
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func getAyahTafsir(surah: UInt32, ayah: UInt32) throws -> CoreAyahTafsirRecord {
        #if canImport(sadaqa_coreFFI)
        return CoreAyahTafsirRecord.fromFfi(try core.getAyahTafsir(surah: surah, ayah: ayah))
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func listAthkarGroups() throws -> [CoreAthkarGroupRecord] {
        #if canImport(sadaqa_coreFFI)
        return try core.listAthkarGroups().map(CoreAthkarGroupRecord.fromFfi)
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func listAthkarByCategory(categoryKey: String) throws -> [CoreAthkarItemRecord] {
        #if canImport(sadaqa_coreFFI)
        return try core.listAthkarByCategory(categoryKey: categoryKey).map(CoreAthkarItemRecord.fromFfi)
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func searchContentFts(query: String, limit: UInt32) throws -> [CoreSearchHitRecord] {
        #if canImport(sadaqa_coreFFI)
        return try core.searchContentFts(query: query, limit: limit).map(CoreSearchHitRecord.fromFfi)
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func searchAyahs(query: String, limit: UInt32) throws -> [CoreAyahSearchHit] {
        #if canImport(sadaqa_coreFFI)
        return try core.searchAyahs(query: query, limit: limit).map {
            CoreAyahSearchHit(ayahNumber: $0.ayahNumber, surah: $0.surah, numberInSurah: $0.numberInSurah, page: $0.page, textUthmani: $0.textUthmani)
        }
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func searchAthkar(query: String, limit: UInt32) throws -> [CoreAthkarSearchHit] {
        #if canImport(sadaqa_coreFFI)
        return try core.searchAthkar(query: query, limit: limit).map {
            CoreAthkarSearchHit(itemId: $0.itemId, categoryId: $0.categoryId, textAr: $0.textAr, countTarget: $0.countTarget)
        }
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func searchCities(query: String, limit: UInt32) throws -> [CoreCitySearchHit] {
        #if canImport(sadaqa_coreFFI)
        return try core.searchCities(query: query, limit: limit).map {
            CoreCitySearchHit(cityId: $0.cityId, nameAr: $0.nameAr, nameEn: $0.nameEn, countryEn: $0.countryEn, lat: $0.lat, lng: $0.lng, timezone: $0.timezone)
        }
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func getReadingProgress() throws -> CoreUserProgress? {
        #if canImport(sadaqa_coreFFI)
        return try core.getReadingProgress().map {
            CoreUserProgress(uuid: $0.uuid, page: $0.page, lineNumber: $0.lineNumber, surah: $0.surah, ayahNumber: $0.ayahNumber, updatedAt: $0.updatedAt)
        }
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func saveReadingProgress(_ progress: CoreUserProgress) throws {
        #if canImport(sadaqa_coreFFI)
        try core.saveReadingProgress(progress: FfiUserProgress(uuid: progress.uuid, page: progress.page, lineNumber: progress.lineNumber, surah: progress.surah, ayahNumber: progress.ayahNumber, updatedAt: progress.updatedAt))
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func upsertBookmark(_ bookmark: CoreBookmarkRecord) throws {
        #if canImport(sadaqa_coreFFI)
        try core.upsertBookmark(bookmark: FfiBookmarkRecord(uuid: bookmark.uuid, page: bookmark.page, lineNumber: bookmark.lineNumber, ayahNumber: bookmark.ayahNumber, labelAr: bookmark.labelAr, createdAt: bookmark.createdAt, updatedAt: bookmark.updatedAt, deleted: bookmark.deleted))
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func listBookmarks() throws -> [CoreBookmarkRecord] {
        #if canImport(sadaqa_coreFFI)
        return try core.listBookmarks().map {
            CoreBookmarkRecord(uuid: $0.uuid, page: $0.page, lineNumber: $0.lineNumber, ayahNumber: $0.ayahNumber, labelAr: $0.labelAr, createdAt: $0.createdAt, updatedAt: $0.updatedAt, deleted: $0.deleted)
        }
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func logSalahState(_ entry: CoreSalahLogEntry) throws {
        #if canImport(sadaqa_coreFFI)
        try core.logSalahState(entry: entry.toFfi())
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func getSalahLog(forDay dayKey: String) throws -> [CoreSalahLogEntry] {
        #if canImport(sadaqa_coreFFI)
        return try core.getSalahLogForDay(dayKey: dayKey).map(CoreSalahLogEntry.fromFfi)
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }

    public func writeWidgetSnapshotAtomic(path: String, snapshot: CoreWidgetSnapshot) throws {
        #if canImport(sadaqa_coreFFI)
        try core.writeWidgetSnapshotAtomic(path: path, snapshot: snapshot.toFfi())
        #else
        throw CoreAPIError.ffiUnavailable
        #endif
    }
}
