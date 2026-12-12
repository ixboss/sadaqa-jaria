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
import SwiftUI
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

    // MARK: - 7. Reading Settings Light/Sepia WCAG Contrast & Keep Screen Awake Lifecycle

    func testReadingSettingsAllThemesWCAGContrastAndIdleTimerLifecycle() {
        XCTAssertEqual(V2MushafReadingTheme.allCases.count, 4)

        for theme in V2MushafReadingTheme.allCases {
            let style = theme.settingsStyle
            XCTAssertEqual(style.colorScheme, theme.isDark ? .dark : .light, "ColorScheme mismatch for \(theme.rawValue)")

            XCTAssertGreaterThanOrEqual(
                AtharTheme.contrastRatio(foregroundHex: style.primaryInkHex, backgroundHex: style.sheetBackgroundHex),
                4.5,
                "Primary ink contrast < 4.5:1 for \(theme.rawValue)"
            )
            XCTAssertGreaterThanOrEqual(
                AtharTheme.contrastRatio(foregroundHex: style.sectionLabelHex, backgroundHex: style.sheetBackgroundHex),
                4.5,
                "Section label contrast < 4.5:1 for \(theme.rawValue)"
            )
            XCTAssertGreaterThanOrEqual(
                AtharTheme.contrastRatio(foregroundHex: style.goldAccentHex, backgroundHex: style.sheetBackgroundHex),
                4.5,
                "Gold accent contrast < 4.5:1 for \(theme.rawValue)"
            )
            XCTAssertGreaterThanOrEqual(
                AtharTheme.contrastRatio(foregroundHex: style.segmentedSelectedForegroundHex, backgroundHex: style.segmentedSelectedBackgroundHex),
                4.5,
                "Selected segmented pill contrast < 4.5:1 for \(theme.rawValue)"
            )
            XCTAssertGreaterThanOrEqual(
                AtharTheme.contrastRatio(foregroundHex: style.segmentedUnselectedForegroundHex, backgroundHex: style.segmentedTrackHex),
                4.5,
                "Unselected segmented pill contrast < 4.5:1 for \(theme.rawValue)"
            )
            XCTAssertGreaterThanOrEqual(
                AtharTheme.contrastRatio(foregroundHex: style.toggleThumbOnHex, backgroundHex: style.toggleOnTrackHex),
                4.5,
                "Toggle ON track/thumb contrast < 4.5:1 for \(theme.rawValue)"
            )
            XCTAssertGreaterThanOrEqual(
                AtharTheme.contrastRatio(foregroundHex: style.toggleThumbOffHex, backgroundHex: style.toggleOffTrackHex),
                4.5,
                "Toggle OFF track/thumb contrast < 4.5:1 for \(theme.rawValue)"
            )
            XCTAssertNotEqual(style.segmentedSelectedBackgroundHex, style.segmentedTrackHex)
            XCTAssertNotEqual(style.toggleOnTrackHex, style.toggleOffTrackHex)

            if !theme.isDark {
                // Warm Paper & Sepia: OFF toggle track must remain clearly visible against light sheet background (no white-on-white).
                XCTAssertGreaterThanOrEqual(
                    AtharTheme.contrastRatio(foregroundHex: style.toggleOffTrackHex, backgroundHex: style.sheetBackgroundHex),
                    4.5,
                    "Light/Sepia toggle OFF track must contrast >= 4.5:1 against sheet background for \(theme.rawValue)"
                )
            }
        }

        // Keep Screen Awake lifecycle scoping: active ONLY when visible + enabled + scenePhase == .active
        XCTAssertTrue(V2MushafPagerView.shouldDisableIdleTimer(keepScreenAwake: true, scenePhase: .active, isVisible: true))
        XCTAssertFalse(V2MushafPagerView.shouldDisableIdleTimer(keepScreenAwake: false, scenePhase: .active, isVisible: true))
        XCTAssertFalse(V2MushafPagerView.shouldDisableIdleTimer(keepScreenAwake: true, scenePhase: .inactive, isVisible: true))
        XCTAssertFalse(V2MushafPagerView.shouldDisableIdleTimer(keepScreenAwake: true, scenePhase: .background, isVisible: true))
        XCTAssertFalse(V2MushafPagerView.shouldDisableIdleTimer(keepScreenAwake: true, scenePhase: .active, isVisible: false))
    }

    // MARK: - 8. Audio Playback Speed (0.75x..1.5x) & Ayah Repeat Transitions

    @MainActor
    func testAudioPlaybackSpeedAndAyahRepeatStateTransitions() throws {
        XCTAssertEqual(V2QuranPlaybackSpeed.allCases.map(\.rawValue), [0.75, 1.0, 1.25, 1.5])
        XCTAssertEqual(V2QuranAyahRepeatMode.allCases, [.off, .three, .five, .infinite])

        let suiteName = "sadaqa.test.audioSpeedRepeat.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let player = V2QuranAudioPlayer(userDefaults: defaults)
        XCTAssertEqual(player.playbackSpeed, .x100)
        XCTAssertEqual(player.repeatMode, .off)
        XCTAssertNil(player.repeatBadgeText(useArabicIndic: false))

        player.setPlaybackSpeed(.x125)
        player.setRepeatMode(.three)
        XCTAssertEqual(player.playbackSpeed, .x125)
        XCTAssertEqual(player.repeatMode, .three)
        XCTAssertEqual(player.repeatBadgeText(useArabicIndic: false), "1/3")
        XCTAssertEqual(player.repeatBadgeText(useArabicIndic: true), "١/٣")

        // Verify persistence across re-instantiation
        let reloaded = V2QuranAudioPlayer(userDefaults: defaults)
        XCTAssertEqual(reloaded.playbackSpeed, .x125)
        XCTAssertEqual(reloaded.repeatMode, .three)

        reloaded.setRepeatMode(.infinite)
        XCTAssertEqual(reloaded.repeatBadgeText(useArabicIndic: false), "∞")

        // Pure repeat state transitions: Off / 3x / 5x / Infinite
        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .off, completedIterations: 1, isContinuous: true), .advanceToNextAyah)
        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .off, completedIterations: 1, isContinuous: false), .stopPlayback)

        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .three, completedIterations: 1, isContinuous: true), .replayCurrentAyah(nextIteration: 2))
        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .three, completedIterations: 2, isContinuous: true), .replayCurrentAyah(nextIteration: 3))
        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .three, completedIterations: 3, isContinuous: true), .advanceToNextAyah)
        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .three, completedIterations: 3, isContinuous: false), .stopPlayback)

        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .five, completedIterations: 4, isContinuous: true), .replayCurrentAyah(nextIteration: 5))
        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .five, completedIterations: 5, isContinuous: true), .advanceToNextAyah)
        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .five, completedIterations: 5, isContinuous: false), .stopPlayback)

        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .infinite, completedIterations: 1, isContinuous: true), .replayCurrentAyah(nextIteration: 2))
        XCTAssertEqual(V2QuranAudioPlayer.completionDecision(repeatMode: .infinite, completedIterations: 99, isContinuous: false), .replayCurrentAyah(nextIteration: 100))
    }

    // MARK: - 9. Offline 15 Tilawah Sajdah Metadata & Rub' al-Hizb Quarter Formatting

    func testCanonical15SajdahAyahsAndRubAlHizbQuarterFormatting() {
        let canonical15: [(Int, Int)] = [
            (7, 206), (13, 15), (16, 50), (17, 109), (19, 58),
            (22, 18), (22, 77), (25, 60), (27, 26), (32, 15),
            (38, 24), (41, 38), (53, 62), (84, 21), (96, 19)
        ]
        XCTAssertEqual(V2MushafCatalog.sajdahAyahs.count, 15)

        for (surah, ayah) in canonical15 {
            XCTAssertTrue(
                V2MushafCatalog.isSajdahAyah(surah: surah, ayah: ayah),
                "Expected canonical Sajdah ayah \(surah):\(ayah) to return true"
            )
        }

        let nonSajdah: [(Int, Int)] = [
            (1, 1), (2, 255), (7, 205), (13, 14), (22, 19), (32, 14), (53, 61), (96, 18), (114, 6)
        ]
        for (surah, ayah) in nonSajdah {
            XCTAssertFalse(
                V2MushafCatalog.isSajdahAyah(surah: surah, ayah: ayah),
                "Expected non-Sajdah ayah \(surah):\(ayah) to return false"
            )
        }

        let sajdahAyah = V2MushafAyah(
            ayahNumber: 3518, surah: 32, numberInSurah: 15, page: 416,
            surahNameAr: "سورة السجدة", surahNameEn: "As-Sajdah",
            textQPCHafs: "إِنَّمَا يُؤْمِنُ بِآيَاتِنَا", codeV1Glyphs: ""
        )
        let normalAyah = V2MushafAyah(
            ayahNumber: 1, surah: 1, numberInSurah: 1, page: 1,
            surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah",
            textQPCHafs: "بِسْمِ ٱللَّهِ", codeV1Glyphs: ""
        )
        let sajdahPage = V2MushafPageData(
            pageNumber: 416, juz: 21, hizb: 42, surahNumber: 32,
            surahNameAr: "سورة السجدة", surahNameEn: "As-Sajdah",
            lines: [], ayahs: [sajdahAyah]
        )
        let normalPage = V2MushafPageData(
            pageNumber: 1, juz: 1, hizb: 1, surahNumber: 1,
            surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah",
            lines: [], ayahs: [normalAyah]
        )
        XCTAssertTrue(V2MushafCatalog.isSajdahAyah(sajdahAyah))
        XCTAssertFalse(V2MushafCatalog.isSajdahAyah(normalAyah))
        XCTAssertTrue(V2MushafCatalog.pageContainsSajdah(sajdahPage))
        XCTAssertFalse(V2MushafCatalog.pageContainsSajdah(normalPage))

        // Rub' al-Hizb quarter labels across all 4 quarters in a Juz (e.g., Juz 2: pages 22..41)
        let q1 = V2MushafCatalog.rubQuarter(forPage: 22)
        let q2 = V2MushafCatalog.rubQuarter(forPage: 25)
        let q3 = V2MushafCatalog.rubQuarter(forPage: 27)
        let q4 = V2MushafCatalog.rubQuarter(forPage: 30)
        XCTAssertEqual(q1.rubQuarter, .hizbStart)
        XCTAssertEqual(q2.rubQuarter, .rub)
        XCTAssertEqual(q3.rubQuarter, .nisf)
        XCTAssertEqual(q4.rubQuarter, .thalathatArba)

        XCTAssertEqual(V2MushafCatalog.formattedHizbQuarterLabel(forPage: 22, isArabic: true, useArabicIndicDigits: true), "بداية الحزب ٣")
        XCTAssertEqual(V2MushafCatalog.formattedHizbQuarterLabel(forPage: 25, isArabic: true, useArabicIndicDigits: false), "ربع الحزب 3")
        XCTAssertEqual(V2MushafCatalog.formattedHizbQuarterLabel(forPage: 27, isArabic: false, useArabicIndicDigits: false), "Hizb 3 · Nisf")
        XCTAssertEqual(V2MushafCatalog.formattedHizbQuarterLabel(forPage: 30, isArabic: false, useArabicIndicDigits: false), "Hizb 3 · Thalathat Arba'")
    }

    // MARK: - 10. Offline Personal Ayah Tadabbur Notes Store (CRUD, Page Lookup, Sort & Reload)

    @MainActor
    func testAyahNotesStoreCRUDPageLookupSortOrderAndPersistenceReload() throws {
        let suiteName = "sadaqa.test.ayahNotes.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = V2AyahNotesStore(defaults: defaults)
        XCTAssertTrue(store.allNotes.isEmpty)

        // Whitespace-only upsert skips creating an empty note
        XCTAssertNil(store.upsert(surah: 1, ayah: 1, page: 1, text: "   \n\t  "))
        XCTAssertTrue(store.allNotes.isEmpty)

        let t1 = Date(timeIntervalSince1970: 1_700_000_100)
        let t2 = Date(timeIntervalSince1970: 1_700_000_200)
        let t3 = Date(timeIntervalSince1970: 1_700_000_300)

        let note1 = try XCTUnwrap(store.upsert(surah: 1, ayah: 1, page: 1, text: "  الحمد مفتاح السورة  ", now: t1))
        XCTAssertEqual(note1.id, "1:1")
        XCTAssertEqual(note1.text, "الحمد مفتاح السورة")
        XCTAssertEqual(note1.createdAt, Int64(t1.timeIntervalSince1970 * 1000))
        XCTAssertEqual(note1.updatedAt, note1.createdAt)

        let note2 = try XCTUnwrap(store.upsert(surah: 2, ayah: 255, page: 42, text: "آية الكرسي أعظم آية", now: t2))
        XCTAssertEqual(note2.id, "2:255")

        // Sorted by updatedAt descending
        XCTAssertEqual(store.allNotes.map(\.id), ["2:255", "1:1"])

        // Update existing note preserves createdAt, updates updatedAt, and promotes to top
        let updated1 = try XCTUnwrap(store.upsert(surah: 1, ayah: 1, page: 1, text: "فاتحة الكتاب وأم القرآن", now: t3))
        XCTAssertEqual(updated1.createdAt, note1.createdAt)
        XCTAssertEqual(updated1.updatedAt, Int64(t3.timeIntervalSince1970 * 1000))
        XCTAssertEqual(store.allNotes.map(\.id), ["1:1", "2:255"])

        // Lookup by surah/ayah & page
        XCTAssertEqual(store.note(for: 2, ayah: 255)?.text, "آية الكرسي أعظم آية")
        XCTAssertNil(store.note(for: 18, ayah: 10))
        XCTAssertEqual(store.notes(onPage: 42).map(\.id), ["2:255"])
        XCTAssertEqual(store.notes(onPage: 1).map(\.id), ["1:1"])
        XCTAssertTrue(store.notes(onPage: 293).isEmpty)

        // Persistence reload across fresh store instance
        let reloaded = V2AyahNotesStore(defaults: defaults)
        XCTAssertEqual(reloaded.allNotes.map(\.id), ["1:1", "2:255"])
        XCTAssertEqual(reloaded.note(for: 1, ayah: 1)?.text, "فاتحة الكتاب وأم القرآن")

        // Whitespace-only upsert on existing note deletes it cleanly
        XCTAssertNil(reloaded.upsert(surah: 1, ayah: 1, page: 1, text: "   \n  "))
        XCTAssertNil(reloaded.note(for: 1, ayah: 1))
        XCTAssertEqual(reloaded.allNotes.map(\.id), ["2:255"])

        // Explicit delete removes remaining note and persists empty state
        reloaded.delete(surah: 2, ayah: 255)
        XCTAssertTrue(reloaded.allNotes.isEmpty)
        XCTAssertTrue(V2AyahNotesStore(defaults: defaults).allNotes.isEmpty)
    }
}
