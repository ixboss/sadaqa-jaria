// ============================================================================
// V2Wave22TodayPolishTests.swift — Permanent @MainActor XCTest Regressions.
// Wave 2.2B: last-third-of-night math, post-Salah window gating & Athkar morph,
// Thursday->Friday Al-Kahf trigger, circadian night tokens, Arabic location hygiene.
// Wave 2.5B: offline Haversine GPS city (Zagazig), docked Salah check-in, Kaaba needle tip.
// ============================================================================

import CoreLocation
import Foundation
import SwiftUI
import XCTest
@testable import SadaqaJaria

@MainActor
final class V2Wave22TodayPolishTests: XCTestCase {

    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suite = "app.sadaqa.v2.wave22b.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sadaqa-wave22b-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - 1. Last Third of the Night Offline Math

    func testLastThirdOfNightOfflineMath() throws {
        // Pure formula: (Fajr - Maghrib) * 2/3 + Maghrib
        let hourMs: Int64 = 3_600_000
        let maghrib9h: Int64 = 1_773_590_400_000 // arbitrary epoch
        let fajr9h = maghrib9h + 9 * hourMs
        XCTAssertEqual(
            V2NightPrayerMath.lastThirdOfNightMs(maghribMs: maghrib9h, nextFajrMs: fajr9h),
            maghrib9h + 6 * hourMs
        )
        XCTAssertEqual(
            V2NightPrayerMath.midnightMs(maghribMs: maghrib9h, nextFajrMs: fajr9h),
            maghrib9h + (9 * hourMs) / 2
        )

        // 10.5-hour winter night -> 7.0h after Maghrib
        let fajr105h = maghrib9h + (10 * hourMs + hourMs / 2)
        XCTAssertEqual(
            V2NightPrayerMath.lastThirdOfNightMs(maghribMs: maghrib9h, nextFajrMs: fajr105h),
            maghrib9h + 7 * hourMs
        )

        // Defensive clamp when nextFajr <= maghrib
        XCTAssertEqual(
            V2NightPrayerMath.lastThirdOfNightMs(maghribMs: maghrib9h, nextFajrMs: maghrib9h - 1000),
            maghrib9h
        )

        // End-to-end TodayViewModel verification post-Isha & pre-Fajr
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let day1 = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)
        let day2 = try core.computePrayerTimes(year: 2026, month: 3, day: 16, config: .cairoDefault)

        let postIsha = Date(timeIntervalSince1970: TimeInterval(day1.isha) / 1000.0 + 45 * 60)
        let vm = V2TodayViewModel(core: core, defaults: defaults, publisher: publisher, now: postIsha)

        let expectedPostIshaLastThird = V2NightPrayerMath.lastThirdOfNightMs(
            maghribMs: day1.maghrib,
            nextFajrMs: day2.fajr
        )
        XCTAssertTrue(vm.isPostIsha)
        XCTAssertEqual(vm.lastThirdOfNightMs, expectedPostIshaLastThird)
        XCTAssertGreaterThan(vm.lastThirdOfNightMs, vm.midnightTimestampMs)
        XCTAssertLessThan(vm.lastThirdOfNightMs, day2.fajr)

        // Pre-Fajr (e.g. 2h before day2 Fajr): uses day1 Maghrib -> day2 Fajr
        let preFajr = Date(timeIntervalSince1970: TimeInterval(day2.fajr) / 1000.0 - 2 * 3600)
        vm.refresh(now: preFajr)
        XCTAssertEqual(vm.lastThirdOfNightMs, expectedPostIshaLastThird)
        XCTAssertTrue(vm.isNightWindow)
    }

    // MARK: - 2. Post-Salah Active-Window Gating & Post-Prayer Athkar Morph

    func testPostSalahWindowGatingAndPostPrayerAthkarMorph() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let times = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)

        // 15 minutes after Maghrib (still before Isha) -> active Maghrib prompt
        let afterMaghrib15m = Date(timeIntervalSince1970: TimeInterval(times.maghrib) / 1000.0 + 15 * 60)
        let vm = V2TodayViewModel(
            core: core, defaults: defaults, publisher: publisher,
            checkInExpiryMinutes: 90, now: afterMaghrib15m
        )
        guard case .prompt(let maghribPrompt) = vm.heroSalahCheckInState else {
            return XCTFail("Expected active Maghrib check-in prompt inside Maghrib window")
        }
        XCTAssertEqual(maghribPrompt.prayer, .maghrib)

        // Tap "صليت" (.prayed) -> smoothly morphs into inline Post-Prayer Athkar chip for Maghrib
        vm.logSalahCheckIn(.prayed, now: afterMaghrib15m)
        XCTAssertNil(vm.activeSalahCheckIn)
        guard case .postPrayerAthkar(let morphedPrayer, let expiresAtMs) = vm.heroSalahCheckInState else {
            return XCTFail("Expected inline morph to .postPrayerAthkar after tapping Prayed")
        }
        XCTAssertEqual(morphedPrayer, .maghrib)
        XCTAssertLessThanOrEqual(expiresAtMs, times.isha)

        // Once Isha starts -> NEVER show stale "صليت المغرب ✓"; shifts strictly to Isha window
        let afterIsha10m = Date(timeIntervalSince1970: TimeInterval(times.isha) / 1000.0 + 10 * 60)
        vm.refresh(now: afterIsha10m)
        guard case .prompt(let ishaPrompt) = vm.heroSalahCheckInState else {
            return XCTFail("Expected Isha check-in prompt after Isha begins, never stale Maghrib")
        }
        XCTAssertEqual(ishaPrompt.prayer, .isha)

        // Tap "صليت" for Isha -> morphs into Post-Prayer Athkar for Isha within Isha window
        vm.logSalahCheckIn(.prayed, now: afterIsha10m)
        guard case .postPrayerAthkar(let ishaMorphed, _) = vm.heroSalahCheckInState else {
            return XCTFail("Expected Isha Post-Prayer Athkar morph")
        }
        XCTAssertEqual(ishaMorphed, .isha)

        // Past Isha check-in window (95m after Isha) -> strictly .hidden
        let afterIsha95m = Date(timeIntervalSince1970: TimeInterval(times.isha) / 1000.0 + 95 * 60)
        vm.refresh(now: afterIsha95m)
        XCTAssertEqual(vm.heroSalahCheckInState, .hidden)

        // Non-prayed check-in (.late) does NOT morph to Post-Prayer Athkar
        let afterDhuhr10m = Date(timeIntervalSince1970: TimeInterval(times.dhuhr) / 1000.0 + 10 * 60)
        vm.refresh(now: afterDhuhr10m)
        vm.logSalahCheckIn(.late, now: afterDhuhr10m)
        XCTAssertEqual(vm.heroSalahCheckInState, .hidden)
    }

    // MARK: - 3. Thursday Maghrib -> Friday Asr Al-Kahf Trigger & Isolated Ephemeral Bookmark

    func testThursdayMaghribToFridayAsrAlKahfTriggerAndEphemeralSunnahBookmark() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let tz = V2OfflineCityCatalog.cairo.timeZone
        // 2026-03-11 = Wednesday, 2026-03-12 = Thursday, 2026-03-13 = Friday, 2026-03-14 = Saturday
        let wedTimes = try core.computePrayerTimes(year: 2026, month: 3, day: 11, config: .cairoDefault)
        let thuTimes = try core.computePrayerTimes(year: 2026, month: 3, day: 12, config: .cairoDefault)
        let friTimes = try core.computePrayerTimes(year: 2026, month: 3, day: 13, config: .cairoDefault)
        let satTimes = try core.computePrayerTimes(year: 2026, month: 3, day: 14, config: .cairoDefault)

        let wedNoon = Date(timeIntervalSince1970: TimeInterval(wedTimes.dhuhr) / 1000.0)
        let thuBeforeMaghrib = Date(timeIntervalSince1970: TimeInterval(thuTimes.maghrib) / 1000.0 - 60)
        let thuAtMaghrib = Date(timeIntervalSince1970: TimeInterval(thuTimes.maghrib) / 1000.0)
        let thuNight = Date(timeIntervalSince1970: TimeInterval(thuTimes.isha) / 1000.0 + 3600)
        let friMorning = Date(timeIntervalSince1970: TimeInterval(friTimes.dhuhr) / 1000.0)
        let friBeforeAsr = Date(timeIntervalSince1970: TimeInterval(friTimes.asr) / 1000.0 - 60)
        let friAtAsr = Date(timeIntervalSince1970: TimeInterval(friTimes.asr) / 1000.0)
        let satMorning = Date(timeIntervalSince1970: TimeInterval(satTimes.dhuhr) / 1000.0)

        XCTAssertFalse(V2JumuahKahfPolicy.isJumuahKahfWindow(now: wedNoon, prayerTimes: wedTimes, timeZone: tz))
        XCTAssertFalse(V2JumuahKahfPolicy.isJumuahKahfWindow(now: thuBeforeMaghrib, prayerTimes: thuTimes, timeZone: tz))
        XCTAssertTrue(V2JumuahKahfPolicy.isJumuahKahfWindow(now: thuAtMaghrib, prayerTimes: thuTimes, timeZone: tz))
        XCTAssertTrue(V2JumuahKahfPolicy.isJumuahKahfWindow(now: thuNight, prayerTimes: thuTimes, timeZone: tz))
        XCTAssertTrue(V2JumuahKahfPolicy.isJumuahKahfWindow(now: friMorning, prayerTimes: friTimes, timeZone: tz))
        XCTAssertTrue(V2JumuahKahfPolicy.isJumuahKahfWindow(now: friBeforeAsr, prayerTimes: friTimes, timeZone: tz))
        XCTAssertFalse(V2JumuahKahfPolicy.isJumuahKahfWindow(now: friAtAsr, prayerTimes: friTimes, timeZone: tz))
        XCTAssertFalse(V2JumuahKahfPolicy.isJumuahKahfWindow(now: satMorning, prayerTimes: satTimes, timeZone: tz))

        // TodayViewModel surfaces Jumu'ah Kahf pill strictly in window
        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let todayVM = V2TodayViewModel(core: core, defaults: defaults, publisher: publisher, now: friMorning)
        XCTAssertTrue(todayVM.isJumuahKahfWindow)
        todayVM.refresh(now: friAtAsr)
        XCTAssertFalse(todayVM.isJumuahKahfWindow)

        // Ephemeral Sunnah bookmark slot preserves primary daily Khatmah page (p. 42)
        try core.saveReadingProgress(
            CoreUserProgress(uuid: "mushaf-wird-progress", page: 42, lineNumber: 1, surah: 2, ayahNumber: nil, updatedAt: 1_773_576_000_000)
        )
        let mushafVM = V2MushafViewModel(
            core: core,
            fontCache: V2QPC1FontCache(urlResolver: { _ in nil })
        )
        XCTAssertEqual(mushafVM.currentPage, 42)
        XCTAssertNil(mushafVM.ephemeralSunnahSession)

        // Open Surah Al-Kahf (p. 293) in isolated ephemeral Sunnah slot
        mushafVM.openEphemeralSunnahReading(page: V2JumuahKahfPolicy.alKahfStartPage)
        XCTAssertEqual(mushafVM.currentPage, 293)
        XCTAssertEqual(mushafVM.ephemeralSunnahSession?.returnWirdPage, 42)
        XCTAssertEqual(mushafVM.ephemeralSunnahSession?.sunnahPage, 293)
        XCTAssertEqual(mushafVM.ephemeralSunnahSession?.isReturnChipDismissed, false)
        XCTAssertEqual(try core.getReadingProgress()?.page, 42, "Opening Al-Kahf must NEVER overwrite primary Khatmah page")

        // Turning pages within Al-Kahf updates ephemeral slot ONLY; primary Khatmah remains p. 42
        mushafVM.advancePage()
        mushafVM.advancePage()
        mushafVM.goToPage(300)
        XCTAssertEqual(mushafVM.currentPage, 300)
        XCTAssertEqual(mushafVM.ephemeralSunnahSession?.sunnahPage, 300)
        XCTAssertEqual(try core.getReadingProgress()?.page, 42, "Paging inside ephemeral Al-Kahf must NEVER overwrite primary Khatmah page")

        // Dismissing return chip hides chip while keeping isolation active
        mushafVM.dismissEphemeralReturnChip()
        XCTAssertEqual(mushafVM.ephemeralSunnahSession?.isReturnChipDismissed, true)
        mushafVM.advancePage()
        XCTAssertEqual(mushafVM.currentPage, 301)
        XCTAssertEqual(try core.getReadingProgress()?.page, 42)

        // Returning to primary Wird restores p. 42 and clears ephemeral session
        mushafVM.returnToPrimaryWird()
        XCTAssertEqual(mushafVM.currentPage, 42)
        XCTAssertNil(mushafVM.ephemeralSunnahSession)
        XCTAssertEqual(try core.getReadingProgress()?.page, 42)
    }

    // MARK: - 4. Circadian Night-Mode Active Surface Switch & Arabic Settings Hygiene

    func testCircadianNightActiveSurfaceTokenSwitchAndArabicSettingsHygiene() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let times = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)

        // Daytime (Dhuhr + 30m) -> bright mint active surface
        let daytime = Date(timeIntervalSince1970: TimeInterval(times.dhuhr) / 1000.0 + 30 * 60)
        let vm = V2TodayViewModel(core: core, defaults: defaults, publisher: publisher, now: daytime)
        XCTAssertFalse(vm.isNightWindow)
        let dayTokens = AtharTheme.activeSurface(for: AtharTheme.dark, isNightWindow: vm.isNightWindow)
        XCTAssertFalse(dayTokens.isNightSoftened)
        XCTAssertEqual(dayTokens.backgroundHex, AtharTheme.Hex.darkActivePrayerHero)
        XCTAssertEqual(dayTokens.foregroundHex, AtharTheme.Hex.darkActivePrayerInk)
        XCTAssertFalse(V2CircadianNightPolicy.isNightWindow(now: daytime, defaults: defaults, fallbackKind: .morning))

        // Nighttime (Isha + 30m) -> calm deep luminous moss/emerald + glowing border + warm cream (>= 7:1)
        let nightAfterIsha = Date(timeIntervalSince1970: TimeInterval(times.isha) / 1000.0 + 30 * 60)
        vm.refresh(now: nightAfterIsha)
        XCTAssertTrue(vm.isNightWindow)
        XCTAssertTrue(V2CircadianNightPolicy.isNightWindow(now: nightAfterIsha, defaults: defaults, fallbackKind: .sleep))

        let nightTokens = AtharTheme.activeSurface(for: AtharTheme.dark, isNightWindow: vm.isNightWindow)
        XCTAssertTrue(nightTokens.isNightSoftened)
        XCTAssertEqual(nightTokens.backgroundHex, AtharTheme.Hex.nightActiveSurface)
        XCTAssertEqual(nightTokens.foregroundHex, AtharTheme.Hex.nightActiveInk)
        XCTAssertEqual(nightTokens.borderHex, AtharTheme.Hex.nightActiveBorder)

        // High-contrast warm cream >= 7:1 WCAG AAA & dramatic night-glare luminance reduction
        let nightContrast = AtharTheme.contrastRatio(
            foregroundHex: nightTokens.foregroundHex,
            backgroundHex: nightTokens.backgroundHex
        )
        XCTAssertGreaterThanOrEqual(nightContrast, 7.0, "Night-softened active surface must preserve >= 7:1 contrast")
        XCTAssertLessThan(
            AtharTheme.relativeLuminance(hex: nightTokens.backgroundHex),
            0.10,
            "Night surface must stay low-luminance to protect dark-adapted eyes"
        )
        XCTAssertGreaterThan(
            AtharTheme.relativeLuminance(hex: dayTokens.backgroundHex),
            0.50
        )

        // Pre-Fajr (30m before Fajr) is also circadian night window
        let preFajr = Date(timeIntervalSince1970: TimeInterval(times.fajr) / 1000.0 - 30 * 60)
        XCTAssertTrue(V2CircadianNightPolicy.isNightWindow(now: preFajr, prayerTimes: times))

        // Arabic Settings Hygiene: localized Arabic location ("القاهرة · مصر"), zero raw English leak
        let cairo = V2OfflineCityCatalog.cairo
        XCTAssertEqual(cairo.localizedLocationTitle(isArabic: true), "القاهرة · مصر")
        XCTAssertFalse(cairo.localizedLocationSubtitle(isArabic: true).contains("Africa/Cairo"))
        XCTAssertFalse(cairo.localizedLocationSubtitle(isArabic: true).contains("Egypt"))
        XCTAssertEqual(V2OfflineCityCatalog.makkah.localizedLocationTitle(isArabic: true), "مكة المكرمة · السعودية")
        XCTAssertEqual(cairo.localizedLocationTitle(isArabic: false), "Cairo · Egypt")
        XCTAssertTrue(cairo.localizedLocationSubtitle(isArabic: false).contains("Africa/Cairo"))
        XCTAssertTrue(V2OfflineCityCatalog.search("مصر").contains(where: { $0.id == "eg-cairo" }))
    }

    // MARK: - 5. Wave 2.4B Asymmetric 6-Prayer Bento Grid (Includes Sunrise / الشروق)

    func testWave24AsymmetricSixPrayerGridIncludesSunriseAndSplitsCleanly() throws {
        let core = MockCoreAPI()
        let (defaults, suite) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let l10n = V2L10n(defaults: defaults)
        l10n.setLanguage(.arabic)
        let publisher = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let times = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)

        // (a) Pre-Fajr: Hero = Fajr, Next Boundary = Sunrise (الشروق), Remaining = 4 prayers
        let preFajr = Date(timeIntervalSince1970: TimeInterval(times.fajr) / 1000.0 - 30 * 60)
        let vm = V2TodayViewModel(core: core, defaults: defaults, publisher: publisher, now: preFajr)
        let preFajrGrid = try XCTUnwrap(vm.asymmetricSixPrayerGrid(l10n: l10n, now: preFajr))
        XCTAssertEqual(preFajrGrid.hero.prayer, .fajr)
        XCTAssertEqual(preFajrGrid.nextBoundary.prayer, .sunrise)
        XCTAssertEqual(preFajrGrid.nextBoundary.label, "الشروق")
        XCTAssertEqual(preFajrGrid.remainingFour.count, 4)
        XCTAssertEqual(Set(preFajrGrid.allSixPrayers), Set(CorePrayerName.allCases))
        XCTAssertTrue(preFajrGrid.allSixPrayers.contains(.sunrise))
        XCTAssertGreaterThan(preFajrGrid.heroProgress, 0.0)
        XCTAssertLessThanOrEqual(preFajrGrid.heroProgress, 1.0)

        // (b) Between Sunrise and Dhuhr: Hero = Dhuhr, Next Boundary = Asr, Sunrise in remaining 4
        let midMorning = Date(timeIntervalSince1970: TimeInterval(times.sunrise) / 1000.0 + 90 * 60)
        vm.refresh(now: midMorning)
        let midMorningGrid = try XCTUnwrap(vm.asymmetricSixPrayerGrid(l10n: l10n, now: midMorning))
        XCTAssertEqual(midMorningGrid.hero.prayer, .dhuhr)
        XCTAssertEqual(midMorningGrid.nextBoundary.prayer, .asr)
        XCTAssertEqual(midMorningGrid.remainingFour.count, 4)
        XCTAssertTrue(midMorningGrid.remainingFour.contains(where: { $0.prayer == .sunrise && $0.label == "الشروق" }))
        XCTAssertEqual(Set(midMorningGrid.allSixPrayers), Set(CorePrayerName.allCases))

        // (c) Post-Isha: Hero = Tomorrow's Fajr, Next Boundary = Sunrise (الشروق)
        let postIsha = Date(timeIntervalSince1970: TimeInterval(times.isha) / 1000.0 + 30 * 60)
        vm.refresh(now: postIsha)
        let postIshaGrid = try XCTUnwrap(vm.asymmetricSixPrayerGrid(l10n: l10n, now: postIsha))
        XCTAssertEqual(postIshaGrid.hero.prayer, .fajr)
        XCTAssertEqual(postIshaGrid.hero.label, l10n.t(.tomorrowsFajr))
        XCTAssertEqual(postIshaGrid.nextBoundary.prayer, .sunrise)
        XCTAssertEqual(postIshaGrid.remainingFour.count, 4)

        // Unified context pill absorbs Last Third of Night at night
        let nightPill = vm.unifiedContextPill(l10n: l10n, now: postIsha)
        XCTAssertTrue(nightPill.label.contains("الثلث الأخير"))
    }

    // MARK: - 6. Wave 2.4B Reliability Center Arabic Localization (Zero English Leaks)

    func testWave24ReliabilityCenterArabicLocalizationZeroEnglishLeaks() {
        XCTAssertEqual(V2ReliabilityCenterL10n.navigationTitle(isArabic: true), "مركز موثوقية الأذان")
        XCTAssertEqual(V2ReliabilityCenterL10n.doneButton(isArabic: true), "تم")
        XCTAssertEqual(V2ReliabilityCenterL10n.notificationsCardTitle(isArabic: true), "الإشعارات الحساسة للوقت")
        XCTAssertEqual(V2ReliabilityCenterL10n.enableAlertsButton(isArabic: true), "تفعيل التنبيهات")
        XCTAssertEqual(V2ReliabilityCenterL10n.fajrAlarmTitle(isArabic: true), "منبه الفجر (iOS 26)")
        XCTAssertEqual(V2ReliabilityCenterL10n.offlineAdhanSoundTitle(isArabic: true), "صوت الأذان دون إنترنت")
        XCTAssertEqual(V2ReliabilityCenterL10n.resyncButtonTitle(isSyncing: false, isArabic: true), "إعادة مزامنة الجدول")

        let summary = V2ReliabilityCenterSummary.build(
            report: nil,
            preferences: V2AlertPreferences(),
            isOS26AlarmKitAvailable: false,
            useArabicIndicDigits: false,
            language: .arabic
        )
        XCTAssertEqual(summary.notificationStatusLabel, "لم يُطلب بعد")
        XCTAssertEqual(summary.formattedSlotRatio, "0/58 تنبيه مجدول")

        let forbiddenEnglish = [
            "Done", "Reliability Center", "Not Requested", "Enable Alerts",
            "slots", "Resync Schedule", "Offline Adhan Sound", "Standard Delivery",
            "Authorized", "Denied", "days covered"
        ]
        let arabicOutputs = [
            V2ReliabilityCenterL10n.navigationTitle(isArabic: true),
            V2ReliabilityCenterL10n.doneButton(isArabic: true),
            V2ReliabilityCenterL10n.notificationsCardTitle(isArabic: true),
            V2ReliabilityCenterL10n.enableAlertsButton(isArabic: true),
            V2ReliabilityCenterL10n.scheduledQueueTitle(isArabic: true),
            V2ReliabilityCenterL10n.offlineAdhanSoundTitle(isArabic: true),
            V2ReliabilityCenterL10n.resyncButtonTitle(isSyncing: false, isArabic: true),
            V2ReliabilityCenterL10n.resyncButtonTitle(isSyncing: true, isArabic: true),
            summary.notificationStatusLabel,
            summary.timeSensitiveStatusLabel,
            summary.fajrAlarmStatusLabel,
            summary.formattedSlotRatio,
            summary.formattedHorizonLabel
        ] + V2AdhanClip.allCases.flatMap { [
            V2ReliabilityCenterL10n.clipTitle($0, isArabic: true),
            V2ReliabilityCenterL10n.clipSubtitle($0, isArabic: true)
        ] }

        for output in arabicOutputs {
            for leak in forbiddenEnglish {
                XCTAssertFalse(output.contains(leak), "Untranslated English leak '\(leak)' found in '\(output)'")
            }
        }
    }

    // MARK: - 7. Wave 2.4B App Store iPad 4-Orientation Info.plist Validation (ITMS-90474)

    func testWave24ProjectYmlHasFourIPadOrientations() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let projectYmlURL = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("project.yml")
        let yaml = try String(contentsOf: projectYmlURL, encoding: .utf8)
        XCTAssertTrue(yaml.contains("UISupportedInterfaceOrientations~ipad:"))
        XCTAssertTrue(yaml.contains("UIInterfaceOrientationPortrait"))
        XCTAssertTrue(yaml.contains("UIInterfaceOrientationPortraitUpsideDown"))
        XCTAssertTrue(yaml.contains("UIInterfaceOrientationLandscapeLeft"))
        XCTAssertTrue(yaml.contains("UIInterfaceOrientationLandscapeRight"))
    }

    // MARK: - 8. Wave 2.5B Haversine GPS city, docked Salah check-in, Kaaba needle tip
    func testWave25BHaversineLookupZagazigCairoMakkahAndSearch() {
        XCTAssertEqual(V2OfflineCityCatalog.nearestCity(lat: 30.5877, lng: 31.5020).id, "eg-zagazig")
        XCTAssertEqual(V2OfflineCityCatalog.nearestCity(lat: 30.0444, lng: 31.2357).id, "eg-cairo")
        XCTAssertEqual(V2OfflineCityCatalog.nearestCity(lat: 21.4225, lng: 39.8262).id, "sa-makkah")
        XCTAssertEqual(V2OfflineCityCatalog.search("الزقازيق").first?.id, "eg-zagazig")
        XCTAssertEqual(V2OfflineCityCatalog.search("Zagazig").first?.id, "eg-zagazig")
        XCTAssertEqual(V2OfflineCityCatalog.cairo.withExactCoordinate(lat: 30.1, lng: 31.3).prayerConfig().lat, 30.1)
    }
    func testWave25BDockedSalahCheckInReturnsToQiblaCompass() throws {
        let core = MockCoreAPI(); let (defaults, suite) = makeIsolatedDefaults(); let tempDir = try makeTempDir()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: tempDir) }
        let times = try core.computePrayerTimes(year: 2026, month: 3, day: 15, config: .cairoDefault)
        func at(_ ms: Int64, _ min: Double) -> Date { Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0 + min * 60) }
        let pub = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let vm = V2TodayViewModel(core: core, defaults: defaults, publisher: pub, checkInExpiryMinutes: 90, now: at(times.dhuhr, 10))
        // Wave 2.6A: Qibla card permanently stays in .compass mode while thumb-zone capsule drives check-in
        XCTAssertEqual(vm.qiblaCardMode, .compass)
        XCTAssertEqual(vm.thumbZoneSalahCapsulePrompt?.prayer, .dhuhr)
        vm.logSalahCheckIn(.prayed, now: at(times.dhuhr, 10))
        XCTAssertEqual(vm.qiblaCardMode, .compass)
        XCTAssertNil(vm.thumbZoneSalahCapsulePrompt)
        vm.refresh(now: at(times.asr, 10))
        XCTAssertEqual(vm.qiblaCardMode, .compass)
        XCTAssertEqual(vm.thumbZoneSalahCapsulePrompt?.prayer, .asr)
        vm.dismissActiveSalahCheckIn()
        XCTAssertEqual(vm.qiblaCardMode, .compass)
        XCTAssertNil(vm.thumbZoneSalahCapsulePrompt)
        vm.refresh(now: at(times.asr, 95))
        XCTAssertEqual(vm.qiblaCardMode, .compass)
        XCTAssertNil(vm.thumbZoneSalahCapsulePrompt)
        XCTAssertNil(V2QiblaDockMotion.animation(reduceMotion: true))
    }

    // MARK: - 9. Wave 2.6A BiDi Arabic Copy, 1-Tap GPS Refresh & Thumb-Zone Salah Capsule
    func testWave26ABiDiCopyGPSRefreshAndThumbZoneCapsule() throws {
        let core = MockCoreAPI(); let (defaults, suite) = makeIsolatedDefaults(); let tempDir = try makeTempDir()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: tempDir) }
        let l10n = V2L10n(defaults: defaults)
        l10n.setLanguage(.arabic)

        // Natural Arabic BiDi strings across all 5 prayers
        let expected: [(CoreSalahName, String, String)] = [
            (.fajr, "أذكار بعد صلاة الفجر", "صلّيت الفجر؟"),
            (.dhuhr, "أذكار بعد صلاة الظهر", "صلّيت الظهر؟"),
            (.asr, "أذكار بعد صلاة العصر", "صلّيت العصر؟"),
            (.maghrib, "أذكار بعد صلاة المغرب", "صلّيت المغرب؟"),
            (.isha, "أذكار بعد صلاة العشاء", "صلّيت العشاء؟")
        ]
        for (prayer, athkar, question) in expected {
            XCTAssertEqual(l10n.postPrayerAthkarLabel(for: prayer), athkar)
            XCTAssertEqual(l10n.salahCheckInQuestion(for: prayer), question)
        }

        // 1-tap offline Haversine GPS refresh updates city to Zagazig without onboarding
        let pub = V2WidgetSnapshotPublisher(core: core, baseURL: tempDir, reloadWidgetsOnPublish: false)
        let vm = V2TodayViewModel(core: core, defaults: defaults, publisher: pub)
        let resolved = vm.updateCityFromGPS(coordinate: CLLocationCoordinate2D(latitude: 30.5877, longitude: 31.5020))
        XCTAssertEqual(resolved.id, "eg-zagazig")
        XCTAssertEqual(vm.city.id, "eg-zagazig")
        XCTAssertEqual(V2GPSFixStore.storedCity(defaults: defaults)?.id, "eg-zagazig")
    }
    func testWave25BKaabaNeedleTipWiredAndZeroReverseGeocoder() throws {
        XCTAssertFalse(V2KaabaGlyph.faces(in: CGRect(x: 0, y: 0, width: 16, height: 16)).band.boundingRect.isEmpty)
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        func src(_ name: String) throws -> String { try String(contentsOf: root.appendingPathComponent("Core/V2/\(name)"), encoding: .utf8) }
        XCTAssertTrue(try src("V2TodayBentoView.swift").contains("V2KaabaGlyph.draw(in: &ctx, center: tip") && src("V2QiblaAndHijriView.swift").contains("V2KaabaGlyphView("))
        let banned = "CLGeo" + "coder"
        for case let url as URL in FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)! where url.pathExtension == "swift" {
            let code = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            XCTAssertFalse(code.contains { $0.contains(banned) }, "\(banned) call in \(url.lastPathComponent)")
        }
    }
}
