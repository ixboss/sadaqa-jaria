// ============================================================================
// V2Wave26GhaythBrandTests.swift — Wave 2.6C / 2.8 Regression Tests:
// 1. iOS 26 Light/Dark/Tinted AppIcon.appiconset Contents.json + 1024x1024 PNGs
// 2. Mathab brand identity strings (AR "مَثَاب" / EN "Mathab") + taglines
// 3. 4-screen <60s offline onboarding progression + thumb-zone ergonomics
// 4. 0.72s curved KeyframeAnimator launch reveal + V2MathabEmblem + reduceMotion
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

    // MARK: - 2. Mathab Brand Identity Strings & 0.72s Launch Timing Contract

    @MainActor
    func testGhaythBrandStringsAndLaunchTimingContract() {
        XCTAssertEqual(V2L10n.brandNameAr, "مَثَاب")
        XCTAssertEqual(V2L10n.brandNameEn, "Mathab")
        XCTAssertEqual(V2L10n.brandTaglineAr, "القرآن، الصلاة، والأذكار في مساحة هادئة تحفظ وقتك")
        XCTAssertEqual(V2L10n.brandTaglineEn, "Quran, prayer, and athkar in one quiet space")
        XCTAssertEqual(V2L10n.text(.brandName, language: .arabic), "مَثَاب")
        XCTAssertEqual(V2L10n.text(.brandName, language: .english), "Mathab")
        XCTAssertEqual(V2L10n.text(.brandTagline, language: .arabic), V2L10n.onboardingSubtitleAr)
        XCTAssertEqual(V2L10n.text(.brandTagline, language: .english), V2L10n.onboardingSubtitleEn)

        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let l10n = V2L10n(defaults: defaults)
        XCTAssertEqual(l10n.t(.brandName), "مَثَاب")
        XCTAssertEqual(l10n.t(.brandTagline), V2L10n.onboardingSubtitleAr)
        l10n.setLanguage(.english)
        XCTAssertEqual(l10n.t(.brandName), "Mathab")
        XCTAssertEqual(l10n.t(.brandTagline), V2L10n.onboardingSubtitleEn)

        XCTAssertEqual(V2L10n.onboardingSubtitleAr, "القرآن، الصلاة، والأذكار في مساحة هادئة تحفظ وقتك")
        XCTAssertEqual(V2L10n.onboardingSubtitleEn, "Quran, prayer, and athkar in one quiet space")
        XCTAssertEqual(V2L10n.text(.onboardingSubtitle, language: .arabic), V2L10n.onboardingSubtitleAr)
        XCTAssertEqual(V2L10n.text(.onboardingSubtitle, language: .english), V2L10n.onboardingSubtitleEn)

        XCTAssertEqual(V2GhaythLaunchOverlay.totalDuration, 0.78, accuracy: 0.001)
        XCTAssertEqual(V2GhaythLaunchOverlay.reduceMotionDuration, 0.18, accuracy: 0.001)
        XCTAssertEqual(V2GhaythLaunchOverlay.settleDuration, 0.31, accuracy: 0.001)
        XCTAssertEqual(V2GhaythLaunchOverlay.identityDissolveDuration, 0.20, accuracy: 0.001)
        XCTAssertEqual(V2GhaythLaunchOverlay.veilClearDuration, 0.27, accuracy: 0.001)
        XCTAssertEqual(
            V2GhaythLaunchOverlay.settleDuration + V2GhaythLaunchOverlay.identityDissolveDuration + V2GhaythLaunchOverlay.veilClearDuration,
            V2GhaythLaunchOverlay.totalDuration,
            accuracy: 0.001
        )
        XCTAssertEqual(V2GhaythLaunchOverlay.heroWordmarkID, "mathab.launch.wordmark")
        XCTAssertFalse(V2GhaythLaunchOverlay.shouldPresent(isOnboardingActive: true))
        XCTAssertTrue(V2GhaythLaunchOverlay.shouldPresent(isOnboardingActive: false))
    }

    func testWave28MathabRebrandAndRubElHizbLaunchErgonomicsContract() throws {
        let iosRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let read: (String) throws -> String = { rel in
            try String(contentsOf: iosRoot.appendingPathComponent(rel), encoding: .utf8)
        }

        let projectYml = try read("project.yml")
        XCTAssertTrue(projectYml.contains("CFBundleDisplayName: مَثَاب"))
        XCTAssertFalse(projectYml.contains("غَيْث") || projectYml.contains("غيث"))

        let rebrandPaths = [
            "Core/V2/V2L10n.swift", "Core/V2/V2SettingsView.swift",
            "Core/V2/V2GhaythShareCardRenderer.swift", "Core/V2/V2MushafTafsirAndShareView.swift",
            "Core/V2/V2OnboardingView.swift", "App/V2/V2GhaythLaunchOverlay.swift"
        ]
        for rel in rebrandPaths {
            let src = try read(rel)
            XCTAssertFalse(src.contains("غَيْث") || src.contains("غيث"), "Leftover Arabic Ghayth in \(rel)")
            XCTAssertFalse(src.contains("\"Ghayth\"") || src.contains("About Ghayth"), "Leftover English Ghayth in \(rel)")
        }

        let launchSrc = try read("App/V2/V2GhaythLaunchOverlay.swift")
        for token in [
            "struct V2MathabEmblem", "#D4B56A", "#A7E8B5", "#0C1813",
            "KeyframeAnimator", "LinearKeyframe(", "CubicKeyframe(",
            ".accessibilityReduceMotion", "shouldPresent(isOnboardingActive:",
            "veilOpacity", "identityOpacity", "identityScale", "identityBlur", "identityOffsetY",
            ".allowsHitTesting(!isVeilClearing)"
        ] {
            XCTAssertTrue(launchSrc.contains(token), "Missing Wave 2.10 launch contract token: \(token)")
        }
        for forbidden in ["matchedGeometryEffect", "TaperedRainStrokeShape", "timingCurve:", "MathabWordmarkGlideModifier", "glideProgress", "arcLift", "headerX"] {
            XCTAssertFalse(launchSrc.contains(forbidden), "Zero-Flight launch must not contain \(forbidden)")
        }

        let rootSrc = try read("App/V2/V2AppRootView.swift")
        XCTAssertTrue(rootSrc.contains("V2GhaythLaunchOverlay.shouldPresent(isOnboardingActive:"), "Root view must skip launch overlay when onboarding is active")

        let onboardingSrc = try read("Core/V2/V2OnboardingView.swift")
        for token in ["V2MathabEmblem(", ".safeAreaInset(edge: .bottom", "minHeight: 56", "width: isActive ? 24 : 7, height: 7", "case .welcome:", "case .location:", "case .dhikr:", "case .reminders:", ".contentShape(Rectangle())", "dhikrAutoAdvanceDelayNs", "dhikrAdvanceToken", "l10n.t(.onboardingSubtitle)", ".contentTransition(.numericText"] {
            XCTAssertTrue(onboardingSrc.contains(token), "Missing onboarding ergonomics token: \(token)")
        }
        XCTAssertFalse(onboardingSrc.contains("اضغط في أي مكان ("), "Onboarding 3/4 tap-anywhere hint caption must be removed")
        XCTAssertFalse(onboardingSrc.contains("Tap anywhere ("), "Onboarding 3/4 English tap-anywhere hint caption must be removed")
        XCTAssertEqual(V2OnboardingView.dhikrAutoAdvanceDelayNs, 350_000_000)

        // Wave 2.10: Mushaf Surah-banner <= lineHeight * 0.78 row-slot + >= 4pt descender clearance (Page 76 / Line-14/15 & all 604 pages)
        XCTAssertEqual(V2MushafPageCanvas.surahBannerHeightRatio, 0.78, accuracy: 0.0001)
        XCTAssertEqual(V2MushafPageCanvas.surahBannerMinimumClearancePt, 4.0, accuracy: 0.0001)
        for slotHeight: CGFloat in [26, 30, 32, 36, 38, 42, 48] {
            let bannerH = V2MushafPageCanvas.surahBannerHeight(forSlotHeight: slotHeight)
            XCTAssertGreaterThan(bannerH, 0)
            XCTAssertLessThanOrEqual(bannerH, slotHeight * 0.78, "Surah banner height \(bannerH) exceeds 0.78x slot \(slotHeight)")
            let topInset15 = V2MushafPageCanvas.surahBannerTopInset(forSlotHeight: slotHeight, lineNumber: 15)
            XCTAssertGreaterThanOrEqual(topInset15, 4.0, "Line 15 banner top inset must guarantee >= 4pt clearance")
            XCTAssertLessThanOrEqual(topInset15 + bannerH, slotHeight + 0.001, "Line 15 banner must stay inside slot")
        }
        let canvasSrc = try read("Core/V2/V2MushafPageCanvas.swift")
        let bookTurnSrc = try read("Core/V2/V2MushafBookPageTurnView.swift")
        let turnCtrlSrc = try read("Core/V2/V2MushafPageTurnController.swift")
        let typesetterSrc = try read("Core/V2/V2MushafTypesetter.swift")
        XCTAssertTrue(canvasSrc.contains("Self.surahBannerHeight(forSlotHeight:)"))
        XCTAssertTrue(canvasSrc.contains("Self.surahBannerTopInset(forSlotHeight:"))
        XCTAssertTrue(canvasSrc.contains(".clipped()"))
        XCTAssertTrue(bookTurnSrc.contains("V2MushafPageCanvas("), "Custom book turn engine must render live V2MushafPageCanvas directly")
        XCTAssertFalse(turnCtrlSrc.contains("UIPageViewController(transitionStyle: .pageCurl"), "UIPageViewController(.pageCurl) must remain removed")
        XCTAssertFalse(turnCtrlSrc.contains("V2MushafPageSnapshotCache"), "Divergent V2MushafPageSnapshotCache must remain removed")
        XCTAssertTrue(typesetterSrc.contains("MushafTypesetter.verticalBoundsInSlot("))

        // Wave 2.10: App-wide smooth .contentTransition(.numericText()) on Tasbih counters & Settings subtitle sync
        let tasbihSrc = try read("Core/V2/V2HapticTasbihView.swift")
        XCTAssertTrue(tasbihSrc.contains(".contentTransition(.numericText"))
        XCTAssertTrue(tasbihSrc.contains(".snappy(duration: 0.22)"))
        let settingsSrc = try read("Core/V2/V2SettingsView.swift")
        XCTAssertTrue(settingsSrc.contains("l10n.t(.brandTagline)"))

        // Wave 2.9: Qibla shortest-path continuous angle unwrapping across North + foreground resume
        XCTAssertEqual(V2QiblaAngleSmoother.shortestDelta(from: 355, to: 5), 10.0, accuracy: 0.001)
        XCTAssertEqual(V2QiblaAngleSmoother.shortestDelta(from: 5, to: 355), -10.0, accuracy: 0.001)
        XCTAssertEqual(V2QiblaAngleSmoother.unwrappedAngle(current: 355, target: 5, smoothingAlpha: 1.0), 365.0, accuracy: 0.001)
        XCTAssertEqual(V2QiblaAngleSmoother.unwrappedAngle(current: 5, target: 355, smoothingAlpha: 1.0), -5.0, accuracy: 0.001)
        let qiblaSrc = try read("Core/V2/V2QiblaAndHijriView.swift")
        for token in ["@Environment(\\.scenePhase)", "case .background:", "case .active:", ".spring(response: 0.25, dampingFraction: 0.92)", "V2QiblaAngleSmoother.unwrappedAngle"] {
            XCTAssertTrue(qiblaSrc.contains(token), "Missing Qibla smoothness/resume token: \(token)")
        }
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
