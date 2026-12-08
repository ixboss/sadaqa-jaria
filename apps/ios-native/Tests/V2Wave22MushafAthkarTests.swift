// ============================================================================
// V2Wave22MushafAthkarTests.swift — Permanent XCTest Regressions for Wave 2.2A,
// Wave 2.3A, Wave 2.4A, and Wave 2.6B (Full-Bleed Athkar Reader):
// 1. 3 Mushaf page-turn modes, RTL mapping, curl backface, Reduce Motion -> Fast Fade.
// 2. Ceremonial p1-2 detection, width-aware 15-line metrics, AAT gold rosettes.
// 3. Sleep Athkar P0 filter, Hub badge policy, Uthmani Quranic formatting,
//    Wave 2.6B cancellable 650ms Mint auto-advance + 450ms lockout + zero nil-session flash.
// 4. Juz spine active sync, scrubber dual-gear haptics, CoreText Mushaf typesetter.
// 5. Wave 2.6B CoreText dynamic Athkar fitting (>=22pt floor + long-tail/AX scroll
//    fallback), 20pt edge exclusion, and cancellable 650ms auto-advance transitions.
// ============================================================================

import CoreGraphics
import Foundation
import SwiftUI
import XCTest
@testable import SadaqaJaria

private final class ContaminatedSleepCoreAPI: CoreAPI, @unchecked Sendable {
    private let base = MockCoreAPI()

    func computePrayerTimes(year: Int32, month: UInt32, day: UInt32, config: CorePrayerConfig) throws -> CoreDayPrayerTimes { try base.computePrayerTimes(year: year, month: month, day: day, config: config) }
    func computeQibla(lat: Double, lng: Double) throws -> CoreQiblaResult { try base.computeQibla(lat: lat, lng: lng) }
    func convertToHijri(year: Int32, month: UInt8, day: UInt8, offsetDays: Int8) throws -> CoreHijriDate { try base.convertToHijri(year: year, month: month, day: day, offsetDays: offsetDays) }
    func getMushafPage(page: UInt32) throws -> CoreMushafPageRecord { try base.getMushafPage(page: page) }
    func getAyahTafsir(surah: UInt32, ayah: UInt32) throws -> CoreAyahTafsirRecord { try base.getAyahTafsir(surah: surah, ayah: ayah) }
    func listAthkarGroups() throws -> [CoreAthkarGroupRecord] { try base.listAthkarGroups() }
    func searchContentFts(query: String, limit: UInt32) throws -> [CoreSearchHitRecord] { try base.searchContentFts(query: query, limit: limit) }
    func searchAyahs(query: String, limit: UInt32) throws -> [CoreAyahSearchHit] { try base.searchAyahs(query: query, limit: limit) }
    func searchAthkar(query: String, limit: UInt32) throws -> [CoreAthkarSearchHit] { try base.searchAthkar(query: query, limit: limit) }
    func searchCities(query: String, limit: UInt32) throws -> [CoreCitySearchHit] { try base.searchCities(query: query, limit: limit) }
    func getReadingProgress() throws -> CoreUserProgress? { try base.getReadingProgress() }
    func saveReadingProgress(_ progress: CoreUserProgress) throws { try base.saveReadingProgress(progress) }
    func upsertBookmark(_ bookmark: CoreBookmarkRecord) throws { try base.upsertBookmark(bookmark) }
    func listBookmarks() throws -> [CoreBookmarkRecord] { try base.listBookmarks() }
    func logSalahState(_ entry: CoreSalahLogEntry) throws { try base.logSalahState(entry) }
    func getSalahLog(forDay dayKey: String) throws -> [CoreSalahLogEntry] { try base.getSalahLog(forDay: dayKey) }
    func writeWidgetSnapshotAtomic(path: String, snapshot: CoreWidgetSnapshot) throws { try base.writeWidgetSnapshotAtomic(path: path, snapshot: snapshot) }

    func listAthkarByCategory(categoryKey: String) throws -> [CoreAthkarItemRecord] {
        guard categoryKey.lowercased() == "sleep" else { return try base.listAthkarByCategory(categoryKey: categoryKey) }
        return [
            CoreAthkarItemRecord(itemId: "cat-1-1", categoryId: "cat-1", categoryNameAr: "أَذْكَارُ الِاسْتِيقَاظِ مِنَ النَّوْمِ", groupId: "sleep_waking", sortOrder: 0, textAr: "الحَمْدُ لِلَّهِ الذِي أَحْيَانَا بَعْدَمَا أَمَاتَنَا، وَإِلَيْهِ النُّشُّورُ", countTarget: 1, sourceAr: "البخاري", fadlAr: nil),
            CoreAthkarItemRecord(itemId: "cat-1-4", categoryId: "cat-1", categoryNameAr: "أَذْكَارُ الِاسْتِيقَاظِ مِنَ النَّوْمِ", groupId: "sleep_waking", sortOrder: 3, textAr: "{إِنَّ فِي خَلْقِ السَّمَاوَاتِ وَالْأَرْضِ وَاخْتِلَافِ اللَّيْلِ وَالنَّهَارِ لَآيَاتٍ لِأُولِي الْأَلْبَابِ (190)}", countTarget: 1, sourceAr: "البخاري", fadlAr: nil),
            CoreAthkarItemRecord(itemId: "cat-29-2", categoryId: "cat-29", categoryNameAr: "أَذْكَارُ النَّوْمِ", groupId: "sleep_waking", sortOrder: 1, textAr: "أَعُوذُ بِاللَّهِ مِنَ الشَّيْطَانِ الرَّجِيمِ\r\n{اللّهُ لاَ إِلَـهَ إِلاَّ هُوَ الْحَيُّ الْقَيُّومُ لاَ تَأْخُذُهُ سِنَةٌ وَلاَ نَوْمٌ}", countTarget: 1, sourceAr: "البخاري", fadlAr: nil),
            CoreAthkarItemRecord(itemId: "cat-29-7", categoryId: "cat-29", categoryNameAr: "أَذْكَارُ النَّوْمِ", groupId: "sleep_waking", sortOrder: 6, textAr: "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا", countTarget: 1, sourceAr: "البخاري", fadlAr: nil),
            CoreAthkarItemRecord(itemId: "cat-31-1", categoryId: "cat-31", categoryNameAr: "دُعَاءُ الفَزَعِ فِي النَّوْمِ", groupId: "sleep_waking", sortOrder: 0, textAr: "أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ غَضَبِهِ", countTarget: 1, sourceAr: "أبو داود", fadlAr: nil)
        ]
    }
}

final class V2Wave22MushafAthkarTests: XCTestCase {

    // MARK: - 1. 3 Mushaf Page-Turn Modes & Reduce Motion -> Fast Fade Mapping

    func testThreePageTurnModesPersistenceRTLAndReduceMotionMapping() throws {
        XCTAssertEqual(V2MushafPageTurnMode.allCases, [.horizontalSlide, .pageCurl, .fastFade])
        XCTAssertEqual(V2MushafPageTurnMode.fastFadeDuration, 0.12, accuracy: 0.001)
        XCTAssertEqual(V2MushafPageTurnMode.curlBackfaceHex(isDarkMode: true), "#131A15")
        XCTAssertEqual(V2MushafPageTurnMode.curlBackfaceHex(isDarkMode: false), AtharTheme.Hex.lightSurface)

        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .horizontalSlide, isReduceMotionEnabled: true), .fastFade)
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .pageCurl, isReduceMotionEnabled: true), .fastFade)
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .fastFade, isReduceMotionEnabled: true), .fastFade)
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .horizontalSlide, isReduceMotionEnabled: false), .horizontalSlide)
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .pageCurl, isReduceMotionEnabled: false), .pageCurl)
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .fastFade, isReduceMotionEnabled: false), .fastFade)

        XCTAssertEqual(V2MushafPageTurnMode.rtlBeforePage(from: 1), 2)
        XCTAssertNil(V2MushafPageTurnMode.rtlAfterPage(from: 1))
        XCTAssertEqual(V2MushafPageTurnMode.rtlBeforePage(from: 42), 43)
        XCTAssertEqual(V2MushafPageTurnMode.rtlAfterPage(from: 42), 41)
        XCTAssertNil(V2MushafPageTurnMode.rtlBeforePage(from: 604))
        XCTAssertEqual(V2MushafPageTurnMode.rtlAfterPage(from: 604), 603)

        let suite = "app.sadaqa.tests.wave22.turnMode.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(V2MushafPageTurnMode.loadPersisted(defaults: defaults), .horizontalSlide)
        V2MushafPageTurnMode.savePersisted(.pageCurl, defaults: defaults)
        XCTAssertEqual(V2MushafPageTurnMode.loadPersisted(defaults: defaults), .pageCurl)
        V2MushafPageTurnMode.savePersisted(.fastFade, defaults: defaults)
        XCTAssertEqual(V2MushafPageTurnMode.loadPersisted(defaults: defaults), .fastFade)
    }

    // MARK: - 2. Ceremonial p1-2 Detection, Width-Safe Layout & Gold Rosette Formatting

    func testCeremonialPagesAndGoldRosetteFormatting() {
        XCTAssertTrue(V2MushafLayoutMetrics.isCeremonialPage(1))
        XCTAssertTrue(V2MushafLayoutMetrics.isCeremonialPage(2))
        XCTAssertFalse(V2MushafLayoutMetrics.isCeremonialPage(3))
        XCTAssertFalse(V2MushafLayoutMetrics.isCeremonialPage(604))
        XCTAssertEqual(V2MushafLayoutMetrics.ceremonialGoldHairlineHex, "#D4B56A")

        let seFont = V2MushafLayoutMetrics.fittedFontSize(containerSize: CGSize(width: 375, height: 667), isCeremonial: false)
        let proFont = V2MushafLayoutMetrics.fittedFontSize(containerSize: CGSize(width: 393, height: 852), isCeremonial: false)
        let maxFont = V2MushafLayoutMetrics.fittedFontSize(containerSize: CGSize(width: 430, height: 932), isCeremonial: false)
        XCTAssertLessThanOrEqual(seFont, proFont)
        XCTAssertLessThanOrEqual(proFont, maxFont)
        XCTAssertGreaterThanOrEqual(seFont, 15.0)
        XCTAssertLessThanOrEqual(maxFont, 24.5)

        XCTAssertEqual(V2MushafTypography.ayahRosetteHex, "#D4B56A")
        XCTAssertEqual(V2MushafTypography.rosettePostScriptName, "GeezaPro")

        let bareSingle = V2MushafTypography.formatOrnamentalLine("بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ١")
        XCTAssertEqual(bareSingle, "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ \u{06DD}١")
        let bareMulti = V2MushafTypography.formatOrnamentalLine("ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ٣ مَـٰلِكِ يَوْمِ ٱلدِّينِ ٤")
        XCTAssertEqual(bareMulti, "ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ \u{06DD}٣ مَـٰلِكِ يَوْمِ ٱلدِّينِ \u{06DD}٤")
        let bareTwoDigit = V2MushafTypography.formatOrnamentalLine("بِمَا كَانُوا۟ يَكْذِبُونَ ١٠ وَإِذَا قِيلَ")
        XCTAssertEqual(bareTwoDigit, "بِمَا كَانُوا۟ يَكْذِبُونَ \u{06DD}١٠ وَإِذَا قِيلَ")
        XCTAssertEqual(V2MushafTypography.formatOrnamentalLine(bareSingle), bareSingle)

        let attr = V2MushafTypography.attributedAyahText(bareMulti, fontSize: 20, inkColor: .white)
        let plain = String(attr.characters)
        XCTAssertTrue(plain.contains("\u{06DD}٣"))
        XCTAssertTrue(plain.contains("\u{06DD}٤"))
    }

    // MARK: - 3. Sleep Athkar Excludes Waking Athkar + Hub Policy + Quranic Formatter + Wave 2.6B 650ms Auto-Advance

    @MainActor
    func testSleepAthkarStrictlyExcludesWakingAthkar() throws {
        let suite = "app.sadaqa.tests.wave22.sleep.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let vm = V2AthkarViewModel(core: ContaminatedSleepCoreAPI(), defaults: defaults)
        let sleepItems = vm.items(for: .sleep)
        XCTAssertFalse(sleepItems.isEmpty, "Sleep Athkar must load canonical bedtime items")
        for item in sleepItems {
            XCTAssertNotEqual(item.categoryId, "cat-1")
            XCTAssertNotEqual(item.categoryId, "cat-31")
            XCTAssertFalse(V2AthkarCategoryFilter.isWakingAthkar(item))
            XCTAssertFalse(item.textAr.contains("أَحْيَانَا"))
        }
        XCTAssertEqual(sleepItems.first?.id, "cat-29-2")
    }

    @MainActor
    func testAthkarHubBadgePolicyQuranicTypographyNoAutoAdvanceAnd450msLockout() throws {
        XCTAssertEqual(V2L10n.text(.dailyAthkarTitle, language: .arabic), "الأذكار اليومية")
        XCTAssertFalse(V2AthkarHubBadgePolicy.shouldShowProgressBadge(progress: 0.0))
        XCTAssertTrue(V2AthkarHubBadgePolicy.shouldShowProgressBadge(progress: 0.25))
        XCTAssertFalse(V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: 0.0, itemCount: 10))
        XCTAssertFalse(V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: 0.99, itemCount: 10))
        XCTAssertFalse(V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: 1.0, itemCount: 0))
        XCTAssertTrue(V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: 1.0, itemCount: 10))

        let alImran = "{إِنَّ فِي خَلْقِ السَّمَاوَاتِ وَالْأَرْضِ وَاخْتِلَافِ اللَّيْلِ وَالنَّهَارِ لَآيَاتٍ لِأُولِي الْأَلْبَابِ (190) الَّذِينَ يَذْكُرُونَ اللَّهَ (191)}"
        XCTAssertTrue(V2AthkarQuranFormatter.isLongQuranicText(alImran))
        let formattedImran = V2AthkarQuranFormatter.formattedPlainText(alImran)
        XCTAssertTrue(formattedImran.contains("﴿") && formattedImran.contains("﴾"))
        XCTAssertFalse(formattedImran.contains("(190)") || formattedImran.contains("(191)"))
        XCTAssertTrue(formattedImran.contains("\u{06DD}١٩٠") && formattedImran.contains("\u{06DD}١٩١"))

        let kursi = "أَعُوذُ بِاللَّهِ مِنَ الشَّيْطَانِ الرَّجِيمِ\r\n{اللّهُ لاَ إِلَـهَ إِلاَّ هُوَ الْحَيُّ الْقَيُّومُ لاَ تَأْخُذُهُ سِنَةٌ وَلاَ نَوْمٌ}"
        XCTAssertTrue(V2AthkarQuranFormatter.isLongQuranicText(kursi))
        XCTAssertFalse(V2AthkarQuranFormatter.isLongQuranicText("بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا"))

        // Wave 2.7A: Snappy 200ms Mint hold & RTL auto-advance across ALL cards (including Quranic)
        // while preserving 450ms tap lockout and zero premature nil-session flash.
        XCTAssertEqual(V2AthkarViewModel.completionBeatDuration, 0.20, accuracy: 0.001)

        let suite = "app.sadaqa.tests.wave26b.autoAdvance.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let vm = V2AthkarViewModel(core: ContaminatedSleepCoreAPI(), defaults: defaults)
        vm.startCollection(.sleep)
        XCTAssertEqual(vm.currentIndex, 0)
        XCTAssertFalse(vm.isPresentingCompletionSummary)

        let immediateEvent = vm.tapCurrentItem()
        XCTAssertEqual(immediateEvent, .itemCompleted)
        XCTAssertEqual(vm.currentIndex, 1)
        XCTAssertNotNil(vm.activeSession)

        vm.resetActiveSession()
        XCTAssertEqual(vm.currentIndex, 0)
        XCTAssertNil(vm.completionSummary)

        let deferredFirst = vm.tapCurrentItem(deferAutoAdvance: true)
        XCTAssertEqual(deferredFirst, .itemCompleted)
        XCTAssertEqual(vm.pendingAutoAdvanceItemId, "cat-29-2")
        XCTAssertTrue(vm.hasPendingAutoAdvance)
        XCTAssertEqual(vm.currentIndex, 0, "200ms Mint hold preserves currentIndex until committed or skipped")
        XCTAssertTrue(vm.commitPendingAutoAdvance())
        XCTAssertEqual(vm.currentIndex, 1)
        XCTAssertFalse(vm.hasPendingAutoAdvance)

        let deferredFinal = vm.tapCurrentItem(deferAutoAdvance: true)
        XCTAssertEqual(deferredFinal, .collectionCompleted)
        XCTAssertTrue(vm.pendingCompletionSummary)
        XCTAssertNotNil(vm.activeSession, "activeSession must NEVER become nil prematurely before dismiss")
        XCTAssertFalse(vm.isPresentingCompletionSummary)
        XCTAssertTrue(vm.commitPendingAutoAdvance())
        XCTAssertTrue(vm.isPresentingCompletionSummary)
        XCTAssertNotNil(vm.activeSession)
        XCTAssertEqual(vm.completionSummary?.completedItemsCount, 2)
        XCTAssertEqual(vm.completionSummary?.totalRecitationsCount, 2)

        // 450ms post-completion touch lockout preserved verbatim
        var guardState = V2TapDebounceGuard()
        XCTAssertEqual(guardState.postCompletionLockout, 0.45, accuracy: 0.001)
        XCTAssertTrue(guardState.shouldAcceptTap(at: 10.000, isAppActive: true))
        guardState.recordCompletion(at: 10.000)
        XCTAssertFalse(guardState.shouldAcceptTap(at: 10.100, isAppActive: true))
        XCTAssertFalse(guardState.shouldAcceptTap(at: 10.449, isAppActive: true))
        XCTAssertTrue(guardState.shouldAcceptTap(at: 10.450, isAppActive: true))
    }

    // MARK: - 4. Wave 2.3A Adaptive Layout, Contrast & Micro-Craft

    @MainActor
    func testWave23AAdaptiveLayoutModeMushafContrastAndConcentricRadii() {
        XCTAssertEqual(V2AdaptiveLayout.twoPageSpreadMinWidth, 840)
        XCTAssertEqual(V2AdaptiveLayout.singleRegularMaxWidth, 680)
        XCTAssertEqual(V2AdaptiveLayout.todayAdaptiveMinColumnWidth, 340)
        XCTAssertEqual(V2AdaptiveLayout.toolsAdaptiveMinColumnWidth, 320)

        XCTAssertFalse(V2AdaptiveLayout.usesAdaptiveGrid(horizontalSizeClass: .compact))
        XCTAssertFalse(V2AdaptiveLayout.usesAdaptiveGrid(horizontalSizeClass: nil))
        XCTAssertTrue(V2AdaptiveLayout.usesAdaptiveGrid(horizontalSizeClass: .regular))

        XCTAssertEqual(V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .compact, containerWidth: 393), .singleCompact)
        XCTAssertEqual(V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .compact, containerWidth: 900), .singleCompact)
        XCTAssertEqual(V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: nil, containerWidth: 1024), .singleCompact)
        XCTAssertEqual(V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .regular, containerWidth: 768), .singleCentered(maxWidth: 680))
        XCTAssertEqual(V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .regular, containerWidth: 839.5), .singleCentered(maxWidth: 680))
        XCTAssertEqual(V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .regular, containerWidth: 840), .twoPageSpread)
        XCTAssertEqual(V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .regular, containerWidth: 1194), .twoPageSpread)

        let pair1 = V2AdaptiveLayout.spreadPagePair(for: 1)
        XCTAssertEqual(pair1.rightPage, 1); XCTAssertEqual(pair1.leftPage, 2)
        let pair2 = V2AdaptiveLayout.spreadPagePair(for: 2)
        XCTAssertEqual(pair2.rightPage, 1); XCTAssertEqual(pair2.leftPage, 2)
        let pair604 = V2AdaptiveLayout.spreadPagePair(for: 604)
        XCTAssertEqual(pair604.rightPage, 603); XCTAssertEqual(pair604.leftPage, 604)

        XCTAssertEqual(AtharTheme.light.mushafInkHex, "#1E1A14")
        XCTAssertEqual(AtharTheme.light.mushafRosetteHex, "#85651E")
        XCTAssertEqual(AtharTheme.dark.mushafInkHex, "#F2EFE9")
        XCTAssertEqual(AtharTheme.dark.mushafRosetteHex, "#D4B56A")
        XCTAssertGreaterThanOrEqual(AtharTheme.contrastRatio(foregroundHex: AtharTheme.light.mushafRosetteHex, backgroundHex: AtharTheme.Hex.lightCanvas), 4.8)
        XCTAssertGreaterThanOrEqual(AtharTheme.contrastRatio(foregroundHex: AtharTheme.light.mushafInkHex, backgroundHex: AtharTheme.Hex.lightCanvas), 15.0)
        XCTAssertGreaterThanOrEqual(AtharTheme.contrastRatio(foregroundHex: AtharTheme.dark.mushafInkHex, backgroundHex: AtharTheme.Hex.darkCanvas), 14.0)
        XCTAssertGreaterThanOrEqual(AtharTheme.contrastRatio(foregroundHex: AtharTheme.Hex.darkSecondaryInk, backgroundHex: AtharTheme.Hex.darkSurface), 4.5)
        XCTAssertGreaterThanOrEqual(AtharTheme.contrastRatio(foregroundHex: AtharTheme.Hex.lightSecondaryInk, backgroundHex: AtharTheme.Hex.lightCanvas), 4.5)

        XCTAssertEqual(V2MushafLayoutMetrics.horizontalSafeMargin(forWidth: 375), 10)
        XCTAssertEqual(V2MushafLayoutMetrics.horizontalSafeMargin(forWidth: 393), 12)
        let proSize = CGSize(width: 393, height: 852)
        XCTAssertGreaterThan(V2MushafPageCanvas.fullBleedFontSize(containerSize: proSize, isCeremonial: false), V2MushafLayoutMetrics.fittedFontSize(containerSize: proSize, isCeremonial: false))

        XCTAssertEqual(AtharTheme.concentricInnerRadius(outer: 24, padding: 12), 12)
        XCTAssertEqual(AtharTheme.concentricInnerRadius(outer: 20, padding: 5), 15)
        XCTAssertEqual(AtharTheme.concentricInnerRadius(outer: 18, padding: 14), 8)
        XCTAssertEqual(AtharTheme.concentricInnerRadius(outer: 16, padding: 14), 8)

        let beforeRamadan = V2RamadanCountdown(isRamadanNow: false, daysRemaining: 75, monthsRemaining: 2, remainingDaysAfterMonths: 15, progressFraction: 0.78)
        let arBadge = V2TodayBentoView.formattedRamadanBadge(beforeRamadan, isArabic: true, ramadanMubarakText: "رمضان مبارك", monthsUnit: "شهر", daysUnit: "يوم", useArabicIndic: false)
        XCTAssertEqual(arBadge, "2 شهر، 15 يوم")
        XCTAssertFalse(arBadge.contains(" ،"))
        let enBadge = V2TodayBentoView.formattedRamadanBadge(beforeRamadan, isArabic: false, ramadanMubarakText: "Ramadan Mubarak", monthsUnit: "mo", daysUnit: "d", useArabicIndic: false)
        XCTAssertEqual(enBadge, "2 mo, 15 d")
    }

    // MARK: - 5. Juz Spine Active Sync & Scrubber Juz-Only Haptics

    @MainActor
    func testJuzSpineActiveSyncAndScrubberJuzOnlyHaptics() {
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [1, 2, 3]), 1)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: []), 1)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [3, 4, 5]), 3)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [4, 5, 6]), 4)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [18, 19, 20]), 15)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [112, 113, 114]), 30)

        let kahfOnly = V2MushafCatalog.surahs.filter { $0.number == 18 }
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [1], filteredSurahs: kahfOnly), 15)
        XCTAssertEqual(V2L10n.text(.mushafJuzLabel, language: .arabic), "الجزء")

        let p1Meta = V2MushafCatalog.hizbAndQuarter(forPage: 1)
        XCTAssertEqual(p1Meta.juz, 1); XCTAssertEqual(p1Meta.hizb, 1); XCTAssertEqual(p1Meta.quarter, 1)
        let p604Meta = V2MushafCatalog.hizbAndQuarter(forPage: 604)
        XCTAssertEqual(p604Meta.juz, 30); XCTAssertEqual(p604Meta.hizb, 60); XCTAssertEqual(p604Meta.quarter, 4)

        XCTAssertFalse(V2MushafScrubberMath.shouldFireJuzSelectionHaptic(previousPage: 1, newPage: 2))
        XCTAssertFalse(V2MushafScrubberMath.shouldFireJuzSelectionHaptic(previousPage: 20, newPage: 21))
        XCTAssertTrue(V2MushafScrubberMath.shouldFireJuzSelectionHaptic(previousPage: 21, newPage: 22))
        XCTAssertTrue(V2MushafScrubberMath.shouldFireJuzSelectionHaptic(previousPage: 22, newPage: 21))
    }

    // MARK: - 6. Wave 2.4A CoreText Typesetter, Ruler Undo-Jump & RTL Transitions

    func testWave24ACoreTextUniformPageTypesetter() {
        let lines: [V2MushafLine] = [
            V2MushafLine(lineNumber: 1, kind: .surahHeader, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: "", surahTitleAr: "سورة البقرة"),
            V2MushafLine(lineNumber: 2, kind: .bismillah, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ"),
            V2MushafLine(lineNumber: 3, kind: .ayahLine, ayahNumbers: [1], codeV1Glyphs: "", textQPCHafs: "ذَٰلِكَ ٱلْكِتَٰبُ لَا رَيْبَ فِيهِ هُدًى لِّلْمُتَّقِينَ ٱلَّذِينَ يُؤْمِنُونَ بِٱلْغَيْبِ وَيُقِيمُونَ ٱلصَّلَوٰةَ ٢"),
            V2MushafLine(lineNumber: 4, kind: .ayahLine, ayahNumbers: [2], codeV1Glyphs: "", textQPCHafs: "وَمِمَّا رَزَقْنَٰهُمْ يُنفِقُونَ وَٱلَّذِينَ يُؤْمِنُونَ بِمَا أُنزِلَ إِلَيْكَ وَمَا أُنزِلَ مِن قَبْلِكَ ٣"),
            V2MushafLine(lineNumber: 5, kind: .ayahLine, ayahNumbers: [3], codeV1Glyphs: "", textQPCHafs: "وَبِٱلْـَٔاخِرَةِ هُمْ يُوقِنُونَ ٤".replacingOccurrences(of: "\u{0640}", with: ""))
        ]
        let pageData = V2MushafPageData(pageNumber: 3, juz: 1, hizb: 1, surahNumber: 2, surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqara", lines: lines, ayahs: [])
        let typesetter = MushafTypesetter(cacheLimit: 16)
        let firstPass = typesetter.typesetPage(pageData, targetWidth: 369, slotHeight: 46, inkHex: AtharTheme.dark.mushafInkHex, rosetteHex: AtharTheme.dark.mushafRosetteHex)

        XCTAssertEqual((firstPass.uniformFontSize * 2.0).rounded(), firstPass.uniformFontSize * 2.0, accuracy: 0.001)
        XCTAssertLessThanOrEqual(firstPass.uniformFontSize, MushafTypesetter.snapHalfPoint(46 * 0.62))
        XCTAssertGreaterThanOrEqual(firstPass.uniformFontSize, MushafTypesetter.minFontSize)
        XCTAssertEqual(firstPass.lines.count, 3)
        for (_, line) in firstPass.lines {
            XCTAssertEqual(line.fontSize, firstPass.uniformFontSize, accuracy: 0.001)
            XCTAssertLessThanOrEqual(line.renderedWidth, 369.5)
            XCTAssertFalse(line.plainText.contains("\u{0640}"))
        }
        if let shortLine = firstPass.lines[5], shortLine.fillRatio < MushafTypesetter.shortLineFillThreshold {
            XCTAssertTrue(shortLine.isCentered); XCTAssertFalse(shortLine.isJustified)
        }
        let cachedPass = typesetter.typesetPage(pageData, targetWidth: 369, slotHeight: 46, inkHex: AtharTheme.dark.mushafInkHex, rosetteHex: AtharTheme.dark.mushafRosetteHex)
        XCTAssertTrue(firstPass === cachedPass)

        let ceremonialData = V2MushafPageData(pageNumber: 1, juz: 1, hizb: 1, surahNumber: 1, surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah", lines: [V2MushafLine(lineNumber: 3, kind: .ayahLine, ayahNumbers: [1], codeV1Glyphs: "", textQPCHafs: "ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ ٢")], ayahs: [])
        let ceremonialPass = typesetter.typesetPage(ceremonialData, targetWidth: 330, slotHeight: 44, inkHex: AtharTheme.light.mushafInkHex, rosetteHex: AtharTheme.light.mushafRosetteHex)
        XCTAssertTrue(ceremonialPass.isCeremonial)
        XCTAssertEqual(ceremonialPass.lines[3]?.isCentered, true)
        XCTAssertEqual(ceremonialPass.lines[3]?.isJustified, false)
    }

    @MainActor
    func testWave24ARulerScrubberUndoJumpAndDualGearHaptics() {
        XCTAssertEqual(V2MushafScrubberMath.rulerPitchPointsPerPage, 7.0, accuracy: 0.001)
        let centerX: CGFloat = 180
        XCTAssertGreaterThan(V2MushafScrubberMath.rulerTickX(forPage: 1, centerPage: 10, centerX: centerX), centerX)
        XCTAssertLessThan(V2MushafScrubberMath.rulerTickX(forPage: 604, centerPage: 10, centerX: centerX), centerX)
        XCTAssertEqual(V2MushafScrubberMath.rulerTickX(forPage: 10, centerPage: 10, centerX: centerX), centerX, accuracy: 0.001)
        XCTAssertEqual(V2MushafScrubberMath.rulerTickX(forPage: 11, centerPage: 10, centerX: centerX), centerX - 7.0, accuracy: 0.001)

        XCTAssertEqual(V2MushafScrubberMath.rulerHapticGear(previousPage: 5, newPage: 5), .none)
        XCTAssertEqual(V2MushafScrubberMath.rulerHapticGear(previousPage: 1, newPage: 2), .pageTick(intensity: 0.35))
        XCTAssertEqual(V2MushafScrubberMath.rulerHapticGear(previousPage: 21, newPage: 22), .juzTick(intensity: 0.85))

        let vm = V2MushafViewModel(core: MockCoreAPI(), initialPage: 10)
        XCTAssertNil(vm.undoJumpAnchorPage)
        vm.goToPage(11); XCTAssertNil(vm.undoJumpAnchorPage)
        vm.goToPage(13); XCTAssertNil(vm.undoJumpAnchorPage)
        vm.goToPage(293)
        XCTAssertEqual(vm.currentPage, 293); XCTAssertEqual(vm.undoJumpAnchorPage, 13)
        XCTAssertTrue(vm.undoJump())
        XCTAssertEqual(vm.currentPage, 13); XCTAssertNil(vm.undoJumpAnchorPage)
        XCTAssertFalse(vm.undoJump())
    }

    func testWave24AAthkarRTLTransitionDirectionMapping() {
        XCTAssertEqual(V2AthkarRTLTransitionPolicy.pushEdge(for: .next, layoutDirection: .rightToLeft), .trailing)
        XCTAssertEqual(V2AthkarRTLTransitionPolicy.pushEdge(for: .previous, layoutDirection: .rightToLeft), .leading)
        XCTAssertEqual(V2AthkarRTLTransitionPolicy.pushEdge(for: .next, layoutDirection: .leftToRight), .trailing)
        XCTAssertEqual(V2AthkarRTLTransitionPolicy.pushEdge(for: .previous, layoutDirection: .leftToRight), .leading)
    }

    // MARK: - 7. Wave 2.6B CoreText Dynamic Fitting, 20pt Edge Exclusion & Cancellable 650ms Auto-Advance

    func testWave26BCoreTextDynamicFittingAndTapEdgeExclusion() {
        let standardCanvas = CGSize(width: 345, height: 480)
        let shortDhikr = "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا"
        let shortFit = V2AthkarTextFitter.fit(text: shortDhikr, isQuranic: false, availableSize: standardCanvas, dynamicTypeSize: .large)
        XCTAssertFalse(shortFit.requiresVerticalScroll, "Short Athkar must fit with zero vertical scroll")
        XCTAssertGreaterThanOrEqual(shortFit.fontSize, V2AthkarTextFitter.minFontSize)
        XCTAssertLessThanOrEqual(shortFit.fontSize, V2AthkarTextFitter.maxRegularFontSize)

        // Long-tail item (Sayyid al-Istighfar repeated to simulate compact/long-tail overflow) falls back gracefully
        let sayyid = "اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ خَلَقْتَنِي وَأَنَا عَبْدُكَ وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ وَأَبُوءُ لَكَ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ"
        let longTailText = Array(repeating: sayyid, count: 4).joined(separator: " ")
        let compactCanvas = CGSize(width: 320, height: 220)
        let longFit = V2AthkarTextFitter.fit(text: longTailText, isQuranic: false, availableSize: compactCanvas, dynamicTypeSize: .large)
        XCTAssertTrue(longFit.requiresVerticalScroll, "Genuine long-tail Athkar must fall back to vertical scroll")
        XCTAssertEqual(longFit.fontSize, V2AthkarTextFitter.minFontSize, accuracy: 0.001)

        // AX accessibility size raises legibility floor above 22pt and falls back to scroll when constrained
        let axFit = V2AthkarTextFitter.fit(text: sayyid, isQuranic: false, availableSize: CGSize(width: 320, height: 180), dynamicTypeSize: .accessibility3)
        XCTAssertGreaterThan(axFit.fontSize, V2AthkarTextFitter.minFontSize)
        XCTAssertTrue(axFit.requiresVerticalScroll)

        // 20pt leading/trailing horizontal edge exclusion for system back-swipe (RTL + LTR)
        XCTAssertEqual(V2AthkarTapZonePolicy.horizontalEdgeExclusion, 20.0, accuracy: 0.001)
        XCTAssertFalse(V2AthkarTapZonePolicy.isCountTapAllowed(locationX: 0, containerWidth: 393))
        XCTAssertFalse(V2AthkarTapZonePolicy.isCountTapAllowed(locationX: 19.9, containerWidth: 393))
        XCTAssertTrue(V2AthkarTapZonePolicy.isCountTapAllowed(locationX: 20.0, containerWidth: 393))
        XCTAssertTrue(V2AthkarTapZonePolicy.isCountTapAllowed(locationX: 196.5, containerWidth: 393))
        XCTAssertTrue(V2AthkarTapZonePolicy.isCountTapAllowed(locationX: 373.0, containerWidth: 393))
        XCTAssertFalse(V2AthkarTapZonePolicy.isCountTapAllowed(locationX: 373.1, containerWidth: 393))
        XCTAssertFalse(V2AthkarTapZonePolicy.isCountTapAllowed(locationX: 393.0, containerWidth: 393))
    }

    @MainActor
    func testWave26BCancellable650msAutoAdvanceStateTransitions() throws {
        let suite = "app.sadaqa.tests.wave27a.fastTapAdvance.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let vm = V2AthkarViewModel(core: ContaminatedSleepCoreAPI(), defaults: defaults)
        vm.startCollection(.sleep)
        XCTAssertEqual(V2AthkarViewModel.completionBeatDuration, 0.20, accuracy: 0.001)
        XCTAssertFalse(vm.hasPendingAutoAdvance)

        // Complete Thikr 0 -> enters 200ms Mint hold; fast double-tap MUST skip remaining hold & advance immediately
        XCTAssertEqual(vm.tapCurrentItem(deferAutoAdvance: true), .itemCompleted)
        XCTAssertTrue(vm.hasPendingAutoAdvance)
        XCTAssertEqual(vm.currentIndex, 0)
        XCTAssertNil(vm.tapCurrentItem(deferAutoAdvance: true), "Fast tap during 200ms hold skips hold without extra count")
        XCTAssertFalse(vm.hasPendingAutoAdvance)
        XCTAssertEqual(vm.currentIndex, 1, "Fast tap during 200ms hold must advance immediately and NEVER strand user")

        // Replay resets current item and cancels any pending hold cleanly
        vm.currentIndex = 0
        vm.resetCurrentItem()
        XCTAssertEqual(vm.completedCount(for: vm.activeSession!.items[0]), 0)
        XCTAssertEqual(vm.tapCurrentItem(deferAutoAdvance: true), .itemCompleted)
        vm.cancelPendingAutoAdvance() // explicit swipe-back / replay cancel still lingers cleanly
        XCTAssertFalse(vm.commitPendingAutoAdvance())
        XCTAssertEqual(vm.currentIndex, 0)
        vm.currentIndex = 1

        // Final Thikr: fast tap during 200ms hold immediately presents Peak-End completion summary
        XCTAssertEqual(vm.tapCurrentItem(deferAutoAdvance: true), .collectionCompleted)
        XCTAssertTrue(vm.pendingCompletionSummary)
        XCTAssertNil(vm.tapCurrentItem(deferAutoAdvance: true))
        XCTAssertFalse(vm.hasPendingAutoAdvance)
        XCTAssertTrue(vm.isPresentingCompletionSummary)
        XCTAssertNotNil(vm.activeSession)

        // Share text includes source attribution
        let shared = vm.shareText(for: vm.activeSession!.items[1])
        XCTAssertTrue(shared.contains("بِاسْمِكَ"))
        XCTAssertTrue(shared.contains("البخاري"))
    }
}
