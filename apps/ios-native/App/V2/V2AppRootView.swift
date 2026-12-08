// ============================================================================
// V2AppRootView.swift — Phase 1 Slice 1.9 V2 App Root & Live Bootstrap.
// - Resolves RO `content.db` from `Bundle.main` and private R/W `user.db` in
//   `Application Support/Athar/user.db` (never App Bundle or App Group).
// - Boots live `RustCoreAPI` when `#if canImport(sadaqa_coreFFI)` and
//   `content.db` exist; gracefully falls back to `MockCoreAPI` otherwise.
// - Presents `V2OnboardingView` -> 2-phase FadeThrough -> `TieredTabShellView`.
// - Triggers atomic `widget_snapshot.json` + <=58-slot Adhan refresh on active.
// - Enforces compile-time Staged Release Train guards (Apple Guideline 2.3.1).
// ============================================================================

import Combine
import Foundation
#if canImport(MetricKit)
import MetricKit
#endif
import SwiftUI

// MARK: - Compile-Time Staged Release Train Guards (Apple Guideline 2.3.1)

public enum V2ReleaseTrain {
    public static let marketingVersion: String = "1.0"

    #if ATHAR_V1_1
    public static let isV11AudioReciterEnabled: Bool = true
    #else
    public static let isV11AudioReciterEnabled: Bool = false
    #endif

    #if ATHAR_V2_0
    public static let isV20SpecialDaysEnabled: Bool = true
    public static let isV20ChallengeFajrAlarmEnabled: Bool = true
    #else
    public static let isV20SpecialDaysEnabled: Bool = false
    public static let isV20ChallengeFajrAlarmEnabled: Bool = false
    #endif
}

// MARK: - Split Storage Path Resolution (RO Bundle vs Private R/W App Support)

public enum V2StoragePaths {
    public static let userSubdirectory = "Athar"
    public static let userDatabaseFilename = "user.db"
    public static let contentDatabaseBaseName = "content"
    public static let contentDatabaseExtension = "db"

    public static func contentDatabaseURL(bundle: Bundle = .main, fileManager: FileManager = .default) -> URL? {
        if let rootURL = bundle.url(forResource: contentDatabaseBaseName, withExtension: contentDatabaseExtension) {
            return rootURL
        }
        if let subURL = bundle.url(forResource: contentDatabaseBaseName, withExtension: contentDatabaseExtension, subdirectory: "Resources") {
            return subURL
        }
        if let resourceURL = bundle.resourceURL {
            for rel in ["\(contentDatabaseBaseName).\(contentDatabaseExtension)", "Resources/\(contentDatabaseBaseName).\(contentDatabaseExtension)"] {
                let candidate = resourceURL.appendingPathComponent(rel)
                if fileManager.fileExists(atPath: candidate.path) { return candidate }
            }
        }
        return nil
    }

    /// Resolves private R/W `Application Support/Athar/user.db` (never App Bundle or App Group).
    public static func userDatabaseURL(fileManager: FileManager = .default) throws -> URL {
        let appSupport = try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let atharDir = appSupport.appendingPathComponent(userSubdirectory, isDirectory: true)
        if !fileManager.fileExists(atPath: atharDir.path) {
            try fileManager.createDirectory(at: atharDir, withIntermediateDirectories: true)
        }
        return atharDir.appendingPathComponent(userDatabaseFilename, isDirectory: false)
    }

    /// Validates that `url` is strictly inside private Application Support and
    /// never inside an `.app` bundle or an App Group shared container.
    public static func isValidPrivateUserDatabaseURL(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let inAppSupport = path.contains("/Application Support/\(userSubdirectory)/\(userDatabaseFilename)")
        let inBundle = path.contains(".app/")
        let inAppGroup = path.contains("group.app.sadaqa") || path.contains("/Shared/AppGroup/")
        return inAppSupport && !inBundle && !inAppGroup
    }
}

// MARK: - Live Rust / Mock Core Bootstrapper

public enum V2CoreBackendKind: Equatable, Sendable {
    case rustFFI(contentDbPath: String, userDbPath: String)
    case mockFallback(reason: String)
}

public struct V2AppBootstrapResult: Sendable {
    public let core: any CoreAPI
    public let backend: V2CoreBackendKind
    public let contentDbURL: URL?
    public let userDbURL: URL?
}

public enum V2AppBootstrapper {
    public static func bootstrap(
        bundle: Bundle = .main,
        fileManager: FileManager = .default
    ) -> V2AppBootstrapResult {
        let contentURL = V2StoragePaths.contentDatabaseURL(bundle: bundle, fileManager: fileManager)
        let userURL = try? V2StoragePaths.userDatabaseURL(fileManager: fileManager)

        #if canImport(sadaqa_coreFFI)
        if let contentURL, let userURL, fileManager.fileExists(atPath: contentURL.path) {
            do {
                let rustCore = try RustCoreAPI(
                    contentDbPath: contentURL.path,
                    userDbPath: userURL.path
                )
                return V2AppBootstrapResult(
                    core: rustCore,
                    backend: .rustFFI(contentDbPath: contentURL.path, userDbPath: userURL.path),
                    contentDbURL: contentURL,
                    userDbURL: userURL
                )
            } catch {
                let reason = "RustCoreAPI open failed: \(error)"
                NSLog("[Athar] ERROR: %@", reason)
                return V2AppBootstrapResult(
                    core: MockCoreAPI(),
                    backend: .mockFallback(reason: reason),
                    contentDbURL: contentURL,
                    userDbURL: userURL
                )
            }
        }
        let reason = contentURL == nil
            ? "Bundled content.db missing from Bundle root and Resources/"
            : "user.db path unavailable in Application Support"
        NSLog("[Athar] ERROR: %@", reason)
        return V2AppBootstrapResult(
            core: MockCoreAPI(),
            backend: .mockFallback(reason: reason),
            contentDbURL: contentURL,
            userDbURL: userURL
        )
        #else
        return V2AppBootstrapResult(
            core: MockCoreAPI(),
            backend: .mockFallback(reason: "sadaqa_coreFFI not linked"),
            contentDbURL: contentURL,
            userDbURL: userURL
        )
        #endif
    }
}

// MARK: - Zero-SDK MetricKit Diagnostics & Sanitized Snapshot (Pillar 5)

public struct V2MetricKitSummary: Codable, Equatable, Sendable {
    public let lastPayloadAtISO8601: String?
    public let crashCount: Int
    public let hangCount: Int
    public let cpuExceptionCount: Int
    public let diskWriteExceptionCount: Int
}

public final class V2MetricKitDiagnosticsManager: NSObject, @unchecked Sendable {
    public static let shared = V2MetricKitDiagnosticsManager()
    public static let storageKey = "sadaqa.v2.diagnostics.metricKitSummary"

    private let lock = NSLock()
    private var isSubscribed: Bool = false
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init()
    }

    /// Registers Apple MetricKit subscriber once at app startup (zero third-party SDKs).
    public func start() {
        lock.lock()
        defer { lock.unlock() }
        guard !isSubscribed else { return }
        isSubscribed = true
        #if canImport(MetricKit) && os(iOS)
        MXMetricManager.shared.add(self)
        #endif
    }

    public var isActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isSubscribed
    }

    public func recordSummary(
        crashCount: Int,
        hangCount: Int,
        cpuExceptionCount: Int = 0,
        diskWriteExceptionCount: Int = 0,
        at date: Date = Date()
    ) {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let summary = V2MetricKitSummary(
            lastPayloadAtISO8601: formatter.string(from: date),
            crashCount: max(0, crashCount),
            hangCount: max(0, hangCount),
            cpuExceptionCount: max(0, cpuExceptionCount),
            diskWriteExceptionCount: max(0, diskWriteExceptionCount)
        )
        if let encoded = try? JSONEncoder().encode(summary) {
            defaults.set(encoded, forKey: Self.storageKey)
        }
    }

    public func latestSummary() -> V2MetricKitSummary? {
        guard let data = defaults.data(forKey: Self.storageKey) else { return nil }
        return try? JSONDecoder().decode(V2MetricKitSummary.self, from: data)
    }

    public func statusDescription() -> String {
        guard let summary = latestSummary(), let ts = summary.lastPayloadAtISO8601 else {
            return isActive ? "subscribed (no payloads yet)" : "idle"
        }
        return "subscribed (last=\(ts), crashes=\(summary.crashCount), hangs=\(summary.hangCount), cpu=\(summary.cpuExceptionCount), disk=\(summary.diskWriteExceptionCount))"
    }
}

#if canImport(MetricKit) && os(iOS)
extension V2MetricKitDiagnosticsManager: MXMetricManagerSubscriber {
    public func didReceive(_ payloads: [MXMetricPayload]) {
        guard !payloads.isEmpty else { return }
        let existing = latestSummary()
        recordSummary(
            crashCount: existing?.crashCount ?? 0,
            hangCount: existing?.hangCount ?? 0,
            cpuExceptionCount: existing?.cpuExceptionCount ?? 0,
            diskWriteExceptionCount: existing?.diskWriteExceptionCount ?? 0,
            at: Date()
        )
    }

    public func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard !payloads.isEmpty else { return }
        var crashes = 0
        var hangs = 0
        var cpu = 0
        var disk = 0
        for payload in payloads {
            crashes += payload.crashDiagnostics?.count ?? 0
            hangs += payload.hangDiagnostics?.count ?? 0
            cpu += payload.cpuExceptionDiagnostics?.count ?? 0
            disk += payload.diskWriteExceptionDiagnostics?.count ?? 0
        }
        recordSummary(
            crashCount: crashes,
            hangCount: hangs,
            cpuExceptionCount: cpu,
            diskWriteExceptionCount: disk,
            at: Date()
        )
    }
}
#endif

/// Strictly sanitized diagnostic snapshot with ZERO PII, ZERO GPS coordinates, and ZERO user content.
public struct V2DiagnosticSnapshot: Codable, Equatable, Sendable {
    public static let dbSchemaVersionConstant: String = "v1"

    public let appVersion: String
    public let buildNumber: String
    public let iosVersion: String
    public let deviceModel: String
    public let dbSchemaVersion: String
    public let locale: String
    public let metricKitStatus: String

    /// Hardware identifier (e.g. "iPhone17,1") via POSIX uname — never user-assigned device name.
    public static func hardwareModelIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let bytes = withUnsafeBytes(of: &systemInfo.machine) { raw -> [UInt8] in
            Array(raw.prefix { $0 != 0 })
        }
        let decoded = String(decoding: bytes, as: UTF8.self)
        return decoded.isEmpty ? "iOS-Device" : decoded
    }

    public static func current(
        bundle: Bundle = .main,
        defaults: UserDefaults = .standard,
        localeIdentifier: String? = nil,
        diagnosticsManager: V2MetricKitDiagnosticsManager = .shared
    ) -> V2DiagnosticSnapshot {
        let appVersion = (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
        let buildNumber = (bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "10"
        let osVer = ProcessInfo.processInfo.operatingSystemVersion
        let iosVersion = "\(osVer.majorVersion).\(osVer.minorVersion).\(osVer.patchVersion)"
        let rawLocale = localeIdentifier
            ?? defaults.string(forKey: V2AppLanguagePreference.storageKey)
            ?? Locale.current.language.languageCode?.identifier
            ?? "ar"
        let sanitizedLocale = String(rawLocale.prefix(12))
            .filter { $0.isLetter || $0 == "-" || $0 == "_" }

        return V2DiagnosticSnapshot(
            appVersion: appVersion,
            buildNumber: buildNumber,
            iosVersion: iosVersion,
            deviceModel: hardwareModelIdentifier(),
            dbSchemaVersion: dbSchemaVersionConstant,
            locale: sanitizedLocale.isEmpty ? "ar" : sanitizedLocale,
            metricKitStatus: diagnosticsManager.statusDescription()
        )
    }

    public func sanitizedJSONString() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(self),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }
}

// MARK: - Root Phase Controller

public enum V2AppRootPhase: Equatable, Sendable {
    case onboarding
    case shell
}

@MainActor
public final class V2AppRootController: ObservableObject {
    public let core: any CoreAPI
    public let defaults: UserDefaults
    public let backend: V2CoreBackendKind
    public let onboardingStore: V2OnboardingStore
    private let notificationService: V2AdhanNotificationService

    @Published public private(set) var phase: V2AppRootPhase
    @Published public private(set) var lastForegroundSyncAt: Date?

    /// Non-nil when `sadaqa_coreFFI` is linked in this binary yet bootstrap fell back to MockCoreAPI.
    public var mockFallbackDebugWarning: String? {
        guard case .mockFallback(let reason) = backend else { return nil }
        #if canImport(sadaqa_coreFFI)
        return "MOCK FALLBACK ACTIVE: \(reason)"
        #else
        return nil
        #endif
    }

    public init(
        bootstrap: V2AppBootstrapResult? = nil,
        defaults: UserDefaults = .standard,
        notificationService: V2AdhanNotificationService? = nil
    ) {
        let resolved = bootstrap ?? V2AppBootstrapper.bootstrap()
        self.core = resolved.core
        self.defaults = defaults
        self.backend = resolved.backend
        let store = V2OnboardingStore(core: resolved.core, defaults: defaults)
        self.onboardingStore = store
        self.notificationService = notificationService ?? V2AdhanNotificationService(defaults: defaults)
        self.phase = store.isCompleted ? .shell : .onboarding
        V2MetricKitDiagnosticsManager.shared.start()
    }

    public func completeOnboarding() {
        phase = .shell
    }

    /// Refreshes atomic `widget_snapshot.json` and <=58-slot Adhan notifications
    /// whenever the app becomes active in the foreground.
    public func handleActiveForeground(now: Date = Date()) async {
        let todayVM = V2TodayViewModel(core: core, defaults: defaults, now: now)
        todayVM.refresh(now: now, publishSnapshot: true)
        await todayVM.resyncAdhanAlerts(service: notificationService, now: now)
        lastForegroundSyncAt = now
    }
}

// MARK: - V2 App Root View (2-Phase FadeThrough)

public struct V2AppRootView: View {
    @StateObject private var controller: V2AppRootController
    @Namespace private var launchHeroNamespace
    @State private var showLaunchOverlay: Bool
    @State private var isLaunchWordmarkInOverlay: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @MainActor
    public init(controller: V2AppRootController? = nil) {
        let resolved = controller ?? V2AppRootController()
        let shouldPresentLaunch = V2GhaythLaunchOverlay.shouldPresent(isOnboardingActive: resolved.phase == .onboarding)
        _controller = StateObject(wrappedValue: resolved)
        _showLaunchOverlay = State(initialValue: shouldPresentLaunch)
        _isLaunchWordmarkInOverlay = State(initialValue: shouldPresentLaunch)
    }

    public var body: some View {
        ZStack {
            switch controller.phase {
            case .onboarding:
                V2OnboardingView(store: controller.onboardingStore) {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
                        controller.completeOnboarding()
                    }
                }
                .transition(fadeThroughTransition)
            case .shell:
                TieredTabShellView(
                    core: controller.core,
                    defaults: controller.defaults,
                    showOnboardingIfNeeded: false
                )
                .transition(fadeThroughTransition)
            }
        }
        .environment(\.v2LaunchHeroNamespace, launchHeroNamespace)
        .environment(\.v2LaunchHeroInOverlay, isLaunchWordmarkInOverlay)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: controller.phase)
        .overlay {
            if showLaunchOverlay {
                V2GhaythLaunchOverlay(heroNamespace: launchHeroNamespace, isWordmarkInOverlay: $isLaunchWordmarkInOverlay)
            }
        }
        .overlay(alignment: .top) {
            if let warning = controller.mockFallbackDebugWarning {
                Text(warning).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.red.opacity(0.92), in: Capsule()).padding(.top, 8)
                    .accessibilityIdentifier("v2.mockFallbackWarning")
            }
        }
        .task { await controller.handleActiveForeground() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active { Task { await controller.handleActiveForeground() } }
        }
    }

    private var fadeThroughTransition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.98)), removal: .opacity)
    }
}
