// ============================================================================
// V2L10n.swift — Live Arabic-First Localization Store (AR default + EN toggle).
// - Default appLanguage = "ar" persisted in UserDefaults (`sadaqa.v2.prefs.language`).
// - Instant reactive switching between Arabic (RTL) and English (LTR).
// - Covers TabView titles, Today Bento, Prayer names, Hijri/Gregorian labels,
//   Settings, Favorites, and Global FTS5 Search.
// ============================================================================

import Foundation
import SwiftUI

public enum V2AppLanguagePreference: String, CaseIterable, Identifiable, Sendable {
    case arabic = "ar"
    case english = "en"

    public static let storageKey = "sadaqa.v2.prefs.language"
    public var id: String { rawValue }

    public var title: String {
        self == .arabic ? "العربية" : "English"
    }

    public var layoutDirection: LayoutDirection {
        self == .arabic ? .rightToLeft : .leftToRight
    }
}

public enum V2StringKey: String, CaseIterable, Sendable {
    // Tabs & Header
    case brandName, brandTagline, onboardingSubtitle
    case tabToday, tabMushaf, tabAthkar, tabTools, tabSearch
    case favorites, reliabilityCenter, settings, done, cancel, reset, change, share

    // Today Bento
    case editBento, finishEditingBento, lockedAnchor, editModeBanner
    case visibleOnToday, hiddenLabel
    case nextPrayer, remainingLabel, prayerTimesTitle, midnight, lastThirdOfNight, tomorrowsFajr
    case nowBadge, expandPrayers, collapsePrayers, afterPrayerAthkarPrefix, dragToReorderHint
    case surahAlKahfJumuah, returnToWird, localOfflineTime
    case qiblaLabel, qiblaTapHint
    case didYouPray, prayed, prayedPrefix, late, exempt, missed, dismissCheckIn, loggedDone
    case dailyAyah, dailyHadith, dailyDua
    case ramadanCountdown, ramadanMubarak, monthsRemaining, daysRemaining
    case continueReadingWird, pageLabel, lineLabel, pagesPerDay
    case quickAthkar, quickQibla, quickTasbih
    case hijriLabel, gregorianLabel, maghribRolled

    // Settings
    case locationOffline, prayerCalculation, calculationMethod, asrMadhab
    case madhabStandard, madhabHanafi
    case displayAndNumerals, themeLabel, themeSystem, themeDark, themeLight
    case appLanguage, arabicIndicNumerals, arabicIndicSubtitle
    case mushafSettingsTitle, mushafPageTurnSection, mushafDisplaySection, mushafReduceMotionNotice
    case mushafJuzLabel, mushafHizbLabel, mushafQuarterLabel, dailyAthkarTitle
    case mushafAudioSpeed, mushafAudioRepeat, mushafRepeatOff, mushafRepeatInfinite
    case mushafSajdahBadge, mushafSajdahTilawah
    case alertsBackupAttribution, adhanReliabilityCenter, backupAndRestore, sourcesAndLicenses
    case religiousRemindersSection, preAdhanReminder, preAdhanOff
    case fridayAlKahfReminder, fridayAlKahfSubtitle
    case sunnahMonThuReminder, sunnahMonThuSubtitle
    case whiteDaysReminder, whiteDaysSubtitle
    case selectCity, searchCityOffline

    // Search & Favorites
    case offlineFtsTitle, offlineFtsSubtitle, searchPrompt, quickSearches
    case noMatchesPrefix, surahsSection, quranAyahs, athkarSection, countLabel, surahLabel
    case favoritesAyahs, favoritesAthkar
    case emptyAyahsTitle, emptyAyahsSubtitle
    case emptyAthkarTitle, emptyAthkarSubtitle
    case tadabburNote, myNotes, addNote, editNote, saveNote, deleteNote
    case notePlaceholder, emptyNotesTitle, emptyNotesSubtitle, notesOnPageBadge

    // Tools Hub & Qibla
    case toolQiblaTitle, toolQiblaSubtitle
    case toolHijriTitle, toolHijriSubtitle
    case toolZakatTitle, toolZakatSubtitle
    case toolKhatmahTitle, toolKhatmahSubtitle
    case toolReliabilityTitle, toolReliabilitySubtitle
    case toolBackupTitle, toolBackupSubtitle
    case toolSourcesTitle, toolSourcesSubtitle
    case qiblaOffline, qiblaLocked, qiblaAligned, qiblaRotateHint
    case qiblaBearing, qiblaDistance, qiblaKmUnit, qiblaUnavailable
}

@MainActor
public final class V2L10n: ObservableObject {
    public static let storageKey = V2AppLanguagePreference.storageKey
    public static let defaultLanguageCode = V2AppLanguagePreference.arabic.rawValue
    nonisolated public static let brandNameAr = "مَثَاب"
    nonisolated public static let brandNameEn = "Mathab"
    nonisolated public static let brandTaglineAr = "القرآن، الصلاة، والأذكار في مساحة هادئة تحفظ وقتك"
    nonisolated public static let brandTaglineEn = "Quran, prayer, and athkar in one quiet space"
    nonisolated public static let onboardingSubtitleAr = "القرآن، الصلاة، والأذكار في مساحة هادئة تحفظ وقتك"
    nonisolated public static let onboardingSubtitleEn = "Quran, prayer, and athkar in one quiet space"

    private let defaults: UserDefaults

    @Published public var language: V2AppLanguagePreference {
        didSet {
            if defaults.string(forKey: Self.storageKey) != language.rawValue {
                defaults.set(language.rawValue, forKey: Self.storageKey)
            }
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.string(forKey: Self.storageKey) ?? Self.defaultLanguageCode
        self.language = V2AppLanguagePreference(rawValue: stored) ?? .arabic
        if defaults.string(forKey: Self.storageKey) == nil {
            defaults.set(Self.defaultLanguageCode, forKey: Self.storageKey)
        }
    }

    public var appLanguage: String {
        get { language.rawValue }
        set { setLanguageCode(newValue) }
    }

    public var isArabic: Bool { language == .arabic }
    public var layoutDirection: LayoutDirection { language.layoutDirection }
    public var locale: Locale { Locale(identifier: isArabic ? "ar" : "en") }

    public func setLanguage(_ newLanguage: V2AppLanguagePreference) {
        language = newLanguage
    }

    public func setLanguageCode(_ code: String) {
        language = V2AppLanguagePreference(rawValue: code.lowercased()) ?? .arabic
    }

    public func toggleLanguage() {
        language = isArabic ? .english : .arabic
    }

    public func syncFromDefaults() {
        let stored = defaults.string(forKey: Self.storageKey) ?? Self.defaultLanguageCode
        let resolved = V2AppLanguagePreference(rawValue: stored) ?? .arabic
        if language != resolved {
            language = resolved
        }
    }

    public func t(_ key: V2StringKey) -> String {
        Self.text(key, language: language)
    }

    public func prayerName(_ prayer: CorePrayerName) -> String {
        isArabic ? prayer.labelAr : prayer.labelEn
    }

    public func salahName(_ salah: CoreSalahName) -> String {
        guard isArabic else { return salah.rawValue.capitalized }
        switch salah {
        case .fajr: return "الفجر"
        case .dhuhr: return "الظهر"
        case .asr: return "العصر"
        case .maghrib: return "المغرب"
        case .isha: return "العشاء"
        }
    }

    /// Pre-composed BiDi-safe post-prayer Athkar label (use with `Text(verbatim:)` to avoid SwiftUI FSI/PDI reversal).
    public func postPrayerAthkarLabel(for salah: CoreSalahName) -> String {
        isArabic
            ? "أذكار بعد صلاة \(salahName(salah))"
            : "After-Prayer Athkar · \(salahName(salah))"
    }

    /// Pre-composed BiDi-safe Salah check-in question (e.g. "صلّيت العصر؟").
    public func salahCheckInQuestion(for salah: CoreSalahName) -> String {
        isArabic
            ? "صلّيت \(salahName(salah))؟"
            : "Did you pray \(salahName(salah))?"
    }

    public func cityName(_ city: V2OfflineCity) -> String {
        isArabic ? city.nameAr : city.nameEn
    }

    public func moduleTitle(_ module: V2BentoModuleKind) -> String {
        guard isArabic else { return module.title }
        switch module {
        case .continueReadingWird: return "متابعة القراءة والورد"
        case .salahCheckIn: return "متابعة الصلاة"
        case .dailyInspiration: return "آية وحديث ودعاء اليوم"
        case .quickActions: return "العد التنازلي لرمضان والإجراءات السريعة"
        }
    }

    public func themeTitle(_ pref: V2ThemePreference) -> String {
        switch pref {
        case .system: return t(.themeSystem)
        case .dark: return t(.themeDark)
        case .light: return t(.themeLight)
        }
    }

    public func preAdhanOptionLabel(minutes: Int, useArabicIndic: Bool) -> String {
        guard minutes > 0 else { return t(.preAdhanOff) }
        let raw = isArabic ? "قبل \(minutes) د" : "\(minutes) min before"
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    public func weekdayName(for date: Date, timeZone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let weekday = cal.component(.weekday, from: date) // 1 = Sun ... 7 = Sat
        let arNames = ["الأحد", "الإثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]
        let enNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        let idx = min(max(weekday - 1, 0), 6)
        return isArabic ? arNames[idx] : enNames[idx]
    }

    public func gregorianShortDate(for date: Date, timeZone: TimeZone, useArabicIndic: Bool) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.day, .month, .year], from: date)
        let day = c.day ?? 1
        let monthIdx = min(max((c.month ?? 1) - 1, 0), 11)
        let year = c.year ?? 2026
        let arMonths = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
                        "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]
        let enMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let raw = isArabic ? "\(day) \(arMonths[monthIdx]) \(year)" : "\(day) \(enMonths[monthIdx]) \(year)"
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    public func hijriMonthName(month: UInt8, fallbackAr: String) -> String {
        if isArabic { return fallbackAr }
        let enMonths = [
            "Muharram", "Safar", "Rabi' I", "Rabi' II", "Jumada I", "Jumada II",
            "Rajab", "Sha'ban", "Ramadan", "Shawwal", "Dhul Qi'dah", "Dhul Hijjah"
        ]
        let idx = min(max(Int(month) - 1, 0), 11)
        return enMonths[idx]
    }

    public func methodLabel(_ method: CoreCalculationMethod) -> String {
        guard isArabic else {
            switch method {
            case .egyptian: return "Egyptian General Authority"
            case .ummAlQura: return "Umm Al-Qura (Makkah)"
            case .muslimWorldLeague: return "Muslim World League (MWL)"
            case .northAmerica: return "ISNA (North America)"
            case .karachi: return "University of Karachi"
            case .dubai: return "Dubai"
            case .kuwait: return "Kuwait"
            case .qatar: return "Qatar"
            case .singapore: return "Singapore"
            case .turkey: return "Diyanet (Turkey)"
            case .tehran: return "Tehran"
            case .moonsightingCommittee: return "Moonsighting Committee"
            }
        }
        switch method {
        case .egyptian: return "الهيئة المصرية العامة للمساحة"
        case .ummAlQura: return "أم القرى (مكة المكرمة)"
        case .muslimWorldLeague: return "رابطة العالم الإسلامي"
        case .northAmerica: return "أمريكا الشمالية (ISNA)"
        case .karachi: return "جامعة كراتشي"
        case .dubai: return "دبي"
        case .kuwait: return "الكويت"
        case .qatar: return "قطر"
        case .singapore: return "سنغافورة"
        case .turkey: return "رئاسة الشؤون الدينية (تركيا)"
        case .tehran: return "طهران"
        case .moonsightingCommittee: return "لجنة رؤية الهلال"
        }
    }

    // MARK: - Canonical Bilingual Dictionary

    public static func text(_ key: V2StringKey, language: V2AppLanguagePreference) -> String {
        let ar = (language == .arabic)
        switch key {
        case .brandName: return ar ? brandNameAr : brandNameEn
        case .brandTagline: return ar ? brandTaglineAr : brandTaglineEn
        case .onboardingSubtitle: return ar ? onboardingSubtitleAr : onboardingSubtitleEn
        case .tabToday: return ar ? "اليوم" : "Today"
        case .tabMushaf: return ar ? "المصحف" : "Mushaf"
        case .tabAthkar: return ar ? "الأذكار" : "Athkar"
        case .tabTools: return ar ? "الأدوات" : "Tools"
        case .tabSearch: return ar ? "بحث" : "Search"
        case .favorites: return ar ? "المفضلة" : "Favorites"
        case .reliabilityCenter: return ar ? "موثوقية الأذان" : "Reliability Center"
        case .settings: return ar ? "الإعدادات" : "Settings"
        case .done: return ar ? "تم" : "Done"
        case .cancel: return ar ? "إلغاء" : "Cancel"
        case .reset: return ar ? "إعادة تعيين" : "Reset"
        case .change: return ar ? "تغيير" : "Change"
        case .share: return ar ? "مشاركة" : "Share"

        case .editBento: return ar ? "تخصيص" : "Edit Bento"
        case .finishEditingBento: return ar ? "إنهاء التخصيص" : "Finish Editing Bento"
        case .lockedAnchor: return ar ? "مثبّت بالأعلى" : "Locked Anchor"
        case .editModeBanner: return ar ? "رتّب أو أخفِ البطاقات أدناه. الصلاة القادمة تبقى مثبّتة." : "Reorder or hide modules below. Next Prayer stays pinned."
        case .visibleOnToday: return ar ? "ظاهر في اليوم" : "Visible on Today"
        case .hiddenLabel: return ar ? "مخفي" : "Hidden"
        case .nextPrayer: return ar ? "الصلاة القادمة" : "Next Prayer"
        case .remainingLabel: return ar ? "المتبقي" : "In"
        case .prayerTimesTitle: return ar ? "مواقيت الصلاة" : "Prayer Times"
        case .midnight: return ar ? "منتصف الليل" : "Midnight"
        case .lastThirdOfNight: return ar ? "الثلث الأخير" : "Last Third of Night"
        case .tomorrowsFajr: return ar ? "فجر الغد" : "Tomorrow's Fajr"
        case .nowBadge: return ar ? "الآن" : "Now"
        case .expandPrayers: return ar ? "عرض المواقيت والثلث الأخير" : "Show all prayers & Last Third"
        case .collapsePrayers: return ar ? "إخفاء التفاصيل" : "Hide prayer grid"
        case .afterPrayerAthkarPrefix: return ar ? "أذكار بعد صلاة" : "After-Prayer Athkar ·"
        case .dragToReorderHint: return ar ? "اسحب لإعادة الترتيب" : "Drag to reorder"
        case .surahAlKahfJumuah: return ar ? "سورة الكهف · الجمعة" : "Surah Al-Kahf · Friday"
        case .returnToWird: return ar ? "العودة إلى وردك" : "Return to your Wird"
        case .localOfflineTime: return ar ? "توقيت محلي دون إنترنت" : "Offline local time"
        case .qiblaLabel: return ar ? "القبلة" : "Qibla"
        case .qiblaTapHint: return ar ? "اضغط للبوصلة" : "Tap for compass"
        case .didYouPray: return ar ? "هل صليت" : "Did you pray"
        case .prayed: return ar ? "صليت" : "Prayed"
        case .prayedPrefix: return ar ? "صليت" : "Prayed"
        case .late: return ar ? "متأخراً" : "Late"
        case .exempt: return ar ? "عذر" : "Exempt"
        case .missed: return ar ? "فاتتني" : "Missed"
        case .dismissCheckIn: return ar ? "إغلاق متابعة الصلاة" : "Dismiss Salah Check-In"
        case .loggedDone: return ar ? "تم التسجيل" : "Logged"
        case .dailyAyah: return ar ? "آية اليوم" : "Daily Ayah"
        case .dailyHadith: return ar ? "حديث اليوم" : "Daily Hadith"
        case .dailyDua: return ar ? "دعاء اليوم" : "Daily Dua"
        case .ramadanCountdown: return ar ? "العد التنازلي لرمضان" : "Ramadan Countdown"
        case .ramadanMubarak: return ar ? "رمضان مبارك" : "Ramadan Mubarak"
        case .monthsRemaining: return ar ? "شهر" : "mo"
        case .daysRemaining: return ar ? "يوم" : "d"
        case .continueReadingWird: return ar ? "متابعة القراءة · ورد اليوم" : "Continue Reading • Today's Wird"
        case .pageLabel: return ar ? "صفحة" : "Page"
        case .lineLabel: return ar ? "سطر" : "Line"
        case .pagesPerDay: return ar ? "٢٠ صفحة/يوم" : "20 pages/day"
        case .quickAthkar: return ar ? "الأذكار" : "Athkar"
        case .quickQibla: return ar ? "القبلة" : "Qibla"
        case .quickTasbih: return ar ? "التسبيح" : "Tasbih"
        case .hijriLabel: return ar ? "هجري" : "Hijri"
        case .gregorianLabel: return ar ? "ميلادي" : "Gregorian"
        case .maghribRolled: return ar ? "بعد المغرب" : "Post-Maghrib"

        case .locationOffline: return ar ? "الموقع (دون إنترنت)" : "Location (Offline)"
        case .prayerCalculation: return ar ? "حساب المواقيت" : "Prayer Calculation"
        case .calculationMethod: return ar ? "طريقة الحساب" : "Calculation Method"
        case .asrMadhab: return ar ? "مذهب العصر" : "Asr Madhab"
        case .madhabStandard: return ar ? "الجمهور (شافعي / مالكي / حنبلي)" : "Standard (Shafi / Maliki / Hanbali)"
        case .madhabHanafi: return ar ? "الحنفي" : "Hanafi"
        case .displayAndNumerals: return ar ? "المظهر والأرقام" : "Display & Numerals"
        case .themeLabel: return ar ? "المظهر" : "Theme"
        case .themeSystem: return ar ? "النظام" : "System"
        case .themeDark: return ar ? "الزمرد الداكن" : "Dark Emerald"
        case .themeLight: return ar ? "الورق الدافئ" : "Warm Paper"
        case .appLanguage: return ar ? "لغة التطبيق" : "App Language"
        case .arabicIndicNumerals: return ar ? "الأرقام العربية (١٢٣)" : "Arabic-Indic Numerals (١٢٣)"
        case .arabicIndicSubtitle: return ar ? "الافتراضي 123؛ يتزامن مع الودجت." : "Default Western 123; syncs to Home & Lock Screen widgets."
        case .mushafSettingsTitle: return ar ? "إعدادات المصحف" : "Mushaf Settings"
        case .mushafPageTurnSection: return ar ? "طريقة تقليب الصفحات" : "Page Turn Style"
        case .mushafDisplaySection: return ar ? "عرض المصحف والحفظ" : "Mushaf Display & Hifz"
        case .mushafReduceMotionNotice: return ar ? "تقليل الحركة مفعّل — يتم استخدام التلاشي السريع تلقائياً." : "Reduce Motion is active — Fast Fade is selected automatically."
        case .mushafJuzLabel: return ar ? "الجزء" : "Juz"
        case .mushafHizbLabel: return ar ? "الحزب" : "Hizb"
        case .mushafQuarterLabel: return ar ? "الربع" : "Q"
        case .mushafAudioSpeed: return ar ? "سرعة التلاوة" : "Playback Speed"
        case .mushafAudioRepeat: return ar ? "تكرار الآية" : "Ayah Repeat"
        case .mushafRepeatOff: return ar ? "بدون تكرار (١×)" : "Off (1x)"
        case .mushafRepeatInfinite: return ar ? "مستمر (∞)" : "Infinite (∞)"
        case .mushafSajdahBadge: return ar ? "سجدة" : "Sajdah"
        case .mushafSajdahTilawah: return ar ? "سجدة تلاوة" : "Sajdah Tilawah"
        case .dailyAthkarTitle: return ar ? "الأذكار اليومية" : "Daily Athkar"
        case .alertsBackupAttribution: return ar ? "التنبيهات والنسخ الاحتياطي والمصادر" : "Alerts, Backup & Attribution"
        case .adhanReliabilityCenter: return ar ? "مركز موثوقية الأذان" : "Adhan Reliability Center"
        case .backupAndRestore: return ar ? "النسخ الاحتياطي والاستعادة (.sadaqa)" : ".sadaqa v1 Backup & Restore"
        case .sourcesAndLicenses: return ar ? "المصادر والتراخيص" : "Sources & Licenses"
        case .religiousRemindersSection: return ar ? "التنبيهات الدينية" : "Religious Reminders"
        case .preAdhanReminder: return ar ? "تنبيه قبل الأذان" : "Pre-Adhan Reminder"
        case .preAdhanOff: return ar ? "إيقاف" : "Off"
        case .fridayAlKahfReminder: return ar ? "سورة الكهف يوم الجمعة" : "Friday Surah Al-Kahf"
        case .fridayAlKahfSubtitle: return ar ? "تذكير صباح الجمعة (9:00 ص)" : "Weekly Friday morning (9:00 AM)"
        case .sunnahMonThuReminder: return ar ? "صيام الإثنين والخميس" : "Monday & Thursday Fasting"
        case .sunnahMonThuSubtitle: return ar ? "تذكير مساء الأحد والأربعاء (8:00 م)" : "Evening before on Sun & Wed (8:00 PM)"
        case .whiteDaysReminder: return ar ? "صيام الأيام البيض (13–15 هـ)" : "White Days Fasting (13–15 Hijri)"
        case .whiteDaysSubtitle: return ar ? "تذكير مساء 12–14 هـ (8:00 م) وفق تعديل الهجري" : "Evening before 12–14 Hijri (8:00 PM), honors ±2 offset"
        case .selectCity: return ar ? "اختر المدينة" : "Select City"
        case .searchCityOffline: return ar ? "ابحث عن مدينة (دون إنترنت)" : "Search city (offline)"

        case .offlineFtsTitle: return ar ? "بحث فوري دون إنترنت" : "Offline FTS5 Search"
        case .offlineFtsSubtitle: return ar ? "ابحث في آيات القرآن الكريم وأذكار حصن المسلم لحظياً دون اتصال." : "Search Quran ayahs and Hisnul Muslim Athkar instantly with zero network calls."
        case .searchPrompt: return ar ? "ابحث في القرآن والأذكار" : "Search Quran & Athkar"
        case .quickSearches: return ar ? "اقتراحات سريعة" : "Quick Searches"
        case .noMatchesPrefix: return ar ? "لا توجد نتائج لـ" : "No matches for"
        case .surahsSection: return ar ? "السور" : "Surahs"
        case .quranAyahs: return ar ? "آيات القرآن" : "Quran Ayahs"
        case .athkarSection: return ar ? "الأذكار" : "Athkar"
        case .countLabel: return ar ? "التكرار" : "Count"
        case .surahLabel: return ar ? "سورة" : "Surah"
        case .favoritesAyahs: return ar ? "الآيات" : "Ayahs"
        case .favoritesAthkar: return ar ? "الأذكار" : "Athkar"
        case .emptyAyahsTitle: return ar ? "لا توجد آيات محفوظة بعد" : "No Saved Ayahs Yet"
        case .emptyAyahsSubtitle: return ar ? "احفظ أي صفحة أو آية من المصحف لتصل إليها بسرعة من هنا." : "Bookmark any page or ayah in the Mushaf to revisit it quickly here."
        case .emptyAthkarTitle: return ar ? "لا توجد أذكار مفضلة بعد" : "No Favorite Athkar Yet"
        case .emptyAthkarSubtitle: return ar ? "اضغط على أيقونة القلب بجانب أي ذكر لحفظه في مفضلتك." : "Tap the heart icon on any dhikr to keep it in your favorites."
        case .tadabburNote: return ar ? "ملاحظة تدبّر" : "Tadabbur Note"
        case .myNotes: return ar ? "ملاحظاتي" : "My Notes"
        case .addNote: return ar ? "إضافة ملاحظة" : "Add Note"
        case .editNote: return ar ? "تعديل" : "Edit"
        case .saveNote: return ar ? "حفظ" : "Save"
        case .deleteNote: return ar ? "حذف" : "Delete"
        case .notePlaceholder: return ar ? "اكتب تدبّرك أو خاطرتك حول هذه الآية..." : "Write your reflection or tadabbur on this ayah..."
        case .emptyNotesTitle: return ar ? "لا توجد ملاحظات تدبّر بعد" : "No Tadabbur Notes Yet"
        case .emptyNotesSubtitle: return ar ? "اضغط مطوّلاً على أي آية في المصحف لإضافة ملاحظة شخصية محفوظة دون إنترنت." : "Long-press any ayah in the Mushaf to save a private offline reflection."
        case .notesOnPageBadge: return ar ? "ملاحظات على هذه الصفحة" : "Notes on this page"

        case .toolQiblaTitle: return ar ? "بوصلة القبلة" : "Offline Qibla Compass"
        case .toolQiblaSubtitle: return ar ? "اتجاه الكعبة والمسافة" : "Kaaba bearing & distance"
        case .toolHijriTitle: return ar ? "التقويم الهجري" : "Hijri Calendar"
        case .toolHijriSubtitle: return ar ? "تعديل الرؤية ±٢ يوم وتبديل اليوم عند المغرب" : "±2 day moon-sighting offset & Maghrib rollover"
        case .toolZakatTitle: return ar ? "حاسبة الزكاة" : "Zakat Calculator"
        case .toolZakatSubtitle: return ar ? "نصاب ٨٥غ ذهب / ٥٩٥غ فضة وزكاة ٢.٥٪" : "85g Gold / 595g Silver nisab & 2.5% calculation"
        case .toolKhatmahTitle: return ar ? "خطة الختمة" : "Khatmah Planner"
        case .toolKhatmahSubtitle: return ar ? "خطة ٦٠٤ صفحات يومية ولكل صلاة متزامنة مع الورد" : "604-page daily & per-prayer plan synced with Wird"
        case .toolReliabilityTitle: return ar ? "مركز موثوقية الأذان" : "Adhan Reliability Center"
        case .toolReliabilitySubtitle: return ar ? "جدول ٥٨ تنبيهاً، تنبيهات حساسة للوقت ومنبه الفجر" : "58-slot queue, Time Sensitive & Fajr AlarmKit"
        case .toolBackupTitle: return ar ? "النسخ الاحتياطي" : ".sadaqa v1 Backup"
        case .toolBackupSubtitle: return ar ? "تصدير واستعادة آمنة للبيانات بتحقق SHA-256" : "Data-only SHA-256 export & transactional restore"
        case .toolSourcesTitle: return ar ? "المصادر والتراخيص" : "Sources & Licenses"
        case .toolSourcesSubtitle: return ar ? "مصحف المدينة، التفسير الميسر، تنزيل، حصن المسلم" : "KFGQPC QPC1, Al-Muyassar, Tanzil, Hisnul Muslim"
        case .qiblaOffline: return ar ? "دون إنترنت" : "OFFLINE"
        case .qiblaLocked: return ar ? "متطابق مع القبلة" : "LOCKED"
        case .qiblaAligned: return ar ? "متطابق مع القبلة" : "Aligned with the Kaaba"
        case .qiblaRotateHint: return ar ? "وجّه الجهاز نحو السهم الذهبي" : "Rotate device toward the gold arrow"
        case .qiblaBearing: return ar ? "الزاوية" : "Bearing"
        case .qiblaDistance: return ar ? "المسافة" : "Distance"
        case .qiblaKmUnit: return ar ? "كم" : "km"
        case .qiblaUnavailable: return ar ? "تعذّر حساب اتجاه القبلة للموقع الحالي." : "Unable to compute Qibla bearing for current location."
        }
    }
}
