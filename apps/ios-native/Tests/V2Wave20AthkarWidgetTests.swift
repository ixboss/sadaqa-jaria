// ============================================================================
// V2Wave20AthkarWidgetTests.swift — Contract tests for Wave 2.0c:
// 1. Complete offline 99 Asma Al-Husna catalog & instant AR/EN search
// 2. Personal Duas CRUD persistence (UserDefaults/JSON, zero SwiftData)
// 3. 50ms anti-pocket debounce + active-app guard & progressional haptic ramp
// 4. Backward-compatible WidgetSnapshot decoding + Maghrib-shifted islamicDayName
// 5. Static import guard: zero SQLite/GRDB/Adhan/Rust/ActivityKit in Widgets/V2
// ============================================================================

import Foundation
import XCTest
@testable import SadaqaJaria

final class V2Wave20AthkarWidgetTests: XCTestCase {

    // MARK: - 1. 99 Asma Al-Husna Completeness & Search

    func testAsmaAlHusnaCatalogHasAll99CanonicalNamesAndSearch() {
        let all = V2AsmaAlHusnaCatalog.allNames
        XCTAssertEqual(all.count, 99)
        XCTAssertEqual(all.first?.number, 1)
        XCTAssertEqual(all.last?.number, 99)
        XCTAssertEqual(Set(all.map(\.number)).count, 99)

        for item in all {
            XCTAssertFalse(item.nameAr.isEmpty)
            XCTAssertFalse(item.transliteration.isEmpty)
            XCTAssertFalse(item.meaningAr.isEmpty)
            XCTAssertFalse(item.meaningEn.isEmpty)
        }

        // Empty query returns all 99
        XCTAssertEqual(V2AsmaAlHusnaCatalog.search("   ").count, 99)

        // Arabic diacritic-insensitive search
        let rahmanHits = V2AsmaAlHusnaCatalog.search("الرحمن")
        XCTAssertTrue(rahmanHits.contains(where: { $0.number == 1 }))

        // English meaning search
        let mercifulHits = V2AsmaAlHusnaCatalog.search("Merciful")
        XCTAssertGreaterThanOrEqual(mercifulHits.count, 2)

        // Number lookup
        let saburHits = V2AsmaAlHusnaCatalog.search("99")
        XCTAssertEqual(saburHits.first?.number, 99)
    }

    // MARK: - 2. Personal Duas CRUD Persistence (UserDefaults/JSON)

    @MainActor
    func testPersonalDuasCRUDPersistsAcrossStoreInstances() throws {
        let suiteName = "sadaqa.wave20c.personalDuas.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = V2PersonalDuasStore(defaults: defaults)
        XCTAssertTrue(store.duas.isEmpty)

        // Reject blank text
        XCTAssertNil(store.add(textAr: "   ", targetCount: 3))

        // Add with out-of-range target clamped to 999
        let added = try XCTUnwrap(
            store.add(
                textAr: "ربنا آتنا في الدنيا حسنة",
                transliteration: "Rabbana atina fid-dunya hasanah",
                targetCount: 1500
            )
        )
        XCTAssertEqual(added.targetCount, 999)
        XCTAssertEqual(store.duas.count, 1)

        // Reload from fresh instance
        let reloaded = V2PersonalDuasStore(defaults: defaults)
        XCTAssertEqual(reloaded.duas.count, 1)
        XCTAssertEqual(reloaded.duas.first?.id, added.id)
        XCTAssertEqual(reloaded.duas.first?.targetCount, 999)

        // Update with clamping to 1
        let updated = reloaded.update(id: added.id, textAr: "اللهم اغفر لي", transliteration: "", targetCount: 0)
        XCTAssertTrue(updated)
        XCTAssertEqual(reloaded.duas.first?.textAr, "اللهم اغفر لي")
        XCTAssertEqual(reloaded.duas.first?.targetCount, 1)

        // Convert to V2AthkarItem for Athkar Reader
        let athkarItem = try XCTUnwrap(reloaded.athkarItems.first)
        XCTAssertEqual(athkarItem.textAr, "اللهم اغفر لي")
        XCTAssertEqual(athkarItem.countTarget, 1)

        // Delete persists
        reloaded.delete(id: added.id)
        let afterDelete = V2PersonalDuasStore(defaults: defaults)
        XCTAssertTrue(afterDelete.duas.isEmpty)
    }

    // MARK: - 3. 50ms Debounce + Active-App Guard & Progressional Haptic Ramp

    func testTapDebounceGuardBlocksSub50msAndInactiveTaps() {
        var guardState = V2TapDebounceGuard()
        XCTAssertEqual(guardState.minimumInterval, 0.05, accuracy: 0.0001)

        // Inactive app always blocked
        XCTAssertFalse(guardState.shouldAcceptTap(at: 10.000, isAppActive: false))

        // First active tap accepted
        XCTAssertTrue(guardState.shouldAcceptTap(at: 10.000, isAppActive: true))
        // Sub-50ms phantom pocket double-taps rejected
        XCTAssertFalse(guardState.shouldAcceptTap(at: 10.020, isAppActive: true))
        XCTAssertFalse(guardState.shouldAcceptTap(at: 10.049, isAppActive: true))
        // At/after 50ms accepted
        XCTAssertTrue(guardState.shouldAcceptTap(at: 10.050, isAppActive: true))
        XCTAssertTrue(guardState.shouldAcceptTap(at: 10.120, isAppActive: true))
    }

    func testProgressionalHapticTierMapping() {
        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 33), .lightGentle)
        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 4), .lightGentle)
        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 4).intensity, 0.55, accuracy: 0.001)

        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 3), .lightFirm)
        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 3).intensity, 0.75, accuracy: 0.001)

        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 2), .mediumRising)
        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 2).intensity, 0.85, accuracy: 0.001)

        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 1), .heavyCrescendo)
        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 1).intensity, 0.95, accuracy: 0.001)

        XCTAssertEqual(V2ProgressionalHapticTier.tier(forRemaining: 0), .completedSuccess)
    }

    // MARK: - 4. Backward-Compatible WidgetSnapshot Decoding & Maghrib-Shifted Weekday

    func testWidgetSnapshotDecodesLegacyAndMaghribShiftedFixtures() throws {
        // Legacy JSON without islamic_day_name or hijri_date_label
        let legacyJSON = """
        {
          "schema_version": 1,
          "generated_at_ms": 1742025600000,
          "city_name": "القاهرة",
          "timezone": "Africa/Cairo",
          "use_arabic_indic_digits": false,
          "next_prayer": "maghrib",
          "next_prayer_at_ms": 1742054700000,
          "next_prayer_formatted": "6:05 PM",
          "prayers": [
            { "name": "fajr", "at_ms": 1742006400000, "formatted": "4:40 AM" },
            { "name": "dhuhr", "at_ms": 1742033100000, "formatted": "12:05 PM" },
            { "name": "asr", "at_ms": 1742045400000, "formatted": "3:30 PM" },
            { "name": "maghrib", "at_ms": 1742054700000, "formatted": "6:05 PM" },
            { "name": "isha", "at_ms": 1742059200000, "formatted": "7:20 PM" }
          ]
        }
        """
        let legacyPayload = try WidgetSnapshotReader.decode(data: Data(legacyJSON.utf8))
        XCTAssertEqual(legacyPayload.hijriDateLabel, "")
        XCTAssertNil(legacyPayload.islamicDayName)

        // New JSON with explicit Maghrib-shifted islamic_day_name
        let modernJSON = """
        {
          "schema_version": 1,
          "generated_at_ms": 1742055000000,
          "city_name": "القاهرة",
          "timezone": "Africa/Cairo",
          "hijri_date_label": "16 رمضان 1447",
          "islamic_day_name": "الإثنين",
          "use_arabic_indic_digits": false,
          "next_prayer": "isha",
          "next_prayer_at_ms": 1742059200000,
          "next_prayer_formatted": "7:20 PM",
          "prayers": [
            { "name": "fajr", "at_ms": 1742006400000, "formatted": "4:40 AM" },
            { "name": "dhuhr", "at_ms": 1742033100000, "formatted": "12:05 PM" },
            { "name": "asr", "at_ms": 1742045400000, "formatted": "3:30 PM" },
            { "name": "maghrib", "at_ms": 1742054700000, "formatted": "6:05 PM" },
            { "name": "isha", "at_ms": 1742059200000, "formatted": "7:20 PM" }
          ]
        }
        """
        let modernPayload = try WidgetSnapshotReader.decode(data: Data(modernJSON.utf8))
        XCTAssertEqual(modernPayload.islamicDayName, "الإثنين")
        XCTAssertEqual(modernPayload.hijriDateLabel, "16 رمضان 1447")
    }

    func testIslamicWeekdayFlipsAtMaghribNotMidnight() throws {
        var cal = Calendar(identifier: .gregorian)
        let tz = try XCTUnwrap(TimeZone(identifier: "Africa/Cairo"))
        cal.timeZone = tz

        // Sunday, 2026-03-15
        let beforeMaghrib = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 15, minute: 0)))
        let maghrib = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 18, minute: 5)))
        let afterMaghrib = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 18, minute: 10)))
        let isha = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 19, minute: 20)))

        XCTAssertEqual(V2IslamicDayName.arabicWeekday(for: beforeMaghrib, maghribDate: maghrib, timeZoneIdentifier: "Africa/Cairo"), "الأحد")
        XCTAssertEqual(V2IslamicDayName.arabicWeekday(for: afterMaghrib, maghribDate: maghrib, timeZoneIdentifier: "Africa/Cairo"), "الإثنين")

        // Timeline builder flips islamicDayName at Maghrib boundary
        let payload = WidgetSnapshotPayload(
            schemaVersion: 1,
            generatedAtMs: Int64(beforeMaghrib.timeIntervalSince1970 * 1000),
            cityName: "القاهرة",
            timezone: "Africa/Cairo",
            hijriDateLabel: "26 رمضان 1447",
            useArabicIndicDigits: false,
            nextPrayer: .maghrib,
            nextPrayerAtMs: Int64(maghrib.timeIntervalSince1970 * 1000),
            nextPrayerFormatted: "6:05 PM",
            prayers: [
                WidgetSnapshotPrayerItem(name: .maghrib, atMs: Int64(maghrib.timeIntervalSince1970 * 1000), formatted: "6:05 PM"),
                WidgetSnapshotPrayerItem(name: .isha, atMs: Int64(isha.timeIntervalSince1970 * 1000), formatted: "7:20 PM")
            ]
        )
        let plan = V2WidgetTimelineBuilder().buildPlan(from: payload, now: beforeMaghrib)
        XCTAssertEqual(plan.entries.count, 2)
        XCTAssertEqual(plan.entries[0].islamicDayName, "الأحد")
        XCTAssertEqual(plan.entries[1].islamicDayName, "الإثنين")
    }

    // MARK: - 5. Static Import Guard in Widgets/V2

    func testWidgetsV2HasZeroForbiddenImports() throws {
        let iosRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let widgetDir = iosRoot.appendingPathComponent("Widgets/V2")
        let readerFile = iosRoot.appendingPathComponent("Widgets/WidgetSnapshotReader.swift")
        guard FileManager.default.fileExists(atPath: readerFile.path) else {
            throw XCTSkip("Source tree not mounted in test runner sandbox")
        }

        var files = [readerFile]
        if let v2Files = try? FileManager.default.contentsOfDirectory(at: widgetDir, includingPropertiesForKeys: nil) {
            files.append(contentsOf: v2Files.filter { $0.pathExtension == "swift" })
        }

        let forbidden = ["import SQLite3", "import GRDB", "import Adhan", "import sadaqa_coreFFI", "import SadaqaCoreFFI", "import ActivityKit"]
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for token in forbidden {
                XCTAssertFalse(source.contains(token), "\(file.lastPathComponent) must not contain \(token)")
            }
        }
    }
}
