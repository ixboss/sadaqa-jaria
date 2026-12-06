// ============================================================================
// V2ShellContractTests.swift — XCTest contract suite for Phase 1 Slice 1.3:
// 1. MockCoreAPI sync+throws contract (prayer, qibla, hijri, search, storage)
// 2. WidgetSnapshotPayload exact Rust JSON field-for-field decoding
// 3. DigitFormatter 12h Western default + 123/١٢٣ conversion
// 4. AtharTheme locked hex tokens + WCAG >= 4.8:1 contrast invariants
// ============================================================================

import Foundation
import XCTest
@testable import SadaqaJaria

final class V2ShellContractTests: XCTestCase {

    // MARK: - 1. MockCoreAPI Contract

    func testMockCoreAPIPrayerQiblaAndHijri() throws {
        let core = MockCoreAPI()

        let cairoTimes = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)
        XCTAssertLessThan(cairoTimes.fajr, cairoTimes.sunrise)
        XCTAssertLessThan(cairoTimes.sunrise, cairoTimes.dhuhr)
        XCTAssertLessThan(cairoTimes.dhuhr, cairoTimes.asr)
        XCTAssertLessThan(cairoTimes.asr, cairoTimes.maghrib)
        XCTAssertLessThan(cairoTimes.maghrib, cairoTimes.isha)

        let makkahTimes = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .makkahDefault)
        XCTAssertNotEqual(cairoTimes.fajr, makkahTimes.fajr)

        let qibla = try core.computeQibla(lat: 30.0444, lng: 31.2357)
        XCTAssertGreaterThan(qibla.bearingDegrees, 130.0)
        XCTAssertGreaterThan(qibla.distanceKm, 1000.0)

        let hijri = try core.convertToHijri(year: 2026, month: 3, day: 15, offsetDays: 0)
        XCTAssertEqual(hijri.year, 1447)
        XCTAssertEqual(hijri.monthNameAr, "رمضان")
    }

    func testMockCoreAPISearchAndStorageRoundTrip() throws {
        let core = MockCoreAPI()

        let ayahs = try core.searchAyahs(query: "بِسْمِ", limit: 5)
        XCTAssertFalse(ayahs.isEmpty)
        XCTAssertEqual(ayahs.first?.surah, 1)

        let athkar = try core.searchAthkar(query: "morning", limit: 5)
        XCTAssertEqual(athkar.count, 3)

        let cities = try core.searchCities(query: "Cairo", limit: 5)
        XCTAssertEqual(cities.first?.timezone, "Africa/Cairo")

        let nextProgress = CoreUserProgress(
            uuid: "prog-42",
            page: 42,
            lineNumber: 7,
            surah: 2,
            ayahNumber: 262,
            updatedAt: 1_743_465_700_000
        )
        try core.saveReadingProgress(nextProgress)
        XCTAssertEqual(try core.getReadingProgress(), nextProgress)

        let bookmark = CoreBookmarkRecord(
            uuid: "bm-42",
            page: 42,
            lineNumber: 7,
            ayahNumber: 262,
            labelAr: "آية الكرسي",
            createdAt: 1_743_465_700_000,
            updatedAt: 1_743_465_700_000,
            deleted: false
        )
        try core.upsertBookmark(bookmark)
        XCTAssertTrue(try core.listBookmarks().contains(where: { $0.uuid == "bm-42" }))

        let salah = CoreSalahLogEntry(
            uuid: "salah-fajr-1",
            dayKey: "2026-03-15",
            prayerName: .fajr,
            status: .prayed,
            loggedAt: 1_743_465_700_000,
            updatedAt: 1_743_465_700_000,
            deleted: false
        )
        try core.logSalahState(salah)
        let dayLog = try core.getSalahLog(forDay: "2026-03-15")
        XCTAssertEqual(dayLog, [salah])
    }

    // MARK: - 2. WidgetSnapshotPayload Exact Rust JSON Fixture

    func testWidgetSnapshotDecodesExactRustJsonFixture() throws {
        // Mirrors exact serde_json output of crates/core/src/storage_models.rs `WidgetSnapshot`.
        let rustFixtureJSON = """
        {
          "schema_version": 1,
          "generated_at_ms": 1742025600000,
          "city_name": "القاهرة",
          "timezone": "Africa/Cairo",
          "hijri_date_label": "15 رمضان 1447",
          "use_arabic_indic_digits": false,
          "next_prayer": "asr",
          "next_prayer_at_ms": 1742045400000,
          "next_prayer_formatted": "3:30 PM",
          "prayers": [
            { "name": "fajr", "at_ms": 1742006400000, "formatted": "4:40 AM" },
            { "name": "sunrise", "at_ms": 1742011500000, "formatted": "6:05 AM" },
            { "name": "dhuhr", "at_ms": 1742033100000, "formatted": "12:05 PM" },
            { "name": "asr", "at_ms": 1742045400000, "formatted": "3:30 PM" },
            { "name": "maghrib", "at_ms": 1742054700000, "formatted": "6:05 PM" },
            { "name": "isha", "at_ms": 1742059200000, "formatted": "7:20 PM" }
          ]
        }
        """

        let data = try XCTUnwrap(rustFixtureJSON.data(using: .utf8))
        let payload = try WidgetSnapshotReader.decode(data: data)

        XCTAssertEqual(payload.schemaVersion, 1)
        XCTAssertEqual(payload.generatedAtMs, 1_742_025_600_000)
        XCTAssertEqual(payload.cityName, "القاهرة")
        XCTAssertEqual(payload.timezone, "Africa/Cairo")
        XCTAssertEqual(payload.hijriDateLabel, "15 رمضان 1447")
        XCTAssertFalse(payload.useArabicIndicDigits)
        XCTAssertEqual(payload.nextPrayer, .asr)
        XCTAssertEqual(payload.nextPrayerAtMs, 1_742_045_400_000)
        XCTAssertEqual(payload.nextPrayerFormatted, "3:30 PM")
        XCTAssertEqual(payload.prayers.count, 6)
        XCTAssertEqual(payload.prayers.first?.name, .fajr)
        XCTAssertEqual(payload.prayers.last?.name, .isha)
    }

    func testAtomicWriteAndWidgetSnapshotReaderRoundTrip() throws {
        let core = MockCoreAPI()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sadaqa-v2-snapshot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = tempDir.appendingPathComponent("widget_snapshot.json")

        let snapshot = CoreWidgetSnapshot(
            schemaVersion: 1,
            generatedAtMs: 1_742_025_600_000,
            cityName: "Makkah",
            timezone: "Asia/Riyadh",
            hijriDateLabel: "15 رمضان 1447",
            useArabicIndicDigits: true,
            nextPrayer: .maghrib,
            nextPrayerAtMs: 1_742_054_700_000,
            nextPrayerFormatted: "٦:٠٥ PM",
            prayers: [
                CoreWidgetPrayerItem(name: .maghrib, atMs: 1_742_054_700_000, formatted: "٦:٠٥ PM")
            ]
        )

        try core.writeWidgetSnapshotAtomic(path: fileURL.path, snapshot: snapshot)

        let reader = WidgetSnapshotReader(overrideFileURL: fileURL)
        let decoded = try reader.loadSnapshot()
        XCTAssertEqual(decoded.cityName, "Makkah")
        XCTAssertEqual(decoded.nextPrayer, .maghrib)
        XCTAssertTrue(decoded.useArabicIndicDigits)
        XCTAssertEqual(decoded.prayers.count, 1)
    }

    // MARK: - 3. DigitFormatter 123 / ١٢٣ Conversion

    func testDigitFormatterWesternAndArabicIndic() {
        XCTAssertEqual(DigitFormatter.format12h(hour24: 0, minute: 5, useArabicIndic: false), "12:05 AM")
        XCTAssertEqual(DigitFormatter.format12h(hour24: 15, minute: 30, useArabicIndic: false), "3:30 PM")
        XCTAssertEqual(DigitFormatter.format12h(hour24: 15, minute: 30, useArabicIndic: true), "٣:٣٠ PM")
        XCTAssertEqual(DigitFormatter.toArabicIndic("0123456789"), "٠١٢٣٤٥٦٧٨٩")
        XCTAssertEqual(DigitFormatter.toWestern("٠١٢٣٤٥٦٧٨٩"), "0123456789")
        XCTAssertEqual(DigitFormatter.format("Page 42", useArabicIndic: true), "Page ٤٢")
        XCTAssertEqual(DigitFormatter.format("Page ٤٢", useArabicIndic: false), "Page 42")
    }

    // MARK: - 4. AtharTheme Locked Hex Tokens & WCAG >= 4.8:1 Invariants

    func testAtharThemeHexAndWCAGInvariants() {
        XCTAssertEqual(AtharTheme.Hex.darkCanvas, "#0C1813")
        XCTAssertEqual(AtharTheme.Hex.darkSurface, "#13241C")
        XCTAssertEqual(AtharTheme.Hex.darkActivePrayerHero, "#A7E8B5")
        XCTAssertEqual(AtharTheme.Hex.darkGoldAccent, "#D4B56A")
        XCTAssertEqual(AtharTheme.Hex.lightCanvas, "#F7F4EC")
        XCTAssertEqual(AtharTheme.Hex.lightGoldAccent, "#85651E")

        // Dark gold accent on dark canvas and dark surface >= 4.8:1
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.Hex.darkGoldAccent, backgroundHex: AtharTheme.Hex.darkCanvas),
            4.8
        )
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.Hex.darkGoldAccent, backgroundHex: AtharTheme.Hex.darkSurface),
            4.8
        )

        // Light antique gold accent on warm paper canvas >= 4.8:1 and surface >= 4.5:1 (WCAG AA)
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.Hex.lightGoldAccent, backgroundHex: AtharTheme.Hex.lightCanvas),
            4.8
        )
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.Hex.lightGoldAccent, backgroundHex: AtharTheme.Hex.lightSurface),
            4.5
        )

        // Active prayer hero dark ink on #A7E8B5 >= 7.0:1 (AAA)
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.Hex.darkActivePrayerInk, backgroundHex: AtharTheme.Hex.darkActivePrayerHero),
            7.0
        )
    }
}
