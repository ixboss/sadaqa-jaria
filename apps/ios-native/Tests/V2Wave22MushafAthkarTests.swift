// ============================================================================
// V2Wave22MushafAthkarTests.swift — Permanent XCTest Regressions for Wave 2.2A:
// 1. 3 Mushaf page-turn modes (.horizontalSlide, .pageCurl, .fastFade),
//    persistence, RTL before/after mapping, #131A15 dark curl backface, and
//    Reduce Motion -> Fast Fade override.
// 2. Ceremonial p1-2 detection & width-aware 15-line metrics + AAT gold
//    rosette formatting (bare Arabic-Indic digits, multi-ayah lines, GeezaPro).
// 3. Sleep Athkar P0 regression: Sleep Athkar NEVER contains Waking Athkar
//    even if a contaminated CoreAPI returns cat-1 waking records first, plus
//    Athkar Hub badge policy (hide 0%, checkmark ONLY at 100%) and Uthmani
//    Quranic formatting (no raw "(190)", no auto-advance, 450ms lockout).
// 4. Juz spine active sync (Al-Fatihah -> Juz 1 regardless of saved currentPage,
//    scrolling to Al-Kahf -> Juz 15, An-Nas -> Juz 30) + Juz-only scrubber haptics.
// ============================================================================

import CoreGraphics
import Foundation
import SwiftUI
import XCTest
@testable import SadaqaJaria

private final class ContaminatedSleepCoreAPI: CoreAPI, @unchecked Sendable {
    private let base = MockCoreAPI()

    func computePrayerTimes(year: Int32, month: UInt32, day: UInt32, config: CorePrayerConfig) throws -> CoreDayPrayerTimes {
        try base.computePrayerTimes(year: year, month: month, day: day, config: config)
    }
    func computeQibla(lat: Double, lng: Double) throws -> CoreQiblaResult { try base.computeQibla(lat: lat, lng: lng) }
    func convertToHijri(year: Int32, month: UInt8, day: UInt8, offsetDays: Int8) throws -> CoreHijriDate {
        try base.convertToHijri(year: year, month: month, day: day, offsetDays: offsetDays)
    }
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
    func writeWidgetSnapshotAtomic(path: String, snapshot: CoreWidgetSnapshot) throws {
        try base.writeWidgetSnapshotAtomic(path: path, snapshot: snapshot)
    }

    func listAthkarByCategory(categoryKey: String) throws -> [CoreAthkarItemRecord] {
        guard categoryKey.lowercased() == "sleep" else {
            return try base.listAthkarByCategory(categoryKey: categoryKey)
        }
        // Reproduces P0 bug: cat-1 Waking Athkar returned FIRST ahead of cat-29 Sleep Athkar.
        return [
            CoreAthkarItemRecord(
                itemId: "cat-1-1", categoryId: "cat-1",
                categoryNameAr: "أَذْكَارُ الِاسْتِيقَاظِ مِنَ النَّوْمِ",
                groupId: "sleep_waking", sortOrder: 0,
                textAr: "الحَمْدُ لِلَّهِ الذِي أَحْيَانَا بَعْدَمَا أَمَاتَنَا، وَإِلَيْهِ النُّشُّورُ",
                countTarget: 1, sourceAr: "البخاري", fadlAr: nil
            ),
            CoreAthkarItemRecord(
                itemId: "cat-1-4", categoryId: "cat-1",
                categoryNameAr: "أَذْكَارُ الِاسْتِيقَاظِ مِنَ النَّوْمِ",
                groupId: "sleep_waking", sortOrder: 3,
                textAr: "{إِنَّ فِي خَلْقِ السَّمَاوَاتِ وَالْأَرْضِ وَاخْتِلَافِ اللَّيْلِ وَالنَّهَارِ لَآيَاتٍ لِأُولِي الْأَلْبَابِ (190)}",
                countTarget: 1, sourceAr: "البخاري", fadlAr: nil
            ),
            CoreAthkarItemRecord(
                itemId: "cat-29-2", categoryId: "cat-29",
                categoryNameAr: "أَذْكَارُ النَّوْمِ",
                groupId: "sleep_waking", sortOrder: 1,
                textAr: "أَعُوذُ بِاللَّهِ مِنَ الشَّيْطَانِ الرَّجِيمِ\r\n{اللّهُ لاَ إِلَـهَ إِلاَّ هُوَ الْحَيُّ الْقَيُّومُ لاَ تَأْخُذُهُ سِنَةٌ وَلاَ نَوْمٌ}",
                countTarget: 1, sourceAr: "البخاري", fadlAr: nil
            ),
            CoreAthkarItemRecord(
                itemId: "cat-29-7", categoryId: "cat-29",
                categoryNameAr: "أَذْكَارُ النَّوْمِ",
                groupId: "sleep_waking", sortOrder: 6,
                textAr: "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا",
                countTarget: 1, sourceAr: "البخاري", fadlAr: nil
            ),
            CoreAthkarItemRecord(
                itemId: "cat-31-1", categoryId: "cat-31",
                categoryNameAr: "دُعَاءُ الفَزَعِ فِي النَّوْمِ",
                groupId: "sleep_waking", sortOrder: 0,
                textAr: "أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ غَضَبِهِ",
                countTarget: 1, sourceAr: "أبو داود", fadlAr: nil
            )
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

        // Reduce Motion ALWAYS maps to Fast Fade regardless of user preference
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .horizontalSlide, isReduceMotionEnabled: true), .fastFade)
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .pageCurl, isReduceMotionEnabled: true), .fastFade)
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .fastFade, isReduceMotionEnabled: true), .fastFade)

        // When Reduce Motion is off, user choice is preserved verbatim
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .horizontalSlide, isReduceMotionEnabled: false), .horizontalSlide)
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .pageCurl, isReduceMotionEnabled: false), .pageCurl)
        XCTAssertEqual(V2MushafPageTurnMode.effectiveMode(preferred: .fastFade, isReduceMotionEnabled: false), .fastFade)

        // RTL data source mapping: before (left) advances N -> N+1, after (right) retreats N -> N-1
        XCTAssertEqual(V2MushafPageTurnMode.rtlBeforePage(from: 1), 2)
        XCTAssertNil(V2MushafPageTurnMode.rtlAfterPage(from: 1))
        XCTAssertEqual(V2MushafPageTurnMode.rtlBeforePage(from: 42), 43)
        XCTAssertEqual(V2MushafPageTurnMode.rtlAfterPage(from: 42), 41)
        XCTAssertNil(V2MushafPageTurnMode.rtlBeforePage(from: 604))
        XCTAssertEqual(V2MushafPageTurnMode.rtlAfterPage(from: 604), 603)

        // Persistence round-trip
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

        // Width-aware 15-line font sizing adapts across iPhone SE (375pt), Pro (393pt), Pro Max (430pt)
        let seFont = V2MushafLayoutMetrics.fittedFontSize(containerSize: CGSize(width: 375, height: 667), isCeremonial: false)
        let proFont = V2MushafLayoutMetrics.fittedFontSize(containerSize: CGSize(width: 393, height: 852), isCeremonial: false)
        let maxFont = V2MushafLayoutMetrics.fittedFontSize(containerSize: CGSize(width: 430, height: 932), isCeremonial: false)
        XCTAssertLessThanOrEqual(seFont, proFont)
        XCTAssertLessThanOrEqual(proFont, maxFont)
        XCTAssertGreaterThanOrEqual(seFont, 15.0)
        XCTAssertLessThanOrEqual(maxFont, 24.5)

        // Rosette formatting wraps bare Arabic-Indic digits from content.db into U+06DD clusters
        XCTAssertEqual(V2MushafTypography.ayahRosetteHex, "#D4B56A")
        XCTAssertEqual(V2MushafTypography.rosettePostScriptName, "GeezaPro")

        let bareSingle = V2MushafTypography.formatOrnamentalLine("بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ١")
        XCTAssertEqual(bareSingle, "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ \u{06DD}١")

        let bareMulti = V2MushafTypography.formatOrnamentalLine("ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ٣ مَـٰلِكِ يَوْمِ ٱلدِّينِ ٤")
        XCTAssertEqual(bareMulti, "ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ \u{06DD}٣ مَـٰلِكِ يَوْمِ ٱلدِّينِ \u{06DD}٤")

        let bareTwoDigit = V2MushafTypography.formatOrnamentalLine("بِمَا كَانُوا۟ يَكْذِبُونَ ١٠ وَإِذَا قِيلَ")
        XCTAssertEqual(bareTwoDigit, "بِمَا كَانُوا۟ يَكْذِبُونَ \u{06DD}١٠ وَإِذَا قِيلَ")

        // Idempotent when already formatted with U+06DD
        XCTAssertEqual(V2MushafTypography.formatOrnamentalLine(bareSingle), bareSingle)

        // Attributed string contains the rosette cluster styled in gold
        let attr = V2MushafTypography.attributedAyahText(bareMulti, fontSize: 20, inkColor: .white)
        let plain = String(attr.characters)
        XCTAssertTrue(plain.contains("\u{06DD}٣"))
        XCTAssertTrue(plain.contains("\u{06DD}٤"))
    }

    // MARK: - 3. Sleep Athkar Excludes Waking Athkar + Hub Policy + Quranic Formatter

    @MainActor
    func testSleepAthkarStrictlyExcludesWakingAthkar() throws {
        let suite = "app.sadaqa.tests.wave22.sleep.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let vm = V2AthkarViewModel(core: ContaminatedSleepCoreAPI(), defaults: defaults)
        let sleepItems = vm.items(for: .sleep)

        XCTAssertFalse(sleepItems.isEmpty, "Sleep Athkar must load canonical bedtime items")
        for item in sleepItems {
            XCTAssertNotEqual(item.categoryId, "cat-1", "Sleep Athkar must NEVER include Waking cat-1")
            XCTAssertNotEqual(item.categoryId, "cat-31", "Sleep Athkar must exclude panic/nightmare cat-31")
            XCTAssertFalse(V2AthkarCategoryFilter.isWakingAthkar(item), "Waking dhikr leaked into Sleep Athkar: \(item.titleAr)")
            XCTAssertFalse(item.textAr.contains("أَحْيَانَا"), "Waking supplication leaked into Sleep Athkar")
        }
        XCTAssertEqual(sleepItems.first?.id, "cat-29-2")
    }

    @MainActor
    func testAthkarHubBadgePolicyQuranicTypographyNoAutoAdvanceAnd450msLockout() throws {
        // Hub badge policy: hide "0%" on unstarted cards; checkmark strictly at 100%
        XCTAssertEqual(V2L10n.text(.dailyAthkarTitle, language: .arabic), "الأذكار اليومية")
        XCTAssertFalse(V2AthkarHubBadgePolicy.shouldShowProgressBadge(progress: 0.0))
        XCTAssertTrue(V2AthkarHubBadgePolicy.shouldShowProgressBadge(progress: 0.25))
        XCTAssertFalse(V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: 0.0, itemCount: 10))
        XCTAssertFalse(V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: 0.99, itemCount: 10))
        XCTAssertFalse(V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: 1.0, itemCount: 0))
        XCTAssertTrue(V2AthkarHubBadgePolicy.shouldShowCompletionCheckmark(progress: 1.0, itemCount: 10))

        // Long Quranic passage formatting: ornate parentheses, zero raw "(190)" ASCII parentheses
        let alImran = "{إِنَّ فِي خَلْقِ السَّمَاوَاتِ وَالْأَرْضِ وَاخْتِلَافِ اللَّيْلِ وَالنَّهَارِ لَآيَاتٍ لِأُولِي الْأَلْبَابِ (190) الَّذِينَ يَذْكُرُونَ اللَّهَ (191)}"
        XCTAssertTrue(V2AthkarQuranFormatter.isLongQuranicText(alImran))
        let formattedImran = V2AthkarQuranFormatter.formattedPlainText(alImran)
        XCTAssertTrue(formattedImran.contains("﴿"))
        XCTAssertTrue(formattedImran.contains("﴾"))
        XCTAssertFalse(formattedImran.contains("(190)"))
        XCTAssertFalse(formattedImran.contains("(191)"))
        XCTAssertTrue(formattedImran.contains("\u{06DD}١٩٠"))
        XCTAssertTrue(formattedImran.contains("\u{06DD}١٩١"))

        let kursi = "أَعُوذُ بِاللَّهِ مِنَ الشَّيْطَانِ الرَّجِيمِ\r\n{اللّهُ لاَ إِلَـهَ إِلاَّ هُوَ الْحَيُّ الْقَيُّومُ لاَ تَأْخُذُهُ سِنَةٌ وَلاَ نَوْمٌ}"
        XCTAssertTrue(V2AthkarQuranFormatter.isLongQuranicText(kursi))
        XCTAssertFalse(V2AthkarQuranFormatter.isLongQuranicText("بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا"))

        // Wave 2.3A: Unified auto-advance across ALL cards (including long Quranic passages)
        // plus 350-450ms completion beat & Peak-End summary without premature nil-session flash.
        XCTAssertGreaterThanOrEqual(V2AthkarViewModel.completionBeatDuration, 0.35)
        XCTAssertLessThanOrEqual(V2AthkarViewModel.completionBeatDuration, 0.45)

        let suite = "app.sadaqa.tests.wave23a.unifiedAutoAdvance.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let vm = V2AthkarViewModel(core: ContaminatedSleepCoreAPI(), defaults: defaults)
        vm.startCollection(.sleep)
        XCTAssertEqual(vm.currentIndex, 0) // cat-29-2 Ayat Al-Kursi (long Quranic, target = 1)
        XCTAssertFalse(vm.isPresentingCompletionSummary)

        // Immediate mode: completing Quranic card auto-advances directly to index 1
        let immediateEvent = vm.tapCurrentItem()
        XCTAssertEqual(immediateEvent, .itemCompleted)
        XCTAssertEqual(vm.currentIndex, 1, "Wave 2.3A unified auto-advance must advance on Quranic cards")
        XCTAssertNotNil(vm.activeSession)

        // Reset and test deferred checkmark bounce beat + Peak-End completion without nil-session flash
        vm.resetActiveSession()
        XCTAssertEqual(vm.currentIndex, 0)
        XCTAssertFalse(vm.isPresentingCompletionSummary)
        XCTAssertNil(vm.completionSummary)

        let deferredFirst = vm.tapCurrentItem(deferAutoAdvance: true)
        XCTAssertEqual(deferredFirst, .itemCompleted)
        XCTAssertEqual(vm.pendingAutoAdvanceItemId, "cat-29-2")
        XCTAssertEqual(vm.currentIndex, 0, "Deferred beat holds index until 400ms checkmark bounce completes")
        XCTAssertTrue(vm.commitPendingAutoAdvance())
        XCTAssertEqual(vm.currentIndex, 1, "Committing beat advances RTL to next card even for Quranic cards")
        XCTAssertNil(vm.pendingAutoAdvanceItemId)

        // Final card completion enters Peak-End completion view while keeping activeSession non-nil
        let deferredFinal = vm.tapCurrentItem(deferAutoAdvance: true)
        XCTAssertEqual(deferredFinal, .collectionCompleted)
        XCTAssertTrue(vm.pendingCompletionSummary)
        XCTAssertNotNil(vm.activeSession, "activeSession must NEVER become nil prematurely before dismiss")
        XCTAssertFalse(vm.isPresentingCompletionSummary)

        XCTAssertTrue(vm.commitPendingAutoAdvance())
        XCTAssertTrue(vm.isPresentingCompletionSummary)
        XCTAssertNotNil(vm.activeSession, "Peak-End summary keeps activeSession non-nil until user taps Done")
        XCTAssertEqual(vm.completionSummary?.completedItemsCount, 2)
        XCTAssertEqual(vm.completionSummary?.totalRecitationsCount, 2)

        // 450ms post-completion touch lockout blocks accidental taps immediately after completion
        var guardState = V2TapDebounceGuard()
        XCTAssertEqual(guardState.postCompletionLockout, 0.45, accuracy: 0.001)
        XCTAssertTrue(guardState.shouldAcceptTap(at: 10.000, isAppActive: true))
        guardState.recordCompletion(at: 10.000)
        XCTAssertFalse(guardState.shouldAcceptTap(at: 10.100, isAppActive: true))
        XCTAssertFalse(guardState.shouldAcceptTap(at: 10.449, isAppActive: true))
        XCTAssertTrue(guardState.shouldAcceptTap(at: 10.450, isAppActive: true))
    }

    // MARK: - 5. Wave 2.3A Adaptive Layout (>=840pt 2-Page Spread), Contrast & Micro-Craft

    @MainActor
    func testWave23AAdaptiveLayoutModeMushafContrastAndConcentricRadii() {
        // Adaptive layout thresholds: compact vs regular (<840 centered 680pt) vs regular (>=840 2-page spread)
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
        XCTAssertEqual(
            V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .regular, containerWidth: 768),
            .singleCentered(maxWidth: 680)
        )
        XCTAssertEqual(
            V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .regular, containerWidth: 839.5),
            .singleCentered(maxWidth: 680)
        )
        XCTAssertEqual(V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .regular, containerWidth: 840), .twoPageSpread)
        XCTAssertEqual(V2AdaptiveLayout.mushafSpreadMode(horizontalSizeClass: .regular, containerWidth: 1194), .twoPageSpread)

        // RTL 2-page Madina spread pairing (odd page on right, even page on left)
        let pair1 = V2AdaptiveLayout.spreadPagePair(for: 1)
        XCTAssertEqual(pair1.rightPage, 1)
        XCTAssertEqual(pair1.leftPage, 2)
        let pair2 = V2AdaptiveLayout.spreadPagePair(for: 2)
        XCTAssertEqual(pair2.rightPage, 1)
        XCTAssertEqual(pair2.leftPage, 2)
        let pair604 = V2AdaptiveLayout.spreadPagePair(for: 604)
        XCTAssertEqual(pair604.rightPage, 603)
        XCTAssertEqual(pair604.leftPage, 604)

        // Light (#F7F4EC) WCAG contrast: Dark Antique Gold rosette #85651E (>=4.8:1), Quran ink #1E1A14
        // Dark (#0C1813) warm off-white Quran ink #F2EFE9
        XCTAssertEqual(AtharTheme.light.mushafInkHex, "#1E1A14")
        XCTAssertEqual(AtharTheme.light.mushafRosetteHex, "#85651E")
        XCTAssertEqual(AtharTheme.dark.mushafInkHex, "#F2EFE9")
        XCTAssertEqual(AtharTheme.dark.mushafRosetteHex, "#D4B56A")
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.light.mushafRosetteHex, backgroundHex: AtharTheme.Hex.lightCanvas),
            4.8
        )
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.light.mushafInkHex, backgroundHex: AtharTheme.Hex.lightCanvas),
            15.0
        )
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.dark.mushafInkHex, backgroundHex: AtharTheme.Hex.darkCanvas),
            14.0
        )
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.Hex.darkSecondaryInk, backgroundHex: AtharTheme.Hex.darkSurface),
            4.5
        )
        XCTAssertGreaterThanOrEqual(
            AtharTheme.contrastRatio(foregroundHex: AtharTheme.Hex.lightSecondaryInk, backgroundHex: AtharTheme.Hex.lightCanvas),
            4.5
        )

        // Full-bleed 10-12pt horizontal margins & larger width-fitted scale vs legacy boxed scale
        XCTAssertEqual(V2MushafLayoutMetrics.horizontalSafeMargin(forWidth: 375), 10)
        XCTAssertEqual(V2MushafLayoutMetrics.horizontalSafeMargin(forWidth: 393), 12)
        let proSize = CGSize(width: 393, height: 852)
        XCTAssertGreaterThan(
            V2MushafPageCanvas.fullBleedFontSize(containerSize: proSize, isCeremonial: false),
            V2MushafLayoutMetrics.fittedFontSize(containerSize: proSize, isCeremonial: false)
        )

        // Concentric corner radii helper: inner = max(8, outer - padding)
        XCTAssertEqual(AtharTheme.concentricInnerRadius(outer: 24, padding: 12), 12)
        XCTAssertEqual(AtharTheme.concentricInnerRadius(outer: 20, padding: 5), 15)
        XCTAssertEqual(AtharTheme.concentricInnerRadius(outer: 18, padding: 14), 8)
        XCTAssertEqual(AtharTheme.concentricInnerRadius(outer: 16, padding: 14), 8)

        // Ramadan countdown Arabic comma spacing (flush comma + single trailing space)
        let beforeRamadan = V2RamadanCountdown(isRamadanNow: false, daysRemaining: 75, monthsRemaining: 2, remainingDaysAfterMonths: 15, progressFraction: 0.78)
        let arBadge = V2TodayBentoView.formattedRamadanBadge(
            beforeRamadan,
            isArabic: true,
            ramadanMubarakText: "رمضان مبارك",
            monthsUnit: "شهر",
            daysUnit: "يوم",
            useArabicIndic: false
        )
        XCTAssertEqual(arBadge, "2 شهر، 15 يوم")
        XCTAssertFalse(arBadge.contains(" ،"))
        let enBadge = V2TodayBentoView.formattedRamadanBadge(
            beforeRamadan,
            isArabic: false,
            ramadanMubarakText: "Ramadan Mubarak",
            monthsUnit: "mo",
            daysUnit: "d",
            useArabicIndic: false
        )
        XCTAssertEqual(enBadge, "2 mo, 15 d")
    }

    // MARK: - 4. Juz Spine Active Sync & Scrubber Juz-Only Haptics

    @MainActor
    func testJuzSpineActiveSyncAndScrubberJuzOnlyHaptics() {
        // At top of Mushaf Hub (Al-Fatihah visible), active Juz MUST be 1 (never stuck on 4/5)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [1, 2, 3]), 1)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: []), 1)

        // Scrolling down to Al-Imran (Surah 3, p. 50 -> Juz 3), An-Nisa (4, p. 76 -> Juz 4), Al-Kahf (18, p. 293 -> Juz 15)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [3, 4, 5]), 3)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [4, 5, 6]), 4)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [18, 19, 20]), 15)
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [112, 113, 114]), 30)

        // Filtered Surah search syncs Juz directly to matched Surah
        let kahfOnly = V2MushafCatalog.surahs.filter { $0.number == 18 }
        XCTAssertEqual(V2MushafHubJuzSync.activeJuz(visibleSurahNumbers: [1], filteredSurahs: kahfOnly), 15)

        // Arabic Juz header label exists in V2L10n
        XCTAssertEqual(V2L10n.text(.mushafJuzLabel, language: .arabic), "الجزء")

        // Hizb & Quarter metadata for Top HUD
        let p1Meta = V2MushafCatalog.hizbAndQuarter(forPage: 1)
        XCTAssertEqual(p1Meta.juz, 1)
        XCTAssertEqual(p1Meta.hizb, 1)
        XCTAssertEqual(p1Meta.quarter, 1)

        let p604Meta = V2MushafCatalog.hizbAndQuarter(forPage: 604)
        XCTAssertEqual(p604Meta.juz, 30)
        XCTAssertEqual(p604Meta.hizb, 60)
        XCTAssertEqual(p604Meta.quarter, 4)

        // Scrubber selection haptics fire ONLY on Juz crossings (never within same Juz)
        XCTAssertFalse(V2MushafScrubberMath.shouldFireJuzSelectionHaptic(previousPage: 1, newPage: 2))
        XCTAssertFalse(V2MushafScrubberMath.shouldFireJuzSelectionHaptic(previousPage: 20, newPage: 21))
        XCTAssertTrue(V2MushafScrubberMath.shouldFireJuzSelectionHaptic(previousPage: 21, newPage: 22))
        XCTAssertTrue(V2MushafScrubberMath.shouldFireJuzSelectionHaptic(previousPage: 22, newPage: 21))
    }

    // MARK: - 6. Wave 2.4A CoreText Uniform-Page Typesetter, Ruler Undo-Jump & Athkar RTL Transitions

    func testWave24ACoreTextUniformPageTypesetter() {
        let lines: [V2MushafLine] = [
            V2MushafLine(lineNumber: 1, kind: .surahHeader, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: "", surahTitleAr: "سورة البقرة"),
            V2MushafLine(lineNumber: 2, kind: .bismillah, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ"),
            V2MushafLine(lineNumber: 3, kind: .ayahLine, ayahNumbers: [1], codeV1Glyphs: "", textQPCHafs: "ذَٰلِكَ ٱلْكِتَٰبُ لَا رَيْبَ فِيهِ هُدًى لِّلْمُتَّقِينَ ٱلَّذِينَ يُؤْمِنُونَ بِٱلْغَيْبِ وَيُقِيمُونَ ٱلصَّلَوٰةَ ٢"),
            V2MushafLine(lineNumber: 4, kind: .ayahLine, ayahNumbers: [2], codeV1Glyphs: "", textQPCHafs: "وَمِمَّا رَزَقْنَٰهُمْ يُنفِقُونَ وَٱلَّذِينَ يُؤْمِنُونَ بِمَا أُنزِلَ إِلَيْكَ وَمَا أُنزِلَ مِن قَبْلِكَ ٣"),
            V2MushafLine(lineNumber: 5, kind: .ayahLine, ayahNumbers: [3], codeV1Glyphs: "", textQPCHafs: "وَبِٱلْـَٔاخِرَةِ هُمْ يُوقِنُونَ ٤".replacingOccurrences(of: "\u{0640}", with: ""))
        ]
        let pageData = V2MushafPageData(
            pageNumber: 3,
            juz: 1,
            hizb: 1,
            surahNumber: 2,
            surahNameAr: "سورة البقرة",
            surahNameEn: "Al-Baqara",
            lines: lines,
            ayahs: []
        )

        let typesetter = MushafTypesetter(cacheLimit: 16)
        let targetWidth: CGFloat = 369
        let slotHeight: CGFloat = 46
        let firstPass = typesetter.typesetPage(
            pageData,
            targetWidth: targetWidth,
            slotHeight: slotHeight,
            inkHex: AtharTheme.dark.mushafInkHex,
            rosetteHex: AtharTheme.dark.mushafRosetteHex
        )

        // Uniform 0.5pt-snapped font size clamped by vertical slotHeight * 0.62
        XCTAssertEqual((firstPass.uniformFontSize * 2.0).rounded(), firstPass.uniformFontSize * 2.0, accuracy: 0.001)
        XCTAssertLessThanOrEqual(firstPass.uniformFontSize, MushafTypesetter.snapHalfPoint(slotHeight * 0.62))
        XCTAssertGreaterThanOrEqual(firstPass.uniformFontSize, MushafTypesetter.minFontSize)

        // Every body line shares the exact ONE uniform font size, has zero width overflow, and zero U+0640 kashida
        XCTAssertEqual(firstPass.lines.count, 3)
        for (_, line) in firstPass.lines {
            XCTAssertEqual(line.fontSize, firstPass.uniformFontSize, accuracy: 0.001)
            XCTAssertLessThanOrEqual(line.renderedWidth, targetWidth + 0.5)
            XCTAssertFalse(line.plainText.contains("\u{0640}"), "Synthetic U+0640 kashida is strictly forbidden")
        }

        // Short line (<0.72 fill ratio) remains optically centered (not justified)
        if let shortLine = firstPass.lines[5], shortLine.fillRatio < MushafTypesetter.shortLineFillThreshold {
            XCTAssertTrue(shortLine.isCentered)
            XCTAssertFalse(shortLine.isJustified)
        }

        // NSCache hit returns the identical cached MushafTypesetPage instance
        let cachedPass = typesetter.typesetPage(
            pageData,
            targetWidth: targetWidth,
            slotHeight: slotHeight,
            inkHex: AtharTheme.dark.mushafInkHex,
            rosetteHex: AtharTheme.dark.mushafRosetteHex
        )
        XCTAssertTrue(firstPass === cachedPass)

        // Ceremonial page 1 keeps all body lines optically centered
        let ceremonialData = V2MushafPageData(
            pageNumber: 1,
            juz: 1,
            hizb: 1,
            surahNumber: 1,
            surahNameAr: "سورة الفاتحة",
            surahNameEn: "Al-Fatihah",
            lines: [
                V2MushafLine(lineNumber: 3, kind: .ayahLine, ayahNumbers: [1], codeV1Glyphs: "", textQPCHafs: "ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ ٢")
            ],
            ayahs: []
        )
        let ceremonialPass = typesetter.typesetPage(
            ceremonialData,
            targetWidth: 330,
            slotHeight: 44,
            inkHex: AtharTheme.light.mushafInkHex,
            rosetteHex: AtharTheme.light.mushafRosetteHex
        )
        XCTAssertTrue(ceremonialPass.isCeremonial)
        XCTAssertEqual(ceremonialPass.lines[3]?.isCentered, true)
        XCTAssertEqual(ceremonialPass.lines[3]?.isJustified, false)
    }

    @MainActor
    func testWave24ARulerScrubberUndoJumpAndDualGearHaptics() {
        // RTL Ruler Scrubber: Page 1 far RIGHT (> centerX), Page 604 far LEFT (< centerX), 7pt/page pitch
        XCTAssertEqual(V2MushafScrubberMath.rulerPitchPointsPerPage, 7.0, accuracy: 0.001)
        let centerX: CGFloat = 180
        XCTAssertGreaterThan(V2MushafScrubberMath.rulerTickX(forPage: 1, centerPage: 10, centerX: centerX), centerX)
        XCTAssertLessThan(V2MushafScrubberMath.rulerTickX(forPage: 604, centerPage: 10, centerX: centerX), centerX)
        XCTAssertEqual(V2MushafScrubberMath.rulerTickX(forPage: 10, centerPage: 10, centerX: centerX), centerX, accuracy: 0.001)
        XCTAssertEqual(V2MushafScrubberMath.rulerTickX(forPage: 11, centerPage: 10, centerX: centerX), centerX - 7.0, accuracy: 0.001)

        // Dual-gear haptics: 0.35 on page tick, 0.85 on Juz tick, .none when unchanged
        XCTAssertEqual(V2MushafScrubberMath.rulerHapticGear(previousPage: 5, newPage: 5), .none)
        XCTAssertEqual(V2MushafScrubberMath.rulerHapticGear(previousPage: 1, newPage: 2), .pageTick(intensity: 0.35))
        XCTAssertEqual(V2MushafScrubberMath.rulerHapticGear(previousPage: 21, newPage: 22), .juzTick(intensity: 0.85))

        // Undo-jump anchor records & restores previous page when jumping >2 pages
        let vm = V2MushafViewModel(core: MockCoreAPI(), initialPage: 10)
        XCTAssertNil(vm.undoJumpAnchorPage)

        // Small adjacent turns (<=2 pages) do NOT trigger undo-jump anchor
        vm.goToPage(11)
        XCTAssertNil(vm.undoJumpAnchorPage)
        vm.goToPage(13)
        XCTAssertNil(vm.undoJumpAnchorPage)

        // Scrubbing/jumping >2 pages records reading anchor (13) and 1-tap undoJump() restores it
        vm.goToPage(293)
        XCTAssertEqual(vm.currentPage, 293)
        XCTAssertEqual(vm.undoJumpAnchorPage, 13)

        XCTAssertTrue(vm.undoJump())
        XCTAssertEqual(vm.currentPage, 13)
        XCTAssertNil(vm.undoJumpAnchorPage)
        XCTAssertFalse(vm.undoJump())
    }

    func testWave24AAthkarRTLTransitionDirectionMapping() {
        // Arabic RTL: Next slides in from physical LEFT (.trailing in RTL), Previous from physical RIGHT (.leading in RTL)
        XCTAssertEqual(
            V2AthkarRTLTransitionPolicy.pushEdge(for: .next, layoutDirection: .rightToLeft),
            .trailing
        )
        XCTAssertEqual(
            V2AthkarRTLTransitionPolicy.pushEdge(for: .previous, layoutDirection: .rightToLeft),
            .leading
        )

        // LTR: Next slides in from physical RIGHT (.trailing in LTR), Previous from physical LEFT (.leading in LTR)
        XCTAssertEqual(
            V2AthkarRTLTransitionPolicy.pushEdge(for: .next, layoutDirection: .leftToRight),
            .trailing
        )
        XCTAssertEqual(
            V2AthkarRTLTransitionPolicy.pushEdge(for: .previous, layoutDirection: .leftToRight),
            .leading
        )
    }
}
