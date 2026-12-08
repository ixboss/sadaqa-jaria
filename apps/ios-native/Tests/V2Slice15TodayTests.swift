// ============================================================================
// V2Slice15TodayTests.swift — Contract tests for Phase 1 Slice 1.5a:
// 1. Offline City & IANA Timezone Catalog (nearest match + search, zero net)
// 2. Hybrid <60s Onboarding 3-step state machine & UserDefaults persistence
// 3. Customizable Bento Edit Mode (locked Next Prayer anchor + persistence)
// 4. Non-judgmental auto-expiring Salah check-in (4-state salah_log contract)
// 5. Atomic `widget_snapshot.json` publisher on city/method/digit changes
// ============================================================================

import CoreLocation
import Foundation
import XCTest
@testable import SadaqaJaria

final class V2Slice15TodayTests: XCTestCase {

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "app.sadaqa.v2.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sadaqa-slice15-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - 1. Offline City Catalog (Zero Network / Zero CLGeocoder)

    func testOfflineCityNearestMatchAndSearch() {
        // Every bundled city must resolve to a valid IANA TimeZone
        XCTAssertGreaterThanOrEqual(V2OfflineCityCatalog.cities.count, 25)
        for city in V2OfflineCityCatalog.cities {
            XCTAssertNotNil(TimeZone(identifier: city.timezoneId), "Invalid IANA TZ: \(city.timezoneId)")
        }

        // Nearest-city resolution from raw GPS coordinates
        let nearCairo = V2OfflineCityCatalog.nearestCity(
            to: CLLocationCoordinate2D(latitude: 30.06, longitude: 31.25)
        )
        XCTAssertEqual(nearCairo.id, "eg-cairo")
        XCTAssertEqual(nearCairo.timezoneId, "Africa/Cairo")
        XCTAssertEqual(nearCairo.defaultMethod, .egyptian)

        let nearMakkah = V2OfflineCityCatalog.nearestCity(
            to: CLLocationCoordinate2D(latitude: 21.43, longitude: 39.83)
        )
        XCTAssertEqual(nearMakkah.id, "sa-makkah")
        XCTAssertEqual(nearMakkah.timezoneId, "Asia/Riyadh")
        XCTAssertEqual(nearMakkah.defaultMethod, .ummAlQura)

        let nearLondon = V2OfflineCityCatalog.nearestCity(
            to: CLLocationCoordinate2D(latitude: 51.51, longitude: -0.11)
        )
        XCTAssertEqual(nearLondon.id, "gb-london")
        XCTAssertEqual(nearLondon.timezoneId, "Europe/London")

        // Manual search filter (English, Arabic, Country, IANA TZ)
        XCTAssertEqual(V2OfflineCityCatalog.search("Cairo").first?.id, "eg-cairo")
        XCTAssertEqual(V2OfflineCityCatalog.search("القاهرة").first?.id, "eg-cairo")
        XCTAssertTrue(V2OfflineCityCatalog.search("Egypt").count >= 4)
        XCTAssertEqual(V2OfflineCityCatalog.search("Asia/Dubai").first?.id, "ae-dubai")
    }

    // MARK: - 2. Hybrid Onboarding 3-Step State Machine & Persistence

    @MainActor
    func testOnboardingThreeStepStateMachineAndPersistence() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(
            core: core,
            baseURL: tempDir,
            reloadWidgetsOnPublish: false
        )
        var hapticSteps: [Int] = []
        let fixedNow = Date(timeIntervalSince1970: 1_773_576_000) // 2026-03-15 12:00 UTC

        let store = V2OnboardingStore(
            core: core,
            defaults: defaults,
            publisher: publisher,
            now: fixedNow,
            onHaptic: { hapticSteps.append($0) }
        )

        // Step 1: First Breath (Welcome)
        XCTAssertFalse(store.isCompleted)
        XCTAssertEqual(store.currentStep, .welcome)
        XCTAssertFalse(store.useArabicIndicDigits)
        store.selectIntent(.dailyQuran)
        XCTAssertTrue(store.advanceStep())
        XCTAssertEqual(store.currentStep, .location)

        // Step 2: Offline City + Live Prayer Preview + 123/١٢٣ toggle
        let matched = store.selectNearestCity(
            coordinate: CLLocationCoordinate2D(latitude: 21.4225, longitude: 39.8262),
            now: fixedNow
        )
        XCTAssertEqual(matched.id, "sa-makkah")
        XCTAssertNotNil(store.previewTimes)
        store.setUseArabicIndicDigits(true, now: fixedNow)
        XCTAssertTrue(store.advanceStep())
        XCTAssertEqual(store.currentStep, .dhikr)

        // Step 3: 3-Tap Haptic Dhikr gate
        XCTAssertFalse(store.canAdvance)
        XCTAssertFalse(store.advanceStep())
        store.recordDhikrTap()
        store.recordDhikrTap()
        XCTAssertFalse(store.isDhikrComplete)
        XCTAssertFalse(store.canAdvance)
        store.recordDhikrTap()
        XCTAssertTrue(store.isDhikrComplete)
        XCTAssertTrue(store.canAdvance)
        XCTAssertEqual(hapticSteps, [1, 2, 3])
        XCTAssertTrue(store.advanceStep())
        XCTAssertEqual(store.currentStep, .reminders)

        // Step 4: Gentle Reminders pre-permission primer
        store.setNotificationsPrimerAccepted(true)

        let snapshot = store.completeOnboarding(now: fixedNow)
        XCTAssertTrue(store.isCompleted)
        XCTAssertEqual(snapshot?.cityName, "مكة المكرمة")
        XCTAssertEqual(snapshot?.useArabicIndicDigits, true)

        // Reload fresh store from same UserDefaults -> state persists
        let reloaded = V2OnboardingStore(core: core, defaults: defaults, publisher: publisher, now: fixedNow)
        XCTAssertTrue(reloaded.isCompleted)
        XCTAssertEqual(reloaded.selectedIntent, .dailyQuran)
        XCTAssertEqual(reloaded.selectedCity.id, "sa-makkah")
        XCTAssertEqual(reloaded.selectedMethod, .ummAlQura)
        XCTAssertTrue(reloaded.useArabicIndicDigits)
        XCTAssertTrue(reloaded.notificationsPrimerAccepted)
    }

    // MARK: - 3. Customizable Bento Edit Mode & Locked Anchor Invariant

    @MainActor
    func testBentoEditModeLockedAnchorAndPersistence() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let vm = V2TodayViewModel(core: core, defaults: defaults, publisher: publisher)

        // Locked top anchor invariant: Next Prayer Hero is always locked & non-removable
        XCTAssertTrue(vm.isAnchorLocked)
        XCTAssertFalse(vm.layout.canHide(identifier: V2BentoLayoutConfig.lockedAnchorId))
        XCTAssertTrue(vm.layout.canHide(identifier: V2BentoModuleKind.dailyInspiration.rawValue))

        // Explicit Edit Mode toggle
        XCTAssertFalse(vm.isEditMode)
        vm.toggleEditMode()
        XCTAssertTrue(vm.isEditMode)

        // Reorder and hide non-anchor modules
        vm.moveModuleDown(.continueReadingWird)
        XCTAssertEqual(vm.layout.orderedModules[0], .salahCheckIn)
        XCTAssertEqual(vm.layout.orderedModules[1], .continueReadingWird)

        vm.setModuleVisible(.dailyInspiration, visible: false)
        XCTAssertFalse(vm.layout.visibleModules.contains(.dailyInspiration))
        XCTAssertEqual(vm.layout.visibleModules.count, 3)

        // Reload from UserDefaults -> custom order & visibility persist
        let reloaded = V2TodayViewModel(core: core, defaults: defaults, publisher: publisher)
        XCTAssertEqual(reloaded.layout.orderedModules[0], .salahCheckIn)
        XCTAssertEqual(reloaded.layout.orderedModules[1], .continueReadingWird)
        XCTAssertFalse(reloaded.layout.isVisible(.dailyInspiration))

        // Reset restores all 4 modules in canonical order
        reloaded.resetLayout()
        XCTAssertEqual(reloaded.layout.orderedModules, V2BentoModuleKind.allCases)
        XCTAssertEqual(reloaded.layout.visibleModules.count, V2BentoModuleKind.allCases.count)
    }

    // MARK: - 4. Non-Judgmental Auto-Expiring Salah Check-In

    @MainActor
    func testSalahCheckInAutoExpiryAndFourStateContract() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let cairoTimes = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)

        // 20 minutes after Dhuhr -> eligible for check-in
        let afterDhuhr20m = Date(timeIntervalSince1970: TimeInterval(cairoTimes.dhuhr) / 1000.0 + 20 * 60)
        let vm = V2TodayViewModel(
            core: core,
            defaults: defaults,
            publisher: publisher,
            checkInExpiryMinutes: 90,
            now: afterDhuhr20m
        )
        XCTAssertEqual(vm.activeSalahCheckIn?.prayer, .dhuhr)

        // 95 minutes after Dhuhr (past 90-minute expiry window) -> auto-expires to nil
        let afterDhuhr95m = Date(timeIntervalSince1970: TimeInterval(cairoTimes.dhuhr) / 1000.0 + 95 * 60)
        vm.refresh(now: afterDhuhr95m)
        XCTAssertNil(vm.activeSalahCheckIn)

        // 15 minutes after Asr -> eligible, log `.prayed` via 4-state contract -> clears prompt & persists
        let afterAsr15m = Date(timeIntervalSince1970: TimeInterval(cairoTimes.asr) / 1000.0 + 15 * 60)
        vm.refresh(now: afterAsr15m)
        XCTAssertEqual(vm.activeSalahCheckIn?.prayer, .asr)

        vm.logSalahCheckIn(.prayed, now: afterAsr15m)
        XCTAssertNil(vm.activeSalahCheckIn)

        let dayKey = V2TodayViewModel.dayKey(for: afterAsr15m, timeZone: V2OfflineCityCatalog.cairo.timeZone)
        let persisted = try core.getSalahLog(forDay: dayKey)
        XCTAssertEqual(persisted.count, 1)
        XCTAssertEqual(persisted.first?.prayerName, .asr)
        XCTAssertEqual(persisted.first?.status, .prayed)

        // 10 minutes after Maghrib -> dismiss without guilt/logging
        let afterMaghrib10m = Date(timeIntervalSince1970: TimeInterval(cairoTimes.maghrib) / 1000.0 + 10 * 60)
        vm.refresh(now: afterMaghrib10m)
        XCTAssertEqual(vm.activeSalahCheckIn?.prayer, .maghrib)
        vm.dismissActiveSalahCheckIn()
        XCTAssertNil(vm.activeSalahCheckIn)
    }

    // MARK: - 5. Atomic Widget Snapshot Publisher Updates on City & Digit Change

    @MainActor
    func testAtomicWidgetSnapshotUpdatesOnCityAndDigitChange() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let fixedNow = Date(timeIntervalSince1970: 1_773_576_000) // 2026-03-15 12:00 UTC

        let vm = V2TodayViewModel(core: core, defaults: defaults, publisher: publisher, now: fixedNow)
        let reader = WidgetSnapshotReader(overrideFileURL: publisher.resolvedSnapshotURL())

        // Initial Cairo snapshot (Western 123 digits)
        let initial = try reader.loadSnapshot()
        XCTAssertEqual(initial.cityName, "القاهرة")
        XCTAssertEqual(initial.timezone, "Africa/Cairo")
        XCTAssertFalse(initial.useArabicIndicDigits)
        XCTAssertEqual(initial.prayers.count, 6)
        XCTAssertTrue(initial.nextPrayerFormatted.contains("AM") || initial.nextPrayerFormatted.contains("PM"))

        // Toggle 123 -> ١٢٣ atomically republishes widget_snapshot.json
        vm.setUseArabicIndicDigits(true, now: fixedNow)
        let arabicDigits = try reader.loadSnapshot()
        XCTAssertTrue(arabicDigits.useArabicIndicDigits)
        XCTAssertTrue(arabicDigits.nextPrayerFormatted.rangeOfCharacter(from: CharacterSet(charactersIn: "٠١٢٣٤٥٦٧٨٩")) != nil)

        // Change city to Makkah atomically republishes widget_snapshot.json
        vm.updateCity(V2OfflineCityCatalog.makkah, now: fixedNow)
        let makkah = try reader.loadSnapshot()
        XCTAssertEqual(makkah.cityName, "مكة المكرمة")
        XCTAssertEqual(makkah.timezone, "Asia/Riyadh")
        XCTAssertTrue(makkah.useArabicIndicDigits)
    }
}
