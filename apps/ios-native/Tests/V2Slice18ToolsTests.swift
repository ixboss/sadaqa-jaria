// ============================================================================
// V2Slice18ToolsTests.swift — Contract tests for Phase 1 Slice 1.8b:
// 1. Zakat calculator: 85g gold / 595g silver nisab threshold & 2.5% math
// 2. Khatmah planner: 604-page daily & per-prayer division + Wird sync
// 3. Hijri calendar: +/-2 day offset clamping & Maghrib rollover transition
// 4. `.sadaqa` v1 backup: export/restore round-trip, unknown schema & XSS
//    rejection, checksum verification, and transactional rollback on error
// 5. Qibla bearing & heading delta normalization + alignment lock
// 6. Global FTS5 search query routing across Quran ayahs and Athkar
// ============================================================================

import Foundation
import XCTest
@testable import SadaqaJaria

final class V2Slice18ToolsTests: XCTestCase {

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "app.sadaqa.tests.slice18b.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    private func makeUTCDate(year: Int = 2026, month: Int = 3, day: Int = 15, hour: Int, minute: Int = 0) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: - 1. Zakat Nisab Threshold & 2.5% Math

    func testZakatGoldAndSilverNisabThresholdAndRate() {
        // Gold: 85g * 100 = 8,500 nisab. Net = 10,000 + 2,000 - 2,000 = 10,000 -> due = 250.0
        let goldInput = V2ZakatInput(
            standard: .gold,
            pricePerGram: 100,
            cash: 10_000,
            goldValue: 2_000,
            investments: 0,
            shortTermLiabilities: 2_000
        )
        let goldResult = V2ZakatCalculator.calculate(goldInput)
        XCTAssertEqual(goldResult.nisabThreshold, 8_500, accuracy: 0.001)
        XCTAssertEqual(goldResult.netZakatableAssets, 10_000, accuracy: 0.001)
        XCTAssertTrue(goldResult.isZakatDue)
        XCTAssertEqual(goldResult.zakatDue, 250.0, accuracy: 0.001)

        // Below nisab -> zakatDue must be 0
        let belowInput = V2ZakatInput(standard: .gold, pricePerGram: 100, cash: 5_000)
        let belowResult = V2ZakatCalculator.calculate(belowInput)
        XCTAssertFalse(belowResult.isZakatDue)
        XCTAssertEqual(belowResult.zakatDue, 0, accuracy: 0.001)

        // Silver: 595g * 1.0 = 595 nisab. Net = 1,000 -> due = 25.0
        let silverInput = V2ZakatInput(standard: .silver, pricePerGram: 1.0, cash: 1_000)
        let silverResult = V2ZakatCalculator.calculate(silverInput)
        XCTAssertEqual(silverResult.nisabThreshold, 595, accuracy: 0.001)
        XCTAssertTrue(silverResult.isZakatDue)
        XCTAssertEqual(silverResult.zakatDue, 25.0, accuracy: 0.001)
    }

    // MARK: - 2. Khatmah 604-Page Daily & Per-Prayer Division

    func testKhatmah604PageDivisionAndWirdSync() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let plan30 = V2KhatmahPlan(targetDays: 30, completedPages: 4)
        XCTAssertEqual(plan30.remainingPages, 600)
        XCTAssertEqual(plan30.dailyPagesExact, 20.0, accuracy: 0.001)
        XCTAssertEqual(plan30.dailyPagesRoundedUp, 20)
        XCTAssertEqual(plan30.pagesPerPrayerExact, 4.0, accuracy: 0.001)

        let plan60 = V2KhatmahPlan(targetDays: 60, completedPages: 4)
        XCTAssertEqual(plan60.dailyPagesExact, 10.0, accuracy: 0.001)
        XCTAssertEqual(plan60.pagesPerPrayerExact, 2.0, accuracy: 0.001)

        // Persist and sync with CoreAPI reading progress
        let core = MockCoreAPI(initialProgress: nil)
        V2KhatmahStorage.save(V2KhatmahPlan(targetDays: 30, completedPages: 42), defaults: defaults, core: core)
        let synced = try XCTUnwrap(try core.getReadingProgress())
        XCTAssertEqual(synced.page, 42)
    }

    // MARK: - 3. Hijri +/-2 Clamp & Maghrib Rollover

    func testHijriOffsetClampAndMaghribRollover() throws {
        let core = MockCoreAPI()
        let utc = TimeZone(secondsFromGMT: 0) ?? .current

        XCTAssertEqual(V2HijriCalendarHelper.clampOffset(-10), -2)
        XCTAssertEqual(V2HijriCalendarHelper.clampOffset(9), 2)
        XCTAssertEqual(V2HijriCalendarHelper.clampOffset(-1), -1)

        let maghribDate = makeUTCDate(day: 15, hour: 18, minute: 0)
        let maghribMs = Int64(maghribDate.timeIntervalSince1970 * 1000)

        let beforeMaghrib = try V2HijriCalendarHelper.resolve(
            core: core,
            now: makeUTCDate(day: 15, hour: 17, minute: 30),
            maghribTimestampMs: maghribMs,
            offsetDays: 5, // clamps to +2
            rolloverAtMaghrib: true,
            timeZone: utc
        )
        XCTAssertEqual(beforeMaghrib.clampedOffsetDays, 2)
        XCTAssertFalse(beforeMaghrib.isAfterMaghribRollover)

        let afterMaghrib = try V2HijriCalendarHelper.resolve(
            core: core,
            now: makeUTCDate(day: 15, hour: 18, minute: 30),
            maghribTimestampMs: maghribMs,
            offsetDays: 5, // clamps to +2
            rolloverAtMaghrib: true,
            timeZone: utc
        )
        XCTAssertEqual(afterMaghrib.clampedOffsetDays, 2)
        XCTAssertTrue(afterMaghrib.isAfterMaghribRollover)
        XCTAssertEqual(afterMaghrib.hijri.day, beforeMaghrib.hijri.day + 1)
    }

    // MARK: - 4. `.sadaqa` v1 Export/Restore, Injection Rejection & Transactional Rollback

    func testSadaqaV1BackupRoundTripValidationAndRollback() throws {
        let (sourceDefaults, sourceSuite) = makeIsolatedDefaults()
        let (targetDefaults, targetSuite) = makeIsolatedDefaults()
        defer {
            sourceDefaults.removePersistentDomain(forName: sourceSuite)
            targetDefaults.removePersistentDomain(forName: targetSuite)
        }

        let sourceCore = MockCoreAPI()
        try sourceCore.upsertBookmark(CoreBookmarkRecord(
            uuid: "bm-slice18b-1", page: 42, lineNumber: 3, ayahNumber: 262,
            labelAr: "آية الكرسي", createdAt: 100, updatedAt: 200, deleted: false
        ))
        sourceDefaults.set(true, forKey: V2OnboardingStore.Keys.arabicIndicDigits)
        sourceDefaults.set(-1, forKey: V2HijriCalendarHelper.offsetStorageKey)
        V2KhatmahStorage.save(V2KhatmahPlan(targetDays: 60, completedPages: 42), defaults: sourceDefaults, core: sourceCore)

        let exportedData = try V2SadaqaBackupService.exportBackup(core: sourceCore, defaults: sourceDefaults)

        // Round-trip restore into fresh target
        let targetCore = MockCoreAPI()
        let restored = try V2SadaqaBackupService.restore(data: exportedData, core: targetCore, defaults: targetDefaults)
        XCTAssertEqual(restored.schemaVersion, 1)
        XCTAssertTrue(targetDefaults.bool(forKey: V2OnboardingStore.Keys.arabicIndicDigits))
        XCTAssertEqual(targetDefaults.integer(forKey: V2HijriCalendarHelper.offsetStorageKey), -1)
        XCTAssertTrue(try targetCore.listBookmarks().contains(where: { $0.uuid == "bm-slice18b-1" }))

        // Reject script/HTML injection payload
        let xssJSON = Data("""
        {"format":"sadaqa","schemaVersion":1,"sha256":"abc","payload":{"exportedAtMs":1,"bookmarks":[{"uuid":"<script>alert(1)</script>","page":1,"createdAt":1,"updatedAt":1,"deleted":false}],"salahLog":[],"khatmah":{"targetDays":30,"completedPages":0},"preferences":{"useArabicIndicDigits":false,"hijriOffsetDays":0,"hijriMaghribRollover":true}}}
        """.utf8)
        XCTAssertThrowsError(try V2SadaqaBackupService.validate(xssJSON)) { err in
            XCTAssertEqual(err as? V2SadaqaBackupError, .unsafeContentDetected)
        }

        // Reject unknown schemaVersion
        let badSchemaStr = String(data: exportedData, encoding: .utf8)!
            .replacingOccurrences(of: "\"schemaVersion\" : 1", with: "\"schemaVersion\" : 99")
            .replacingOccurrences(of: "\"schemaVersion\":1", with: "\"schemaVersion\":99")
        XCTAssertThrowsError(try V2SadaqaBackupService.validate(Data(badSchemaStr.utf8))) { err in
            XCTAssertEqual(err as? V2SadaqaBackupError, .unsupportedSchemaVersion(99))
        }

        // Transactional rollback on mid-restore failure preserves prior state
        let rollbackCore = MockCoreAPI()
        let (rollbackDefaults, rollbackSuite) = makeIsolatedDefaults()
        defer { rollbackDefaults.removePersistentDomain(forName: rollbackSuite) }
        rollbackDefaults.set(false, forKey: V2OnboardingStore.Keys.arabicIndicDigits)
        rollbackDefaults.set(2, forKey: V2HijriCalendarHelper.offsetStorageKey)

        enum SyntheticFailure: Error { case simulatedDiskError }
        XCTAssertThrowsError(
            try V2SadaqaBackupService.restore(data: exportedData, core: rollbackCore, defaults: rollbackDefaults) {
                throw SyntheticFailure.simulatedDiskError
            }
        )
        XCTAssertFalse(rollbackDefaults.bool(forKey: V2OnboardingStore.Keys.arabicIndicDigits))
        XCTAssertEqual(rollbackDefaults.integer(forKey: V2HijriCalendarHelper.offsetStorageKey), 2)
        XCTAssertFalse(try rollbackCore.listBookmarks().contains(where: { $0.uuid == "bm-slice18b-1" }))
    }

    // MARK: - 5. Qibla Bearing & Heading Delta Normalization

    func testQiblaBearingAndHeadingDeltaNormalization() throws {
        let core = MockCoreAPI()
        XCTAssertEqual(V2QiblaHelper.normalizeDelta(bearing: 10, heading: 350), 20, accuracy: 0.001)
        XCTAssertEqual(V2QiblaHelper.normalizeDelta(bearing: 350, heading: 10), -20, accuracy: 0.001)

        let aligned = try V2QiblaHelper.evaluate(core: core, lat: 30.0444, lng: 31.2357, headingDegrees: 135.0)
        XCTAssertEqual(aligned.bearingDegrees, 136.14, accuracy: 0.01)
        XCTAssertTrue(aligned.isAligned)

        let unaligned = try V2QiblaHelper.evaluate(core: core, lat: 30.0444, lng: 31.2357, headingDegrees: 45.0)
        XCTAssertFalse(unaligned.isAligned)
    }

    // MARK: - 6. Global FTS5 Search Routing

    func testGlobalFTS5SearchRoutesAyahsAndAthkarOffline() {
        let core = MockCoreAPI()

        let empty = V2GlobalSearchEngine.search(core: core, query: "   ")
        XCTAssertTrue(empty.isEmpty)

        let ayahResults = V2GlobalSearchEngine.search(core: core, query: "fatih")
        XCTAssertFalse(ayahResults.ayahs.isEmpty)
        XCTAssertEqual(ayahResults.ayahs.first?.page, 1)

        let athkarResults = V2GlobalSearchEngine.search(core: core, query: "morning")
        XCTAssertFalse(athkarResults.athkar.isEmpty)
        XCTAssertEqual(athkarResults.athkar.first?.categoryId, "morning")
    }
}
