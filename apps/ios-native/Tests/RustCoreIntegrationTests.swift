// ============================================================================
// RustCoreIntegrationTests.swift — Live Swift -> UniFFI -> Rust -> SQLite
// integration tests for Phase 1 Slice 1.4.
// Compiles cleanly both before and after linking SadaqaCoreFFI.xcframework.
// ============================================================================

import Foundation
import XCTest
@testable import SadaqaJaria

#if canImport(sadaqa_coreFFI)
import SQLite3
#endif

final class RustCoreIntegrationTests: XCTestCase {

    #if canImport(sadaqa_coreFFI)

    private var tempDir: URL!
    private var contentDbURL: URL!
    private var userDbURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sadaqa-rust-core-int-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        contentDbURL = tempDir.appendingPathComponent("content.db")
        userDbURL = tempDir.appendingPathComponent("user.db")
        try Self.createMinimalContentDb(at: contentDbURL.path)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
        try super.tearDownWithError()
    }

    func testLivePrayerQiblaHijriAndSearchRoundTrip() throws {
        let core = try RustCoreAPI(contentDbPath: contentDbURL.path, userDbPath: userDbURL.path)

        let cairo = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)
        XCTAssertLessThan(cairo.fajr, cairo.sunrise)
        XCTAssertLessThan(cairo.sunrise, cairo.dhuhr)
        XCTAssertLessThan(cairo.dhuhr, cairo.asr)
        XCTAssertLessThan(cairo.asr, cairo.maghrib)
        XCTAssertLessThan(cairo.maghrib, cairo.isha)

        let qibla = try core.computeQibla(lat: 30.0444, lng: 31.2357)
        XCTAssertEqual(qibla.bearingDegrees, 136.14, accuracy: 1.5)
        XCTAssertEqual(qibla.distanceKm, 1286.0, accuracy: 25.0)

        let hijri = try core.convertToHijri(year: 2026, month: 3, day: 15, offsetDays: 0)
        XCTAssertEqual(hijri.year, 1447)
        XCTAssertEqual(hijri.month, 9)
        XCTAssertEqual(hijri.monthNameAr, "رمضان")

        let ayahHits = try core.searchAyahs(query: "العالمين", limit: 5)
        XCTAssertEqual(ayahHits.count, 1)
        XCTAssertEqual(ayahHits.first?.surah, 1)

        let athkarHits = try core.searchAthkar(query: "سبحان", limit: 5)
        XCTAssertEqual(athkarHits.count, 1)
        XCTAssertEqual(athkarHits.first?.itemId, "cat-1-1")

        let cityHits = try core.searchCities(query: "القاهره", limit: 5)
        XCTAssertEqual(cityHits.count, 1)
        XCTAssertEqual(cityHits.first?.timezone, "Africa/Cairo")
    }

    func testLiveBookmarksSalahFourStatesAndAtomicWidgetSnapshot() throws {
        let core = try RustCoreAPI(contentDbPath: contentDbURL.path, userDbPath: userDbURL.path)

        // Bookmarks upsert + list + soft-delete
        let bm = CoreBookmarkRecord(
            uuid: "bm-live-1",
            page: 42,
            lineNumber: 3,
            ayahNumber: 262,
            labelAr: "آية الكرسي",
            createdAt: 1_742_025_600_000,
            updatedAt: 1_742_025_600_000,
            deleted: false
        )
        try core.upsertBookmark(bm)
        XCTAssertTrue(try core.listBookmarks().contains(where: { $0.uuid == "bm-live-1" && $0.page == 42 }))

        let tombstoned = CoreBookmarkRecord(
            uuid: "bm-live-1",
            page: 42,
            lineNumber: 3,
            ayahNumber: 262,
            labelAr: "آية الكرسي",
            createdAt: 1_742_025_600_000,
            updatedAt: 1_742_025_700_000,
            deleted: true
        )
        try core.upsertBookmark(tombstoned)
        XCTAssertFalse(try core.listBookmarks().contains(where: { $0.uuid == "bm-live-1" }))

        // salah_log all 4 states: prayed, late, missed, exempt
        let dayKey = "2026-03-15"
        let states: [(CoreSalahName, CoreSalahStatus)] = [
            (.fajr, .prayed),
            (.dhuhr, .late),
            (.asr, .missed),
            (.maghrib, .exempt),
        ]
        for (idx, pair) in states.enumerated() {
            try core.logSalahState(CoreSalahLogEntry(
                uuid: "salah-live-\(idx)",
                dayKey: dayKey,
                prayerName: pair.0,
                status: pair.1,
                loggedAt: 1_742_025_600_000 + Int64(idx * 1000),
                updatedAt: 1_742_025_600_000 + Int64(idx * 1000),
                deleted: false
            ))
        }
        let logged = try core.getSalahLog(forDay: dayKey)
        XCTAssertEqual(logged.count, 4)
        for (prayer, expectedStatus) in states {
            XCTAssertEqual(logged.first(where: { $0.prayerName == prayer })?.status, expectedStatus)
        }

        // Atomic widget_snapshot.json write -> WidgetSnapshotReader decode
        let snapshotURL = tempDir.appendingPathComponent("widget_snapshot.json")
        let snapshot = CoreWidgetSnapshot(
            schemaVersion: 1,
            generatedAtMs: 1_742_025_600_000,
            cityName: "القاهرة",
            timezone: "Africa/Cairo",
            hijriDateLabel: "25 رمضان 1447",
            useArabicIndicDigits: false,
            nextPrayer: .asr,
            nextPrayerAtMs: 1_742_045_400_000,
            nextPrayerFormatted: "3:30 PM",
            prayers: [
                CoreWidgetPrayerItem(name: .fajr, atMs: 1_742_006_400_000, formatted: "4:40 AM"),
                CoreWidgetPrayerItem(name: .asr, atMs: 1_742_045_400_000, formatted: "3:30 PM"),
            ]
        )
        try core.writeWidgetSnapshotAtomic(path: snapshotURL.path, snapshot: snapshot)

        let decoded = try WidgetSnapshotReader(overrideFileURL: snapshotURL).loadSnapshot()
        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertEqual(decoded.cityName, "القاهرة")
        XCTAssertEqual(decoded.timezone, "Africa/Cairo")
        XCTAssertEqual(decoded.nextPrayer, .asr)
        XCTAssertEqual(decoded.prayers.count, 2)
    }

    func testLiveMushafPagesTafsirAthkarGroupsAndUnifiedFts() throws {
        let dbPath = V2StoragePaths.contentDatabaseURL()?.path ?? contentDbURL.path
        let core = try RustCoreAPI(contentDbPath: dbPath, userDbPath: userDbURL.path)

        let page1 = try core.getMushafPage(page: 1)
        let page18 = try core.getMushafPage(page: 18)
        XCTAssertEqual(page1.pageNumber, 1)
        XCTAssertEqual(page18.pageNumber, 18)
        XCTAssertFalse(page1.ayahs.isEmpty)
        XCTAssertFalse(page18.ayahs.isEmpty)
        XCTAssertNotEqual(page1.ayahs.first?.ayahNumber, page18.ayahs.first?.ayahNumber)
        XCTAssertNotEqual(page1.ayahs.first?.textQpcHafs, page18.ayahs.first?.textQpcHafs)

        let tafsir = try core.getAyahTafsir(surah: 2, ayah: 255)
        XCTAssertFalse(tafsir.tafsirMuyassarAr.isEmpty)
        XCTAssertFalse(tafsir.translationEn.isEmpty)

        let groups = try core.listAthkarGroups()
        XCTAssertEqual(groups.count, 7)
        let morning = try core.listAthkarByCategory(categoryKey: "morning")
        XCTAssertFalse(morning.isEmpty)

        let hits = try core.searchContentFts(query: "الحمد", limit: 10)
        XCTAssertFalse(hits.isEmpty)
    }

    private static func createMinimalContentDb(at path: String) throws {
        var db: OpaquePointer?
        guard sqlite3_open(path, &db) == SQLITE_OK, let handle = db else {
            throw NSError(domain: "RustCoreIntegrationTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "sqlite3_open failed"])
        }
        defer { sqlite3_close(handle) }

        let sql = """
        CREATE TABLE surahs (number INTEGER PRIMARY KEY, name_ar TEXT NOT NULL, name_en TEXT NOT NULL, name_translit TEXT NOT NULL, revelation_type TEXT NOT NULL, ayah_count INTEGER NOT NULL, start_page INTEGER NOT NULL, bismillah_rendered INTEGER NOT NULL DEFAULT 1, order_of_revelation INTEGER);
        CREATE TABLE mushaf_pages (page_number INTEGER PRIMARY KEY, line_count INTEGER NOT NULL DEFAULT 15, juz_start INTEGER, hizb_start INTEGER, surah_start INTEGER, ayah_start INTEGER, plate_note TEXT);
        CREATE TABLE mushaf_lines (page_number INTEGER NOT NULL, line_number INTEGER NOT NULL, kind TEXT NOT NULL, ayah_number INTEGER, surah INTEGER, text_ar TEXT, glyphs_qpc TEXT, PRIMARY KEY (page_number, line_number));
        CREATE TABLE mushaf_words (word_id INTEGER PRIMARY KEY, surah INTEGER NOT NULL, ayah_number INTEGER NOT NULL, word_seq INTEGER NOT NULL, page_number INTEGER NOT NULL, line_number INTEGER NOT NULL, line_position INTEGER NOT NULL, text_uthmani TEXT NOT NULL, glyphs_qpc TEXT NOT NULL);
        CREATE TABLE ayahs (ayah_number INTEGER PRIMARY KEY, surah INTEGER NOT NULL, number_in_surah INTEGER NOT NULL, page INTEGER NOT NULL, juz INTEGER NOT NULL, hizb_quarter INTEGER NOT NULL, text_uthmani TEXT NOT NULL, text_imlaei TEXT NOT NULL, sajdah TEXT DEFAULT 'none');
        CREATE TABLE tafsir_books (book_id TEXT PRIMARY KEY, name_ar TEXT NOT NULL, name_en TEXT NOT NULL, author TEXT NOT NULL, bundled INTEGER NOT NULL DEFAULT 1, version TEXT NOT NULL DEFAULT '1');
        CREATE TABLE tafsirs (book_id TEXT NOT NULL, ayah_number INTEGER NOT NULL, body TEXT NOT NULL, PRIMARY KEY (book_id, ayah_number));
        CREATE TABLE translation_books (book_id TEXT PRIMARY KEY, name_ar TEXT NOT NULL, name_en TEXT NOT NULL, language TEXT NOT NULL, bundled INTEGER NOT NULL DEFAULT 1, version TEXT NOT NULL DEFAULT '1');
        CREATE TABLE translations (book_id TEXT NOT NULL, ayah_number INTEGER NOT NULL, body TEXT NOT NULL, PRIMARY KEY (book_id, ayah_number));
        CREATE TABLE athkar_groups (group_id TEXT PRIMARY KEY, name_ar TEXT NOT NULL, name_en TEXT NOT NULL, icon TEXT NOT NULL DEFAULT 'dhikr', sort_order INTEGER NOT NULL UNIQUE);
        CREATE TABLE athkar_categories (category_id TEXT PRIMARY KEY, group_id TEXT, name_ar TEXT NOT NULL, name_en TEXT, icon TEXT NOT NULL DEFAULT 'dhikr', sort_order INTEGER NOT NULL, solar_window TEXT);
        CREATE TABLE athkar_items (item_id TEXT PRIMARY KEY, category_id TEXT NOT NULL, sort_order INTEGER NOT NULL, text_ar TEXT NOT NULL, count_target INTEGER NOT NULL DEFAULT 1, source_ar TEXT, grade TEXT, fadl_ar TEXT, audio_key TEXT);
        CREATE TABLE cities (city_id INTEGER PRIMARY KEY, name_ar TEXT NOT NULL, name_en TEXT NOT NULL, country_ar TEXT NOT NULL, country_en TEXT NOT NULL, lat REAL NOT NULL, lng REAL NOT NULL, elevation REAL NOT NULL DEFAULT 0, timezone TEXT NOT NULL, population INTEGER, is_preseed INTEGER NOT NULL DEFAULT 0);
        CREATE VIRTUAL TABLE fts_ayahs USING fts5(text_norm, tokenize='unicode61 remove_diacritics 2');
        CREATE VIRTUAL TABLE fts_athkar USING fts5(text_norm, tokenize='unicode61 remove_diacritics 2');
        CREATE VIRTUAL TABLE fts_cities USING fts5(name_norm, country_norm, tokenize='unicode61 remove_diacritics 2');
        INSERT INTO mushaf_pages (page_number, line_count, juz_start, hizb_start) VALUES (1, 15, 1, 1), (18, 15, 1, 4), (42, 15, 3, 9);
        INSERT INTO surahs (number, name_ar, name_en, name_translit, revelation_type, ayah_count, start_page, bismillah_rendered) VALUES (1, 'سورة الفاتحة', 'Al-Fatiha', 'Al-Fatiha', 'makkah', 7, 1, 0), (2, 'سورة البقرة', 'Al-Baqara', 'Al-Baqara', 'madinah', 286, 2, 1);
        INSERT INTO ayahs (ayah_number, surah, number_in_surah, page, juz, hizb_quarter, text_uthmani, text_imlaei) VALUES (2, 1, 2, 1, 1, 1, 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ', 'الحمد لله رب العالمين'), (120, 2, 113, 18, 1, 4, 'وَقَالَتِ ٱلْيَهُودُ لَيْسَتِ ٱلنَّصَـٰرَىٰ عَلَىٰ شَىْءٍ', 'وقالت اليهود ليست النصارى على شيء'), (262, 2, 255, 42, 3, 9, 'ٱللَّهُ لَآ إِلَـٰهَ إِلَّا هُوَ ٱلْحَىُّ ٱلْقَيُّومُ', 'الله لا اله الا هو الحي القيوم');
        INSERT INTO mushaf_lines (page_number, line_number, kind, ayah_number, surah, text_ar, glyphs_qpc) VALUES (1, 1, 'surah_name', NULL, 1, 'سورة الفاتحة', 'QPC_HDR_1'), (1, 2, 'text', 2, NULL, 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ', 'QPC_P1_L2'), (18, 1, 'text', 120, NULL, 'وَقَالَتِ ٱلْيَهُودُ', 'QPC_P18_L1');
        INSERT INTO tafsir_books (book_id, name_ar, name_en, author) VALUES ('muyassar', 'التفسير الميسر', 'Al-Muyassar', 'King Fahd Complex');
        INSERT INTO tafsirs (book_id, ayah_number, body) VALUES ('muyassar', 262, 'الله الذي لا إله إلا هو الحي القيوم');
        INSERT INTO translation_books (book_id, name_ar, name_en, language) VALUES ('en_sahih', 'صحيح إنترناشيونال', 'Saheeh International', 'en');
        INSERT INTO translations (book_id, ayah_number, body) VALUES ('en_sahih', 262, 'Allah - there is no deity except Him, the Ever-Living.');
        INSERT INTO athkar_groups (group_id, name_ar, name_en, icon, sort_order) VALUES ('morning_evening','أذكار الصباح والمساء','Morning & Evening','sun',1),('prayer_mosque','الصلاة والمسجد','Prayer & Mosque','mosque',2),('sleep_waking','النوم والاستيقاظ','Sleep & Waking','moon',3),('daily_home','الحياة اليومية والمنزل','Daily Life & Home','home',4),('distress_ruqyah','الكرب والرقية','Distress & Ruqyah','shield',5),('travel_weather','السفر والمطر','Travel & Weather','compass',6),('praise_istighfar','التسبيح والاستغفار','Praise & Istighfar','sparkles',7);
        INSERT INTO athkar_categories (category_id, group_id, name_ar, name_en, sort_order, solar_window) VALUES ('cat-1', 'morning_evening', 'أذكار الصباح', 'Morning', 1, 'fajr');
        INSERT INTO fts_ayahs (rowid, text_norm) VALUES (2, 'الحمد لله رب العالمين');
        INSERT INTO athkar_items (item_id, category_id, sort_order, text_ar, count_target) VALUES ('cat-1-1', 'cat-1', 0, 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', 100);
        INSERT INTO fts_athkar (rowid, text_norm) SELECT rowid, 'سبحان الله وبحمده' FROM athkar_items WHERE item_id = 'cat-1-1';
        INSERT INTO cities (city_id, name_ar, name_en, country_ar, country_en, lat, lng, elevation, timezone, population, is_preseed) VALUES (360630, 'القاهرة', 'Cairo', 'Egypt', 'Egypt', 30.0444, 31.2357, 23, 'Africa/Cairo', 9500000, 1);
        INSERT INTO fts_cities (rowid, name_norm, country_norm) SELECT rowid, 'القاهره', 'egypt' FROM cities WHERE city_id = 360630;
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(handle, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "unknown sqlite3_exec error"
            sqlite3_free(errMsg)
            throw NSError(domain: "RustCoreIntegrationTests", code: 2, userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }

    #else

    func testRustCoreFFIIntegrationRequiresXCFramework() throws {
        throw XCTSkip("SadaqaCoreFFI.xcframework not linked yet — run ./scripts/build-ios-xcframework.sh && node scripts/enable-ios-rust-link.mjs && (cd apps/ios-native && xcodegen generate)")
    }

    #endif
}
