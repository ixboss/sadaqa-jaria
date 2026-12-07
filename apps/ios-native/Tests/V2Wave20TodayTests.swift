// ============================================================================
// V2Wave20TodayTests.swift — Contract tests for Wave 2.0a:
// 1. Live Arabic-first localization (AR default + live AR/EN toggle + UserDefaults)
// 2. Gravity-Responsive Today Bento (.critical <=30m vs .restful >30m + 90s grace)
// 3. Locked RTL TabView order (Today leading-right, Search trailing-left)
// 4. Daily Inspiration 3-tab cycling (Ayah | Hadith | Dua) & Ramadan Countdown
// 5. Search 300ms debounce, quick-search chips, FTS5 sanitization & 6-tile grid
// ============================================================================

import Foundation
import SwiftUI
import XCTest
@testable import SadaqaJaria

final class V2Wave20TodayTests: XCTestCase {

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "app.sadaqa.v2.wave20.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sadaqa-wave20-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - 1. Arabic Default & Live AR/EN Switching

    @MainActor
    func testArabicDefaultAndLiveLanguageSwitchingPersistence() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let l10n = V2L10n(defaults: defaults)
        XCTAssertEqual(l10n.appLanguage, "ar")
        XCTAssertTrue(l10n.isArabic)
        XCTAssertEqual(l10n.layoutDirection, .rightToLeft)
        XCTAssertEqual(AtharShellTab.today.localizedTitle(l10n), "اليوم")
        XCTAssertEqual(l10n.t(.settings), "الإعدادات")
        XCTAssertEqual(l10n.t(.favoritesAyahs), "الآيات")
        XCTAssertEqual(l10n.t(.favoritesAthkar), "الأذكار")
        XCTAssertEqual(l10n.prayerName(.asr), "العصر")

        // Live switch to English
        l10n.setLanguage(.english)
        XCTAssertEqual(l10n.appLanguage, "en")
        XCTAssertFalse(l10n.isArabic)
        XCTAssertEqual(l10n.layoutDirection, .leftToRight)
        XCTAssertEqual(AtharShellTab.today.localizedTitle(l10n), "Today")
        XCTAssertEqual(l10n.t(.settings), "Settings")
        XCTAssertEqual(l10n.prayerName(.asr), "Asr")
        XCTAssertEqual(defaults.string(forKey: V2L10n.storageKey), "en")

        // Reload from UserDefaults -> persists "en", then toggle back to "ar"
        let reloaded = V2L10n(defaults: defaults)
        XCTAssertEqual(reloaded.appLanguage, "en")
        reloaded.toggleLanguage()
        XCTAssertEqual(reloaded.appLanguage, "ar")
        XCTAssertEqual(reloaded.layoutDirection, .rightToLeft)
    }

    // MARK: - 2. Gravity Bento (.critical <=30m vs .restful >30m) + 90s Grace Guard

    @MainActor
    func testGravityPriorityAndNinetySecondGraceGuard() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let cairoTimes = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)
        let asrDate = Date(timeIntervalSince1970: TimeInterval(cairoTimes.asr) / 1000.0)

        // 45 minutes before Asr -> .restful
        let fortyFiveBeforeAsr = asrDate.addingTimeInterval(-45 * 60)
        let vm = V2TodayViewModel(core: core, defaults: defaults, publisher: publisher, now: fortyFiveBeforeAsr)
        XCTAssertEqual(vm.nextPrayerName, .asr)
        XCTAssertEqual(vm.gravityMode, .restful)

        // 20 minutes before Asr -> .critical (forced evaluation)
        let twentyBeforeAsr = asrDate.addingTimeInterval(-20 * 60)
        vm.refresh(now: twentyBeforeAsr)
        vm.evaluateGravityMode(now: twentyBeforeAsr, force: true)
        XCTAssertEqual(vm.gravityMode, .critical)

        // 30s later (inside 90s grace window) even if forced restful time were checked -> stays .critical
        let withinGrace = twentyBeforeAsr.addingTimeInterval(30)
        vm.evaluateGravityMode(now: withinGrace, force: false)
        XCTAssertEqual(vm.gravityMode, .critical)

        // Simulate scene active 40s after evaluation with >30m remaining (e.g. just after Asr) -> blocked by 90s grace
        let afterAsr = asrDate.addingTimeInterval(10)
        let earlyEvalTime = twentyBeforeAsr.addingTimeInterval(40)
        vm.refresh(now: afterAsr)
        vm.evaluateGravityMode(now: earlyEvalTime, force: false)
        XCTAssertEqual(vm.gravityMode, .critical)

        // After 95s (> 90s grace window) -> transitions cleanly to .restful
        let pastGrace = twentyBeforeAsr.addingTimeInterval(95)
        vm.refresh(now: afterAsr)
        vm.evaluateGravityMode(now: pastGrace, force: false)
        XCTAssertEqual(vm.gravityMode, .restful)
    }

    // MARK: - 3. Locked RTL Tab Order Contract

    func testLockedRTLTabBarOrderContract() {
        XCTAssertEqual(AtharShellTab.lockedTabBarLayoutDirection, .rightToLeft)
        XCTAssertEqual(AtharShellTab.primaryTabs, [.today, .mushaf, .athkar, .tools])
        XCTAssertEqual(AtharShellTab.primaryTabs.first, .today)
        XCTAssertEqual(AtharShellTab.visualLeftToRightPrimaryTabs, [.tools, .athkar, .mushaf, .today])
        XCTAssertEqual(AtharShellTab.visualLeftToRightPrimaryTabs.last, .today)
        XCTAssertTrue(AtharShellTab.isSearchOnLeft)
    }

    // MARK: - 4. Daily Inspiration 3-Tab Cycling, 6-Tile Grid & Ramadan Countdown

    @MainActor
    func testDailyInspirationCyclingAndRamadanCountdown() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let vm = V2TodayViewModel(core: core, defaults: defaults, publisher: publisher)
        let l10n = V2L10n(defaults: defaults)

        // 3-tab cycling: ayah -> hadith -> dua -> ayah
        XCTAssertEqual(vm.selectedInspirationTab, .ayah)
        XCTAssertEqual(vm.currentInspirationItem.tab, .ayah)
        vm.cycleInspirationTab()
        XCTAssertEqual(vm.selectedInspirationTab, .hadith)
        XCTAssertEqual(vm.currentInspirationItem.tab, .hadith)
        vm.cycleInspirationTab()
        XCTAssertEqual(vm.selectedInspirationTab, .dua)
        XCTAssertEqual(vm.currentInspirationItem.tab, .dua)
        vm.cycleInspirationTab()
        XCTAssertEqual(vm.selectedInspirationTab, .ayah)

        // Remaining prayer tiles (3x2 = 6 tiles including Midnight)
        let tiles = vm.remainingPrayerTiles(l10n: l10n)
        XCTAssertEqual(tiles.count, 6)
        XCTAssertTrue(tiles.contains(where: { $0.id == "midnight" }))

        // Ramadan countdown math: during Ramadan vs Sha'ban
        let duringRamadan = V2RamadanCountdown.from(hijri: CoreHijriDate(year: 1447, month: 9, day: 15, monthNameAr: "رمضان"))
        XCTAssertTrue(duringRamadan.isRamadanNow)
        XCTAssertEqual(duringRamadan.daysRemaining, 0)

        let beforeRamadan = V2RamadanCountdown.from(hijri: CoreHijriDate(year: 1447, month: 7, day: 10, monthNameAr: "رجب"))
        XCTAssertFalse(beforeRamadan.isRamadanNow)
        XCTAssertGreaterThan(beforeRamadan.daysRemaining, 30)
        XCTAssertGreaterThanOrEqual(beforeRamadan.monthsRemaining, 1)
    }

    // MARK: - 5. Search 300ms Debounce, Quick Chips & Query Sanitization

    func testSearchDebounceChipsAndSanitization() {
        XCTAssertEqual(V2GlobalSearchEngine.debounceMilliseconds, 300)
        XCTAssertEqual(
            V2GlobalSearchEngine.quickSearchChips,
            ["آية الكرسي", "سورة الكهف", "الصبر", "أذكار الصباح", "دعاء السفر"]
        )

        XCTAssertEqual(
            V2GlobalSearchEngine.sanitizeQuery("  \"آية*   الكرسي\" (255)^  "),
            "آية الكرسي 255"
        )
        XCTAssertEqual(V2GlobalSearchEngine.sanitizeQuery("   *** \"\"   "), "")

        let core = MockCoreAPI()
        let emptyRes = V2GlobalSearchEngine.search(core: core, query: "  \"\"*  ")
        XCTAssertTrue(emptyRes.isEmpty)
        XCTAssertEqual(emptyRes.query, "")

        let validRes = V2GlobalSearchEngine.search(core: core, query: "بِسْمِ")
        XCTAssertFalse(validRes.ayahs.isEmpty)
    }
}
