// ============================================================================
// V2Slice18AthkarTests.swift — Contract tests for Phase 1 Slice 1.8a:
// 1. All 7 canonical Hisnul Muslim groups present, ordered, and non-empty
//    (enforces grouped hierarchy; never an ungrouped 130+ flat list)
// 2. Morning, Evening, Sleep (night-window aware), After-Prayer, and Ruqyah
//    collection loading
// 3. Dhikr tap countdown, auto-advance on completion, reset, daily completion
//    persistence, and favorites toggle
// 4. Haptic Tasbih presets, milestone triggers (33/66/99/100), cycles, and
//    UserDefaults persistence across reloads
// 5. Unified 123 / Arabic-Indic digit formatting in Athkar & Tasbih
// ============================================================================

import CoreGraphics
import Foundation
import XCTest
@testable import SadaqaJaria

final class V2Slice18AthkarTests: XCTestCase {

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "app.sadaqa.tests.slice18.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    private func makeDate(hour: Int, minute: Int = 0) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal.date(from: DateComponents(year: 2026, month: 4, day: 10, hour: hour, minute: minute))!
    }

    // MARK: - 1. 7 Canonical Hisnul Muslim Groups

    @MainActor
    func testSevenCanonicalHisnulMuslimGroupsPresentAndNonEmpty() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let vm = V2AthkarViewModel(core: MockCoreAPI(), defaults: defaults)

        let expectedGroupIds: [V2HisnulGroupID] = [
            .morningEvening,
            .prayerMosque,
            .sleepWaking,
            .dailyHome,
            .distressRuqyah,
            .travelWeather,
            .praiseIstighfar
        ]

        XCTAssertEqual(vm.hisnulGroups.count, 7)
        XCTAssertEqual(vm.hisnulGroups.map(\.groupId), expectedGroupIds)
        XCTAssertEqual(vm.hisnulGroups.map(\.sortOrder), [1, 2, 3, 4, 5, 6, 7])

        for group in vm.hisnulGroups {
            XCTAssertFalse(group.nameAr.isEmpty, "Arabic title missing for \(group.groupId.rawValue)")
            XCTAssertFalse(group.nameEn.isEmpty, "English title missing for \(group.groupId.rawValue)")
            XCTAssertFalse(group.items.isEmpty, "Group \(group.groupId.rawValue) must be non-empty")
            for item in group.items {
                XCTAssertFalse(item.textAr.isEmpty)
                XCTAssertGreaterThanOrEqual(item.countTarget, 1)
            }
        }
    }

    // MARK: - 2. Daily Collections & Time-of-Day / Night Window Awareness

    @MainActor
    func testDailyCollectionsAndRuqyahLoadWithTimeOfDayAwareness() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let vm = V2AthkarViewModel(core: MockCoreAPI(), defaults: defaults)

        for kind in V2AthkarCollectionKind.allCases {
            let items = vm.items(for: kind)
            XCTAssertFalse(items.isEmpty, "Collection \(kind.rawValue) must contain items")
        }

        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current

        XCTAssertEqual(vm.recommendedCollection(at: makeDate(hour: 6), calendar: utcCal), .morning)
        XCTAssertEqual(vm.recommendedCollection(at: makeDate(hour: 16), calendar: utcCal), .evening)
        XCTAssertEqual(vm.recommendedCollection(at: makeDate(hour: 22), calendar: utcCal), .sleep)
        XCTAssertEqual(vm.recommendedCollection(at: makeDate(hour: 2), calendar: utcCal), .sleep)
    }

    // MARK: - 3. Tap Countdown, Auto-Advance, Reset, Persistence & Favorites

    @MainActor
    func testDhikrTapCountdownAutoAdvanceResetAndPersistence() throws {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let fixedNow = makeDate(hour: 8)
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current

        let vm = V2AthkarViewModel(core: MockCoreAPI(), defaults: defaults, now: fixedNow, calendar: utcCal)
        vm.startCollection(.sleep)

        let session = try XCTUnwrap(vm.activeSession)
        XCTAssertEqual(session.items.count, 2)
        XCTAssertEqual(vm.currentIndex, 0)

        let first = session.items[0]   // target = 1
        let second = session.items[1]  // target = 3

        // Completing item 0 (target 1) emits itemCompleted and auto-advances to index 1
        let firstEvent = vm.tapCurrentItem()
        XCTAssertEqual(firstEvent, .itemCompleted)
        XCTAssertEqual(vm.remainingCount(for: first), 0)
        XCTAssertTrue(vm.isItemCompleted(first))
        XCTAssertEqual(vm.currentIndex, 1)

        // Tap item 1 (target 3): 1/3 -> tap, 2/3 -> tap, 3/3 -> collectionCompleted
        XCTAssertEqual(vm.tapCurrentItem(), .tap)
        XCTAssertEqual(vm.remainingCount(for: second), 2)
        XCTAssertEqual(vm.tapCurrentItem(), .tap)
        XCTAssertEqual(vm.remainingCount(for: second), 1)
        XCTAssertEqual(vm.tapCurrentItem(), .collectionCompleted)
        XCTAssertEqual(vm.remainingCount(for: second), 0)
        XCTAssertTrue(vm.isCollectionCompletedToday(V2AthkarCollectionKind.sleep.rawValue))

        // Favorites toggle persists
        XCTAssertFalse(vm.isFavorite(itemId: first.id))
        vm.toggleFavorite(itemId: first.id)
        XCTAssertTrue(vm.isFavorite(itemId: first.id))

        // Reload new ViewModel with same defaults & dayKey -> completion and favorites restored
        let reloaded = V2AthkarViewModel(core: MockCoreAPI(), defaults: defaults, now: fixedNow, calendar: utcCal)
        XCTAssertTrue(reloaded.isCollectionCompletedToday(V2AthkarCollectionKind.sleep.rawValue))
        XCTAssertTrue(reloaded.isFavorite(itemId: first.id))
        XCTAssertEqual(reloaded.completedCount(for: second), 3)

        // Reset session clears counts and completion flag
        reloaded.startCollection(.sleep)
        reloaded.resetActiveSession()
        XCTAssertEqual(reloaded.currentIndex, 0)
        XCTAssertEqual(reloaded.completedCount(for: first), 0)
        XCTAssertEqual(reloaded.completedCount(for: second), 0)
        XCTAssertFalse(reloaded.isCollectionCompletedToday(V2AthkarCollectionKind.sleep.rawValue))
    }

    // MARK: - 4. Haptic Tasbih Milestones (33 / 66 / 99 / 100) & Persistence

    @MainActor
    func testHapticTasbihMilestonesAndPersistence() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let fixedNow = makeDate(hour: 19)
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current

        let store = V2TasbihStore(defaults: defaults, now: fixedNow, calendar: utcCal)
        XCTAssertEqual(V2TasbihPreset.allPresets.count, 5)
        XCTAssertEqual(store.activeTarget, 33)

        var milestoneCounts: [Int] = []
        for _ in 1...100 {
            let pulse = store.increment()
            if case .milestone(let count) = pulse {
                milestoneCounts.append(count)
            }
        }

        // SubhanAllah (target 33) triggers milestones at 33, 66, 99, and canonical 100
        XCTAssertEqual(milestoneCounts, [33, 66, 99, 100])
        XCTAssertEqual(store.sessionCount, 100)
        XCTAssertEqual(store.completedCycles, 3)
        XCTAssertEqual(store.todayTotal, 100)
        XCTAssertEqual(store.lifetimeTotal, 100)

        // Persist and reload on same day
        let reloaded = V2TasbihStore(defaults: defaults, now: fixedNow, calendar: utcCal)
        XCTAssertEqual(reloaded.sessionCount, 100)
        XCTAssertEqual(reloaded.completedCycles, 3)
        XCTAssertEqual(reloaded.todayTotal, 100)
        XCTAssertEqual(reloaded.lifetimeTotal, 100)

        // Switching to Istighfar sets target to 100 and resets session while preserving totals
        reloaded.selectPreset(.istighfar)
        XCTAssertEqual(reloaded.activeTarget, 100)
        XCTAssertEqual(reloaded.sessionCount, 0)
        XCTAssertEqual(reloaded.todayTotal, 100)
        XCTAssertEqual(reloaded.lifetimeTotal, 100)

        // Custom preset configuration
        reloaded.configureCustom(phraseAr: "يا حي يا قيوم", phraseEn: "Ya Hayyu Ya Qayyum", target: 40)
        XCTAssertTrue(reloaded.activePreset.isCustom)
        XCTAssertEqual(reloaded.activeTarget, 40)
        XCTAssertEqual(reloaded.activePhraseEn, "Ya Hayyu Ya Qayyum")
    }

    // MARK: - 5. Unified 123 / Arabic-Indic Digit Formatting

    @MainActor
    func testAthkarAndTasbihRespectUnifiedDigitFormatting() {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let vm = V2AthkarViewModel(core: MockCoreAPI(), defaults: defaults)
        let tasbih = V2TasbihStore(defaults: defaults)

        XCTAssertEqual(vm.formattedNumber(33, useArabicIndic: false), "33")
        XCTAssertEqual(vm.formattedNumber(33, useArabicIndic: true), "٣٣")
        XCTAssertEqual(tasbih.formatted(100, useArabicIndic: false), "100")
        XCTAssertEqual(tasbih.formatted(100, useArabicIndic: true), "١٠٠")

        vm.startCollection(.morning)
        XCTAssertEqual(vm.formattedStep(useArabicIndic: false), "1 / 3")
        XCTAssertEqual(vm.formattedStep(useArabicIndic: true), "١ / ٣")
    }

    // MARK: - 6. Wave 2.9 Athkar Font-Fit Cache Determinism & Hub Bottom Clearance

    func testWave29AthkarTextFitCacheDeterminismAndHubClearance() throws {
        V2AthkarTextFitter.clearCache()
        XCTAssertEqual(V2AthkarTextFitter.cacheCount, 0)

        let sample = "أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ"
        let sizeA = CGSize(width: 342, height: 420)
        let sizeSameBucket = CGSize(width: 343, height: 421)

        let first = V2AthkarTextFitter.fitCached(thikrID: "morning-1", text: sample, isQuranic: false, availableSize: sizeA)
        XCTAssertEqual(V2AthkarTextFitter.cacheCount, 1)

        let hit = try XCTUnwrap(V2AthkarTextFitter.cachedFit(thikrID: "morning-1", isQuranic: false, availableSize: sizeSameBucket))
        XCTAssertEqual(hit, first, "Same (thikrID, widthBucket, heightBucket) must return deterministic cached fit")
        XCTAssertEqual(V2AthkarTextFitter.cacheCount, 1)

        _ = V2AthkarTextFitter.fitCached(thikrID: "morning-2", text: sample, isQuranic: false, availableSize: sizeA)
        XCTAssertEqual(V2AthkarTextFitter.cacheCount, 2)

        let iosRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let readerSrc = try String(contentsOf: iosRoot.appendingPathComponent("Core/V2/V2AthkarReaderView.swift"), encoding: .utf8)
        XCTAssertTrue(readerSrc.contains("V2AthkarTextFitter.fitCached("))
        XCTAssertTrue(readerSrc.contains("V2AthkarTextFitter.prefetchAdjacent("))

        let hubSrc = try String(contentsOf: iosRoot.appendingPathComponent("Core/V2/V2AthkarHubView.swift"), encoding: .utf8)
        XCTAssertTrue(hubSrc.contains(".safeAreaPadding(.bottom, 28)"))
        XCTAssertTrue(hubSrc.contains("V2TodaySpacing.tabBarBreathingInset"))
    }
}
