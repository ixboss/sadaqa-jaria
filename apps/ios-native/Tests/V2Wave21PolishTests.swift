// ============================================================================
// V2Wave21PolishTests.swift — Contract tests for Wave 2.1a & Wave 2.1b:
// 1. RTL Mushaf Scrubber math (t=0 -> 604, t=1 -> 1) & 40pt Fine Mode (1p/8pt)
// 2. Post-Isha "فجر الغد" / "Tomorrow's Fajr" guard & nil activePrayerIndex
// 3. 114-Surah Search hits ("سورة الكهف" / "الكهف" -> p. 293) & U+06DD rosettes
// 4. .systemLarge inclusion, .widgetAccentable(), & UthmanicHafs in PrayerWidgets
// 5. Static import guard: zero SQLite/GRDB/Adhan/Rust/ActivityKit in Widgets/V2
// ============================================================================

import Foundation
import SwiftUI
import XCTest
@testable import SadaqaJaria

final class V2Wave21PolishTests: XCTestCase {

    // MARK: - 1. RTL Mushaf Scrubber & 40pt Fine Mode Math

    func testRTLMushafScrubberCoarseAndFineModeMath() {
        let width: CGFloat = 300

        // RTL mapping: left endpoint (t=0, x=0) = page 604; right endpoint (t=1, x=width) = page 1
        XCTAssertEqual(V2MushafScrubberMath.rtlPage(forX: 0, width: width), 604)
        XCTAssertEqual(V2MushafScrubberMath.rtlPage(forX: width, width: width), 1)
        XCTAssertEqual(V2MushafScrubberMath.rtlPage(forX: -40, width: width), 604)
        XCTAssertEqual(V2MushafScrubberMath.rtlPage(forX: width + 40, width: width), 1)
        XCTAssertEqual(V2MushafScrubberMath.rtlPage(forX: width * 0.5, width: width), 303)

        // Inverse X mapping
        XCTAssertEqual(V2MushafScrubberMath.rtlX(forPage: 1, width: width), width, accuracy: 0.01)
        XCTAssertEqual(V2MushafScrubberMath.rtlX(forPage: 604, width: width), 0, accuracy: 0.01)

        // 40pt Fine Mode contract: 1 page per 8pt horizontal travel, clamped to 1...604
        XCTAssertEqual(V2MushafScrubberMath.fineModeLiftThreshold, 40.0, accuracy: 0.001)
        XCTAssertEqual(V2MushafScrubberMath.fineModePointsPerPage, 8.0, accuracy: 0.001)
        XCTAssertEqual(V2MushafScrubberMath.fineModePage(anchorPage: 42, anchorX: 150, currentX: 142), 43)
        XCTAssertEqual(V2MushafScrubberMath.fineModePage(anchorPage: 42, anchorX: 150, currentX: 166), 40)
        XCTAssertEqual(V2MushafScrubberMath.fineModePage(anchorPage: 2, anchorX: 150, currentX: 250), 1)
        XCTAssertEqual(V2MushafScrubberMath.fineModePage(anchorPage: 603, anchorX: 150, currentX: 50), 604)

        // Bubble center clamping inside rail bounds
        XCTAssertEqual(V2MushafScrubberMath.clampedBubbleCenterX(thumbX: 5, railWidth: 300, bubbleWidth: 120), 60, accuracy: 0.01)
        XCTAssertEqual(V2MushafScrubberMath.clampedBubbleCenterX(thumbX: 295, railWidth: 300, bubbleWidth: 120), 240, accuracy: 0.01)
    }

    // MARK: - 2. Post-Isha "فجر الغد" Guard & Active Prayer Index

    func testPostIshaTomorrowsFajrGuardAndActivePrayerIndex() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "Africa/Cairo"))

        let fajr = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 4, minute: 40)))
        let sunrise = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 6, minute: 5)))
        let dhuhr = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 12, minute: 5)))
        let asr = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 15, minute: 30)))
        let maghrib = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 18, minute: 5)))
        let isha = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 19, minute: 20)))
        let tomorrowFajr = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 16, hour: 4, minute: 39)))

        let prayers: [WidgetSnapshotPrayerItem] = [
            WidgetSnapshotPrayerItem(name: .fajr, atMs: Int64(fajr.timeIntervalSince1970 * 1000), formatted: "4:40 AM"),
            WidgetSnapshotPrayerItem(name: .sunrise, atMs: Int64(sunrise.timeIntervalSince1970 * 1000), formatted: "6:05 AM"),
            WidgetSnapshotPrayerItem(name: .dhuhr, atMs: Int64(dhuhr.timeIntervalSince1970 * 1000), formatted: "12:05 PM"),
            WidgetSnapshotPrayerItem(name: .asr, atMs: Int64(asr.timeIntervalSince1970 * 1000), formatted: "3:30 PM"),
            WidgetSnapshotPrayerItem(name: .maghrib, atMs: Int64(maghrib.timeIntervalSince1970 * 1000), formatted: "6:05 PM"),
            WidgetSnapshotPrayerItem(name: .isha, atMs: Int64(isha.timeIntervalSince1970 * 1000), formatted: "7:20 PM")
        ]

        // Daytime check (before Asr) -> highlights Asr at index 2
        let beforeAsr = asr.addingTimeInterval(-30 * 60)
        let dayPayload = WidgetSnapshotPayload(
            schemaVersion: 1, generatedAtMs: Int64(beforeAsr.timeIntervalSince1970 * 1000),
            cityName: "القاهرة", timezone: "Africa/Cairo", hijriDateLabel: "26 رمضان 1447",
            useArabicIndicDigits: false, nextPrayer: .asr,
            nextPrayerAtMs: Int64(asr.timeIntervalSince1970 * 1000), nextPrayerFormatted: "3:30 PM",
            prayers: prayers
        )
        let dayEntry = try XCTUnwrap(V2WidgetTimelineBuilder().buildPlan(from: dayPayload, now: beforeAsr).entries.first)
        XCTAssertFalse(dayEntry.isPostIsha)
        XCTAssertEqual(dayEntry.nextPrayerDisplayLabelAr, "العصر")
        XCTAssertEqual(dayEntry.countdownHeaderLabelAr, "باقٍ على العصر")
        XCTAssertEqual(dayEntry.activePrayerIndex, 2)

        // Post-Isha check (1h after Isha, targeting Tomorrow's Fajr) -> "فجر الغد" + activePrayerIndex == nil
        let afterIsha = isha.addingTimeInterval(60 * 60)
        let nightPayload = WidgetSnapshotPayload(
            schemaVersion: 1, generatedAtMs: Int64(afterIsha.timeIntervalSince1970 * 1000),
            cityName: "القاهرة", timezone: "Africa/Cairo", hijriDateLabel: "27 رمضان 1447",
            useArabicIndicDigits: false, nextPrayer: .fajr,
            nextPrayerAtMs: Int64(tomorrowFajr.timeIntervalSince1970 * 1000), nextPrayerFormatted: "4:39 AM",
            prayers: prayers
        )
        let nightEntry = try XCTUnwrap(V2WidgetTimelineBuilder().buildPlan(from: nightPayload, now: afterIsha).entries.first)
        XCTAssertTrue(nightEntry.isPostIsha)
        XCTAssertEqual(nightEntry.nextPrayer, .fajr)
        XCTAssertEqual(nightEntry.nextPrayerDisplayLabelAr, "فجر الغد")
        XCTAssertEqual(nightEntry.nextPrayerDisplayLabelEn, "Tomorrow's Fajr")
        XCTAssertEqual(nightEntry.countdownHeaderLabelAr, "فجر الغد")
        XCTAssertNil(nightEntry.activePrayerIndex, "Post-Isha must NOT highlight today's already-passed Fajr column")
    }

    // MARK: - 3. Surah Search Hits & U+06DD Rosette Accessibility

    func testSurahSearchHitsAndOrnamentalRosetteContract() {
        let kahfFull = V2GlobalSearchEngine.matchSurahs(query: "سورة الكهف")
        XCTAssertEqual(kahfFull.first?.number, 18)
        XCTAssertEqual(kahfFull.first?.startPage, 293)

        let kahfShort = V2GlobalSearchEngine.matchSurahs(query: "الكهف")
        XCTAssertEqual(kahfShort.first?.number, 18)
        XCTAssertEqual(kahfShort.first?.startPage, 293)

        let compacted = V2MushafTypography.formatOrnamentalLine("بِسْمِ اللَّهِ \u{06DD} 1")
        XCTAssertTrue(compacted.contains("\u{06DD}١"))
        XCTAssertFalse(compacted.contains("\u{06DD} "))
        XCTAssertEqual(V2MushafTypography.ayahAccessibilityLabel(ayahNumbers: [42]), "الآية 42")
    }

    // MARK: - 4. .systemLarge Family & UthmanicHafs Font in PrayerWidgets

    func testThreeDensityWidgetFamiliesAndFontRegistrationInProjectYml() throws {
        let iosRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let widgetFile = iosRoot.appendingPathComponent("Widgets/V2/V2PrayerWidgets.swift")
        let projectYml = iosRoot.appendingPathComponent("project.yml")
        guard FileManager.default.fileExists(atPath: widgetFile.path),
              FileManager.default.fileExists(atPath: projectYml.path) else {
            throw XCTSkip("Source tree not mounted in test runner sandbox")
        }

        let widgetSource = try String(contentsOf: widgetFile, encoding: .utf8)
        XCTAssertTrue(widgetSource.contains(".systemSmall"))
        XCTAssertTrue(widgetSource.contains(".systemMedium"))
        XCTAssertTrue(widgetSource.contains(".systemLarge"))
        XCTAssertTrue(widgetSource.contains(".accessoryRectangular"))
        XCTAssertTrue(widgetSource.contains(".accessoryCircular"))
        XCTAssertTrue(widgetSource.contains(".accessoryInline"))
        XCTAssertTrue(widgetSource.contains(".widgetAccentable()"))
        XCTAssertTrue(widgetSource.contains(".containerBackground(for: .widget)"))
        XCTAssertTrue(widgetSource.contains(".environment(\\.layoutDirection, .rightToLeft)"))
        XCTAssertTrue(widgetSource.contains("KFGQPCHAFSUthmanicScript-Regula"))

        let yml = try String(contentsOf: projectYml, encoding: .utf8)
        let prayerWidgetsRange = try XCTUnwrap(yml.range(of: "PrayerWidgets:"))
        let testsRange = try XCTUnwrap(yml.range(of: "SadaqaJariaTests:"))
        let prayerWidgetsBlock = String(yml[prayerWidgetsRange.lowerBound..<testsRange.lowerBound])
        XCTAssertTrue(prayerWidgetsBlock.contains("Resources/fonts/UthmanicHafs1Ver18.ttf"))
        XCTAssertTrue(prayerWidgetsBlock.contains("UIAppFonts:"))
        XCTAssertTrue(prayerWidgetsBlock.contains("UthmanicHafs1Ver18.ttf"))
    }

    // MARK: - 5. Zero Forbidden Imports in Widgets/V2

    func testWidgetsV2ContainsZeroForbiddenImports() throws {
        let iosRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let widgetFiles = [
            iosRoot.appendingPathComponent("Widgets/V2/V2PrayerWidgets.swift"),
            iosRoot.appendingPathComponent("Widgets/WidgetSnapshotReader.swift"),
            iosRoot.appendingPathComponent("Core/V2/V2WidgetTimelineBuilder.swift")
        ]
        guard FileManager.default.fileExists(atPath: widgetFiles[0].path) else {
            throw XCTSkip("Source tree not mounted in test runner sandbox")
        }

        let forbidden = ["import SQLite3", "import GRDB", "import Adhan", "import sadaqa_coreFFI", "import SadaqaCoreFFI", "import ActivityKit"]
        for file in widgetFiles {
            let source = try String(contentsOf: file, encoding: .utf8)
            for token in forbidden {
                XCTAssertFalse(source.contains(token), "\(file.lastPathComponent) must not contain \(token)")
            }
        }
    }
}
