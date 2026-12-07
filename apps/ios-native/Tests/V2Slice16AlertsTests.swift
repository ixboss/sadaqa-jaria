// ============================================================================
// V2Slice16AlertsTests.swift — Contract tests for Phase 1 Slice 1.6:
// 1. <=58-slot nearest-first hard cap across 15-day schedules + zero past slots
// 2. Atomic diff/replace with `athar.prayer.*` prefix isolation + Time Sensitive
// 3. 3 offline Adhan CAF clips (`makkah`, `madinah`, `aqsa`) + <=29s invariant
// 4. Opt-in iOS 26 Fajr AlarmKit routing + automatic iOS 18-25 / denied / error fallback
// 5. Reliability Center diagnostic summary (Western 123 & Arabic-Indic ١٢٣)
// ============================================================================

import Foundation
import XCTest
@testable import SadaqaJaria

// MARK: - Deterministic In-Memory Test Doubles

private final class MockNotificationCenter: NotificationCenterProtocol, @unchecked Sendable {
    private let lock = NSLock()
    var authSnapshot: V2NotificationAuthSnapshot
    var grantPermissionResult: Bool = true
    private(set) var pendingIds: [String]
    private(set) var removedIdBatches: [[String]] = []
    private(set) var addedRequests: [V2NotificationRequestPayload] = []

    init(
        authSnapshot: V2NotificationAuthSnapshot = V2NotificationAuthSnapshot(
            authorizationStatus: .authorized,
            timeSensitiveEnabled: true,
            soundEnabled: true
        ),
        initialPendingIds: [String] = []
    ) {
        self.authSnapshot = authSnapshot
        self.pendingIds = initialPendingIds
    }

    func authorizationSnapshot() async -> V2NotificationAuthSnapshot {
        lock.withLock { authSnapshot }
    }

    func requestAuthorization() async -> Bool {
        lock.withLock {
            if grantPermissionResult {
                authSnapshot = V2NotificationAuthSnapshot(
                    authorizationStatus: .authorized,
                    timeSensitiveEnabled: true,
                    soundEnabled: true
                )
            }
            return grantPermissionResult
        }
    }

    func pendingNotificationIdentifiers() async -> [String] {
        lock.withLock { pendingIds }
    }

    func removePendingNotifications(withIdentifiers identifiers: [String]) {
        lock.withLock {
            removedIdBatches.append(identifiers)
            let removeSet = Set(identifiers)
            pendingIds.removeAll { removeSet.contains($0) }
        }
    }

    func addNotificationRequest(_ request: V2NotificationRequestPayload) async throws {
        lock.withLock {
            addedRequests.append(request)
            pendingIds.append(request.identifier)
        }
    }
}

private final class MockFajrAlarmBackend: V2FajrAlarmBackendProtocol, @unchecked Sendable {
    private let lock = NSLock()
    let isOS26Available: Bool
    var authState: V2FajrAlarmAuthorizationState
    var requestedAuthResult: V2FajrAlarmAuthorizationState?
    var shouldThrowOnSchedule: Bool = false

    private(set) var scheduledAlarms: [(id: UUID, fireDate: Date, title: String, soundFileName: String)] = []
    private(set) var cancelledAlarmIds: [UUID] = []

    init(isOS26Available: Bool, authState: V2FajrAlarmAuthorizationState) {
        self.isOS26Available = isOS26Available
        self.authState = authState
    }

    func currentAuthorizationState() -> V2FajrAlarmAuthorizationState {
        lock.withLock { authState }
    }

    func requestAuthorization() async -> V2FajrAlarmAuthorizationState {
        lock.withLock {
            if let result = requestedAuthResult {
                authState = result
            }
            return authState
        }
    }

    func scheduleFajrAlarm(id: UUID, fireDate: Date, title: String, soundFileName: String) async throws {
        try lock.withLock {
            if shouldThrowOnSchedule {
                throw NSError(domain: "V2Slice16Test", code: 42, userInfo: [NSLocalizedDescriptionKey: "simulated alarm error"])
            }
            scheduledAlarms.append((id: id, fireDate: fireDate, title: title, soundFileName: soundFileName))
        }
    }

    func cancelFajrAlarm(id: UUID) throws {
        lock.withLock {
            cancelledAlarmIds.append(id)
        }
    }
}

// MARK: - Slice 1.6 Contract Test Suite

final class V2Slice16AlertsTests: XCTestCase {

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "app.sadaqa.v2.slice16.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    private func fixedReferenceDate() -> Date {
        // 2026-04-01 06:00:00 UTC (after Cairo Fajr/Sunrise on day 0, before Dhuhr)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal.date(from: DateComponents(year: 2026, month: 4, day: 1, hour: 6, minute: 0, second: 0))!
    }

    // MARK: - 1. <=58-Slot Hard Cap, Nearest-First Ordering, Zero Past Slots, Digit Toggle

    func testPlannerHardCap58NearestFirstAndZeroPastSlots() {
        let core = MockCoreAPI()
        let now = fixedReferenceDate()
        let days = V2AdhanAlertPlanner.buildMultiDaySchedule(
            core: core,
            city: V2OfflineCityCatalog.cairo,
            config: V2OfflineCityCatalog.cairo.prayerConfig(),
            startDate: now,
            dayCount: 15
        )
        XCTAssertEqual(days.count, 15)

        let planner = V2AdhanAlertPlanner()
        let prefsWestern = V2AlertPreferences(
            enabledPrayers: V2AlertPreferences.defaultEnabledPrayers,
            selectedClip: .makkah,
            preAlertOffsetMinutes: 10,
            fajrAlarmKitOptIn: false,
            useArabicIndicDigits: false
        )

        let plan = planner.plan(
            days: days,
            preferences: prefsWestern,
            timeZoneIdentifier: V2OfflineCityCatalog.cairo.timezoneId,
            existingPendingIdentifiers: [],
            now: now
        )

        // Strictly <=58 cap (15 days * 5 prayers * 2 slots = 150 raw candidates -> capped at 58)
        XCTAssertEqual(plan.slotsToSchedule.count, 58)
        XCTAssertEqual(plan.maxSlots, 58)
        XCTAssertGreaterThan(plan.horizonDaysCovered, 0)

        // Nearest-first ascending ordering + zero past slots + deterministic athar.prayer.* prefix
        var previousMs: Int64 = Int64(now.timeIntervalSince1970 * 1000.0)
        for slot in plan.slotsToSchedule {
            XCTAssertTrue(slot.id.hasPrefix(V2AdhanAlertPlanner.identifierPrefix))
            XCTAssertGreaterThan(slot.fireAtMs, Int64(now.timeIntervalSince1970 * 1000.0))
            XCTAssertGreaterThanOrEqual(slot.fireAtMs, previousMs)
            previousMs = slot.fireAtMs
        }

        // Verify Western 12h formatting vs Arabic-Indic digit formatting
        let firstBodyWestern = plan.slotsToSchedule.first?.body ?? ""
        XCTAssertTrue(firstBodyWestern.contains("AM") || firstBodyWestern.contains("PM"))
        XCTAssertFalse(firstBodyWestern.contains("٠") || firstBodyWestern.contains("١"))

        var prefsArabic = prefsWestern
        prefsArabic.useArabicIndicDigits = true
        let arabicPlan = planner.plan(
            days: days,
            preferences: prefsArabic,
            timeZoneIdentifier: V2OfflineCityCatalog.cairo.timezoneId,
            existingPendingIdentifiers: [],
            now: now
        )
        let firstBodyArabic = arabicPlan.slotsToSchedule.first?.body ?? ""
        XCTAssertTrue(
            firstBodyArabic.contains("٠") || firstBodyArabic.contains("١") || firstBodyArabic.contains("٢")
                || firstBodyArabic.contains("٣") || firstBodyArabic.contains("٤") || firstBodyArabic.contains("٥")
        )
    }

    // MARK: - 2. Atomic Diff/Replace with `athar.prayer.*` Prefix Isolation

    func testAtomicDiffReplaceIsolatesPrayerPrefix() async {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let core = MockCoreAPI()
        let now = fixedReferenceDate()
        let mockCenter = MockNotificationCenter(initialPendingIds: [
            "athar.prayer.2026-03-30.fajr.adhan",
            "athar.prayer.2026-03-31.isha.adhan",
            "athar.khatmah.daily.reminder",
            "custom.user.note"
        ])
        let mockAlarm = MockFajrAlarmBackend(isOS26Available: false, authState: .unsupportedOS)
        let service = V2AdhanNotificationService(
            notificationCenter: mockCenter,
            fajrAlarmAdapter: V2FajrAlarmKitAdapter(backend: mockAlarm, defaults: defaults),
            defaults: defaults
        )

        let prefs = V2AlertPreferences(selectedClip: .madinah, fajrAlarmKitOptIn: false)
        let report = await service.syncSchedule(
            core: core,
            city: V2OfflineCityCatalog.cairo,
            config: V2OfflineCityCatalog.cairo.prayerConfig(),
            preferences: prefs,
            now: now,
            dayCount: 15
        )

        XCTAssertEqual(report.removedStaleCount, 2)
        XCTAssertEqual(report.scheduledNotificationCount, 58)
        XCTAssertEqual(
            mockCenter.removedIdBatches.first,
            ["athar.prayer.2026-03-30.fajr.adhan", "athar.prayer.2026-03-31.isha.adhan"]
        )

        // Non-prayer IDs must remain untouched
        let remainingPending = await mockCenter.pendingNotificationIdentifiers()
        XCTAssertTrue(remainingPending.contains("athar.khatmah.daily.reminder"))
        XCTAssertTrue(remainingPending.contains("custom.user.note"))
        XCTAssertFalse(remainingPending.contains("athar.prayer.2026-03-30.fajr.adhan"))

        // All scheduled Adhan notifications must be Time Sensitive with selected offline .caf clip
        XCTAssertEqual(mockCenter.addedRequests.count, 58)
        XCTAssertTrue(mockCenter.addedRequests.allSatisfy { $0.isTimeSensitive && $0.soundFileName == "madinah_adhan.caf" })
    }

    // MARK: - 3. Offline Adhan Clips + <=29s Invariant

    func testOfflineAdhanClipResolutionAndDurationInvariant() {
        XCTAssertEqual(V2AdhanClip.allCases.count, 3)
        XCTAssertEqual(
            V2AdhanClip.allCases.map(\.fileName),
            ["makkah_adhan.caf", "madinah_adhan.caf", "aqsa_adhan.caf"]
        )
        for clip in V2AdhanClip.allCases {
            XCTAssertTrue(clip.isWithinNotificationDurationLimit, "\(clip.fileName) exceeds 29s cap")
            XCTAssertLessThanOrEqual(clip.durationSeconds, V2AdhanClip.maxAllowedDurationSeconds)
            if let url = clip.bundledURL(in: .main), let data = try? Data(contentsOf: url), data.count >= 4 {
                let magic = String(data: data.prefix(4), encoding: .ascii)
                XCTAssertEqual(magic, "caff", "\(clip.fileName) must have valid CAF magic header")
            }
        }
    }

    // MARK: - 4. Opt-In iOS 26 Fajr AlarmKit Routing & Automatic Fallback

    func testFajrAlarmKitOptInRoutingAndAutomaticFallbacks() async {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let core = MockCoreAPI()
        let now = fixedReferenceDate()
        let days = V2AdhanAlertPlanner.buildMultiDaySchedule(
            core: core,
            city: V2OfflineCityCatalog.cairo,
            config: V2OfflineCityCatalog.cairo.prayerConfig(),
            startDate: now,
            dayCount: 15
        )
        let prefs = V2AlertPreferences(selectedClip: .aqsa, fajrAlarmKitOptIn: true)

        // (A) iOS 26 available + authorized -> schedules nearest Fajr via AlarmKit, no duplicate UN slot
        let centerA = MockNotificationCenter()
        let alarmA = MockFajrAlarmBackend(isOS26Available: true, authState: .authorized)
        let serviceA = V2AdhanNotificationService(
            notificationCenter: centerA,
            fajrAlarmAdapter: V2FajrAlarmKitAdapter(backend: alarmA, defaults: defaults),
            defaults: defaults
        )
        let reportA = await serviceA.syncSchedule(
            days: days,
            preferences: prefs,
            timeZoneIdentifier: V2OfflineCityCatalog.cairo.timezoneId,
            now: now
        )
        XCTAssertTrue(reportA.fajrAlarmOutcome.usesAlarmKit)
        XCTAssertEqual(alarmA.scheduledAlarms.count, 1)
        XCTAssertEqual(alarmA.scheduledAlarms.first?.soundFileName, "aqsa_adhan.caf")
        XCTAssertEqual(reportA.scheduledNotificationCount, 57)
        XCTAssertEqual(reportA.totalActiveAlertSlots, 58)

        // (B) iOS 18-25 fallback -> 0 AlarmKit schedules, full 58 Time Sensitive UN slots including Fajr
        let centerB = MockNotificationCenter()
        let alarmB = MockFajrAlarmBackend(isOS26Available: false, authState: .unsupportedOS)
        let serviceB = V2AdhanNotificationService(
            notificationCenter: centerB,
            fajrAlarmAdapter: V2FajrAlarmKitAdapter(backend: alarmB, defaults: defaults),
            defaults: defaults
        )
        let reportB = await serviceB.syncSchedule(
            days: days,
            preferences: prefs,
            timeZoneIdentifier: V2OfflineCityCatalog.cairo.timezoneId,
            now: now
        )
        XCTAssertEqual(reportB.fajrAlarmOutcome, .fallbackToNotification(reason: .osBelow26))
        XCTAssertEqual(alarmB.scheduledAlarms.count, 0)
        XCTAssertEqual(reportB.scheduledNotificationCount, 58)

        // (C) iOS 26 denied -> automatic fallback to UNUserNotificationCenter
        let centerC = MockNotificationCenter()
        let alarmC = MockFajrAlarmBackend(isOS26Available: true, authState: .denied)
        let serviceC = V2AdhanNotificationService(
            notificationCenter: centerC,
            fajrAlarmAdapter: V2FajrAlarmKitAdapter(backend: alarmC, defaults: defaults),
            defaults: defaults
        )
        let reportC = await serviceC.syncSchedule(
            days: days,
            preferences: prefs,
            timeZoneIdentifier: V2OfflineCityCatalog.cairo.timezoneId,
            now: now
        )
        XCTAssertEqual(reportC.fajrAlarmOutcome, .fallbackToNotification(reason: .permissionDenied))
        XCTAssertEqual(reportC.scheduledNotificationCount, 58)

        // (D) iOS 26 scheduling error -> automatic fallback to UNUserNotificationCenter
        let centerD = MockNotificationCenter()
        let alarmD = MockFajrAlarmBackend(isOS26Available: true, authState: .authorized)
        alarmD.shouldThrowOnSchedule = true
        let serviceD = V2AdhanNotificationService(
            notificationCenter: centerD,
            fajrAlarmAdapter: V2FajrAlarmKitAdapter(backend: alarmD, defaults: defaults),
            defaults: defaults
        )
        let reportD = await serviceD.syncSchedule(
            days: days,
            preferences: prefs,
            timeZoneIdentifier: V2OfflineCityCatalog.cairo.timezoneId,
            now: now
        )
        XCTAssertFalse(reportD.fajrAlarmOutcome.usesAlarmKit)
        XCTAssertEqual(reportD.scheduledNotificationCount, 58)
    }

    // MARK: - 5. Reliability Center Summary Diagnostics

    @MainActor
    func testReliabilityCenterSummaryDiagnostics() async {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let core = MockCoreAPI()
        let now = fixedReferenceDate()
        var useArabicIndic = false
        let mockCenter = MockNotificationCenter()
        let mockAlarm = MockFajrAlarmBackend(isOS26Available: true, authState: .authorized)
        let service = V2AdhanNotificationService(
            notificationCenter: mockCenter,
            fajrAlarmAdapter: V2FajrAlarmKitAdapter(backend: mockAlarm, defaults: defaults),
            defaults: defaults
        )

        let viewModel = V2ReliabilityCenterViewModel(
            core: core,
            service: service,
            cityProvider: { V2OfflineCityCatalog.cairo },
            configProvider: { V2OfflineCityCatalog.cairo.prayerConfig() },
            arabicIndicProvider: { useArabicIndic }
        )

        await viewModel.selectClip(.madinah, now: now)
        let westernSummary = viewModel.summary
        XCTAssertTrue(westernSummary.isNotificationReady)
        XCTAssertTrue(westernSummary.isTimeSensitiveReady)
        XCTAssertEqual(westernSummary.selectedClip, .madinah)
        XCTAssertEqual(westernSummary.activeSlots, 58)
        XCTAssertEqual(westernSummary.formattedSlotRatio, "58/58 slots")
        XCTAssertFalse(westernSummary.isFajrAlarmKitActive)

        // Opt-in Fajr AlarmKit + toggle Arabic-Indic digits
        useArabicIndic = true
        await viewModel.setFajrAlarmKitOptIn(true, now: now)
        let arabicSummary = viewModel.summary
        XCTAssertTrue(arabicSummary.isFajrAlarmKitActive)
        XCTAssertEqual(arabicSummary.formattedSlotRatio, "٥٨/٥٨ slots")
        XCTAssertGreaterThan(arabicSummary.horizonDaysCovered, 0)
    }
}
