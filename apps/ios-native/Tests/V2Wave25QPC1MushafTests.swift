// ============================================================================
// V2Wave25QPC1MushafTests.swift — Permanent XCTest Regressions for Wave 2.5A:
// 1. All 604 QPC1 TTF fonts exist in QPC1Fonts bundle/resource folder.
// 2. Lazy CGFont/CTFont loading for pages 1, 2, 21, 27, 604 produces 0 .notdef
//    (glyph 0) for canonical code_v1 lines on pages 21 & 27, and uniform-page
//    CoreText typesetting achieves edge-to-edge 15-line Medina parity.
// 3. V2QPC1FontCache LRU stays <= 6 entries after loading 12 pages and evicts
//    all entries on UIApplication.didReceiveMemoryWarningNotification.
// 4. project.yml bundles Resources/QPC1Fonts (type: folder) in SadaqaJaria
//    only (NOT PrayerWidgets) and never lists the 604 fonts in UIAppFonts.
// ============================================================================

import CoreGraphics
import CoreText
import Foundation
import XCTest
#if canImport(UIKit)
import UIKit
#endif
@testable import SadaqaJaria

final class V2Wave25QPC1MushafTests: XCTestCase {

    // MARK: - Helpers

    private func resolveQPC1FontsDirectory() -> URL? {
        if let bundleFolder = Bundle.main.url(forResource: V2QPC1FontCache.qpc1FontsFolderName, withExtension: nil),
           FileManager.default.fileExists(atPath: bundleFolder.path) {
            return bundleFolder
        }
        let testsFile = URL(fileURLWithPath: #filePath)
        let iosRoot = testsFile.deletingLastPathComponent().deletingLastPathComponent()
        let sourceFolder = iosRoot.appendingPathComponent("Resources/QPC1Fonts")
        if FileManager.default.fileExists(atPath: sourceFolder.path) {
            return sourceFolder
        }
        return nil
    }

    private func makeBundleBackedCache(
        fontsDir: URL,
        notificationCenter: NotificationCenter = .default
    ) -> V2QPC1FontCache {
        V2QPC1FontCache(
            maxCapacity: 6,
            prefetchRadius: 2,
            notificationCenter: notificationCenter
        ) { page in
            let url = fontsDir.appendingPathComponent("p\(page).ttf")
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
    }

    // MARK: - 1. All 604 QPC1 Font Files Exist & Non-Empty

    func testAll604QPC1FontFilesExistInBundleFolder() throws {
        let fontsDir = try XCTUnwrap(resolveQPC1FontsDirectory(), "QPC1Fonts folder missing from bundle and Resources/QPC1Fonts")
        let fm = FileManager.default
        for page in 1...604 {
            let fileURL = fontsDir.appendingPathComponent("p\(page).ttf")
            XCTAssertTrue(fm.fileExists(atPath: fileURL.path), "Missing QPC1 font file p\(page).ttf")
            let attrs = try fm.attributesOfItem(atPath: fileURL.path)
            let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
            XCTAssertGreaterThan(size, 1024, "QPC1 font p\(page).ttf is unexpectedly small (\(size) bytes)")
        }
    }

    // MARK: - 2. CGFont/CTFont Load & Zero .notdef on Pages 1, 2, 21, 27, 604

    func testQPC1FontsLoadCleanlyAndProduceZeroNotdefOnPages21And27() throws {
        let fontsDir = try XCTUnwrap(resolveQPC1FontsDirectory())
        let cache = makeBundleBackedCache(fontsDir: fontsDir)

        for page in [1, 2, 21, 27, 604] {
            let resolved = cache.font(forPage: page, size: 24)
            XCTAssertTrue(resolved.isQPC1GlyphFont, "Expected real QPC1 CGFont for page \(page)")
            XCTAssertNotNil(resolved.cgFont, "Expected non-nil CGFont backing for page \(page)")
            let resized = resolved.ctFont(atSize: 22)
            XCTAssertEqual(CTFontGetSize(resized), 22, accuracy: 0.01)
        }

        // Canonical QPC V1 code_v1 lines from content.db for pages 21 & 27
        let page21Lines = [
            "\u{FB51} \u{FB52} \u{FB53} \u{FB54} \u{FB55} \u{FB56}\u{FB57} \u{FB58} \u{FB59} \u{FB5A} \u{FB5B}",
            "\u{FB5C}\u{FB5D} \u{FB5E} \u{FB5F} \u{FB60} \u{FB61} \u{FB62} \u{FB63} \u{FB64} \u{FB65} \u{FB66}",
            "\u{FB67} \u{FB68} \u{FB69} \u{FB6A} \u{FB6B} \u{FB6C} \u{FB6D} \u{FB6E} \u{FB6F}"
        ]
        let page27Lines = [
            "\u{FB51} \u{FB52} \u{FB53} \u{FB54} \u{FB55} \u{FB56} \u{FB57} \u{FB58} \u{FB59} \u{FB5A}",
            "\u{FB5B} \u{FB5C} \u{FB5D} \u{FB5E} \u{FB5F} \u{FB60} \u{FB61} \u{FB62}",
            "\u{FB63} \u{FB64} \u{FB65} \u{FB66} \u{FB67} \u{FB68} \u{FB69} \u{FB6A}"
        ]

        let font21 = cache.font(forPage: 21, size: 24)
        for (idx, codeLine) in page21Lines.enumerated() {
            XCTAssertEqual(
                MushafTypesetter.countMissingGlyphs(in: codeLine, ctFont: font21.ctFont),
                0,
                "Page 21 line \(idx + 1) produced .notdef glyphs"
            )
        }

        let font27 = cache.font(forPage: 27, size: 24)
        for (idx, codeLine) in page27Lines.enumerated() {
            XCTAssertEqual(
                MushafTypesetter.countMissingGlyphs(in: codeLine, ctFont: font27.ctFont),
                0,
                "Page 27 line \(idx + 1) produced .notdef glyphs"
            )
        }

        // Verify uniform-page CoreText typesetting on page 21 uses QPC1 glyphs at legible full-bleed size
        let mushafLines21 = page21Lines.enumerated().map { idx, code in
            V2MushafLine(lineNumber: idx + 1, kind: .ayahLine, ayahNumbers: [135], codeV1Glyphs: code, textQPCHafs: "")
        }
        let pageData21 = V2MushafPageData(
            pageNumber: 21, juz: 1, hizb: 2, surahNumber: 2,
            surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah",
            lines: mushafLines21, ayahs: []
        )
        let typesetter = MushafTypesetter(cacheLimit: 8)
        let typeset21 = typesetter.typesetPage(
            pageData21,
            targetWidth: 369,
            slotHeight: 48,
            inkHex: AtharTheme.dark.mushafInkHex,
            rosetteHex: AtharTheme.dark.mushafRosetteHex,
            resolvedQPCFont: font21
        )
        XCTAssertTrue(typeset21.usesQPC1Glyphs)
        XCTAssertGreaterThanOrEqual(typeset21.uniformFontSize, 20.0)
        for (_, line) in typeset21.lines {
            XCTAssertTrue(line.isQPC1Glyphs)
            XCTAssertLessThanOrEqual(line.renderedWidth, 369.5)
            XCTAssertGreaterThanOrEqual(line.fillRatio, 0.90)
        }
    }

    // MARK: - 3. LRU Capacity <= 6 After 12 Pages & Memory Warning Eviction

    func testQPC1FontCacheLRUBoundAndMemoryWarningEviction() throws {
        let fontsDir = try XCTUnwrap(resolveQPC1FontsDirectory())
        let nc = NotificationCenter()
        let cache = makeBundleBackedCache(fontsDir: fontsDir, notificationCenter: nc)

        for page in 1...12 {
            let resolved = cache.font(forPage: page, size: 24)
            XCTAssertTrue(resolved.isQPC1GlyphFont)
            XCTAssertLessThanOrEqual(cache.cachedCount, 6)
        }

        XCTAssertEqual(cache.cachedCount, 6)
        XCTAssertEqual(cache.cachedPagesLRUOrder, [7, 8, 9, 10, 11, 12])
        XCTAssertEqual(cache.evictionCount, 6)

        #if canImport(UIKit)
        nc.post(name: V2QPC1FontCache.memoryWarningNotificationName, object: nil)
        XCTAssertEqual(cache.cachedCount, 0, "QPC1FontCache must clear on memory warning")
        XCTAssertTrue(cache.cachedPagesLRUOrder.isEmpty)
        #endif
    }

    // MARK: - 4. project.yml QPC1Fonts Folder Wiring & UIAppFonts / PrayerWidgets Guard

    func testProjectYmlQPC1FontsWiringAndExclusions() throws {
        let testsFile = URL(fileURLWithPath: #filePath)
        let iosRoot = testsFile.deletingLastPathComponent().deletingLastPathComponent()
        let projectYml = iosRoot.appendingPathComponent("project.yml")
        let yml = try String(contentsOf: projectYml, encoding: .utf8)

        let appStart = try XCTUnwrap(yml.range(of: "  SadaqaJaria:")?.lowerBound)
        let widStart = try XCTUnwrap(yml.range(of: "  PrayerWidgets:")?.lowerBound)
        let tstStart = try XCTUnwrap(yml.range(of: "  SadaqaJariaTests:")?.lowerBound)

        let appBlock = String(yml[appStart..<widStart])
        let widBlock = String(yml[widStart..<tstStart])

        XCTAssertTrue(appBlock.contains("path: Resources/QPC1Fonts"), "SadaqaJaria must wire Resources/QPC1Fonts")
        XCTAssertTrue(appBlock.contains("type: folder"), "Resources/QPC1Fonts must be wired as type: folder")
        XCTAssertFalse(widBlock.contains("QPC1Fonts"), "PrayerWidgets must NOT bundle QPC1Fonts")

        // Verify UIAppFonts does NOT list any of the 604 per-page QPC1 fonts
        XCTAssertFalse(yml.contains("QPC1Fonts/p1.ttf"))
        XCTAssertFalse(yml.contains("QCF_P001"))
        XCTAssertFalse(yml.contains("- p1.ttf"))
    }

    // MARK: - 5. Wave 2.6A Snapshot-Backed PageCurl LRU Cache & Memory-Warning Eviction

    func testWave26APageSnapshotCacheLRUCapAndMemoryWarningEviction() throws {
        #if canImport(UIKit)
        let nc = NotificationCenter()
        let snapshotCache = V2MushafPageSnapshotCache(maxCapacity: 5, prefetchRadius: 2, notificationCenter: nc)
        let fontCache = V2QPC1FontCache(urlResolver: { _ in nil })
        let spec = V2MushafSnapshotSpec(
            size: CGSize(width: 390, height: 760),
            scale: 2.0,
            palette: AtharTheme.dark,
            useArabicIndicDigits: true
        )

        for page in 1...8 {
            let pageData = V2MushafPageData(
                pageNumber: page, juz: 1, hizb: 1, surahNumber: 2,
                surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah",
                lines: [V2MushafLine(lineNumber: 1, kind: .ayahLine, ayahNumbers: [UInt32(page)], codeV1Glyphs: "", textQPCHafs: "بِسْمِ ٱللَّهِ")],
                ayahs: []
            )
            let img = try XCTUnwrap(snapshotCache.snapshot(for: pageData, spec: spec, fontCache: fontCache))
            XCTAssertEqual(img.scale, 2.0, accuracy: 0.01)
            XCTAssertEqual(img.size.width, 390, accuracy: 1.0)
            XCTAssertEqual(img.size.height, 760, accuracy: 1.0)
            XCTAssertLessThanOrEqual(snapshotCache.cachedCount, 5)
        }

        XCTAssertEqual(snapshotCache.cachedCount, 5)
        XCTAssertEqual(snapshotCache.evictionCount, 3)
        XCTAssertEqual(snapshotCache.cachedPagesLRUOrder, [4, 5, 6, 7, 8])

        nc.post(name: V2QPC1FontCache.memoryWarningNotificationName, object: nil)
        XCTAssertEqual(snapshotCache.cachedCount, 0, "Snapshot cache must clear on memory warning")
        XCTAssertTrue(snapshotCache.cachedPagesLRUOrder.isEmpty)
        #endif
    }
}
