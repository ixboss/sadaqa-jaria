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

    func testSadaqaBackupHardeningRejectsPathTraversalOversizedZipBombAndBadSHA256() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let core = MockCoreAPI()
        try core.upsertBookmark(CoreBookmarkRecord(
            uuid: "bm-hardening-1", page: 18, lineNumber: 2, ayahNumber: 120,
            labelAr: "سورة البقرة", createdAt: 100, updatedAt: 200, deleted: false
        ))
        try core.logSalahState(CoreSalahLogEntry(
            uuid: "salah-hardening-1", dayKey: "2026-03-15", prayerName: .fajr,
            status: .prayed, loggedAt: 100, updatedAt: 200, deleted: false
        ))
        let validJSON = try V2SadaqaBackupService.exportBackup(
            core: core, defaults: defaults, salahDayKeys: ["2026-03-15"]
        )

        // 1. Valid ZIP-wrapped .sadaqa v1 archive round-trips cleanly
        let validZip = V2SadaqaBackupService.packageBackupAsZip(validJSON, entryName: "backup.json")
        let decodedZip = try V2SadaqaBackupService.validate(validZip)
        XCTAssertEqual(decodedZip.schemaVersion, 1)
        XCTAssertTrue(decodedZip.payload.bookmarks.contains(where: { $0.uuid == "bm-hardening-1" && $0.page == 18 }))
        XCTAssertTrue(decodedZip.payload.salahLog.contains(where: { $0.uuid == "salah-hardening-1" }))

        // 2. Reject path traversal (../) in ZIP archive entry
        let traversalZip = V2SadaqaBackupService.packageBackupAsZip(validJSON, entryName: "../evil.json")
        XCTAssertThrowsError(try V2SadaqaBackupService.validate(traversalZip)) { err in
            XCTAssertEqual(err as? V2SadaqaBackupError, .pathTraversalDetected("../evil.json"))
        }

        // 3. Reject absolute path (/etc/passwd) in ZIP archive entry
        let absoluteZip = V2SadaqaBackupService.packageBackupAsZip(validJSON, entryName: "/etc/passwd")
        XCTAssertThrowsError(try V2SadaqaBackupService.validate(absoluteZip)) { err in
            XCTAssertEqual(err as? V2SadaqaBackupError, .pathTraversalDetected("/etc/passwd"))
        }

        // 4. Reject path traversal inside JSON record identifier
        let validEnv = try JSONDecoder().decode(V2SadaqaBackupEnvelope.self, from: validJSON)
        let badBm = V2BackupBookmark(
            uuid: "../escape-id", page: 1, lineNumber: nil, ayahNumber: nil,
            labelAr: nil, createdAt: 1, updatedAt: 2, deleted: false
        )
        let badPayload = V2SadaqaBackupPayload(
            exportedAtMs: validEnv.payload.exportedAtMs,
            bookmarks: [badBm],
            salahLog: [],
            khatmah: validEnv.payload.khatmah,
            preferences: validEnv.payload.preferences
        )
        let badHash = try V2SadaqaBackupService.computeSHA256(for: badPayload)
        let badJSON = try JSONEncoder().encode(V2SadaqaBackupEnvelope(
            format: "sadaqa", schemaVersion: 1, sha256: badHash, payload: badPayload
        ))
        XCTAssertThrowsError(try V2SadaqaBackupService.validate(badJSON)) { err in
            XCTAssertEqual(err as? V2SadaqaBackupError, .pathTraversalDetected("../escape-id"))
        }

        // 5. Reject oversized payload (>50 MB cap)
        let oversized = Data(count: V2SadaqaBackupEnvelope.maxDecompressedBytes + 1)
        XCTAssertThrowsError(try V2SadaqaBackupService.validate(oversized)) { err in
            XCTAssertEqual(err as? V2SadaqaBackupError, .oversizedPayload(V2SadaqaBackupEnvelope.maxDecompressedBytes + 1))
        }

        // 6. Reject Zip Bomb exceeding max entry count (>64 entries)
        let tooManyEntries = (0..<(V2SadaqaBackupEnvelope.maxArchiveEntryCount + 1)).map { idx in
            (name: "entry-\(idx).txt", data: Data("x".utf8))
        }
        let bombZip = V2SadaqaBackupService.packageEntriesAsZip(tooManyEntries)
        XCTAssertThrowsError(try V2SadaqaBackupService.validate(bombZip)) { err in
            XCTAssertEqual(
                err as? V2SadaqaBackupError,
                .archiveEntryLimitExceeded(V2SadaqaBackupEnvelope.maxArchiveEntryCount + 1)
            )
        }

        // 7. Reject tampered SHA-256 checksum (raw JSON and ZIP)
        let badChecksumEnv = V2SadaqaBackupEnvelope(
            format: "sadaqa",
            schemaVersion: 1,
            sha256: String(repeating: "0", count: 64),
            payload: validEnv.payload
        )
        let badChecksumJSON = try JSONEncoder().encode(badChecksumEnv)
        XCTAssertThrowsError(try V2SadaqaBackupService.validate(badChecksumJSON)) { err in
            XCTAssertEqual(err as? V2SadaqaBackupError, .checksumMismatch)
        }
        let badChecksumZip = V2SadaqaBackupService.packageBackupAsZip(badChecksumJSON)
        XCTAssertThrowsError(try V2SadaqaBackupService.validate(badChecksumZip)) { err in
            XCTAssertEqual(err as? V2SadaqaBackupError, .checksumMismatch)
        }

        // 8. Transactional rollback also restores bookmarks & salahLog on failure
        let rollbackCore = MockCoreAPI()
        enum SyntheticRollbackErr: Error { case forced }
        XCTAssertThrowsError(
            try V2SadaqaBackupService.restore(data: validZip, core: rollbackCore, defaults: defaults) {
                throw SyntheticRollbackErr.forced
            }
        )
        let activeSalahAfterRollback = try rollbackCore.getSalahLog(forDay: "2026-03-15").filter { !$0.deleted }
        XCTAssertTrue(activeSalahAfterRollback.isEmpty)
        let activeBookmarksAfterRollback = try rollbackCore.listBookmarks()
        XCTAssertFalse(activeBookmarksAfterRollback.contains(where: { $0.uuid == "bm-hardening-1" }))
        XCTAssertTrue(activeBookmarksAfterRollback.contains(where: { $0.uuid == "mock-bm-01" }))
    }

    func testDiagnosticSnapshotContainsZeroPIIOrCoordinates() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let diagnostics = V2MetricKitDiagnosticsManager(defaults: defaults)
        diagnostics.recordSummary(
            crashCount: 1,
            hangCount: 2,
            cpuExceptionCount: 0,
            diskWriteExceptionCount: 0,
            at: Date(timeIntervalSince1970: 1_743_465_600)
        )

        let snapshot = V2DiagnosticSnapshot.current(
            defaults: defaults,
            localeIdentifier: "ar",
            diagnosticsManager: diagnostics
        )
        let jsonText = snapshot.sanitizedJSONString()
        let obj = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(jsonText.utf8)) as? [String: Any]
        )

        let expectedKeys: Set<String> = [
            "appVersion", "buildNumber", "iosVersion", "deviceModel",
            "dbSchemaVersion", "locale", "metricKitStatus"
        ]
        XCTAssertEqual(Set(obj.keys), expectedKeys)
        XCTAssertEqual(snapshot.dbSchemaVersion, "v1")
        XCTAssertEqual(snapshot.locale, "ar")
        XCTAssertTrue(snapshot.metricKitStatus.contains("crashes=1"))
        XCTAssertTrue(snapshot.metricKitStatus.contains("hangs=2"))

        let lowered = jsonText.lowercased()
        let forbiddenPIIAndCoordTokens = [
            "latitude", "longitude", "\"lat\"", "\"lng\"", "coordinate", "gps",
            "city", "email", "phone", "username", "devicename",
            "bookmark", "note", "dua", "ipaddress", "deviceid", "idfa", "idfv"
        ]
        for token in forbiddenPIIAndCoordTokens {
            XCTAssertFalse(lowered.contains(token), "Diagnostic snapshot leaked forbidden token: \(token)")
        }

        XCTAssertEqual(V2LegalURLs.privacyPolicy.absoluteString, "https://ixboss.github.io/sadaqa-jaria/privacy.html")
        XCTAssertEqual(V2LegalURLs.support.absoluteString, "https://ixboss.github.io/sadaqa-jaria/support.html")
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

    // MARK: - 7. Wave 2.7B 3-Mode Khatmah Planner, Auto-Rebalance & Arabic Qiraati

    func testWave27BKhatmahThreeModesAndAutoRebalanceEdgeCases() throws {
        let utc = TimeZone(secondsFromGMT: 0) ?? .current
        let day0 = makeUTCDate(year: 2026, month: 3, day: 1, hour: 9)
        let day10 = makeUTCDate(year: 2026, month: 3, day: 11, hour: 9)
        let day29 = makeUTCDate(year: 2026, month: 3, day: 30, hour: 9)

        // Mode 1 (By Duration): 30 days at page 0 -> 604/30 = 20.133 -> ceil 21 pages/day
        let m1 = V2KhatmahPlannerState(mode: .byDuration, targetDays: 30, completedPages: 0, startDateEpochSec: day0.timeIntervalSince1970)
        let s1 = V2KhatmahPlannerEngine.evaluate(m1, now: day0, timeZone: utc)
        XCTAssertEqual(s1.adjustedDailyPages, 21)
        XCTAssertEqual(s1.baseDailyPagesExact, 604.0 / 30.0, accuracy: 0.001)
        XCTAssertEqual(s1.paceStatus, .onTrack)

        // Mode 2 (By Daily Target): 1 juz/day -> 30 days + Hijri & Gregorian finish strings
        let m2 = V2KhatmahPlannerState(mode: .byDailyTarget, targetUnit: .juz, targetAmount: 1, completedPages: 0, startDateEpochSec: day0.timeIntervalSince1970)
        let s2 = V2KhatmahPlannerEngine.evaluate(m2, now: day0, timeZone: utc)
        XCTAssertEqual(s2.remainingDays, 30)
        XCTAssertFalse(s2.projectedFinishHijriAr.isEmpty)
        XCTAssertFalse(s2.projectedFinishGregorianEn.isEmpty)

        // Mode 3 (Per-Prayer Split): 20 pages/day -> [4, 4, 4, 4, 4] + per-date toggle persistence
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var m3 = V2KhatmahPlannerState(mode: .perPrayer, perPrayerDailyPages: 20, completedPages: 0, startDateEpochSec: day0.timeIntervalSince1970)
        let s3 = V2KhatmahPlannerEngine.evaluate(m3, now: day0, timeZone: utc)
        XCTAssertEqual(s3.prayerSplit.map(\.pages), [4, 4, 4, 4, 4])
        let key = V2KhatmahPlannerEngine.dayKey(for: day0, timeZone: utc)
        m3.togglePrayer(.fajr, dayKey: key, slotPages: 4)
        V2KhatmahPlannerStorage.save(m3, defaults: defaults, core: MockCoreAPI(initialProgress: nil))
        let reloaded = V2KhatmahPlannerStorage.load(defaults: defaults, core: nil)
        XCTAssertTrue(reloaded.completedSlots(forDayKey: key).contains(.fajr))
        XCTAssertEqual(reloaded.completedPages, 4)

        // Auto-Rebalance: behind schedule (day 10 of 30, 100p read -> 504p / 20d = 26p/day)
        let behind = V2KhatmahPlannerState(mode: .byDuration, targetDays: 30, completedPages: 100, startDateEpochSec: day0.timeIntervalSince1970)
        let sBehind = V2KhatmahPlannerEngine.evaluate(behind, now: day10, timeZone: utc)
        XCTAssertEqual(sBehind.adjustedDailyPages, 26)
        XCTAssertTrue(sBehind.isRebalanced)
        if case .behind(let delta) = sBehind.paceStatus { XCTAssertGreaterThan(delta, 0) } else { XCTFail("Expected behind status") }

        // Auto-Rebalance: ahead of schedule (day 10 of 30, 300p read -> 304p / 20d = 16p/day)
        let ahead = V2KhatmahPlannerState(mode: .byDuration, targetDays: 30, completedPages: 300, startDateEpochSec: day0.timeIntervalSince1970)
        let sAhead = V2KhatmahPlannerEngine.evaluate(ahead, now: day10, timeZone: utc)
        XCTAssertEqual(sAhead.adjustedDailyPages, 16)
        if case .ahead(let delta) = sAhead.paceStatus { XCTAssertGreaterThan(delta, 0) } else { XCTFail("Expected ahead status") }

        // Edge cases: 1 day left & completed (page 604)
        let oneDayLeft = V2KhatmahPlannerState(mode: .byDuration, targetDays: 30, completedPages: 554, startDateEpochSec: day0.timeIntervalSince1970)
        let sOneDay = V2KhatmahPlannerEngine.evaluate(oneDayLeft, now: day29, timeZone: utc)
        XCTAssertEqual(sOneDay.remainingDays, 1)
        XCTAssertEqual(sOneDay.adjustedDailyPages, 50)

        let done = V2KhatmahPlannerState(mode: .byDuration, targetDays: 30, completedPages: 604, startDateEpochSec: day0.timeIntervalSince1970)
        let sDone = V2KhatmahPlannerEngine.evaluate(done, now: day10, timeZone: utc)
        XCTAssertEqual(sDone.remainingPages, 0)
        XCTAssertEqual(sDone.adjustedDailyPages, 0)
        XCTAssertEqual(sDone.paceStatus, .completed)
    }

    func testWave27BArabicQiraatiSubtitleHasZeroLatinSurahNames() {
        let baqarah = V2MushafCatalog.surah(forPage: 2)
        let arSubtitle = V2MushafHubView.qiraatiSubtitle(surah: baqarah, juz: 1, isArabic: true, useArabicIndic: false)
        XCTAssertTrue(arSubtitle.contains("الجزء 1"))
        XCTAssertNil(arSubtitle.range(of: "[A-Za-z]", options: .regularExpression), "Arabic Qiraati subtitle leaked Latin text: \(arSubtitle)")

        let enSubtitle = V2MushafHubView.qiraatiSubtitle(surah: baqarah, juz: 1, isArabic: false, useArabicIndic: false)
        XCTAssertTrue(enSubtitle.hasPrefix("Juz 1"))
        XCTAssertTrue(enSubtitle.contains(baqarah.nameEn))
    }

    func testWave28KhatmahPlannerThumbZoneErgonomicsContract() throws {
        let viewURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Core/V2/V2KhatmahPlannerView.swift")
        let src = try String(contentsOf: viewURL, encoding: .utf8)
        for token in [".safeAreaInset(edge: .bottom", "bottomSummaryActionRail", ".ultraThinMaterial", "Spacer(minLength:"] { XCTAssertTrue(src.contains(token), "Missing Khatmah ergonomics token: \(token)") }
    }

    // MARK: - 8. `.sadaqa` v1 Backup Ayah Notes Round-Trip & Legacy Compatibility

    @MainActor
    func testSadaqaV1BackupAyahNotesRoundTripRollbackAndLegacyCompatibility() throws {
        let (sourceDefaults, sourceSuite) = makeIsolatedDefaults()
        let (targetDefaults, targetSuite) = makeIsolatedDefaults()
        defer {
            sourceDefaults.removePersistentDomain(forName: sourceSuite)
            targetDefaults.removePersistentDomain(forName: targetSuite)
        }

        let sourceCore = MockCoreAPI()
        let sourceNotes = V2AyahNotesStore(defaults: sourceDefaults)
        sourceNotes.upsert(
            surah: 2, ayah: 255, page: 42,
            text: "تأمل في اسم الله الحي القيوم",
            now: Date(timeIntervalSince1970: 1_700_100_000)
        )
        sourceNotes.upsert(
            surah: 18, ayah: 10, page: 294,
            text: "دعاء أهل الكهف بالرحمة والرشد",
            now: Date(timeIntervalSince1970: 1_700_200_000)
        )

        // 1. Export includes ayahNotes and round-trips into a fresh target
        let exportedData = try V2SadaqaBackupService.exportBackup(core: sourceCore, defaults: sourceDefaults)
        let targetCore = MockCoreAPI()
        let restoredEnv = try V2SadaqaBackupService.restore(data: exportedData, core: targetCore, defaults: targetDefaults)
        XCTAssertEqual(restoredEnv.payload.ayahNotes?.count, 2)

        let targetNotes = V2AyahNotesStore(defaults: targetDefaults)
        XCTAssertEqual(targetNotes.allNotes.map(\.id), ["18:10", "2:255"])
        XCTAssertEqual(targetNotes.note(for: 2, ayah: 255)?.text, "تأمل في اسم الله الحي القيوم")
        XCTAssertEqual(targetNotes.note(for: 18, ayah: 10)?.pageNumber, 294)

        // 2. Transactional rollback restores previous ayahNotes on failure
        let (rollbackDefaults, rollbackSuite) = makeIsolatedDefaults()
        defer { rollbackDefaults.removePersistentDomain(forName: rollbackSuite) }
        let priorNotes = V2AyahNotesStore(defaults: rollbackDefaults)
        priorNotes.upsert(surah: 1, ayah: 1, page: 1, text: "ملاحظة قديمة", now: Date(timeIntervalSince1970: 1_700_000_000))

        enum SyntheticNotesRollbackError: Error { case forced }
        XCTAssertThrowsError(
            try V2SadaqaBackupService.restore(data: exportedData, core: MockCoreAPI(), defaults: rollbackDefaults) {
                throw SyntheticNotesRollbackError.forced
            }
        )
        let afterRollback = V2AyahNotesStore(defaults: rollbackDefaults)
        XCTAssertEqual(afterRollback.allNotes.map(\.id), ["1:1"])
        XCTAssertEqual(afterRollback.note(for: 1, ayah: 1)?.text, "ملاحظة قديمة")

        // 3. Strictly backward-compatible: legacy v1 payload WITHOUT ayahNotes decodes & restores cleanly
        let legacyPayload = V2SadaqaBackupPayload(
            exportedAtMs: 1_700_000_000_000,
            bookmarks: [
                V2BackupBookmark(
                    uuid: "legacy-bm-1", page: 10, lineNumber: 1, ayahNumber: 70,
                    labelAr: "سورة البقرة", createdAt: 100, updatedAt: 200, deleted: false
                )
            ],
            salahLog: [],
            khatmah: V2KhatmahPlan(targetDays: 30, completedPages: 10),
            preferences: V2BackupPreferences(
                useArabicIndicDigits: false,
                hijriOffsetDays: 0,
                hijriMaghribRollover: true
            ),
            ayahNotes: nil
        )
        let legacyHash = try V2SadaqaBackupService.computeSHA256(for: legacyPayload)
        let legacyJSON = Data("""
        {
          "format": "sadaqa",
          "schemaVersion": 1,
          "sha256": "\(legacyHash)",
          "payload": {
            "exportedAtMs": 1700000000000,
            "bookmarks": [
              {
                "uuid": "legacy-bm-1",
                "page": 10,
                "lineNumber": 1,
                "ayahNumber": 70,
                "labelAr": "سورة البقرة",
                "createdAt": 100,
                "updatedAt": 200,
                "deleted": false
              }
            ],
            "salahLog": [],
            "khatmah": {
              "targetDays": 30,
              "completedPages": 10
            },
            "preferences": {
              "useArabicIndicDigits": false,
              "hijriOffsetDays": 0,
              "hijriMaghribRollover": true
            }
          }
        }
        """.utf8)

        let legacyTargetCore = MockCoreAPI()
        let decodedLegacy = try V2SadaqaBackupService.restore(
            data: legacyJSON,
            core: legacyTargetCore,
            defaults: targetDefaults
        )
        XCTAssertNil(decodedLegacy.payload.ayahNotes)
        XCTAssertTrue(try legacyTargetCore.listBookmarks().contains(where: { $0.uuid == "legacy-bm-1" }))
        // Existing notes remain untouched when restoring a legacy backup that has no ayahNotes key
        XCTAssertEqual(V2AyahNotesStore(defaults: targetDefaults).allNotes.count, 2)
    }
}
