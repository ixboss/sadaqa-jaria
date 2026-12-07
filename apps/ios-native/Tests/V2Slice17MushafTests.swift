// ============================================================================
// V2Slice17MushafTests.swift — Contract tests for Phase 1 Slice 1.7:
// 1. V2QPC1FontCache strict LRU capacity <= 6 & exact eviction order
// 2. Deterministic +/-2 prefetch window bounds at pages 1, 302, and 604
// 3. Verified RTL swipe direction contract (left-to-right -> next page,
//    right-to-left -> previous page, clamped to 1...604) + Wird sync
// 4. Clean Mode, Reflow/Dynamic Type, Hifz hide/reveal & bookmark transitions
// 5. Offline Tafsir Al-Muyassar (AR) + EN translation lookup (zero network)
// 6. Share Card Unicode-only invariant (zero PUA codepoints + Surah:Ayah)
// ============================================================================

import Foundation
import XCTest
@testable import SadaqaJaria

private final class LockedPageRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var pages: [Int] = []

    func record(_ page: Int) {
        lock.withLock { pages.append(page) }
    }

    var recorded: [Int] {
        lock.withLock { pages }
    }
}

final class V2Slice17MushafTests: XCTestCase {

    // MARK: - 1. Font Cache LRU <= 6 & Eviction Order

    func testQPC1FontCacheStrictLRUCapacityAndEvictionOrder() {
        let recorder = LockedPageRecorder()
        let cache = V2QPC1FontCache(maxCapacity: 6, prefetchRadius: 2) { page in
            recorder.record(page)
            return nil // Exercise graceful Uthmani/system fallback in Simulator tests
        }

        for page in 1...6 {
            let font = cache.font(forPage: page, size: 22)
            XCTAssertEqual(font.page, page)
            XCTAssertFalse(font.isQPC1GlyphFont)
        }
        XCTAssertEqual(cache.cachedCount, 6)
        XCTAssertEqual(cache.cachedPagesLRUOrder, [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(cache.evictionCount, 0)

        // Touch page 1 -> promotes page 1 to MRU; page 2 becomes LRU victim
        _ = cache.font(forPage: 1, size: 22)
        XCTAssertEqual(cache.cachedPagesLRUOrder, [2, 3, 4, 5, 6, 1])

        // Loading page 7 must evict page 2 and keep count <= 6
        _ = cache.font(forPage: 7, size: 22)
        XCTAssertLessThanOrEqual(cache.cachedCount, 6)
        XCTAssertEqual(cache.cachedCount, 6)
        XCTAssertFalse(cache.isPageCached(2))
        XCTAssertTrue(cache.isPageCached(1))
        XCTAssertTrue(cache.isPageCached(7))
        XCTAssertEqual(cache.cachedPagesLRUOrder, [3, 4, 5, 6, 1, 7])
        XCTAssertEqual(cache.evictionCount, 1)

        // Loading page 8 evicts page 3
        _ = cache.font(forPage: 8, size: 22)
        XCTAssertEqual(cache.cachedCount, 6)
        XCTAssertFalse(cache.isPageCached(3))
        XCTAssertEqual(cache.evictionCount, 2)
        XCTAssertFalse(recorder.recorded.isEmpty)
    }

    // MARK: - 2. +/-2 Prefetch Window Bounds (Pages 1, 302, 604)

    func testPrefetchWindowBoundsAtEdgesAndMiddle() {
        XCTAssertEqual(V2QPC1FontCache.prefetchWindow(around: 1), [1, 2, 3])
        XCTAssertEqual(V2QPC1FontCache.prefetchWindow(around: 302), [300, 301, 302, 303, 304])
        XCTAssertEqual(V2QPC1FontCache.prefetchWindow(around: 604), [602, 603, 604])

        // Out-of-bounds clamping
        XCTAssertEqual(V2QPC1FontCache.prefetchWindow(around: -10), [1, 2, 3])
        XCTAssertEqual(V2QPC1FontCache.prefetchWindow(around: 999), [602, 603, 604])

        let cache = V2QPC1FontCache(maxCapacity: 6, prefetchRadius: 2) { _ in nil }

        let window1 = cache.prefetch(around: 1)
        XCTAssertEqual(window1, [1, 2, 3])
        XCTAssertEqual(cache.cachedPagesLRUOrder.last, 1)
        XCTAssertLessThanOrEqual(cache.cachedCount, 6)

        let window302 = cache.prefetch(around: 302)
        XCTAssertEqual(window302, [300, 301, 302, 303, 304])
        XCTAssertEqual(cache.cachedPagesLRUOrder.last, 302)
        XCTAssertLessThanOrEqual(cache.cachedCount, 6)
        for p in window302 {
            XCTAssertTrue(cache.isPageCached(p))
        }

        let window604 = cache.prefetch(around: 604)
        XCTAssertEqual(window604, [602, 603, 604])
        XCTAssertEqual(cache.cachedPagesLRUOrder.last, 604)
        XCTAssertLessThanOrEqual(cache.cachedCount, 6)
    }

    // MARK: - 3. Verified RTL Swipe Direction & Reading Progress Sync

    @MainActor
    func testRTLSwipeDirectionAndClampingWithWirdSync() throws {
        let core = MockCoreAPI(initialProgress: nil)
        var syncCallbackCount = 0
        let vm = V2MushafViewModel(
            core: core,
            fontCache: V2QPC1FontCache(urlResolver: { _ in nil }),
            initialPage: 1,
            onProgressSynced: { syncCallbackCount += 1 }
        )

        XCTAssertEqual(vm.currentPage, 1)
        XCTAssertEqual(vm.activePageData.lines.count, 15)

        // Right-to-left swipe at page 1 stays clamped at 1
        vm.handleHorizontalSwipe(.rightToLeft)
        XCTAssertEqual(vm.currentPage, 1)

        // Left-to-right swipe advances to page 2 (RTL Mushaf contract)
        vm.handleHorizontalSwipe(.leftToRight)
        XCTAssertEqual(vm.currentPage, 2)

        // Positive horizontal drag translation -> left-to-right -> page 3
        vm.handleSwipeTranslation(horizontalDelta: 60)
        XCTAssertEqual(vm.currentPage, 3)

        // Negative horizontal drag translation -> right-to-left -> page 2
        vm.handleSwipeTranslation(horizontalDelta: -60)
        XCTAssertEqual(vm.currentPage, 2)

        // Continue Reading / Today's Wird synced via CoreAPI
        let storedProgress = try XCTUnwrap(try core.getReadingProgress())
        XCTAssertEqual(storedProgress.page, 2)
        XCTAssertGreaterThanOrEqual(syncCallbackCount, 3)

        // Clamp upper bound at 604
        vm.goToPage(604)
        XCTAssertEqual(vm.currentPage, 604)
        vm.advancePage()
        XCTAssertEqual(vm.currentPage, 604)
        vm.retreatPage()
        XCTAssertEqual(vm.currentPage, 603)
    }

    // MARK: - 4. Clean Mode, Reflow/Dynamic Type, Hifz Hide/Reveal & Bookmarks

    @MainActor
    func testCleanModeReflowHifzAndBookmarkTransitions() throws {
        let core = MockCoreAPI()
        let vm = V2MushafViewModel(
            core: core,
            fontCache: V2QPC1FontCache(urlResolver: { _ in nil }),
            initialPage: 1
        )

        // Clean Mode toggle
        XCTAssertFalse(vm.isCleanMode)
        vm.toggleCleanMode()
        XCTAssertTrue(vm.isCleanMode)
        XCTAssertEqual(vm.currentPage, 1)
        vm.toggleCleanMode()
        XCTAssertFalse(vm.isCleanMode)

        // Reading Mode toggle (.qpc15Line <-> .reflowDynamicType)
        XCTAssertEqual(vm.readingMode, .qpc15Line)
        vm.toggleReadingMode()
        XCTAssertEqual(vm.readingMode, .reflowDynamicType)
        vm.setReadingMode(.qpc15Line)
        XCTAssertEqual(vm.readingMode, .qpc15Line)

        // Hifz Hide / Reveal per ayah
        let firstAyah = try XCTUnwrap(vm.activePageData.ayahs.first)
        let secondAyah = try XCTUnwrap(vm.activePageData.ayahs.dropFirst().first)
        XCTAssertFalse(vm.isHifzMode)
        XCTAssertFalse(vm.isAyahHiddenByHifz(firstAyah.ayahNumber))

        vm.toggleHifzMode()
        XCTAssertTrue(vm.isHifzMode)
        XCTAssertTrue(vm.isAyahHiddenByHifz(firstAyah.ayahNumber))
        XCTAssertTrue(vm.isAyahHiddenByHifz(secondAyah.ayahNumber))

        // Tap-to-reveal single ayah leaves others hidden
        vm.toggleHifzReveal(for: firstAyah.ayahNumber)
        XCTAssertFalse(vm.isAyahHiddenByHifz(firstAyah.ayahNumber))
        XCTAssertTrue(vm.isAyahHiddenByHifz(secondAyah.ayahNumber))

        // Reveal all, then page turn resets revealed state
        vm.revealAllHifzAyahsOnCurrentPage()
        XCTAssertFalse(vm.isAyahHiddenByHifz(secondAyah.ayahNumber))
        vm.advancePage()
        let page2Ayah = try XCTUnwrap(vm.activePageData.ayahs.first)
        XCTAssertTrue(vm.isAyahHiddenByHifz(page2Ayah.ayahNumber))

        // Bookmark toggle round-trip via CoreAPI
        XCTAssertFalse(vm.isBookmarked(page: 2, ayahNumber: page2Ayah.ayahNumber))
        vm.toggleBookmark(ayah: page2Ayah)
        XCTAssertTrue(vm.isBookmarked(page: 2, ayahNumber: page2Ayah.ayahNumber))
        XCTAssertTrue(try core.listBookmarks().contains(where: { $0.page == 2 && $0.ayahNumber == page2Ayah.ayahNumber }))
        vm.toggleBookmark(ayah: page2Ayah)
        XCTAssertFalse(vm.isBookmarked(page: 2, ayahNumber: page2Ayah.ayahNumber))
    }

    // MARK: - 5. Offline Tafsir Al-Muyassar + EN Translation Lookup

    @MainActor
    func testOfflineTafsirAlMuyassarAndEnglishTranslationLookup() throws {
        let core = MockCoreAPI()
        let vm = V2MushafViewModel(
            core: core,
            fontCache: V2QPC1FontCache(urlResolver: { _ in nil }),
            initialPage: 1
        )

        let fatiha1 = try XCTUnwrap(vm.activePageData.ayahs.first)
        let entry1 = vm.tafsirAndTranslation(for: fatiha1)
        XCTAssertEqual(entry1.tafsirSourceAr, "التفسير الميسر")
        XCTAssertFalse(entry1.tafsirMuyassarAr.isEmpty)
        XCTAssertFalse(entry1.translationEn.isEmpty)
        XCTAssertTrue(entry1.translationEn.localizedCaseInsensitiveContains("Allah"))

        // Ayat al-Kursi (page 42)
        vm.goToPage(42)
        let kursi = try XCTUnwrap(vm.activePageData.ayahs.first)
        let kursiEntry = vm.tafsirAndTranslation(for: kursi)
        XCTAssertEqual(kursiEntry.surah, 2)
        XCTAssertEqual(kursiEntry.numberInSurah, 255)
        XCTAssertFalse(kursiEntry.tafsirMuyassarAr.isEmpty)
        XCTAssertTrue(kursiEntry.translationEn.localizedCaseInsensitiveContains("Ever-Living"))

        // Generic fallback page 302 still resolves non-empty offline Tafsir & EN translation
        vm.goToPage(302)
        let midAyah = try XCTUnwrap(vm.activePageData.ayahs.first)
        let midEntry = vm.tafsirAndTranslation(for: midAyah)
        XCTAssertFalse(midEntry.tafsirMuyassarAr.isEmpty)
        XCTAssertFalse(midEntry.translationEn.isEmpty)
    }

    // MARK: - 6. Share Card Unicode-Only Invariant (Zero PUA Codepoints)

    @MainActor
    func testShareCardUsesUnicodeOnlyAndStripsPUACodepoints() {
        let contaminatedAyah = V2MushafAyah(
            ayahNumber: 262,
            surah: 2,
            numberInSurah: 255,
            page: 42,
            surahNameAr: "سورة البقرة",
            surahNameEn: "Al-Baqarah",
            textQPCHafs: "ٱللَّهُ لَآ إِلَـٰهَ إِلَّا هُوَ ٱلْحَىُّ ٱلْقَيُّومُ\u{E001}\u{F0001} ﴿٢٥٥﴾",
            codeV1Glyphs: "\u{E000}\u{E001}\u{E002}"
        )
        let tafsir = V2AyahTafsirEntry(
            ayahNumber: 262,
            surah: 2,
            numberInSurah: 255,
            tafsirMuyassarAr: "تفسير ميسر",
            translationEn: "Allah - there is no deity except Him, the Ever-Living."
        )

        XCTAssertTrue(V2AyahShareCardPayload.containsPUACodepoints(contaminatedAyah.codeV1Glyphs))
        XCTAssertTrue(V2AyahShareCardPayload.containsPUACodepoints(contaminatedAyah.textQPCHafs))

        let payload = V2AyahShareCardPayload.make(ayah: contaminatedAyah, tafsir: tafsir, includeTranslation: true)
        XCTAssertFalse(V2AyahShareCardPayload.containsPUACodepoints(payload.arabicTextUnicode))
        XCTAssertFalse(V2AyahShareCardPayload.containsPUACodepoints(payload.plainTextShareString))
        XCTAssertTrue(payload.arabicTextUnicode.contains("ٱللَّهُ"))
        XCTAssertEqual(payload.attributionEn, "Al-Baqarah 2:255")
        XCTAssertTrue(payload.plainTextShareString.contains("Al-Baqarah 2:255"))

        #if canImport(UIKit)
        let rendered = V2AyahShareCardRenderer.renderUIImage(payload: payload, palette: AtharTheme.light)
        XCTAssertNotNil(rendered)
        #endif
    }
}
