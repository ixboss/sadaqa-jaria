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

    /// Locates bundled read-only `content.db` (checks bundle root and `Resources/`).
    public static func contentDatabaseURL(bundle: Bundle = .main, fileManager: FileManager = .default) -> URL? {
        if let rootURL = bundle.url(
            forResource: contentDatabaseBaseName,
            withExtension: contentDatabaseExtension
        ) {
            return rootURL
        }
        if let subURL = bundle.url(
            forResource: contentDatabaseBaseName,
            withExtension: contentDatabaseExtension,
            subdirectory: "Resources"
        ) {
            return subURL
        }
        if let resourceURL = bundle.resourceURL {
            for rel in ["\(contentDatabaseBaseName).\(contentDatabaseExtension)", "Resources/\(contentDatabaseBaseName).\(contentDatabaseExtension)"] {
                let candidate = resourceURL.appendingPathComponent(rel)
                if fileManager.fileExists(atPath: candidate.path) {
                    return candidate
                }
            }
        }
        return nil
    }

    /// Resolves private R/W `Application Support/Athar/user.db` (never App Bundle or App Group).
    public static func userDatabaseURL(fileManager: FileManager = .default) throws -> URL {
        let appSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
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
    }

    public func completeOnboarding() {
        phase = .shell
    }

    /// Refreshes atomic `widget_snapshot.json` and <=58-slot Adhan notifications
    /// whenever the app becomes active in the foreground.
    public func handleActiveForeground(now: Date = Date()) async {
        let todayVM = V2TodayViewModel(core: core, defaults: defaults, now: now)
        todayVM.refresh(now: now, publishSnapshot: true)

        var prefs = notificationService.loadPreferences()
        prefs.useArabicIndicDigits = todayVM.useArabicIndicDigits
        let config = CorePrayerConfig(
            lat: todayVM.city.lat,
            lng: todayVM.city.lng,
            method: todayVM.method
        )
        _ = await notificationService.syncSchedule(
            core: core,
            city: todayVM.city,
            config: config,
            preferences: prefs,
            now: now,
            requestFajrAlarmAuthIfNeeded: false
        )
        lastForegroundSyncAt = now
    }
}

// MARK: - V2 App Root View (2-Phase FadeThrough)

public struct V2AppRootView: View {
    @StateObject private var controller: V2AppRootController
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @MainActor
    public init(controller: V2AppRootController? = nil) {
        _controller = StateObject(wrappedValue: controller ?? V2AppRootController())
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
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: controller.phase)
        .overlay(alignment: .top) {
            if let warning = controller.mockFallbackDebugWarning {
                Text(warning)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.red.opacity(0.92), in: Capsule())
                    .padding(.top, 8)
                    .accessibilityIdentifier("v2.mockFallbackWarning")
            }
        }
        .task {
            await controller.handleActiveForeground()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await controller.handleActiveForeground() }
            }
        }
    }

    private var fadeThroughTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.98)),
            removal: .opacity
        )
    }
}
