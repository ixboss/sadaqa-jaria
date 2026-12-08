// ============================================================================
// V2Wave26GhaythBrandTests.swift — Wave 2.6C Regression Tests:
// 1. iOS 26 Light/Dark/Tinted AppIcon.appiconset Contents.json + 1024x1024 PNGs
// 2. Ghayth brand identity strings (AR "غَيْث" / EN "Ghayth")
// 3. 4-screen <60s offline onboarding progression + skip state transitions
// 4. 1.0s Ghayth launch animation timing constants
// ============================================================================

import CoreGraphics
import CoreLocation
import Foundation
#if canImport(UIKit)
import UIKit
#endif
import XCTest
@testable import SadaqaJaria

final class V2Wave26GhaythBrandTests: XCTestCase {

    // MARK: - Nonisolated Helpers (Strict Swift 5/6 Concurrency Safe)

    nonisolated private static func appIconSetDirectory(sourceFile: String = #filePath) -> URL {
        URL(fileURLWithPath: sourceFile)
            .deletingLastPathComponent() // Tests/
            .deletingLastPathComponent() // apps/ios-native/
            .appendingPathComponent("Resources/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
    }

    nonisolated private static func pngDimensions(at url: URL) throws -> (width: Int, height: Int) {
        let data = try Data(contentsOf: url)
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard data.count >= 24, Array(data.prefix(8)) == signature else {
            throw NSError(domain: "V2Wave26GhaythBrandTests", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Invalid PNG signature at \(url.path)"
            ])
        }
        let width = Int(data[16]) << 24 | Int(data[17]) << 16 | Int(data[18]) << 8 | Int(data[19])
        let height = Int(data[20]) << 24 | Int(data[21]) << 16 | Int(data[22]) << 8 | Int(data[23])
        return (width, height)
    }

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "app.sadaqa.v2.wave26c.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sadaqa-wave26c-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - 1. iOS 26 Light/Dark/Tinted AppIcon Asset Catalog Contract

    func testAppIconAssetCatalogHasValidLightDarkTinted1024PNGs() throws {
        let iconDir = Self.appIconSetDirectory()
        let contentsURL = iconDir.appendingPathComponent("Contents.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: contentsURL.path), "Missing AppIcon Contents.json")

        let data = try Data(contentsOf: contentsURL)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let images = try XCTUnwrap(json["images"] as? [[String: Any]])
        XCTAssertEqual(images.count, 3, "Expected Light, Dark, and Tinted icon entries")

        var foundLight = false
        var foundDark = false
        var foundTinted = false

        for entry in images {
            XCTAssertEqual(entry["idiom"] as? String, "universal")
            XCTAssertEqual(entry["platform"] as? String, "ios")
            XCTAssertEqual(entry["size"] as? String, "1024x1024")
            let filename = try XCTUnwrap(entry["filename"] as? String)
            let pngURL = iconDir.appendingPathComponent(filename)
            XCTAssertTrue(FileManager.default.fileExists(atPath: pngURL.path), "Missing PNG: \(filename)")

            let dims = try Self.pngDimensions(at: pngURL)
            XCTAssertEqual(dims.width, 1024, "Expected 1024px width for \(filename)")
            XCTAssertEqual(dims.height, 1024, "Expected 1024px height for \(filename)")

            if let appearances = entry["appearances"] as? [[String: String]],
               let luminosity = appearances.first(where: { $0["appearance"] == "luminosity" })?["value"] {
                if luminosity == "dark" { foundDark = true }
                if luminosity == "tinted" { foundTinted = true }
            } else {
                foundLight = true
            }
        }

        XCTAssertTrue(foundLight, "Missing Light AppIcon appearance")
        XCTAssertTrue(foundDark, "Missing Dark AppIcon appearance")
        XCTAssertTrue(foundTinted, "Missing Tinted AppIcon appearance")
    }

    // MARK: - 2. Ghayth Brand Identity Strings (AR / EN)

    @MainActor
    func testGhaythBrandStringsAndLaunchTimingContract() {
        XCTAssertEqual(V2L10n.brandNameAr, "غَيْث")
        XCTAssertEqual(V2L10n.brandNameEn, "Ghayth")
        XCTAssertEqual(V2L10n.text(.brandName, language: .arabic), "غَيْث")
        XCTAssertEqual(V2L10n.text(.brandName, language: .english), "Ghayth")

        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let l10n = V2L10n(defaults: defaults)
        XCTAssertEqual(l10n.t(.brandName), "غَيْث")
        l10n.setLanguage(.english)
        XCTAssertEqual(l10n.t(.brandName), "Ghayth")

        XCTAssertEqual(V2GhaythLaunchOverlay.totalDuration, 1.0, accuracy: 0.001)
        XCTAssertEqual(V2GhaythLaunchOverlay.reduceMotionDuration, 0.25, accuracy: 0.001)
        XCTAssertEqual(V2GhaythLaunchOverlay.strokeStagger, 0.06, accuracy: 0.001)
        XCTAssertEqual(V2GhaythLaunchOverlay.emblemSettleDuration, 0.55, accuracy: 0.001)
        XCTAssertEqual(V2GhaythLaunchOverlay.heroMorphDuration, 0.45, accuracy: 0.001)
        XCTAssertEqual(V2GhaythLaunchOverlay.heroWordmarkID, "ghayth.launch.wordmark")
    }

    // MARK: - 3. 4-Screen Onboarding Progression & Skip State Transitions

    @MainActor
    func testFourStepOnboardingProgressionAndDhikrGate() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        var hapticSteps: [Int] = []
        let fixedNow = Date(timeIntervalSince1970: 1_773_576_000)

        let store = V2OnboardingStore(
            core: core,
            defaults: defaults,
            publisher: publisher,
            now: fixedNow,
            onHaptic: { hapticSteps.append($0) }
        )

        XCTAssertEqual(V2OnboardingStep.allCases, [.welcome, .location, .dhikr, .reminders])
        XCTAssertEqual(store.currentStep, .welcome)
        XCTAssertFalse(store.isCompleted)
        XCTAssertTrue(store.canAdvance)

        // Screen 1 -> Screen 2 (Location)
        XCTAssertTrue(store.advanceStep())
        XCTAssertEqual(store.currentStep, .location)
        let matched = store.selectNearestCity(
            coordinate: CLLocationCoordinate2D(latitude: 21.4225, longitude: 39.8262),
            now: fixedNow
        )
        XCTAssertEqual(matched.id, "sa-makkah")
        XCTAssertNotNil(store.previewTimes)

        // Screen 2 -> Screen 3 (First Tactile Moment: 3x "سبحان الله")
        XCTAssertTrue(store.advanceStep())
        XCTAssertEqual(store.currentStep, .dhikr)
        XCTAssertEqual(store.currentDhikrPhrase.arabic, "سُبْحَانَ اللَّهِ")
        XCTAssertFalse(store.canAdvance)
        XCTAssertFalse(store.advanceStep())

        store.recordDhikrTap()
        store.recordDhikrTap()
        XCTAssertFalse(store.isDhikrComplete)
        store.recordDhikrTap()
        XCTAssertTrue(store.isDhikrComplete)
        XCTAssertEqual(store.dhikrProgress, 1.0, accuracy: 0.001)
        XCTAssertEqual(hapticSteps, [1, 2, 3])

        // Screen 3 -> Screen 4 (Gentle Reminders)
        XCTAssertTrue(store.advanceStep())
        XCTAssertEqual(store.currentStep, .reminders)
        XCTAssertFalse(store.advanceStep(), "Reminders is the terminal onboarding step")

        // Back navigation works cleanly
        store.previousStep()
        XCTAssertEqual(store.currentStep, .dhikr)
        XCTAssertTrue(store.advanceStep())
        XCTAssertEqual(store.currentStep, .reminders)

        store.setNotificationsPrimerAccepted(true)
        let snapshot = store.completeOnboarding(now: fixedNow)
        XCTAssertTrue(store.isCompleted)
        XCTAssertEqual(snapshot?.cityName, "مكة المكرمة")
    }

    @MainActor
    func testOnboardingSkipCompletesCleanlyFromFirstBreath() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let fixedNow = Date(timeIntervalSince1970: 1_773_576_000)

        let store = V2OnboardingStore(core: core, defaults: defaults, publisher: publisher, now: fixedNow)
        XCTAssertEqual(store.currentStep, .welcome)
        XCTAssertFalse(store.isCompleted)

        let snapshot = store.skipOnboarding(now: fixedNow)
        XCTAssertTrue(store.isCompleted)
        XCTAssertNotNil(snapshot)
        XCTAssertTrue(defaults.bool(forKey: V2OnboardingStore.Keys.completed))
    }

    // MARK: - 4. Wave 2.7A Unified 1080x1350 Branded PNG Share Card Renderer

    @MainActor
    func testGhaythShareCardRendererProducesValid1080x1350PNGForAyahAndThikr() throws {
        XCTAssertEqual(V2GhaythShareCardRenderer.cardSize, CGSize(width: 1080, height: 1350))

        let ayahPayload = V2AyahShareCardPayload(
            arabicTextUnicode: "ٱللَّهُ لَا إِلَـٰهَ إِلَّا هُوَ ٱلْحَيُّ ٱلْقَيُّومُ",
            translationEn: "Allah — there is no deity except Him, the Ever-Living.",
            attributionEn: "Al-Baqarah 2:255",
            attributionAr: "سورة البقرة · الآية ٢٥٥",
            surah: 2,
            numberInSurah: 255
        )
        let ayahContent = V2GhaythShareCardContent.ayah(ayahPayload)
        XCTAssertFalse(V2AyahShareCardPayload.containsPUACodepoints(ayahContent.arabicText))

        let thikrItem = V2AthkarItem(
            id: "morning-1", categoryId: "morning",
            titleAr: "أذكار الصباح", titleEn: "Morning",
            textAr: "أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ",
            transliteration: "", translationEn: "",
            sourceAr: "رواه مسلم", sourceEn: "Sahih Muslim", countTarget: 1
        )
        let thikrContent = V2GhaythShareCardContent.thikr(thikrItem)

        #if canImport(UIKit)
        for (label, content) in [("Ayah", ayahContent), ("Thikr", thikrContent)] {
            let image = try XCTUnwrap(V2GhaythShareCardRenderer.renderUIImage(content: content), "Failed to render \(label) card")
            XCTAssertEqual(Int(image.size.width.rounded()), 1080, "\(label) width must be 1080")
            XCTAssertEqual(Int(image.size.height.rounded()), 1350, "\(label) height must be 1350")
            let png = try XCTUnwrap(image.pngData(), "\(label) PNG data must be non-nil")
            XCTAssertGreaterThan(png.count, 1024, "\(label) PNG must be non-empty")
            XCTAssertEqual(Array(png.prefix(8)), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], "\(label) must have valid PNG header")
        }
        #endif
    }
}
