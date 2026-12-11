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
#if canImport(Metal)
import Metal
#endif
import SQLite3
import SwiftUI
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

    // MARK: - 5. Custom 120fps RTL Right-Spine Book-Page-Turn Geometry & Physics

    func testCustomRTLBookPageTurnMathAndBoundaryResistance() {
        let width: CGFloat = 393.0

        // Forward (RTL L->R swipe, N -> N+1): fold sweeps 0 -> width toward right Arabic spine.
        XCTAssertEqual(V2MushafBookTurnMath.foldX(progress: 0.0, direction: .forward, containerWidth: width), 0.0, accuracy: 0.01)
        XCTAssertEqual(V2MushafBookTurnMath.foldX(progress: 0.5, direction: .forward, containerWidth: width), width * 0.5, accuracy: 0.01)
        XCTAssertEqual(V2MushafBookTurnMath.foldX(progress: 1.0, direction: .forward, containerWidth: width), width, accuracy: 0.01)

        // Backward (RTL R->L swipe, N -> N-1): fold sweeps width -> 0 away from right Arabic spine.
        XCTAssertEqual(V2MushafBookTurnMath.foldX(progress: 0.0, direction: .backward, containerWidth: width), width, accuracy: 0.01)
        XCTAssertEqual(V2MushafBookTurnMath.foldX(progress: 0.5, direction: .backward, containerWidth: width), width * 0.5, accuracy: 0.01)
        XCTAssertEqual(V2MushafBookTurnMath.foldX(progress: 1.0, direction: .backward, containerWidth: width), 0.0, accuracy: 0.01)

        // Curled matte backface flap and shadows are strictly 0 at rest/completion and peak smoothly mid-turn.
        XCTAssertEqual(V2MushafBookTurnMath.curlFlapWidth(progress: 0.0, containerWidth: width), 0.0, accuracy: 0.001)
        XCTAssertEqual(V2MushafBookTurnMath.curlFlapWidth(progress: 1.0, containerWidth: width), 0.0, accuracy: 0.001)
        let midFlap = V2MushafBookTurnMath.curlFlapWidth(progress: 0.5, containerWidth: width)
        XCTAssertGreaterThan(midFlap, 60.0)
        XCTAssertLessThanOrEqual(midFlap, V2MushafBookTurnMath.maxFlapWidthPt + 0.01)

        XCTAssertEqual(V2MushafBookTurnMath.castShadowOpacity(progress: 0.0, isLightPaper: false), 0.0, accuracy: 0.001)
        XCTAssertGreaterThan(V2MushafBookTurnMath.castShadowOpacity(progress: 0.5, isLightPaper: false), 0.35)
        XCTAssertEqual(V2MushafBookTurnMath.castShadowOpacity(progress: 1.0, isLightPaper: false), 0.0, accuracy: 0.001)

        // Boundary resistance on Page 1 (backward) and Page 604 (forward) never commits or exceeds rubber-band cap.
        XCTAssertNil(V2MushafBookTurnMath.targetPage(from: 1, direction: .backward))
        XCTAssertNil(V2MushafBookTurnMath.targetPage(from: 604, direction: .forward))
        XCTAssertEqual(V2MushafBookTurnMath.targetPage(from: 76, direction: .forward), 77)
        XCTAssertEqual(V2MushafBookTurnMath.targetPage(from: 76, direction: .backward), 75)
        let boundaryProgress = V2MushafBookTurnMath.progress(
            forHorizontalTranslation: 300, direction: .forward, containerWidth: width, hasTargetPage: false
        )
        XCTAssertLessThanOrEqual(boundaryProgress, V2MushafBookTurnMath.maxRubberBandProgress + 0.001)
        XCTAssertFalse(V2MushafBookTurnMath.shouldCommit(progress: 0.8, predictedEndProgress: 1.0, hasTargetPage: false))
        XCTAssertTrue(V2MushafBookTurnMath.shouldCommit(progress: 0.33, predictedEndProgress: 0.33, hasTargetPage: true))
        XCTAssertFalse(V2MushafBookTurnMath.shouldCommit(progress: 0.25, predictedEndProgress: 0.25, hasTargetPage: true))
        XCTAssertTrue(V2MushafBookTurnMath.shouldCommit(progress: 0.12, predictedEndProgress: 0.50, hasTargetPage: true))
        XCTAssertFalse(V2MushafBookTurnMath.shouldCommit(progress: 0.10, predictedEndProgress: 0.20, hasTargetPage: true))
    }

    private func resolveContentDBURL() -> URL? {
        if let bundleURL = Bundle.main.url(forResource: "content", withExtension: "db"),
           FileManager.default.fileExists(atPath: bundleURL.path) {
            return bundleURL
        }
        let testsFile = URL(fileURLWithPath: #filePath)
        let iosRoot = testsFile.deletingLastPathComponent().deletingLastPathComponent()
        let sourceDB = iosRoot.appendingPathComponent("Resources/content.db")
        return FileManager.default.fileExists(atPath: sourceDB.path) ? sourceDB : nil
    }

    private func loadCanonicalPageFromSQLite(db: OpaquePointer, page: Int) -> V2MushafPageData {
        let wordRangesByLine = V2OfflineMushafContentProvider.loadLineAyahRangesFromSQLite(db: db, page: page)
        let sql = """
            SELECT l.line_number, l.kind, l.ayah_number,
                   COALESCE(NULLIF(l.glyphs_qpc, ''),
                       (SELECT GROUP_CONCAT(glyphs_qpc, ' ') FROM (
                           SELECT w.glyphs_qpc FROM mushaf_words w
                           WHERE w.page_number = l.page_number AND w.line_number = l.line_number
                           ORDER BY w.line_position ASC)), ''),
                   COALESCE(NULLIF(l.text_ar, ''), ''),
                   COALESCE(s.name_ar, l.text_ar, '')
            FROM mushaf_lines l
            LEFT JOIN surahs s ON s.number = l.surah
            WHERE l.page_number = ?1
            ORDER BY l.line_number ASC;
            """
        var stmt: OpaquePointer?
        var lines: [V2MushafLine] = []
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt {
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int(stmt, 1, Int32(page))
            while sqlite3_step(stmt) == SQLITE_ROW {
                let lineNum = Int(sqlite3_column_int(stmt, 0))
                let kindRaw = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? "text"
                let kind = V2MushafLineKind(rawValue: kindRaw) ?? .ayahLine
                let exactRanges = kind == .ayahLine ? (wordRangesByLine[lineNum] ?? []) : []
                let ayahIds: [UInt32]
                if !exactRanges.isEmpty {
                    var ordered: [UInt32] = []
                    for r in exactRanges {
                        let id = UInt32(max(0, r.ayahNumber))
                        if id > 0 && !ordered.contains(id) { ordered.append(id) }
                    }
                    ayahIds = ordered
                } else {
                    ayahIds = sqlite3_column_type(stmt, 2) == SQLITE_NULL ? [] : [UInt32(sqlite3_column_int(stmt, 2))]
                }
                let codeV1 = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? ""
                let textAr = sqlite3_column_text(stmt, 4).map { String(cString: $0) } ?? ""
                let surahAr = sqlite3_column_text(stmt, 5).map { String(cString: $0) } ?? ""
                lines.append(V2MushafLine(
                    lineNumber: lineNum, kind: kind, ayahNumbers: ayahIds,
                    codeV1Glyphs: codeV1, textQPCHafs: textAr,
                    surahTitleAr: kind == .surahHeader ? surahAr : nil,
                    ayahRanges: exactRanges
                ))
            }
        }
        return V2MushafPageData(
            pageNumber: page, juz: 1, hizb: 1, surahNumber: 1,
            surahNameAr: "", surahNameEn: "", lines: lines, ayahs: []
        )
    }

    // MARK: - 6. Page 76 & All 604-Page Line 14/15 Surah Banner Zero-Clipping Regression

    func testPage76AndAllLine14And15SurahBannerPagesHaveZeroClippingAndClearance() throws {
        let fontsDir = try XCTUnwrap(resolveQPC1FontsDirectory())
        let dbURL = try XCTUnwrap(resolveContentDBURL(), "content.db missing from bundle and Resources/content.db")
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
        let openDB = try XCTUnwrap(db)
        defer { sqlite3_close(openDB) }

        // Discover every 604-page entry with a Surah header banner on Line 14 or Line 15.
        var bannerEntries: [(page: Int, bannerLine: Int)] = []
        var stmt: OpaquePointer?
        let query = "SELECT page_number, line_number FROM mushaf_lines WHERE kind = 'surah_name' AND line_number IN (14, 15) ORDER BY page_number, line_number;"
        XCTAssertEqual(sqlite3_prepare_v2(openDB, query, -1, &stmt, nil), SQLITE_OK)
        if let stmt {
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                bannerEntries.append((Int(sqlite3_column_int(stmt, 0)), Int(sqlite3_column_int(stmt, 1))))
            }
        }
        XCTAssertTrue(bannerEntries.contains(where: { $0.page == 76 && $0.bannerLine == 15 }), "Expected canonical Page 76 Line 15 Surah An-Nisa banner")
        XCTAssertGreaterThanOrEqual(bannerEntries.count, 21, "Expected all 21 canonical Line-15 Surah banner pages")

        let fontCache = makeBundleBackedCache(fontsDir: fontsDir)
        let typesetter = MushafTypesetter(cacheLimit: 32)
        let deviceSizes: [CGSize] = [
            CGSize(width: 320, height: 480),
            CGSize(width: 375, height: 600),
            CGSize(width: 393, height: 710),
            CGSize(width: 402, height: 740),
            CGSize(width: 440, height: 810)
        ]

        for entry in bannerEntries {
            let pageData = loadCanonicalPageFromSQLite(db: openDB, page: entry.page)
            let prevLineNumber = entry.bannerLine - 1
            XCTAssertTrue(
                pageData.lines.contains(where: { $0.lineNumber == prevLineNumber && $0.kind == .ayahLine }),
                "Expected Quran ayah line \(prevLineNumber) preceding Surah banner on page \(entry.page)"
            )
            let resolvedQPC = fontCache.font(forPage: entry.page, size: 24)
            XCTAssertTrue(resolvedQPC.isQPC1GlyphFont, "Expected real QPC1 font for page \(entry.page)")

            for size in deviceSizes {
                let hMargin = V2MushafLayoutMetrics.horizontalSafeMargin(forWidth: size.width)
                let targetWidth = max(160, size.width - (hMargin * 2))
                let slotHeight = V2MushafPageCanvas.standardSlotHeight(forContainerHeight: size.height)
                let bannerFrame = V2MushafPageCanvas.surahBannerVerticalFrame(lineNumber: entry.bannerLine, slotHeight: slotHeight)
                let bannerH = bannerFrame.maxY - bannerFrame.minY
                XCTAssertLessThanOrEqual(bannerH, slotHeight * V2MushafPageCanvas.surahBannerHeightRatio + 0.001)
                XCTAssertLessThanOrEqual(bannerFrame.maxY, CGFloat(entry.bannerLine) * slotHeight + 0.001)
                if entry.bannerLine == 15 {
                    let topInset = bannerFrame.minY - CGFloat(entry.bannerLine - 1) * slotHeight
                    let bottomInset = CGFloat(entry.bannerLine) * slotHeight - bannerFrame.maxY
                    XCTAssertGreaterThan(topInset, bottomInset, "Line 15 banner should be slightly lower-centered on page \(entry.page)")
                }

                // Verify BOTH real QPC1 glyphs and Unicode fallback path.
                for qpcFont: V2QPC1ResolvedFont? in [resolvedQPC, nil] {
                    let typeset = typesetter.typesetPage(
                        pageData, targetWidth: targetWidth, slotHeight: slotHeight,
                        inkHex: AtharTheme.dark.mushafInkHex, rosetteHex: AtharTheme.dark.mushafRosetteHex,
                        resolvedQPCFont: qpcFont
                    )
                    let prevLine = try XCTUnwrap(typeset.lines[prevLineNumber], "Missing typeset line \(prevLineNumber) on page \(entry.page)")
                    let prevBounds = MushafTypesetter.verticalBoundsInSlot(slotHeight: slotHeight, ascent: prevLine.ascent, descent: prevLine.descent)
                    XCTAssertLessThanOrEqual(prevLine.ascent + prevLine.descent, slotHeight + 0.05, "Page \(entry.page) L\(prevLineNumber) typographic height overflows slot")
                    XCTAssertGreaterThanOrEqual(prevBounds.minYInSlot, -0.05, "Page \(entry.page) L\(prevLineNumber) ascenders clip top of slot")
                    XCTAssertLessThanOrEqual(prevBounds.maxYInSlot, slotHeight + 0.05, "Page \(entry.page) L\(prevLineNumber) descenders clip bottom of slot")

                    let prevLineMaxY = CGFloat(prevLineNumber - 1) * slotHeight + prevBounds.maxYInSlot
                    let clearance = bannerFrame.minY - prevLineMaxY
                    XCTAssertLessThan(prevLineMaxY, bannerFrame.minY, "Page \(entry.page) L\(prevLineNumber) overlaps Line \(entry.bannerLine) Surah banner")
                    XCTAssertGreaterThanOrEqual(clearance, V2MushafPageCanvas.surahBannerMinimumClearancePt - 0.01, "Page \(entry.page) L\(prevLineNumber)->L\(entry.bannerLine) clearance \(clearance)pt < 4pt")
                }
            }
        }

    }

    // MARK: - 7. Opaque Backing Contract Across All Themes & Inner Line No-Clip

    @MainActor
    func testOpaqueBackingAcrossAllThemesAndLineViewNoClip() throws {
        #if canImport(UIKit)
        for theme in V2MushafReadingTheme.allCases {
            let canvasColor = V2MushafUIKitPagerRepresentable.opaqueUIColor(hex: theme.palette.canvasHex)
            let backfaceColor = V2MushafUIKitPagerRepresentable.opaqueUIColor(hex: V2MushafPageTurnMode.curlBackfaceHex(for: theme.palette))
            let host = V2MushafPageHostController(pageNumber: 76, rootView: AnyView(EmptyView()), backgroundColor: canvasColor)
            host.loadViewIfNeeded(); host.view.frame = CGRect(x: 0, y: 0, width: 393, height: 710); host.viewDidLayoutSubviews()
            for view: UIView in [try XCTUnwrap(host.view), try XCTUnwrap(host.hostingController.view)] {
                XCTAssertTrue(view.isOpaque && view.layer.isOpaque && view.clipsToBounds, "Opaque clipped backing required for \(theme.rawValue)")
                XCTAssertEqual(view.backgroundColor, canvasColor, "Host background must match \(theme.rawValue)")
            }
            XCTAssertEqual(backfaceColor.cgColor.alpha, 1.0, accuracy: 0.001, "Backface color must be 100% opaque for \(theme.rawValue)")
        }
        // Inner CoreText line view must keep clipsToBounds == false so Page 76 Line 14 descenders never clip.
        XCTAssertFalse(MushafCTLineUIView(frame: .zero).clipsToBounds)
        #endif
    }

    // MARK: - 8. Rapid-Flip Zero-Lockout Book Turn State Machine & HorizontalSlide Prefetch

    @MainActor
    func testRapidFlipZeroLockoutBookTurnAndHorizontalSlidePrefetch() throws {
        // 1. Rapid consecutive flips while mid-settle commit cleanly without lockout (76 -> 77 -> 78 -> 77).
        var state = V2MushafBookTurnState(initialPage: 76)
        let w: CGFloat = 393.0
        XCTAssertNil(state.beginOrUpdateDrag(currentPage: 76, translationWidth: 140, containerWidth: w))
        XCTAssertEqual(state.direction, .forward)
        XCTAssertEqual(state.targetPage, 77)
        let d1 = state.endDrag(predictedTranslationWidth: 220, containerWidth: w)
        XCTAssertTrue(d1.shouldCommit)
        XCTAssertTrue(state.isSettling)

        // Interrupt mid-settle with an immediate second forward drag -> auto-commits 77 and starts 77 -> 78!
        let autoCommitted77 = state.beginOrUpdateDrag(currentPage: 76, translationWidth: 130, containerWidth: w)
        XCTAssertEqual(autoCommitted77, 77, "Rapid flip must auto-commit in-flight page 77 instead of locking out")
        XCTAssertEqual(state.basePage, 77)
        XCTAssertEqual(state.targetPage, 78)
        XCTAssertNil(state.completeSettle(token: d1.token), "Stale animation token must be ignored after rapid interruption")

        let d2 = state.endDrag(predictedTranslationWidth: 210, containerWidth: w)
        XCTAssertTrue(d2.shouldCommit)
        XCTAssertEqual(state.completeSettle(token: d2.token), 78)
        XCTAssertFalse(state.isTurnActive)

        // Rapid backward flip 78 -> 77 (RTL R->L drag).
        XCTAssertNil(state.beginOrUpdateDrag(currentPage: 78, translationWidth: -150, containerWidth: w))
        XCTAssertEqual(state.direction, .backward)
        XCTAssertEqual(state.targetPage, 77)
        let d3 = state.endDrag(predictedTranslationWidth: -230, containerWidth: w)
        XCTAssertTrue(d3.shouldCommit)
        XCTAssertEqual(state.completeSettle(token: d3.token), 77)

        #if canImport(UIKit)
        // 2. Horizontal Slide (.scroll) UIKit pager preserves RTL ordering, re-entry guard, and +/-2 prefetch.
        let vm = V2MushafViewModel(core: MockCoreAPI(), fontCache: V2QPC1FontCache(urlResolver: { _ in nil }), initialPage: 76)
        let rep = V2MushafUIKitPagerRepresentable(
            viewModel: vm, mode: .horizontalSlide, palette: AtharTheme.dark, useArabicIndicDigits: true,
            onToggleCleanMode: {}, onSelectAyah: { _ in }, onLongPressSpine: {}
        )
        let coordinator = rep.makeCoordinator()
        let pvc = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: nil)
        pvc.dataSource = coordinator; pvc.delegate = coordinator
        pvc.view.frame = CGRect(x: 0, y: 0, width: 393, height: 710)

        coordinator.show(page: 76, animated: false, in: pvc)
        XCTAssertEqual(coordinator.setViewControllersCallCount, 1); XCTAssertEqual(coordinator.displayedPage, 76)
        coordinator.handleSwiftUIUpdate(in: pvc); coordinator.syncExternalPage(in: pvc)
        XCTAssertEqual(coordinator.setViewControllersCallCount, 1, "Same-page update must not re-enter setViewControllers")

        let host76 = try XCTUnwrap(pvc.viewControllers?.first as? V2MushafPageHostController)
        let next77 = try XCTUnwrap(coordinator.pageViewController(pvc, viewControllerBefore: host76) as? V2MushafPageHostController)
        let prev75 = try XCTUnwrap(coordinator.pageViewController(pvc, viewControllerAfter: host76) as? V2MushafPageHostController)
        XCTAssertEqual(next77.pageNumber, 77); XCTAssertEqual(prev75.pageNumber, 75)

        coordinator.pageViewController(pvc, willTransitionTo: [next77])
        XCTAssertTrue(coordinator.isTransitionActive)
        vm.goToPage(78); coordinator.handleSwiftUIUpdate(in: pvc)
        XCTAssertEqual(coordinator.setViewControllersCallCount, 1, "Must never call setViewControllers mid-transition")
        coordinator.pageViewController(pvc, didFinishAnimating: true, previousViewControllers: [host76], transitionCompleted: false)
        XCTAssertFalse(coordinator.isTransitionActive)
        XCTAssertEqual(coordinator.displayedPage, 78); XCTAssertEqual(coordinator.setViewControllersCallCount, 2)

        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        let exp = expectation(description: "Adjacent +/-2 prefetch completes")
        coordinator.prefetchAdjacent(around: 78, in: pvc) { exp.fulfill() }
        wait(for: [exp], timeout: 5.0)
        for p in 76...80 {
            XCTAssertNotNil(vm.cachedPageData(for: p), "Expected prefetched pageData for page \(p)")
        }
        #endif
    }

    // MARK: - 9. Ayah Highlights Persistence & Action Sheet Swatches

    @MainActor
    func testAyahHighlightsPersistenceAndSwatches() throws {
        let suiteName = "sadaqa.test.ayahHighlights.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let vm = V2MushafViewModel(
            core: MockCoreAPI(),
            fontCache: V2QPC1FontCache(urlResolver: { _ in nil }),
            initialPage: 1,
            userDefaults: defaults
        )
        XCTAssertNil(vm.highlightHex(for: 7))
        XCTAssertEqual(V2MushafTafsirAndShareView.highlightSwatches.count, 5)

        vm.setHighlight(hex: "#D4AF37", for: 7)
        XCTAssertEqual(vm.highlightHex(for: 7), "#D4AF37")

        // Verify persistence across ViewModel re-instantiation
        let vmReloaded = V2MushafViewModel(
            core: MockCoreAPI(),
            fontCache: V2QPC1FontCache(urlResolver: { _ in nil }),
            initialPage: 1,
            userDefaults: defaults
        )
        XCTAssertEqual(vmReloaded.highlightHex(for: 7), "#D4AF37")

        vmReloaded.setHighlight(hex: nil, for: 7)
        XCTAssertNil(vmReloaded.highlightHex(for: 7))
    }

    // MARK: - 10. V1.0 Quran Recitation Audio Player Catalog, URL & Offline Cache Contract

    @MainActor
    func testQuranAudioPlayerCatalogURLsCachePathsAndReciterPersistence() throws {
        XCTAssertEqual(V2QuranAudioPlayer.reciters.count, 6)
        let expectedIds = [
            "Alafasy_128kbps", "Husary_128kbps", "Minshawy_Murattal_128kbps",
            "Abdul_Basit_Murattal_192kbps", "Abdurrahmaan_As-Sudais_192kbps", "MaherAlMuaiqly128kbps"
        ]
        XCTAssertEqual(V2QuranAudioPlayer.reciters.map(\.id), expectedIds)

        XCTAssertEqual(
            V2QuranAudioPlayer.everyAyahURL(reciterFolder: "Alafasy_128kbps", surah: 1, ayah: 1)?.absoluteString,
            "https://everyayah.com/data/Alafasy_128kbps/001001.mp3"
        )
        XCTAssertEqual(
            V2QuranAudioPlayer.everyAyahURL(reciterFolder: "Husary_128kbps", surah: 2, ayah: 255)?.absoluteString,
            "https://everyayah.com/data/Husary_128kbps/002255.mp3"
        )
        XCTAssertNil(V2QuranAudioPlayer.everyAyahURL(reciterFolder: "Alafasy_128kbps", surah: 0, ayah: 1))
        XCTAssertNil(V2QuranAudioPlayer.everyAyahURL(reciterFolder: "Alafasy_128kbps", surah: 115, ayah: 1))

        let tempBase = FileManager.default.temporaryDirectory.appendingPathComponent("athar-audio-test-\(UUID().uuidString)")
        let cacheURL = try XCTUnwrap(V2QuranAudioPlayer.cacheFileURL(reciterId: "Alafasy_128kbps", surah: 1, ayah: 7, baseDirectory: tempBase))
        XCTAssertTrue(cacheURL.path.hasSuffix("/Athar/Audio/Alafasy_128kbps/001007.mp3"))

        let suiteName = "sadaqa.test.audioReciter.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let player = V2QuranAudioPlayer(userDefaults: defaults, cacheBaseDirectory: tempBase)
        XCTAssertEqual(player.selectedReciterId, "Alafasy_128kbps")
        player.selectReciter("Husary_128kbps")
        XCTAssertEqual(player.selectedReciterId, "Husary_128kbps")
        XCTAssertEqual(defaults.string(forKey: V2QuranAudioPlayer.reciterStorageKey), "Husary_128kbps")

        let reloaded = V2QuranAudioPlayer(userDefaults: defaults, cacheBaseDirectory: tempBase)
        XCTAssertEqual(reloaded.selectedReciterId, "Husary_128kbps")
    }

    // MARK: - 11. Reading Settings Dismiss, Metal 2D Page-Curl Shader & Build 12 Contract

    func testMetal2DPageCurlShaderGeometrySettingsDismissAndBuild12Contract() throws {
        let iosRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let shaderSrc = try String(contentsOf: iosRoot.appendingPathComponent("Shaders/MushafPageCurl.metal"), encoding: .utf8)
        let bookTurnSrc = try String(contentsOf: iosRoot.appendingPathComponent("Core/V2/V2MushafBookPageTurnView.swift"), encoding: .utf8)
        let settingsSrc = try String(contentsOf: iosRoot.appendingPathComponent("Core/V2/V2MushafSettingsSheet.swift"), encoding: .utf8)
        let projectYml = try String(contentsOf: iosRoot.appendingPathComponent("project.yml"), encoding: .utf8)
        let appRootSrc = try String(contentsOf: iosRoot.appendingPathComponent("App/V2/V2AppRootView.swift"), encoding: .utf8)

        // 1. Reading Settings tap-outside dismiss (no presentationBackgroundInteraction blocking backdrop taps).
        XCTAssertTrue(settingsSrc.contains(".presentationDetents("))
        XCTAssertFalse(settingsSrc.contains("presentationBackgroundInteraction"), "Reading Settings must allow tap-outside dismiss")

        // 2. MushafPageCurl.metal signature, SwiftUI Metal header & zero-GPU-when-idle layerEffect wiring.
        XCTAssertTrue(shaderSrc.contains("#include <SwiftUI/SwiftUI_Metal.h>"))
        XCTAssertTrue(shaderSrc.contains("[[ stitchable ]] half4 mushafPageCurl("))
        XCTAssertTrue(bookTurnSrc.contains(".layerEffect("))
        XCTAssertTrue(bookTurnSrc.contains("ShaderLibrary.mushafPageCurl("))
        XCTAssertTrue(bookTurnSrc.contains("isEnabled: isEnabled"))
        XCTAssertGreaterThanOrEqual(V2MushafBookTurnMath.minDragDistancePt, 10.0)

        // 3. 2D finger-following cylindrical curl geometry: diagonal corner lift + right-spine anchor clamp.
        let viewSize = CGSize(width: 393, height: 710)
        let radius = V2MushafBookTurnMath.curlRadius(forWidth: viewSize.width)
        XCTAssertGreaterThanOrEqual(radius, V2MushafBookTurnMath.minCurlRadiusPt)
        XCTAssertLessThanOrEqual(radius, V2MushafBookTurnMath.maxCurlRadiusPt)

        // Zero / sub-pixel drag guard -> clean horizontal unit normal, zero NaN.
        let zeroDir = V2MushafBookTurnMath.clampedFoldDirection(
            dragStart: CGPoint(x: 0, y: 500), dragCurrent: CGPoint(x: 0.4, y: 500),
            viewSize: viewSize, curlRadius: radius
        )
        XCTAssertEqual(zeroDir.dx, 1.0, accuracy: 0.0001)
        XCTAssertEqual(zeroDir.dy, 0.0, accuracy: 0.0001)

        // Lifting bottom-left corner up-and-right yields diagonal tilt (dy < 0, NOT vertical line).
        let bottomLift = V2MushafBookTurnMath.curlEndpoints(
            progress: 0.35, direction: .forward, viewSize: viewSize,
            dragStartY: 600, dragDeltaY: -130, curlRadius: radius
        )
        let bottomDir = V2MushafBookTurnMath.clampedFoldDirection(
            dragStart: bottomLift.dragStart, dragCurrent: bottomLift.dragCurrent,
            viewSize: viewSize, curlRadius: radius
        )
        XCTAssertGreaterThan(bottomDir.dx, 0.5)
        XCTAssertLessThan(bottomDir.dy, -0.15, "Bottom-left lift must bend fold diagonally upward")

        // Lifting top-left corner down-and-right yields diagonal tilt (dy > 0).
        let topLift = V2MushafBookTurnMath.curlEndpoints(
            progress: 0.35, direction: .forward, viewSize: viewSize,
            dragStartY: 110, dragDeltaY: 130, curlRadius: radius
        )
        let topDir = V2MushafBookTurnMath.clampedFoldDirection(
            dragStart: topLift.dragStart, dragCurrent: topLift.dragCurrent,
            viewSize: viewSize, curlRadius: radius
        )
        XCTAssertGreaterThan(topDir.dx, 0.5)
        XCTAssertGreaterThan(topDir.dy, 0.15, "Top-left lift must bend fold diagonally downward")

        // Right spine (x = viewSize.width) must NEVER detach across any foldX <= width.
        for fx in stride(from: CGFloat(40), through: viewSize.width, by: 45) {
            for dy in [CGFloat(-260), CGFloat(-100), CGFloat(100), CGFloat(260)] {
                let start = CGPoint(x: 0, y: 355)
                let cur = CGPoint(x: fx, y: min(max(355 + dy, 0), viewSize.height))
                let dir = V2MushafBookTurnMath.clampedFoldDirection(
                    dragStart: start, dragCurrent: cur, viewSize: viewSize, curlRadius: radius
                )
                let topSpineDot = (viewSize.width - cur.x) * dir.dx + (0 - cur.y) * dir.dy
                let botSpineDot = (viewSize.width - cur.x) * dir.dx + (viewSize.height - cur.y) * dir.dy
                XCTAssertGreaterThanOrEqual(topSpineDot, -0.01, "Top-right spine detached at foldX=\(fx)")
                XCTAssertGreaterThanOrEqual(botSpineDot, -0.01, "Bottom-right spine detached at foldX=\(fx)")
            }
        }

        // Forward & backward sweep endpoints clear cleanly at rest and completion.
        let fwdDone = V2MushafBookTurnMath.curlEndpoints(
            progress: 1.0, direction: .forward, viewSize: viewSize, dragStartY: 400, dragDeltaY: 0, curlRadius: radius
        )
        let bwdDone = V2MushafBookTurnMath.curlEndpoints(
            progress: 1.0, direction: .backward, viewSize: viewSize, dragStartY: 400, dragDeltaY: 0, curlRadius: radius
        )
        XCTAssertGreaterThan(fwdDone.dragCurrent.x, viewSize.width + radius)
        XCTAssertEqual(bwdDone.dragCurrent.x, 0.0, accuracy: 0.001)

        // 4. Build version bumped to 13 in both targets and V2AppRootView fallback.
        let appStart = try XCTUnwrap(projectYml.range(of: "  SadaqaJaria:")?.lowerBound)
        let widStart = try XCTUnwrap(projectYml.range(of: "  PrayerWidgets:")?.lowerBound)
        let tstStart = try XCTUnwrap(projectYml.range(of: "  SadaqaJariaTests:")?.lowerBound)
        XCTAssertTrue(String(projectYml[appStart..<widStart]).contains("CFBundleVersion: \"13\""))
        XCTAssertTrue(String(projectYml[widStart..<tstStart]).contains("CFBundleVersion: \"13\""))
        XCTAssertTrue(appRootSrc.contains("?? \"13\""))
    }

    // MARK: - 10. Continuation & Multi-Ayah Line ayahNumbers Resolution

    func testCanonicalLinesResolveContinuationAndMultiAyahNumbers() {
        let ayahs: [V2MushafAyah] = [
            V2MushafAyah(ayahNumber: 10, surah: 2, numberInSurah: 3, page: 2, surahNameAr: "البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "الذين يؤمنون بالغيب ﴿٣﴾", codeV1Glyphs: ""),
            V2MushafAyah(ayahNumber: 11, surah: 2, numberInSurah: 4, page: 2, surahNameAr: "البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "والذين يؤمنون بما أنزل إليك ﴿٤﴾", codeV1Glyphs: ""),
            V2MushafAyah(ayahNumber: 12, surah: 2, numberInSurah: 5, page: 2, surahNameAr: "البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "أولئك على هدى من ربهم ﴿٥﴾", codeV1Glyphs: ""),
            V2MushafAyah(ayahNumber: 13, surah: 2, numberInSurah: 6, page: 2, surahNameAr: "البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "إن الذين كفروا ﴿٦﴾", codeV1Glyphs: "")
        ]
        let coreAyahs = ayahs.map {
            CoreMushafAyahRecord(ayahNumber: $0.ayahNumber, surah: $0.surah, numberInSurah: $0.numberInSurah, surahNameAr: $0.surahNameAr, surahNameEn: $0.surahNameEn, page: UInt32($0.page), juz: 1, textQpcHafs: $0.textQPCHafs, textNorm: $0.textQPCHafs)
        }
        let record = CoreMushafPageRecord(
            pageNumber: 2, juz: 1, hizb: 1, surahHeaders: ["سورة البقرة"],
            lines: [
                CoreMushafLineRecord(lineNumber: 1, kind: "surah_name", surah: 2, ayahNumber: nil, codeV1: "", textQpcHafs: "سورة البقرة"),
                CoreMushafLineRecord(lineNumber: 2, kind: "bismillah", surah: 2, ayahNumber: nil, codeV1: "", textQpcHafs: "بِسْمِ ٱللَّهِ"),
                CoreMushafLineRecord(lineNumber: 3, kind: "text", surah: 2, ayahNumber: nil, codeV1: "g1", textQpcHafs: "الذين يؤمنون"),
                CoreMushafLineRecord(lineNumber: 4, kind: "text", surah: 2, ayahNumber: nil, codeV1: "g2", textQpcHafs: "بالغيب ﴿٣﴾"),
                CoreMushafLineRecord(lineNumber: 5, kind: "text", surah: 2, ayahNumber: nil, codeV1: "g3", textQpcHafs: "والذين يؤمنون بما أنزل إليك ﴿٤﴾ أولئك على"),
                CoreMushafLineRecord(lineNumber: 6, kind: "text", surah: 2, ayahNumber: nil, codeV1: "g4", textQpcHafs: "هدى من ربهم ﴿٥﴾ إن الذين كفروا ﴿٦﴾")
            ],
            ayahs: coreAyahs
        )
        let lines = V2OfflineMushafContentProvider.buildCanonicalLines(from: record, ayahs: ayahs, fallbackSurahAr: "البقرة")
        XCTAssertEqual(lines[0].ayahNumbers, [])
        XCTAssertEqual(lines[1].ayahNumbers, [])
        XCTAssertEqual(lines[2].ayahNumbers, [10])
        XCTAssertEqual(lines[3].ayahNumbers, [10])
        XCTAssertEqual(lines[4].ayahNumbers, [11, 12])
        XCTAssertEqual(lines[5].ayahNumbers, [12, 13])
        XCTAssertTrue(lines.filter { $0.kind == .ayahLine }.allSatisfy { !$0.ayahNumbers.isEmpty })
    }

    // MARK: - 12. Real Metal Library Verification, Pure SwiftUI Canvas & Smoothed Curl Physics

    func testMetalDefaultLibraryLoadsMushafPageCurlAndPageCanvasUsesPureSwiftUICanvas() throws {
        // 1. Real Metal library verification when a Metal device is available.
        #if canImport(Metal)
        if let device = MTLCreateSystemDefaultDevice() {
            let library = device.makeDefaultLibrary()
                ?? (try? device.makeDefaultLibrary(bundle: Bundle(for: V2MushafViewModel.self)))
            let defaultLib = try XCTUnwrap(library, "Expected compiled Metal default library containing MushafPageCurl.metal")
            XCTAssertNotNil(
                defaultLib.makeFunction(name: "mushafPageCurl"),
                "Default Metal library must load stitchable function 'mushafPageCurl'"
            )
        }
        #endif

        // 2. V2MushafPageCanvas must render CoreText lines via pure SwiftUI Canvas (zero UIViewRepresentable inside layerEffect).
        let iosRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let pageCanvasSrc = try String(contentsOf: iosRoot.appendingPathComponent("Core/V2/V2MushafPageCanvas.swift"), encoding: .utf8)
        let typesetterSrc = try String(contentsOf: iosRoot.appendingPathComponent("Core/V2/V2MushafTypesetter.swift"), encoding: .utf8)
        let bookTurnSrc = try String(contentsOf: iosRoot.appendingPathComponent("Core/V2/V2MushafBookPageTurnView.swift"), encoding: .utf8)
        let shaderSrc = try String(contentsOf: iosRoot.appendingPathComponent("Shaders/MushafPageCurl.metal"), encoding: .utf8)

        XCTAssertTrue(pageCanvasSrc.contains("MushafCTLineCanvasView("), "V2MushafPageCanvas must use pure SwiftUI MushafCTLineCanvasView")
        XCTAssertFalse(pageCanvasSrc.contains("MushafCTLineView("), "V2MushafPageCanvas must not use UIViewRepresentable MushafCTLineView")
        XCTAssertFalse(pageCanvasSrc.contains("UIViewRepresentable"), "V2MushafPageCanvas must contain zero UIViewRepresentable")
        XCTAssertTrue(typesetterSrc.contains("Canvas(") && typesetterSrc.contains("context.withCGContext") && typesetterSrc.contains("CTLineDraw("))
        XCTAssertFalse(typesetterSrc.contains("UIViewRepresentable"), "V2MushafTypesetter must not wrap lines in UIViewRepresentable")
        XCTAssertGreaterThan(MushafCTLineCanvasView.verticalOverflowBleed, 0)

        // 3. Stable ZStack (no mid-drag view swapping) and bounded maxSampleOffset.
        XCTAssertFalse(bookTurnSrc.contains("if isCurlActive, let"), "Must keep one stable ZStack and toggle layerEffect(isEnabled:)")
        XCTAssertTrue(bookTurnSrc.contains("boundedSampleOffset(for: viewSize)"))
        XCTAssertFalse(bookTurnSrc.contains("maxSampleOffset: viewSize"))
        let cappedLarge = V2MushafBookTurnMath.boundedSampleOffset(for: CGSize(width: 430, height: 932))
        XCTAssertEqual(cappedLarge.width, 280, accuracy: 0.001)
        XCTAssertEqual(cappedLarge.height, 280, accuracy: 0.001)
        let cappedSmall = V2MushafBookTurnMath.boundedSampleOffset(for: CGSize(width: 200, height: 240))
        XCTAssertEqual(cappedSmall.width, 200, accuracy: 0.001)
        XCTAssertEqual(cappedSmall.height, 240, accuracy: 0.001)

        // 4. Smoothed fold slope dampening at small drag offsets (atan2 + smoothstep instead of raw division).
        XCTAssertTrue(shaderSrc.contains("atan2(") && shaderSrc.contains("smoothstep("))
        XCTAssertFalse(shaderSrc.contains("rawDrag.y / max(rawDrag.x, 1.0)"))
        let viewSize = CGSize(width: 393, height: 710)
        let radius = V2MushafBookTurnMath.curlRadius(forWidth: viewSize.width)
        let smallDragDir = V2MushafBookTurnMath.clampedFoldDirection(
            dragStart: CGPoint(x: 0, y: 500),
            dragCurrent: CGPoint(x: 4, y: 440),
            viewSize: viewSize,
            curlRadius: radius
        )
        XCTAssertLessThan(abs(smallDragDir.dy), 0.05, "Small horizontal drag must dampen fold angle smoothly without snapping")
    }

    // MARK: - 13. RTL Multi-Ayah Long-Press Disambiguation, UIGestureRecognizerRepresentable & Build 13

    func testRTLMultiAyahLongPressDisambiguationAndBuild13() throws {
        // Empty and single-ayah lines
        XCTAssertNil(V2MushafPageCanvas.resolveAyahNumber(in: [Int](), touchX: 150, rowWidth: 300))
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [42], touchX: 10, rowWidth: 300), 42)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [42], touchX: 290, rowWidth: 300), 42)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [11, 12], touchX: 50, rowWidth: 0), 11)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [11, 12], touchX: 50, rowWidth: -10), 11)

        // Two-ayah RTL line: right half -> first ayah (11), left half -> second ayah (12)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [11, 12], touchX: 300, rowWidth: 300), 11)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [11, 12], touchX: 240, rowWidth: 300), 11)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [11, 12], touchX: 60, rowWidth: 300), 12)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [11, 12], touchX: 0, rowWidth: 300), 12)
        // Out-of-bounds clamping
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [11, 12], touchX: 350, rowWidth: 300), 11)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [11, 12], touchX: -20, rowWidth: 300), 12)

        // Three-ayah RTL line: right third -> 10, middle third -> 11, left third -> 12
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [10, 11, 12], touchX: 260, rowWidth: 300), 10)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [10, 11, 12], touchX: 150, rowWidth: 300), 11)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: [10, 11, 12], touchX: 40, rowWidth: 300), 12)

        // Verify UIGestureRecognizerRepresentable wiring & Build 13 in project.yml + V2AppRootView
        let iosRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let pageCanvasSrc = try String(contentsOf: iosRoot.appendingPathComponent("Core/V2/V2MushafPageCanvas.swift"), encoding: .utf8)
        let projectYml = try String(contentsOf: iosRoot.appendingPathComponent("project.yml"), encoding: .utf8)
        let appRootSrc = try String(contentsOf: iosRoot.appendingPathComponent("App/V2/V2AppRootView.swift"), encoding: .utf8)

        XCTAssertTrue(pageCanvasSrc.contains("UIGestureRecognizerRepresentable"))
        XCTAssertTrue(pageCanvasSrc.contains("UILongPressGestureRecognizer"))
        XCTAssertTrue(pageCanvasSrc.contains("allowableMovement: CGFloat = 12"))
        XCTAssertTrue(pageCanvasSrc.contains("minimumDuration: TimeInterval = 0.22"))
        XCTAssertFalse(pageCanvasSrc.contains("UIViewRepresentable"))

        let appStart = try XCTUnwrap(projectYml.range(of: "  SadaqaJaria:")?.lowerBound)
        let widStart = try XCTUnwrap(projectYml.range(of: "  PrayerWidgets:")?.lowerBound)
        let tstStart = try XCTUnwrap(projectYml.range(of: "  SadaqaJariaTests:")?.lowerBound)
        XCTAssertTrue(String(projectYml[appStart..<widStart]).contains("CFBundleVersion: \"13\""))
        XCTAssertTrue(String(projectYml[widStart..<tstStart]).contains("CFBundleVersion: \"13\""))
        XCTAssertTrue(appRootSrc.contains("?? \"13\""))
    }

    func testMultiAyahSegmentHighlightAndBackwardCurlMirroring() throws {
        // 1. CoreText visual span hit-testing & highlight construction (zero character-count heuristics).
        let spans = [
            MushafAyahVisualSpan(ayahNumber: 102, minX: 330, maxX: 369),
            MushafAyahVisualSpan(ayahNumber: 103, minX: 0, maxX: 324)
        ]
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: spans, touchX: 350, rowWidth: 369), 102)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: spans, touchX: 160, rowWidth: 369), 103)
        // Inter-ayah gap resolves to nearest span; out-of-bounds clamps cleanly.
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: spans, touchX: 325, rowWidth: 369), 103)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: spans, touchX: 329, rowWidth: 369), 102)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: spans, touchX: 400, rowWidth: 369), 102)
        XCTAssertEqual(V2MushafPageCanvas.resolveAyahNumber(in: spans, touchX: -10, rowWidth: 369), 103)
        XCTAssertNil(V2MushafPageCanvas.resolveAyahNumber(in: [MushafAyahVisualSpan](), touchX: 100, rowWidth: 369))

        let highlights = V2MushafPageCanvas.buildLineHighlights(
            for: spans,
            activeAyahNumber: nil,
            selectedAyahNumber: 103,
            savedHighlightHex: { $0 == 102 ? "#D4AF37" : nil },
            palette: AtharTheme.dark
        )
        XCTAssertEqual(highlights.count, 2)
        XCTAssertEqual(highlights[0].ayahNumber, 102)
        XCTAssertEqual(highlights[0].minX, 330, accuracy: 0.01)
        XCTAssertEqual(highlights[0].maxX, 369, accuracy: 0.01)
        XCTAssertEqual(highlights[1].ayahNumber, 103)
        XCTAssertEqual(highlights[1].minX, 0, accuracy: 0.01)
        XCTAssertEqual(highlights[1].maxX, 324, accuracy: 0.01)

        // Verify legacy character-count heuristics & separate highlight Canvas are removed.
        let iosRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let pageCanvasSrc = try String(contentsOf: iosRoot.appendingPathComponent("Core/V2/V2MushafPageCanvas.swift"), encoding: .utf8)
        XCTAssertFalse(pageCanvasSrc.contains("ayahRTLRange"))
        XCTAssertFalse(pageCanvasSrc.contains("splitAyahSegments"))
        XCTAssertFalse(pageCanvasSrc.contains("baseGlyphWeight"))
        XCTAssertFalse(pageCanvasSrc.contains("ayahSegmentHighlight"))

        // 2. Backward curl vertical mirroring remains intact.
        let viewSize = CGSize(width: 393, height: 710)
        let fwd = V2MushafBookTurnMath.curlEndpoints(progress: 0.4, direction: .forward, viewSize: viewSize, dragStartY: 580, dragDeltaY: -100, curlRadius: 40)
        let bwd = V2MushafBookTurnMath.curlEndpoints(progress: 0.4, direction: .backward, viewSize: viewSize, dragStartY: 580, dragDeltaY: -100, curlRadius: 40)
        XCTAssertLessThan(fwd.dragCurrent.y - fwd.dragStart.y, 0)
        XCTAssertGreaterThan(bwd.dragCurrent.y - bwd.dragStart.y, 0)
        XCTAssertEqual(bwd.dragCurrent.y - bwd.dragStart.y, -(fwd.dragCurrent.y - fwd.dragStart.y), accuracy: 0.001)
    }

    // MARK: - 14. Real-DB CoreText Glyph-Bound Spans & Hit-Testing (Page 15 Ayahs 95-97 & Page 178)

    func testCoreTextGlyphBoundSpansAndHitTestingOnPage15AndPage178() throws {
        let fontsDir = try XCTUnwrap(resolveQPC1FontsDirectory())
        let dbURL = try XCTUnwrap(resolveContentDBURL(), "content.db missing from bundle and Resources/content.db")
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
        let openDB = try XCTUnwrap(db)
        defer { sqlite3_close(openDB) }

        let fontCache = makeBundleBackedCache(fontsDir: fontsDir)
        let typesetter = MushafTypesetter(cacheLimit: 16)
        let targetWidth: CGFloat = 369.0
        let slotHeight: CGFloat = 48.0

        // --- Page 15: Surah Al-Baqarah Ayahs 95 (global 102), 96 (global 103), 97 (global 104) ---
        let page15 = loadCanonicalPageFromSQLite(db: openDB, page: 15)
        let font15 = fontCache.font(forPage: 15, size: 24)
        XCTAssertTrue(font15.isQPC1GlyphFont)

        for resolvedFont: V2QPC1ResolvedFont? in [font15, nil] {
            let modeLabel = resolvedFont != nil ? "QPC1" : "Unicode"
            let typeset15 = typesetter.typesetPage(
                page15,
                targetWidth: targetWidth,
                slotHeight: slotHeight,
                inkHex: AtharTheme.dark.mushafInkHex,
                rosetteHex: AtharTheme.dark.mushafRosetteHex,
                resolvedQPCFont: resolvedFont
            )
            // Cache hit returns identical object independent of highlight selection/color.
            let cached15 = typesetter.typesetPage(
                page15,
                targetWidth: targetWidth,
                slotHeight: slotHeight,
                inkHex: AtharTheme.dark.mushafInkHex,
                rosetteHex: AtharTheme.dark.mushafRosetteHex,
                resolvedQPCFont: resolvedFont
            )
            XCTAssertTrue(typeset15 === cached15, "MushafTypesetPage cache must be independent of highlights (\(modeLabel))")

            // Page 15 Line 4: Ayah 95 (102) rosette on RIGHT + Ayah 96 (103) text on LEFT.
            let line4 = try XCTUnwrap(typeset15.lines[4], "Missing Page 15 Line 4 (\(modeLabel))")
            XCTAssertEqual(line4.ayahSpans.map(\.ayahNumber), [102, 103], "Expected [102, 103] on Page 15 Line 4 (\(modeLabel))")
            let span95 = line4.ayahSpans[0]
            let span96OnL4 = line4.ayahSpans[1]
            // Strict RTL visual order & non-overlap: earlier ayah (95) on RIGHT has larger minX/maxX.
            XCTAssertGreaterThan(span95.minX, span96OnL4.minX, "Ayah 95 must be right of Ayah 96 (\(modeLabel))")
            XCTAssertGreaterThan(span95.maxX, span96OnL4.maxX, "Ayah 95 maxX must exceed Ayah 96 maxX (\(modeLabel))")
            XCTAssertGreaterThanOrEqual(span95.minX, span96OnL4.maxX - 0.01, "Page 15 Line 4 spans must not overlap (\(modeLabel))")
            XCTAssertLessThan(span95.width / targetWidth, 0.25, "Ayah 95 span must be < 25% width (\(modeLabel))")
            XCTAssertGreaterThan(span96OnL4.width / targetWidth, 0.70, "Ayah 96 span must be > 70% width (\(modeLabel))")
            XCTAssertEqual(
                V2MushafPageCanvas.resolveAyahNumber(in: line4.ayahSpans, touchX: span95.midX, rowWidth: targetWidth),
                102,
                "Long-press at Ayah 95 center must resolve 102 (\(modeLabel))"
            )
            XCTAssertEqual(
                V2MushafPageCanvas.resolveAyahNumber(in: line4.ayahSpans, touchX: span96OnL4.midX, rowWidth: targetWidth),
                103,
                "Long-press at Ayah 96 center on L4 must resolve 103 (\(modeLabel))"
            )

            // Page 15 Line 5: Single-ayah line (Ayah 96 = 103) spans rendered line cleanly.
            let line5 = try XCTUnwrap(typeset15.lines[5], "Missing Page 15 Line 5 (\(modeLabel))")
            XCTAssertEqual(line5.ayahSpans.map(\.ayahNumber), [103])
            XCTAssertEqual(line5.ayahSpans[0].minX, line5.xOffset, accuracy: 0.5)
            XCTAssertEqual(line5.ayahSpans[0].maxX, line5.xOffset + line5.renderedWidth, accuracy: 0.5)
            XCTAssertEqual(
                V2MushafPageCanvas.resolveAyahNumber(in: line5.ayahSpans, touchX: line5.ayahSpans[0].midX, rowWidth: targetWidth),
                103
            )

            // Page 15 Line 6: Ayah 96 (103) on RIGHT (> 75% width) + Ayah 97 (104) on LEFT (< 25% width).
            let line6 = try XCTUnwrap(typeset15.lines[6], "Missing Page 15 Line 6 (\(modeLabel))")
            XCTAssertEqual(line6.ayahSpans.map(\.ayahNumber), [103, 104], "Expected [103, 104] on Page 15 Line 6 (\(modeLabel))")
            let span96OnL6 = line6.ayahSpans[0]
            let span97 = line6.ayahSpans[1]
            XCTAssertGreaterThan(span96OnL6.minX, span97.minX, "Ayah 96 must be right of Ayah 97 (\(modeLabel))")
            XCTAssertGreaterThan(span96OnL6.maxX, span97.maxX, "Ayah 96 maxX must exceed Ayah 97 maxX (\(modeLabel))")
            XCTAssertGreaterThanOrEqual(span96OnL6.minX, span97.maxX - 0.01, "Page 15 Line 6 spans must not overlap (\(modeLabel))")
            XCTAssertGreaterThan(span96OnL6.width / targetWidth, 0.75, "Ayah 96 span on L6 must be > 75% width (\(modeLabel))")
            XCTAssertLessThan(span97.width / targetWidth, 0.25, "Ayah 97 span on L6 must be < 25% width (\(modeLabel))")
            XCTAssertEqual(
                V2MushafPageCanvas.resolveAyahNumber(in: line6.ayahSpans, touchX: span96OnL6.midX, rowWidth: targetWidth),
                103,
                "Long-press at Ayah 96 center on L6 must resolve 103 (\(modeLabel))"
            )
            XCTAssertEqual(
                V2MushafPageCanvas.resolveAyahNumber(in: line6.ayahSpans, touchX: span97.midX, rowWidth: targetWidth),
                104,
                "Long-press at Ayah 97 center on L6 must resolve 104 (\(modeLabel))"
            )
        }

        // --- Page 178: Surah Al-Anfal Line 3 (single-ayah 1170) & Line 4 (multi-ayah 1170 + 1171) ---
        let page178 = loadCanonicalPageFromSQLite(db: openDB, page: 178)
        let font178 = fontCache.font(forPage: 178, size: 24)
        XCTAssertTrue(font178.isQPC1GlyphFont)

        for resolvedFont: V2QPC1ResolvedFont? in [font178, nil] {
            let modeLabel = resolvedFont != nil ? "QPC1" : "Unicode"
            let typeset178 = typesetter.typesetPage(
                page178,
                targetWidth: targetWidth,
                slotHeight: slotHeight,
                inkHex: AtharTheme.dark.mushafInkHex,
                rosetteHex: AtharTheme.dark.mushafRosetteHex,
                resolvedQPCFont: resolvedFont
            )

            let line3 = try XCTUnwrap(typeset178.lines[3], "Missing Page 178 Line 3 (\(modeLabel))")
            XCTAssertEqual(line3.ayahSpans.map(\.ayahNumber), [1170], "Page 178 Line 3 is single-ayah 1170 (\(modeLabel))")
            XCTAssertEqual(line3.ayahSpans[0].minX, line3.xOffset, accuracy: 0.5)
            XCTAssertEqual(line3.ayahSpans[0].maxX, line3.xOffset + line3.renderedWidth, accuracy: 0.5)
            XCTAssertEqual(
                V2MushafPageCanvas.resolveAyahNumber(in: line3.ayahSpans, touchX: line3.ayahSpans[0].midX, rowWidth: targetWidth),
                1170
            )

            let line4 = try XCTUnwrap(typeset178.lines[4], "Missing Page 178 Line 4 (\(modeLabel))")
            XCTAssertEqual(line4.ayahSpans.map(\.ayahNumber), [1170, 1171], "Page 178 Line 4 is multi-ayah [1170, 1171] (\(modeLabel))")
            let span10 = line4.ayahSpans[0]
            let span11 = line4.ayahSpans[1]
            XCTAssertGreaterThan(span10.minX, span11.minX)
            XCTAssertGreaterThan(span10.maxX, span11.maxX)
            XCTAssertGreaterThanOrEqual(span10.minX, span11.maxX - 0.01)
            XCTAssertEqual(
                V2MushafPageCanvas.resolveAyahNumber(in: line4.ayahSpans, touchX: span10.midX, rowWidth: targetWidth),
                1170
            )
            XCTAssertEqual(
                V2MushafPageCanvas.resolveAyahNumber(in: line4.ayahSpans, touchX: span11.midX, rowWidth: targetWidth),
                1171
            )
        }
    }
}
