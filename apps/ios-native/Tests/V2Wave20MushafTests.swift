// ============================================================================
// V2Wave20MushafTests.swift — Contract tests for Wave 2.0b Flagship Mushaf:
// 1. Canonical 114-Surah catalog & 30-Juz start page mapping
// 2. Long-Press Spine Navigator fraction-to-index clamping & instant jump
// 3. Zero-vertical-scroll 15-line vs Reflow Dynamic Type mode contract
// 4. Ornamental ayah end marker (`\u{06DD}` + Arabic-Indic digits) formatting
// 5. `UIAppFonts` registration in `project.yml` & bundled Uthmani font asset
// ============================================================================

import Foundation
import XCTest
@testable import SadaqaJaria

final class V2Wave20MushafTests: XCTestCase {

    // MARK: - 1. 114-Surah Catalog & 30-Juz Mapping

    func testCanonical114SurahCatalogAnd30JuzMapping() {
        let surahs = V2MushafCatalog.surahs
        XCTAssertEqual(surahs.count, 114)
        XCTAssertEqual(surahs.first?.number, 1)
        XCTAssertEqual(surahs.first?.startPage, 1)
        XCTAssertEqual(surahs.last?.number, 114)
        XCTAssertEqual(surahs.last?.startPage, 604)

        // Spot-check canonical Madina Mushaf start pages
        XCTAssertEqual(surahs[1].startPage, 2)    // Al-Baqarah
        XCTAssertEqual(surahs[17].startPage, 293) // Al-Kahf
        XCTAssertEqual(surahs[35].startPage, 440) // Yaseen
        XCTAssertEqual(surahs[66].startPage, 562) // Al-Mulk

        // Monotonic non-decreasing start pages within 1...604
        for idx in 0..<surahs.count {
            XCTAssertEqual(surahs[idx].number, idx + 1)
            XCTAssertGreaterThanOrEqual(surahs[idx].startPage, 1)
            XCTAssertLessThanOrEqual(surahs[idx].startPage, 604)
            XCTAssertFalse(surahs[idx].nameAr.isEmpty)
            XCTAssertGreaterThan(surahs[idx].ayahCount, 0)
            if idx > 0 {
                XCTAssertGreaterThanOrEqual(surahs[idx].startPage, surahs[idx - 1].startPage)
            }
        }

        // 30-Juz canonical start pages
        XCTAssertEqual(V2MushafCatalog.juzStartPages.count, 30)
        XCTAssertEqual(V2MushafCatalog.startPage(forJuz: 1), 1)
        XCTAssertEqual(V2MushafCatalog.startPage(forJuz: 15), 282)
        XCTAssertEqual(V2MushafCatalog.startPage(forJuz: 30), 582)
        XCTAssertEqual(V2MushafCatalog.startPage(forJuz: 0), 1)
        XCTAssertEqual(V2MushafCatalog.startPage(forJuz: 99), 582)

        XCTAssertEqual(V2MushafCatalog.juz(forPage: 1), 1)
        XCTAssertEqual(V2MushafCatalog.juz(forPage: 282), 15)
        XCTAssertEqual(V2MushafCatalog.juz(forPage: 604), 30)
        XCTAssertEqual(V2MushafCatalog.surah(forPage: 293).number, 18)
    }

    // MARK: - 2. Spine Navigator Clamping & Instant Jump

    @MainActor
    func testSpineNavigatorClampingAndInstantJump() {
        XCTAssertEqual(V2MushafSpineMath.clampedIndex(forFraction: -0.5, count: 114), 0)
        XCTAssertEqual(V2MushafSpineMath.clampedIndex(forFraction: 0.0, count: 114), 0)
        XCTAssertEqual(V2MushafSpineMath.clampedIndex(forFraction: 1.0, count: 114), 113)
        XCTAssertEqual(V2MushafSpineMath.clampedIndex(forFraction: 2.5, count: 114), 113)

        XCTAssertEqual(V2MushafSpineMath.surah(forFraction: 0.0).number, 1)
        XCTAssertEqual(V2MushafSpineMath.surah(forFraction: 1.0).number, 114)
        XCTAssertEqual(V2MushafSpineMath.juz(forFraction: 0.0), 1)
        XCTAssertEqual(V2MushafSpineMath.juz(forFraction: 1.0), 30)

        XCTAssertEqual(V2MushafSpineMath.targetPage(forFraction: 0.0, mode: .surah), 1)
        XCTAssertEqual(V2MushafSpineMath.targetPage(forFraction: 1.0, mode: .surah), 604)
        XCTAssertEqual(V2MushafSpineMath.targetPage(forFraction: 1.0, mode: .juz), 582)

        // Instant jump through ViewModel preserves RTL clamping
        let core = MockCoreAPI()
        let vm = V2MushafViewModel(core: core, fontCache: V2QPC1FontCache(urlResolver: { _ in nil }), initialPage: 1)
        let targetPage = V2MushafSpineMath.targetPage(forFraction: 1.0, mode: .juz)
        vm.goToPage(targetPage)
        XCTAssertEqual(vm.currentPage, 582)
    }

    // MARK: - 3. Zero-Vertical-Scroll 15-Line vs Reflow Mode Contract

    @MainActor
    func testZeroVerticalScroll15LineVsReflowContract() {
        XCTAssertFalse(V2MushafTypography.usesVerticalScrollIn15LineMode)
        XCTAssertTrue(V2MushafTypography.usesVerticalScrollInReflowMode)
        XCTAssertEqual(V2MushafTypography.uthmaniPostScriptName, "KFGQPCHAFSUthmanicScript-Regula")

        let vm = V2MushafViewModel(core: MockCoreAPI(), fontCache: V2QPC1FontCache(urlResolver: { _ in nil }), initialPage: 1)
        XCTAssertEqual(vm.readingMode, .qpc15Line)
        vm.toggleReadingMode()
        XCTAssertEqual(vm.readingMode, .reflowDynamicType)
        vm.toggleReadingMode()
        XCTAssertEqual(vm.readingMode, .qpc15Line)
    }

    // MARK: - 4. Ornamental Ayah End Marker Formatting (`\u{06DD}`)

    func testOrnamentalAyahMarkerFormatting() {
        XCTAssertEqual(V2MushafTypography.ornamentalAyahMarker(number: 1), "\u{06DD}١")
        XCTAssertEqual(V2MushafTypography.ornamentalAyahMarker(number: 255), "\u{06DD}٢٥٥")

        let converted = V2MushafTypography.formatOrnamentalLine("بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ﴿١﴾")
        XCTAssertTrue(converted.contains("\u{06DD}١"))
        XCTAssertFalse(converted.contains("﴿"))

        let appended = V2MushafTypography.formatOrnamentalLine("ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ", fallbackAyahNumber: 2)
        XCTAssertTrue(appended.hasSuffix("\u{06DD}٢"))
    }

    // MARK: - 5. UIAppFonts Registration in project.yml & Bundled Font Asset

    func testUIAppFontsRegisteredAndBundledInProject() throws {
        let testsFile = URL(fileURLWithPath: #filePath)
        let iosRoot = testsFile.deletingLastPathComponent().deletingLastPathComponent()
        let projectYml = iosRoot.appendingPathComponent("project.yml")
        let fontFile = iosRoot.appendingPathComponent("Resources/fonts/UthmanicHafs1Ver18.ttf")

        if FileManager.default.fileExists(atPath: projectYml.path) {
            let ymlText = try String(contentsOf: projectYml, encoding: .utf8)
            XCTAssertTrue(ymlText.contains("UIAppFonts:"))
            XCTAssertTrue(ymlText.contains("Resources/fonts/UthmanicHafs1Ver18.ttf"))
            XCTAssertTrue(FileManager.default.fileExists(atPath: fontFile.path), "Bundled Uthmani font missing at \(fontFile.path)")
        }
    }
}
