// ============================================================================
// V2Slice15WidgetTests.swift — Contract tests for Phase 1 Slice 1.5b:
// 1. Pure-JSON timeline generation across prayer boundaries + .after reload
// 2. Safe non-inverted Text(timerInterval:) bounds on past/expired timestamps
// 3. Missing-snapshot placeholder fallback & stale snapshot graceful handling
// 4. Global 123 / Arabic-Indic (١٢٣) propagation from widget_snapshot.json
// 5. Static guard: zero SQLite/GRDB/Adhan/SadaqaCoreFFI/ActivityKit in Widgets/V2
// ============================================================================

import Foundation
import XCTest
@testable import SadaqaJaria

final class V2Slice15WidgetTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sadaqa-slice15b-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func makeSampleSnapshot(
        baseDate: Date,
        useArabicIndicDigits: Bool
    ) -> CoreWidgetSnapshot {
        let baseMs = Int64(baseDate.timeIntervalSince1970 * 1000.0)
        let fajrMs = baseMs - 6 * 3_600_000
        let sunriseMs = baseMs - 4 * 3_600_000
        let dhuhrMs = baseMs - 1 * 3_600_000
        let asrMs = baseMs + 1 * 3_600_000
        let maghribMs = baseMs + 4 * 3_600_000
        let ishaMs = baseMs + 6 * 3_600_000

        let fmt: (String) -> String = { V2WidgetDigitStyle.formatDigits($0, useArabicIndic: useArabicIndicDigits) }

        return CoreWidgetSnapshot(
            schemaVersion: 1,
            generatedAtMs: baseMs,
            cityName: "القاهرة",
            timezone: "Africa/Cairo",
            hijriDateLabel: fmt("15 رمضان 1447"),
            useArabicIndicDigits: useArabicIndicDigits,
            nextPrayer: .asr,
            nextPrayerAtMs: asrMs,
            nextPrayerFormatted: fmt("3:30 PM"),
            prayers: [
                CoreWidgetPrayerItem(name: .fajr, atMs: fajrMs, formatted: fmt("4:40 AM")),
                CoreWidgetPrayerItem(name: .sunrise, atMs: sunriseMs, formatted: fmt("6:05 AM")),
                CoreWidgetPrayerItem(name: .dhuhr, atMs: dhuhrMs, formatted: fmt("12:05 PM")),
                CoreWidgetPrayerItem(name: .asr, atMs: asrMs, formatted: fmt("3:30 PM")),
                CoreWidgetPrayerItem(name: .maghrib, atMs: maghribMs, formatted: fmt("6:05 PM")),
                CoreWidgetPrayerItem(name: .isha, atMs: ishaMs, formatted: fmt("7:20 PM"))
            ]
        )
    }

    // MARK: - 1. Timeline Generation Across Prayer Boundaries

    func testTimelineGeneratesEntriesAcrossUpcomingPrayerBoundaries() throws {
        let core = MockCoreAPI()
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let now = Date(timeIntervalSince1970: 1_773_576_000) // fixed reference instant
        let snapshot = makeSampleSnapshot(baseDate: now, useArabicIndicDigits: false)
        let fileURL = tempDir.appendingPathComponent(WidgetSnapshotReader.defaultFileName)
        try core.writeWidgetSnapshotAtomic(path: fileURL.path, snapshot: snapshot)

        let builder = V2WidgetTimelineBuilder(baseURL: tempDir)
        let plan = builder.buildTimelinePlan(now: now)

        // Three upcoming prayers: Asr (+1h), Maghrib (+4h), Isha (+6h)
        XCTAssertEqual(plan.entries.count, 3)
        XCTAssertEqual(plan.entries[0].nextPrayer, .asr)
        XCTAssertEqual(plan.entries[0].date, now)
        XCTAssertEqual(plan.entries[1].nextPrayer, .maghrib)
        XCTAssertEqual(plan.entries[1].date, plan.entries[0].nextPrayerDate)
        XCTAssertEqual(plan.entries[2].nextPrayer, .isha)
        XCTAssertEqual(plan.entries[2].date, plan.entries[1].nextPrayerDate)

        // Five daily prayers excludes sunrise
        XCTAssertEqual(plan.entries[0].fiveDailyPrayers.count, 5)
        XCTAssertFalse(plan.entries[0].fiveDailyPrayers.contains(where: { $0.name == .sunrise }))

        // Reload policy date aligns with final scheduled prayer transition
        XCTAssertEqual(plan.reloadDate, plan.entries[2].nextPrayerDate)
        XCTAssertFalse(plan.entries[0].isPlaceholder)
        XCTAssertFalse(plan.entries[0].isStale)
    }

    // MARK: - 2. Safe Non-Inverted Text(timerInterval:) Bounds

    func testSafeCountdownRangeNeverInvertsOnExpiredTimestamps() {
        let now = Date(timeIntervalSince1970: 1_773_576_000)
        let past = now.addingTimeInterval(-3600)
        let future = now.addingTimeInterval(1800)

        let expiredRange = V2WidgetCountdownRange.safeRange(from: now, to: past)
        XCTAssertLessThanOrEqual(expiredRange.lowerBound, expiredRange.upperBound)
        XCTAssertEqual(expiredRange.lowerBound, now)
        XCTAssertEqual(expiredRange.upperBound, now)
        XCTAssertTrue(V2WidgetCountdownRange.isExpired(at: now, target: past))
        XCTAssertTrue(V2WidgetCountdownRange.isExpired(at: now, target: now))

        let activeRange = V2WidgetCountdownRange.safeRange(from: now, to: future)
        XCTAssertEqual(activeRange.lowerBound, now)
        XCTAssertEqual(activeRange.upperBound, future)
        XCTAssertFalse(V2WidgetCountdownRange.isExpired(at: now, target: future))
    }

    // MARK: - 3. Missing & Stale Snapshot Fallbacks

    func testMissingSnapshotReturnsPlaceholderFallback() throws {
        let emptyDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: emptyDir) }

        let now = Date(timeIntervalSince1970: 1_773_576_000)
        let builder = V2WidgetTimelineBuilder(baseURL: emptyDir)
        let plan = builder.buildTimelinePlan(now: now)

        XCTAssertEqual(plan.entries.count, 1)
        let entry = try XCTUnwrap(plan.entries.first)
        XCTAssertTrue(entry.isPlaceholder)
        XCTAssertFalse(entry.cityName.isEmpty)
        XCTAssertLessThanOrEqual(entry.countdownRange.lowerBound, entry.countdownRange.upperBound)
        XCTAssertGreaterThan(plan.reloadDate, now)
    }

    func testStaleSnapshotAllPrayersInPastDoesNotTrap() throws {
        let core = MockCoreAPI()
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let yesterday = Date(timeIntervalSince1970: 1_773_489_600)
        let now = yesterday.addingTimeInterval(24 * 3600)
        let snapshot = makeSampleSnapshot(baseDate: yesterday, useArabicIndicDigits: false)
        let fileURL = tempDir.appendingPathComponent(WidgetSnapshotReader.defaultFileName)
        try core.writeWidgetSnapshotAtomic(path: fileURL.path, snapshot: snapshot)

        let builder = V2WidgetTimelineBuilder(baseURL: tempDir)
        let plan = builder.buildTimelinePlan(now: now)

        XCTAssertEqual(plan.entries.count, 1)
        let entry = try XCTUnwrap(plan.entries.first)
        XCTAssertTrue(entry.isStale)
        XCTAssertTrue(entry.isCountdownExpired)
        XCTAssertLessThanOrEqual(entry.countdownRange.lowerBound, entry.countdownRange.upperBound)
        XCTAssertGreaterThan(plan.reloadDate, now)
    }

    // MARK: - 4. Global 123 / Arabic-Indic (١٢٣) Propagation

    func testDigitPreferencePropagatesFromWidgetSnapshotJson() throws {
        let core = MockCoreAPI()
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let now = Date(timeIntervalSince1970: 1_773_576_000)
        let fileURL = tempDir.appendingPathComponent(WidgetSnapshotReader.defaultFileName)
        let builder = V2WidgetTimelineBuilder(baseURL: tempDir)

        // Western 123
        let westernSnapshot = makeSampleSnapshot(baseDate: now, useArabicIndicDigits: false)
        try core.writeWidgetSnapshotAtomic(path: fileURL.path, snapshot: westernSnapshot)
        let westernEntry = builder.buildCurrentEntry(now: now)
        XCTAssertFalse(westernEntry.useArabicIndicDigits)
        XCTAssertEqual(westernEntry.displayLocale, V2WidgetDigitStyle.westernLocale)
        XCTAssertEqual(westernEntry.nextPrayerFormatted, "3:30 PM")

        // Arabic-Indic ١٢٣
        let arabicSnapshot = makeSampleSnapshot(baseDate: now, useArabicIndicDigits: true)
        try core.writeWidgetSnapshotAtomic(path: fileURL.path, snapshot: arabicSnapshot)
        let arabicEntry = builder.buildCurrentEntry(now: now)
        XCTAssertTrue(arabicEntry.useArabicIndicDigits)
        XCTAssertEqual(arabicEntry.displayLocale, V2WidgetDigitStyle.arabicIndicLocale)
        XCTAssertEqual(arabicEntry.nextPrayerFormatted, "٣:٣٠ PM")
        XCTAssertTrue(arabicEntry.hijriDateLabel.contains("١٥"))
    }

    // MARK: - 5. Static Guard: Zero Forbidden Imports in Widgets/V2

    func testWidgetsV2ContainsZeroForbiddenImports() throws {
        let testsFile = URL(fileURLWithPath: #filePath)
        let iosRoot = testsFile.deletingLastPathComponent().deletingLastPathComponent()
        let widgetFiles = [
            iosRoot.appendingPathComponent("Widgets/V2/V2PrayerWidgets.swift"),
            iosRoot.appendingPathComponent("Widgets/WidgetSnapshotReader.swift"),
            iosRoot.appendingPathComponent("Core/V2/V2WidgetTimelineBuilder.swift")
        ]

        guard FileManager.default.fileExists(atPath: widgetFiles[0].path) else {
            throw XCTSkip("Source tree not mounted in test runner sandbox")
        }

        let forbiddenImports = [
            "import SQLite3",
            "import GRDB",
            "import Adhan",
            "import sadaqa_coreFFI",
            "import SadaqaCoreFFI",
            "import ActivityKit"
        ]

        for url in widgetFiles {
            let source = try String(contentsOf: url, encoding: .utf8)
            for forbidden in forbiddenImports {
                XCTAssertFalse(
                    source.contains(forbidden),
                    "\(url.lastPathComponent) must not contain '\(forbidden)'"
                )
            }
        }
    }
}
