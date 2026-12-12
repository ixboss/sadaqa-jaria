// ============================================================================
// V2AdhanNotificationService.swift — Offline <=29s Adhan CAF notification
// scheduler with Time Sensitive delivery, injectable NotificationCenterProtocol,
// and coordinated iOS 26 Fajr AlarmKit fallback.
// ============================================================================

import Foundation
import UserNotifications

// MARK: - Notification Center Contract (Injectable for Unit Tests)

public enum V2NotificationAuthStatus: String, Equatable, Sendable {
    case notDetermined
    case denied
    case authorized
    case provisional
    case ephemeral
}

public struct V2NotificationAuthSnapshot: Equatable, Sendable {
    public let authorizationStatus: V2NotificationAuthStatus
    public let timeSensitiveEnabled: Bool
    public let soundEnabled: Bool

    public init(
        authorizationStatus: V2NotificationAuthStatus,
        timeSensitiveEnabled: Bool,
        soundEnabled: Bool
    ) {
        self.authorizationStatus = authorizationStatus
        self.timeSensitiveEnabled = timeSensitiveEnabled
        self.soundEnabled = soundEnabled
    }

    public var isDeliveryReady: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional
    }
}

public struct V2NotificationRequestPayload: Equatable, Sendable {
    public let identifier: String
    public let title: String
    public let body: String
    public let fireDate: Date
    public let soundFileName: String?
    public let isTimeSensitive: Bool

    public init(
        identifier: String,
        title: String,
        body: String,
        fireDate: Date,
        soundFileName: String?,
        isTimeSensitive: Bool = true
    ) {
        self.identifier = identifier
        self.title = title
        self.body = body
        self.fireDate = fireDate
        self.soundFileName = soundFileName
        self.isTimeSensitive = isTimeSensitive
    }
}

public protocol NotificationCenterProtocol: Sendable {
    func authorizationSnapshot() async -> V2NotificationAuthSnapshot
    func requestAuthorization() async -> Bool
    func pendingNotificationIdentifiers() async -> [String]
    func removePendingNotifications(withIdentifiers identifiers: [String])
    func addNotificationRequest(_ request: V2NotificationRequestPayload) async throws
}

// MARK: - System UNUserNotificationCenter Implementation

public final class V2SystemNotificationCenter: NotificationCenterProtocol, @unchecked Sendable {
    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    public func authorizationSnapshot() async -> V2NotificationAuthSnapshot {
        let settings = await center.notificationSettings()
        let status: V2NotificationAuthStatus
        switch settings.authorizationStatus {
        case .notDetermined: status = .notDetermined
        case .denied: status = .denied
        case .authorized: status = .authorized
        case .provisional: status = .provisional
        case .ephemeral: status = .ephemeral
        @unknown default: status = .denied
        }
        let timeSensitive = settings.timeSensitiveSetting == .enabled
        let sound = settings.soundSetting == .enabled
        return V2NotificationAuthSnapshot(
            authorizationStatus: status,
            timeSensitiveEnabled: timeSensitive,
            soundEnabled: sound
        )
    }

    public func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    public func pendingNotificationIdentifiers() async -> [String] {
        let requests = await center.pendingNotificationRequests()
        return requests.map(\.identifier)
    }

    public func removePendingNotifications(withIdentifiers identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    public func addNotificationRequest(_ request: V2NotificationRequestPayload) async throws {
        let content = UNMutableNotificationContent()
        content.title = request.title
        content.body = request.body
        if let soundFileName = request.soundFileName, !soundFileName.isEmpty {
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: soundFileName))
        } else {
            content.sound = .default
        }
        if request.isTimeSensitive {
            content.interruptionLevel = .timeSensitive
        }

        let components = Calendar(identifier: .gregorian).dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: request.fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let unRequest = UNNotificationRequest(
            identifier: request.identifier,
            content: content,
            trigger: trigger
        )
        try await center.add(unRequest)
    }
}

// MARK: - Sync Report & Preferences Store

public struct V2AdhanSyncReport: Equatable, Sendable {
    public let scheduledNotificationCount: Int
    public let maxSlots: Int
    public let horizonDaysCovered: Int
    public let removedStaleCount: Int
    public let fajrAlarmOutcome: V2FajrAlarmScheduleOutcome
    public let authSnapshot: V2NotificationAuthSnapshot
    public let selectedClip: V2AdhanClip
    public let syncedAt: Date

    public init(
        scheduledNotificationCount: Int,
        maxSlots: Int,
        horizonDaysCovered: Int,
        removedStaleCount: Int,
        fajrAlarmOutcome: V2FajrAlarmScheduleOutcome,
        authSnapshot: V2NotificationAuthSnapshot,
        selectedClip: V2AdhanClip,
        syncedAt: Date
    ) {
        self.scheduledNotificationCount = scheduledNotificationCount
        self.maxSlots = maxSlots
        self.horizonDaysCovered = horizonDaysCovered
        self.removedStaleCount = removedStaleCount
        self.fajrAlarmOutcome = fajrAlarmOutcome
        self.authSnapshot = authSnapshot
        self.selectedClip = selectedClip
        self.syncedAt = syncedAt
    }

    public var totalActiveAlertSlots: Int {
        scheduledNotificationCount + (fajrAlarmOutcome.usesAlarmKit ? 1 : 0)
    }
}

// MARK: - Adhan Notification Service

public final class V2AdhanNotificationService: @unchecked Sendable {
    public enum Keys {
        public static let preferences = "sadaqa.v2.alerts.preferences"
    }

    private let notificationCenter: any NotificationCenterProtocol
    private let fajrAlarmAdapter: V2FajrAlarmKitAdapter
    private let planner: V2AdhanAlertPlanner
    private let defaults: UserDefaults
    private let lock = NSLock()

    public init(
        notificationCenter: any NotificationCenterProtocol = V2SystemNotificationCenter(),
        fajrAlarmAdapter: V2FajrAlarmKitAdapter = V2FajrAlarmKitAdapter(),
        planner: V2AdhanAlertPlanner = V2AdhanAlertPlanner(),
        defaults: UserDefaults = .standard
    ) {
        self.notificationCenter = notificationCenter
        self.fajrAlarmAdapter = fajrAlarmAdapter
        self.planner = planner
        self.defaults = defaults
    }

    public var isFajrAlarmKitOSAvailable: Bool {
        fajrAlarmAdapter.isOS26Available
    }

    public func loadPreferences() -> V2AlertPreferences {
        lock.withLock {
            guard let data = defaults.data(forKey: Keys.preferences),
                  let decoded = try? JSONDecoder().decode(V2AlertPreferences.self, from: data) else {
                return V2AlertPreferences()
            }
            return decoded
        }
    }

    public func savePreferences(_ preferences: V2AlertPreferences) {
        lock.withLock {
            if let data = try? JSONEncoder().encode(preferences) {
                defaults.set(data, forKey: Keys.preferences)
            }
        }
    }

    public func currentAuthorizationSnapshot() async -> V2NotificationAuthSnapshot {
        await notificationCenter.authorizationSnapshot()
    }

    @discardableResult
    public func requestNotificationPermission() async -> Bool {
        await notificationCenter.requestAuthorization()
    }

    /// Atomically resyncs upcoming Adhan notifications (strictly <=58 slots) and
    /// coordinates opt-in iOS 26 Fajr AlarmKit with automatic Time Sensitive fallback.
    @discardableResult
    public func syncSchedule(
        days: [V2ScheduledDayInput],
        preferences: V2AlertPreferences,
        timeZoneIdentifier: String,
        now: Date = Date(),
        requestFajrAlarmAuthIfNeeded: Bool = false
    ) async -> V2AdhanSyncReport {
        savePreferences(preferences)

        let existingPending = await notificationCenter.pendingNotificationIdentifiers()
        let plan = planner.plan(
            days: days,
            preferences: preferences,
            timeZoneIdentifier: timeZoneIdentifier,
            existingPendingIdentifiers: existingPending,
            now: now
        )

        // 1. Coordinate optional iOS 26 Fajr AlarmKit for the nearest Fajr Adhan slot.
        let fajrOutcome = await fajrAlarmAdapter.syncFajrAlarm(
            candidate: plan.nextFajrAlarmCandidate,
            optInEnabled: preferences.fajrAlarmKitOptIn,
            requestAuthorizationIfNeeded: requestFajrAlarmAuthIfNeeded
        )

        // If AlarmKit owns the nearest Fajr slot, omit that single duplicate from UNUserNotificationCenter.
        // On any fallback (iOS 18-25, denied, error, or opt-in off), retain the Time Sensitive Fajr slot.
        let alarmOwnedSlotId: String? = fajrOutcome.usesAlarmKit ? plan.nextFajrAlarmCandidate?.id : nil
        let notificationSlots = plan.slotsToSchedule.filter { $0.id != alarmOwnedSlotId }

        // 2. Atomic remove-stale + schedule-fresh for managed `athar.prayer.*` / `athar.reminder.*` IDs only.
        notificationCenter.removePendingNotifications(withIdentifiers: plan.identifiersToRemove)

        var scheduledCount = 0
        for slot in notificationSlots {
            let payload = V2NotificationRequestPayload(
                identifier: slot.id,
                title: slot.title,
                body: slot.body,
                fireDate: slot.fireDate,
                soundFileName: slot.soundFileName,
                isTimeSensitive: slot.isTimeSensitive
            )
            do {
                try await notificationCenter.addNotificationRequest(payload)
                scheduledCount += 1
            } catch {
                continue
            }
        }

        let authSnapshot = await notificationCenter.authorizationSnapshot()
        return V2AdhanSyncReport(
            scheduledNotificationCount: scheduledCount,
            maxSlots: plan.maxSlots,
            horizonDaysCovered: plan.horizonDaysCovered,
            removedStaleCount: plan.identifiersToRemove.count,
            fajrAlarmOutcome: fajrOutcome,
            authSnapshot: authSnapshot,
            selectedClip: preferences.selectedClip,
            syncedAt: now
        )
    }

    /// Convenience helper computing a 15-day schedule from `CoreAPI` (honoring configured Hijri +/-2 offset) and syncing atomically.
    @discardableResult
    public func syncSchedule(
        core: any CoreAPI,
        city: V2OfflineCity,
        config: CorePrayerConfig,
        preferences: V2AlertPreferences,
        now: Date = Date(),
        dayCount: Int = V2AdhanAlertPlanner.defaultHorizonDays,
        hijriOffsetDays: Int? = nil,
        requestFajrAlarmAuthIfNeeded: Bool = false
    ) async -> V2AdhanSyncReport {
        let resolvedHijriOffset = hijriOffsetDays ?? defaults.integer(forKey: V2HijriCalendarHelper.offsetStorageKey)
        let days = V2AdhanAlertPlanner.buildMultiDaySchedule(
            core: core,
            city: city,
            config: config,
            startDate: now,
            dayCount: dayCount,
            hijriOffsetDays: resolvedHijriOffset
        )
        return await syncSchedule(
            days: days,
            preferences: preferences,
            timeZoneIdentifier: city.timezoneId,
            now: now,
            requestFajrAlarmAuthIfNeeded: requestFajrAlarmAuthIfNeeded
        )
    }
}
