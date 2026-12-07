// ============================================================================
// V2Slice19CutoverTests.swift — Contract tests for Phase 1 Slice 1.9:
// 1. Split storage path separation (RO Bundle content.db vs private R/W
//    Application Support/Athar/user.db; never App Bundle or App Group SQLite)
// 2. V2AppRootController bootstrap state machine (onboarding -> shell +
//    foreground widget & Adhan schedule sync)
// 3. Native iOS 26 AppIcon.appiconset Contents.json + 3 valid 1024x1024 PNGs
//    (Light, Dark luminosity, Tinted luminosity)
// 4. Compile-time Staged Release Train guards (zero V1.1/V2.0 leaks in V1.0)
// ============================================================================

import Foundation
import XCTest
@testable import SadaqaJaria

private final class StubNotificationCenter: NotificationCenterProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var scheduledIds: [String] = []

    func authorizationSnapshot() async -> V2NotificationAuthSnapshot {
        V2NotificationAuthSnapshot(authorizationStatus: .authorized, timeSensitiveEnabled: true, soundEnabled: true)
    }

    func requestAuthorization() async -> Bool { true }

    func pendingNotificationIdentifiers() async -> [String] {
        lock.withLock { scheduledIds }
    }

    func removePendingNotifications(withIdentifiers identifiers: [String]) {
        lock.withLock { scheduledIds.removeAll { identifiers.contains($0) } }
    }

    func addNotificationRequest(_ request: V2NotificationRequestPayload) async throws {
        lock.withLock { scheduledIds.append(request.identifier) }
    }
}

final class V2Slice19CutoverTests: XCTestCase {

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "app.sadaqa.tests.slice19.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    // MARK: - 1. Split Storage Path Separation

    func testStoragePathSeparationAndAppGroupRejection() throws {
        let userURL = try V2StoragePaths.userDatabaseURL()
        XCTAssertTrue(V2StoragePaths.isValidPrivateUserDatabaseURL(userURL))
        XCTAssertTrue(userURL.path.hasSuffix("/Application Support/Athar/user.db"))

        let badAppGroupURL = URL(fileURLWithPath: "/private/var/mobile/Containers/Shared/AppGroup/group.app.sadaqa.shared/user.db")
        XCTAssertFalse(V2StoragePaths.isValidPrivateUserDatabaseURL(badAppGroupURL))

        let badBundleURL = URL(fileURLWithPath: "/private/var/containers/Bundle/Application/UUID/SadaqaJaria.app/user.db")
        XCTAssertFalse(V2StoragePaths.isValidPrivateUserDatabaseURL(badBundleURL))
    }

    // MARK: - 2. V2AppRootController State Machine & Foreground Sync

    @MainActor
    func testAppRootBootstrapStateMachineAndForegroundSync() async {
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let bootstrap = V2AppBootstrapper.bootstrap()
        let stubCenter = StubNotificationCenter()
        let notifService = V2AdhanNotificationService(notificationCenter: stubCenter, defaults: defaults)

        let controller = V2AppRootController(
            bootstrap: bootstrap,
            defaults: defaults,
            notificationService: notifService
        )

        // Fresh install starts in onboarding phase
        XCTAssertEqual(controller.phase, .onboarding)

        // Complete onboarding -> transitions cleanly to shell phase
        controller.onboardingStore.completeOnboarding()
        controller.completeOnboarding()
        XCTAssertEqual(controller.phase, .shell)

        // Active foreground triggers atomic widget snapshot + <=58-slot Adhan sync
        let fixedNow = Date(timeIntervalSince1970: 1_743_465_600)
        await controller.handleActiveForeground(now: fixedNow)
        XCTAssertEqual(controller.lastForegroundSyncAt, fixedNow)

        // Subsequent launch with completed onboarding starts directly in shell
        let secondLaunch = V2AppRootController(
            bootstrap: bootstrap,
            defaults: defaults,
            notificationService: notifService
        )
        XCTAssertEqual(secondLaunch.phase, .shell)
    }

    // MARK: - 3. iOS 26 Light / Dark / Tinted AppIcon Asset Catalog Validity

    func testAppIconAssetCatalogAndThree1024PNGs() throws {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let iconSetDir = testsDir
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Assets.xcassets/AppIcon.appiconset", isDirectory: true)

        let contentsURL = iconSetDir.appendingPathComponent("Contents.json")
        guard FileManager.default.fileExists(atPath: contentsURL.path) else {
            throw XCTSkip("Source-relative AppIcon.appiconset not mounted in this test sandbox")
        }

        let jsonData = try Data(contentsOf: contentsURL)
        let jsonObject = try XCTUnwrap(JSONSerialization.jsonObject(with: jsonData) as? [String: Any])
        let images = try XCTUnwrap(jsonObject["images"] as? [[String: Any]])
        XCTAssertEqual(images.count, 3)

        let expectedFiles = ["AppIcon-Light.png", "AppIcon-Dark.png", "AppIcon-Tinted.png"]
        let filenames = images.compactMap { $0["filename"] as? String }
        XCTAssertEqual(Set(filenames), Set(expectedFiles))

        let pngSignature = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        for filename in expectedFiles {
            let pngURL = iconSetDir.appendingPathComponent(filename)
            let data = try Data(contentsOf: pngURL)
            XCTAssertGreaterThan(data.count, 24, "\(filename) is too small")
            XCTAssertEqual(data.prefix(8), pngSignature, "\(filename) missing PNG signature")

            // IHDR width (bytes 16..19) and height (bytes 20..23) big-endian UInt32
            let width = data.subdata(in: 16..<20).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            let height = data.subdata(in: 20..<24).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            XCTAssertEqual(width, 1024, "\(filename) width must be 1024")
            XCTAssertEqual(height, 1024, "\(filename) height must be 1024")
        }
    }

    // MARK: - 4. Compile-Time Staged Release Train Guard (V1.0)

    func testStagedReleaseTrainGuardsDisableV11AndV20InV10Build() {
        XCTAssertEqual(V2ReleaseTrain.marketingVersion, "1.0")
        XCTAssertFalse(V2ReleaseTrain.isV11AudioReciterEnabled)
        XCTAssertFalse(V2ReleaseTrain.isV20SpecialDaysEnabled)
        XCTAssertFalse(V2ReleaseTrain.isV20ChallengeFajrAlarmEnabled)
    }
}
