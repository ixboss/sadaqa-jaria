// ============================================================================
// V2FajrAlarmKitAdapter.swift — Opt-in iOS 26 Fajr AlarmKit Adapter with
// automatic clean fallback to Time Sensitive UNUserNotificationCenter on
// iOS 18-25, denied/unavailable authorization, or scheduling error.
// - Guarded with `#if canImport(AlarmKit)` and `@available(iOS 26.1, *)`.
// - Fajr ONLY; zero ActivityKit / Live Activity; zero deprecated stop-button initializer.
// ============================================================================

import Foundation
import SwiftUI

#if canImport(AlarmKit)
import AlarmKit
#endif

// MARK: - AlarmKit Metadata (iOS 26+)

#if canImport(AlarmKit)
@available(iOS 26.1, *)
nonisolated public struct FajrAlarmMetadata: AlarmMetadata {
    public init() {}
}
#endif

// MARK: - Domain Types & Injectable Backend Protocol

public enum V2FajrAlarmAuthorizationState: String, Equatable, Sendable {
    case unsupportedOS
    case notDetermined
    case authorized
    case denied
}

public enum V2FajrFallbackReason: Equatable, Sendable {
    case optInDisabled
    case osBelow26
    case permissionDenied
    case permissionNotDetermined
    case noUpcomingFajr
    case schedulingFailed(String)

    public var summaryText: String {
        switch self {
        case .optInDisabled:
            return "Off — Fajr uses Time Sensitive notification"
        case .osBelow26:
            return "iOS 18-25 fallback — Time Sensitive Fajr active"
        case .permissionDenied:
            return "Alarm permission denied — Time Sensitive Fajr active"
        case .permissionNotDetermined:
            return "Alarm permission pending — Time Sensitive Fajr active"
        case .noUpcomingFajr:
            return "No upcoming Fajr slot in schedule"
        case .schedulingFailed(let detail):
            return "Fallback active (\(detail))"
        }
    }
}

public enum V2FajrAlarmScheduleOutcome: Equatable, Sendable {
    case scheduledAlarmKit(alarmId: UUID, fireDate: Date)
    case fallbackToNotification(reason: V2FajrFallbackReason)

    public var usesAlarmKit: Bool {
        if case .scheduledAlarmKit = self { return true }
        return false
    }
}

public protocol V2FajrAlarmBackendProtocol: Sendable {
    var isOS26Available: Bool { get }
    func currentAuthorizationState() -> V2FajrAlarmAuthorizationState
    func requestAuthorization() async -> V2FajrAlarmAuthorizationState
    func scheduleFajrAlarm(id: UUID, fireDate: Date, title: String, soundFileName: String) async throws
    func cancelFajrAlarm(id: UUID) throws
}

// MARK: - System iOS 26 AlarmKit Backend

public struct V2SystemFajrAlarmBackend: V2FajrAlarmBackendProtocol {
    public init() {}

    public var isOS26Available: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) {
            return true
        }
        #endif
        return false
    }

    public func currentAuthorizationState() -> V2FajrAlarmAuthorizationState {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) {
            switch AlarmManager.shared.authorizationState {
            case .authorized:
                return .authorized
            case .denied:
                return .denied
            case .notDetermined:
                return .notDetermined
            @unknown default:
                return .denied
            }
        }
        #endif
        return .unsupportedOS
    }

    public func requestAuthorization() async -> V2FajrAlarmAuthorizationState {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) {
            do {
                let state = try await AlarmManager.shared.requestAuthorization()
                switch state {
                case .authorized:
                    return .authorized
                case .denied:
                    return .denied
                case .notDetermined:
                    return .notDetermined
                @unknown default:
                    return .denied
                }
            } catch {
                return .denied
            }
        }
        #endif
        return .unsupportedOS
    }

    public func scheduleFajrAlarm(id: UUID, fireDate: Date, title: String, soundFileName: String) async throws {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) {
            let alertPresentation = AlarmPresentation.Alert(
                title: LocalizedStringResource(stringLiteral: title)
            )
            let presentation = AlarmPresentation(alert: alertPresentation)
            let attributes = AlarmAttributes<FajrAlarmMetadata>(
                presentation: presentation,
                metadata: FajrAlarmMetadata(),
                tintColor: AtharTheme.dark.emeraldAccent
            )
            let configuration = AlarmManager.AlarmConfiguration.alarm(
                schedule: .fixed(fireDate),
                attributes: attributes,
                sound: .named(soundFileName)
            )
            _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration)
            return
        }
        #endif
        throw V2FajrAlarmError.unsupportedOS
    }

    public func cancelFajrAlarm(id: UUID) throws {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) {
            try AlarmManager.shared.cancel(id: id)
            return
        }
        #endif
    }
}

public enum V2FajrAlarmError: Error, Equatable, Sendable {
    case unsupportedOS
    case denied
}

// MARK: - Opt-In Fajr AlarmKit Adapter (Guaranteed Clean Fallback)

public final class V2FajrAlarmKitAdapter: @unchecked Sendable {
    public enum Keys {
        public static let activeAlarmId = "sadaqa.v2.alerts.fajrAlarmId"
    }

    private let backend: any V2FajrAlarmBackendProtocol
    private let defaults: UserDefaults
    private let lock = NSLock()

    public init(
        backend: any V2FajrAlarmBackendProtocol = V2SystemFajrAlarmBackend(),
        defaults: UserDefaults = .standard
    ) {
        self.backend = backend
        self.defaults = defaults
    }

    public var isOS26Available: Bool {
        backend.isOS26Available
    }

    public func currentAuthorizationState() -> V2FajrAlarmAuthorizationState {
        guard backend.isOS26Available else { return .unsupportedOS }
        return backend.currentAuthorizationState()
    }

    public func cancelScheduledFajrAlarm() {
        guard let existingId = storedAlarmId() else { return }
        if backend.isOS26Available {
            try? backend.cancelFajrAlarm(id: existingId)
        }
        clearStoredAlarmId()
    }

    /// Attempts to schedule the next Fajr alarm via iOS 26 AlarmKit when opted-in.
    /// Always falls back cleanly to `.fallbackToNotification` on iOS 18-25,
    /// denied/unavailable permission, non-Fajr input, or scheduling failure.
    public func syncFajrAlarm(
        candidate: V2PlannedAlertSlot?,
        optInEnabled: Bool,
        requestAuthorizationIfNeeded: Bool = false
    ) async -> V2FajrAlarmScheduleOutcome {
        guard optInEnabled else {
            cancelScheduledFajrAlarm()
            return .fallbackToNotification(reason: .optInDisabled)
        }

        guard backend.isOS26Available else {
            clearStoredAlarmId()
            return .fallbackToNotification(reason: .osBelow26)
        }

        guard let fajrSlot = candidate,
              fajrSlot.prayer == .fajr,
              fajrSlot.kind == .adhan else {
            cancelScheduledFajrAlarm()
            return .fallbackToNotification(reason: .noUpcomingFajr)
        }

        var authState = backend.currentAuthorizationState()
        if authState == .notDetermined && requestAuthorizationIfNeeded {
            authState = await backend.requestAuthorization()
        }

        switch authState {
        case .unsupportedOS:
            clearStoredAlarmId()
            return .fallbackToNotification(reason: .osBelow26)
        case .denied:
            cancelScheduledFajrAlarm()
            return .fallbackToNotification(reason: .permissionDenied)
        case .notDetermined:
            cancelScheduledFajrAlarm()
            return .fallbackToNotification(reason: .permissionNotDetermined)
        case .authorized:
            break
        }

        // Replace any previously scheduled Fajr alarm atomically
        cancelScheduledFajrAlarm()

        let alarmId = UUID()
        do {
            try await backend.scheduleFajrAlarm(
                id: alarmId,
                fireDate: fajrSlot.fireDate,
                title: fajrSlot.title,
                soundFileName: fajrSlot.soundFileName ?? V2AdhanClip.makkah.fileName
            )
            storeAlarmId(alarmId)
            return .scheduledAlarmKit(alarmId: alarmId, fireDate: fajrSlot.fireDate)
        } catch {
            clearStoredAlarmId()
            return .fallbackToNotification(reason: .schedulingFailed(error.localizedDescription))
        }
    }

    // MARK: - Persistence Helpers

    private func storedAlarmId() -> UUID? {
        lock.withLock {
            defaults.string(forKey: Keys.activeAlarmId).flatMap(UUID.init(uuidString:))
        }
    }

    private func storeAlarmId(_ id: UUID) {
        lock.withLock {
            defaults.set(id.uuidString, forKey: Keys.activeAlarmId)
        }
    }

    private func clearStoredAlarmId() {
        lock.withLock {
            defaults.removeObject(forKey: Keys.activeAlarmId)
        }
    }
}
