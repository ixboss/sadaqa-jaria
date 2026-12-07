// ============================================================================
// V2AthkarViewModel.swift — Phase 1 Slice 1.8a Athkar data & session engine.
// Supports Morning, Evening, Sleep (night-window aware), After-Prayer, Ruqyah,
// and Hisnul Muslim strictly organized into the 7 canonical grouped categories.
// Zero network calls; offline-first persistence via UserDefaults + CoreAPI.
// ============================================================================

import Combine
import Foundation

// MARK: - Daily Collections & 7 Canonical Hisnul Muslim Groups

public enum V2AthkarCollectionKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case morning, evening, sleep
    case afterPrayer = "after_prayer"
    case ruqyah

    public var id: String { rawValue }
    public static let dailyHeroCollections: [V2AthkarCollectionKind] = [.morning, .evening, .sleep, .afterPrayer]

    public var titleAr: String {
        switch self {
        case .morning: return "أذكار الصباح"
        case .evening: return "أذكار المساء"
        case .sleep: return "أذكار النوم"
        case .afterPrayer: return "أذكار بعد الصلاة"
        case .ruqyah: return "الرقية الشرعية"
        }
    }

    public var titleEn: String {
        switch self {
        case .morning: return "Morning"
        case .evening: return "Evening"
        case .sleep: return "Sleep"
        case .afterPrayer: return "After Prayer"
        case .ruqyah: return "Ruqyah"
        }
    }

    public var subtitleEn: String {
        switch self {
        case .morning: return "Fajr to Midday"
        case .evening: return "Asr to Maghrib"
        case .sleep: return "Night Protection"
        case .afterPrayer: return "Post-Salah Adhkar"
        case .ruqyah: return "Quranic & Prophetic Protection"
        }
    }

    public var systemImage: String {
        switch self {
        case .morning: return "sunrise.fill"
        case .evening: return "sunset.fill"
        case .sleep: return "moon.stars.fill"
        case .afterPrayer: return "hands.sparkles.fill"
        case .ruqyah: return "shield.lefthalf.filled"
        }
    }

    /// Time-of-day recommendation with night-window awareness for Sleep Athkar.
    public static func recommendedForDate(_ date: Date, calendar: Calendar = .current) -> V2AthkarCollectionKind {
        let hour = calendar.component(.hour, from: date)
        if hour >= 4 && hour < 12 { return .morning }
        if hour >= 12 && hour < 21 { return .evening }
        return .sleep
    }
}

/// Strictly mirrors the 7 canonical `athkar_groups` in `build-content-db.mjs`.
public enum V2HisnulGroupID: String, CaseIterable, Identifiable, Codable, Sendable {
    case morningEvening = "morning_evening"
    case prayerMosque = "prayer_mosque"
    case sleepWaking = "sleep_waking"
    case dailyHome = "daily_home"
    case distressRuqyah = "distress_ruqyah"
    case travelWeather = "travel_weather"
    case praiseIstighfar = "praise_istighfar"

    public var id: String { rawValue }

    private var meta: (order: Int, ar: String, en: String, icon: String) {
        switch self {
        case .morningEvening: return (1, "أذكار الصباح والمساء", "Morning & Evening", "sun.max.fill")
        case .prayerMosque: return (2, "الصلاة والمسجد", "Prayer & Mosque", "building.columns.fill")
        case .sleepWaking: return (3, "النوم والاستيقاظ", "Sleep & Waking", "moon.stars.fill")
        case .dailyHome: return (4, "الحياة اليومية والمنزل", "Daily Life & Home", "house.fill")
        case .distressRuqyah: return (5, "الكرب والرقية", "Distress & Ruqyah", "shield.lefthalf.filled")
        case .travelWeather: return (6, "السفر والمطر", "Travel & Weather", "safari.fill")
        case .praiseIstighfar: return (7, "التسبيح والاستغفار", "Praise & Istighfar", "sparkles")
        }
    }

    public var sortOrder: Int { meta.order }
    public var nameAr: String { meta.ar }
    public var nameEn: String { meta.en }
    public var systemImage: String { meta.icon }
}

// MARK: - Dhikr Item, Group & Active Session Models

public struct V2AthkarItem: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let categoryId: String
    public let titleAr: String
    public let titleEn: String
    public let textAr: String
    public let transliteration: String
    public let translationEn: String
    public let sourceAr: String
    public let sourceEn: String
    public let countTarget: Int

    public init(
        id: String, categoryId: String, titleAr: String, titleEn: String,
        textAr: String, transliteration: String, translationEn: String,
        sourceAr: String, sourceEn: String, countTarget: Int
    ) {
        self.id = id
        self.categoryId = categoryId
        self.titleAr = titleAr
        self.titleEn = titleEn
        self.textAr = textAr
        self.transliteration = transliteration
        self.translationEn = translationEn
        self.sourceAr = sourceAr
        self.sourceEn = sourceEn
        self.countTarget = max(1, countTarget)
    }
}

public struct V2HisnulGroup: Identifiable, Equatable, Sendable {
    public var id: V2HisnulGroupID { groupId }
    public let groupId: V2HisnulGroupID
    public let nameAr: String
    public let nameEn: String
    public let systemImage: String
    public let sortOrder: Int
    public let items: [V2AthkarItem]
}

public struct V2AthkarActiveSession: Identifiable, Equatable, Sendable {
    public let id: String
    public let titleAr: String
    public let titleEn: String
    public let items: [V2AthkarItem]
}

public enum V2AthkarHapticEvent: Equatable, Sendable {
    case tap
    case itemCompleted
    case collectionCompleted
}

// MARK: - ViewModel

@MainActor
public final class V2AthkarViewModel: ObservableObject {
    private enum StorageKey {
        static let completedPrefix = "v2.athkar.completed."
        static let tapsPrefix = "v2.athkar.taps."
        static let favorites = "v2.athkar.favorites"
        static let showTransliteration = "v2.athkar.showTransliteration"
        static let showTranslation = "v2.athkar.showTranslation"
    }

    private let core: any CoreAPI
    private let defaults: UserDefaults
    private let dayKey: String

    @Published public private(set) var hisnulGroups: [V2HisnulGroup]
    @Published public private(set) var completedCollectionIds: Set<String>
    @Published public private(set) var favoriteItemIds: Set<String>
    @Published public var activeSession: V2AthkarActiveSession?
    @Published public var currentIndex: Int = 0
    @Published public private(set) var tapCounts: [String: Int]
    @Published public var showTransliteration: Bool {
        didSet { defaults.set(showTransliteration, forKey: StorageKey.showTransliteration) }
    }
    @Published public var showTranslation: Bool {
        didSet { defaults.set(showTranslation, forKey: StorageKey.showTranslation) }
    }
    @Published public private(set) var lastHapticEvent: V2AthkarHapticEvent?

    public init(
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.core = core
        self.defaults = defaults
        let key = Self.makeDayKey(for: now, calendar: calendar)
        self.dayKey = key
        self.hisnulGroups = Self.buildCanonicalHisnulGroups()
        self.completedCollectionIds = Set(defaults.stringArray(forKey: StorageKey.completedPrefix + key) ?? [])
        self.favoriteItemIds = Set(defaults.stringArray(forKey: StorageKey.favorites) ?? [])

        if let data = defaults.data(forKey: StorageKey.tapsPrefix + key),
           let decoded = try? JSONDecoder().decode([String: Int].self, from: data) {
            self.tapCounts = decoded
        } else {
            self.tapCounts = [:]
        }
        self.showTransliteration = defaults.object(forKey: StorageKey.showTransliteration) == nil
            ? true : defaults.bool(forKey: StorageKey.showTransliteration)
        self.showTranslation = defaults.object(forKey: StorageKey.showTranslation) == nil
            ? true : defaults.bool(forKey: StorageKey.showTranslation)
    }

    // MARK: - Collections & Lookup

    public func recommendedCollection(at date: Date = Date(), calendar: Calendar = .current) -> V2AthkarCollectionKind {
        V2AthkarCollectionKind.recommendedForDate(date, calendar: calendar)
    }

    public func items(for collection: V2AthkarCollectionKind) -> [V2AthkarItem] {
        Self.curatedItems(for: collection)
    }

    public func hisnulGroup(for id: V2HisnulGroupID) -> V2HisnulGroup? {
        hisnulGroups.first { $0.groupId == id }
    }

    public func searchCoreAthkar(query: String, limit: UInt32 = 20) -> [CoreAthkarSearchHit] {
        (try? core.searchAthkar(query: query, limit: limit)) ?? []
    }

    // MARK: - Session Control

    public func startCollection(_ collection: V2AthkarCollectionKind) {
        openSession(id: collection.rawValue, titleAr: collection.titleAr, titleEn: collection.titleEn, items: items(for: collection))
    }

    public func startHisnulGroup(_ group: V2HisnulGroup) {
        openSession(id: "hisn.\(group.groupId.rawValue)", titleAr: group.nameAr, titleEn: group.nameEn, items: group.items)
    }

    public func openSession(id: String, titleAr: String, titleEn: String, items: [V2AthkarItem]) {
        activeSession = V2AthkarActiveSession(id: id, titleAr: titleAr, titleEn: titleEn, items: items)
        currentIndex = items.firstIndex(where: { !isItemCompleted($0) }) ?? 0
    }

    public var currentItem: V2AthkarItem? {
        guard let session = activeSession, session.items.indices.contains(currentIndex) else { return nil }
        return session.items[currentIndex]
    }

    public func completedCount(for item: V2AthkarItem) -> Int {
        min(max(tapCounts[item.id] ?? 0, 0), item.countTarget)
    }

    public func remainingCount(for item: V2AthkarItem) -> Int {
        max(0, item.countTarget - completedCount(for: item))
    }

    public func isItemCompleted(_ item: V2AthkarItem) -> Bool {
        completedCount(for: item) >= item.countTarget
    }

    public func isCollectionCompletedToday(_ collectionId: String) -> Bool {
        completedCollectionIds.contains(collectionId)
    }

    public func collectionProgress(for collection: V2AthkarCollectionKind) -> Double {
        let list = items(for: collection)
        guard !list.isEmpty else { return 0 }
        return Double(list.filter { isItemCompleted($0) }.count) / Double(list.count)
    }

    public func activeSessionProgress() -> Double {
        guard let session = activeSession, !session.items.isEmpty else { return 0 }
        return Double(session.items.filter { isItemCompleted($0) }.count) / Double(session.items.count)
    }

    @discardableResult
    public func tapCurrentItem() -> V2AthkarHapticEvent? {
        guard let session = activeSession, session.items.indices.contains(currentIndex) else { return nil }
        let item = session.items[currentIndex]
        let current = completedCount(for: item)
        guard current < item.countTarget else {
            advanceToNextIncomplete(in: session)
            return nil
        }

        let updated = current + 1
        tapCounts[item.id] = updated
        persistTapCounts()

        let event: V2AthkarHapticEvent
        if updated >= item.countTarget {
            if session.items.allSatisfy({ isItemCompleted($0) }) {
                completedCollectionIds.insert(session.id)
                persistCompletedCollections()
                event = .collectionCompleted
            } else {
                event = .itemCompleted
                advanceToNextIncomplete(in: session)
            }
        } else {
            event = .tap
        }
        lastHapticEvent = event
        return event
    }

    public func resetCurrentItem() {
        guard let item = currentItem, let session = activeSession else { return }
        tapCounts[item.id] = 0
        completedCollectionIds.remove(session.id)
        persistTapCounts()
        persistCompletedCollections()
    }

    public func resetActiveSession() {
        guard let session = activeSession else { return }
        for item in session.items { tapCounts[item.id] = 0 }
        completedCollectionIds.remove(session.id)
        currentIndex = 0
        persistTapCounts()
        persistCompletedCollections()
    }

    public func toggleFavorite(itemId: String) {
        if favoriteItemIds.contains(itemId) { favoriteItemIds.remove(itemId) }
        else { favoriteItemIds.insert(itemId) }
        defaults.set(Array(favoriteItemIds).sorted(), forKey: StorageKey.favorites)
    }

    public func isFavorite(itemId: String) -> Bool { favoriteItemIds.contains(itemId) }

    public func formattedNumber(_ value: Int, useArabicIndic: Bool) -> String {
        DigitFormatter.format("\(value)", useArabicIndic: useArabicIndic)
    }

    public func formattedStep(useArabicIndic: Bool) -> String {
        guard let session = activeSession, !session.items.isEmpty else {
            return DigitFormatter.format("0 / 0", useArabicIndic: useArabicIndic)
        }
        return DigitFormatter.format("\(currentIndex + 1) / \(session.items.count)", useArabicIndic: useArabicIndic)
    }

    private func advanceToNextIncomplete(in session: V2AthkarActiveSession) {
        if currentIndex + 1 < session.items.count { currentIndex += 1 }
        else if let firstIncomplete = session.items.firstIndex(where: { !isItemCompleted($0) }) { currentIndex = firstIncomplete }
    }

    private func persistTapCounts() {
        if let encoded = try? JSONEncoder().encode(tapCounts) {
            defaults.set(encoded, forKey: StorageKey.tapsPrefix + dayKey)
        }
    }

    private func persistCompletedCollections() {
        defaults.set(Array(completedCollectionIds).sorted(), forKey: StorageKey.completedPrefix + dayKey)
    }

    private static func makeDayKey(for date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", locale: DigitFormatter.posixLocale, c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }
}

// MARK: - Canonical Offline Corpus (Daily Collections + 7 Hisnul Muslim Groups)

private extension V2AthkarViewModel {
    static func curatedItems(for collection: V2AthkarCollectionKind) -> [V2AthkarItem] {
        switch collection {
        case .morning:
            return [
                V2AthkarItem(id: "morning-kursi", categoryId: "morning", titleAr: "آية الكرسي", titleEn: "Ayat al-Kursi", textAr: "اللَّهُ لَا إِلَـٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ ۚ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ", transliteration: "Allahu la ilaha illa Huwal-Hayyul-Qayyum...", translationEn: "Allah — there is no deity except Him, the Ever-Living, the Sustainer of all existence.", sourceAr: "البقرة: ٢٥٥ • رواه النسائي", sourceEn: "Al-Baqarah 2:255 • An-Nasa'i", countTarget: 1),
                V2AthkarItem(id: "morning-asbahna", categoryId: "morning", titleAr: "أصبحنا وأصبح الملك لله", titleEn: "Morning Praise", textAr: "أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ", transliteration: "Asbahna wa asbahal-mulku lillah, walhamdulillahi...", translationEn: "We have reached the morning and at this very time all sovereignty belongs to Allah.", sourceAr: "صحيح مسلم", sourceEn: "Sahih Muslim", countTarget: 1),
                V2AthkarItem(id: "morning-tasbih", categoryId: "morning", titleAr: "سبحان الله وبحمده", titleEn: "SubhanAllah wa bihamdih", textAr: "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", transliteration: "SubhanAllahi wa bihamdihi", translationEn: "Glory is to Allah and praise is to Him.", sourceAr: "صحيح مسلم", sourceEn: "Sahih Muslim", countTarget: 3)
            ]
        case .evening:
            return [
                V2AthkarItem(id: "evening-amsayna", categoryId: "evening", titleAr: "أمسينا وأمسى الملك لله", titleEn: "Evening Praise", textAr: "أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ", transliteration: "Amsayna wa amsal-mulku lillah, walhamdulillahi...", translationEn: "We have reached the evening and at this very time all sovereignty belongs to Allah.", sourceAr: "صحيح مسلم", sourceEn: "Sahih Muslim", countTarget: 1),
                V2AthkarItem(id: "evening-protection", categoryId: "evening", titleAr: "بسم الله الذي لا يضر مع اسمه شيء", titleEn: "Protection from Harm", textAr: "بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ", transliteration: "Bismillahil-ladhi la yadurru ma'as-mihi shay'un...", translationEn: "In the name of Allah with whose name nothing on earth or in heaven can cause harm.", sourceAr: "أبو داود والترمذي", sourceEn: "Abu Dawud & At-Tirmidhi", countTarget: 3)
            ]
        case .sleep:
            return [
                V2AthkarItem(id: "sleep-bismika", categoryId: "sleep", titleAr: "باسمك اللهم أموت وأحيا", titleEn: "Before Sleeping", textAr: "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا", transliteration: "Bismika Allahumma amutu wa ahya", translationEn: "In Your name, O Allah, I die and I live.", sourceAr: "صحيح البخاري", sourceEn: "Sahih al-Bukhari", countTarget: 1),
                V2AthkarItem(id: "sleep-qini", categoryId: "sleep", titleAr: "اللهم قني عذابك", titleEn: "Protection on Resurrection", textAr: "اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ", transliteration: "Allahumma qini 'adhabaka yawma tab'athu 'ibadak", translationEn: "O Allah, protect me from Your punishment on the Day You resurrect Your servants.", sourceAr: "أبو داود والترمذي", sourceEn: "Abu Dawud & At-Tirmidhi", countTarget: 3)
            ]
        case .afterPrayer:
            return [
                V2AthkarItem(id: "after-prayer-istighfar", categoryId: "after_prayer", titleAr: "الاستغفار بعد السلام", titleEn: "Seeking Forgiveness", textAr: "أَسْتَغْفِرُ اللَّهَ", transliteration: "Astaghfirullah", translationEn: "I seek the forgiveness of Allah.", sourceAr: "صحيح مسلم", sourceEn: "Sahih Muslim", countTarget: 3),
                V2AthkarItem(id: "after-prayer-salam", categoryId: "after_prayer", titleAr: "اللهم أنت السلام", titleEn: "Source of Peace", textAr: "اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ", transliteration: "Allahumma Antas-Salam wa minkas-salam...", translationEn: "O Allah, You are Peace and from You comes peace. Blessed are You, O Possessor of majesty and honor.", sourceAr: "صحيح مسلم", sourceEn: "Sahih Muslim", countTarget: 1)
            ]
        case .ruqyah:
            return [
                V2AthkarItem(id: "ruqyah-fatihah", categoryId: "ruqyah", titleAr: "سورة الفاتحة", titleEn: "Surah Al-Fatihah", textAr: "بِسْمِ اللَّهِ الرَّحْمَـٰنِ الرَّحِيمِ ۝ الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ", transliteration: "Bismillahir-Rahmanir-Rahim. Al-hamdu lillahi Rabbil-'alamin...", translationEn: "In the name of Allah, the Most Gracious, the Most Merciful. All praise is due to Allah, Lord of the worlds.", sourceAr: "صحيح البخاري", sourceEn: "Sahih al-Bukhari", countTarget: 3),
                V2AthkarItem(id: "ruqyah-shifa", categoryId: "ruqyah", titleAr: "أذهب الباس رب الناس", titleEn: "Prophetic Healing Supplication", textAr: "اللَّهُمَّ رَبَّ النَّاسِ أَذْهِبِ الْبَاسَ، اشْفِ أَنْتَ الشَّافِي، لَا شِفَاءَ إِلَّا شِفَاؤُكَ", transliteration: "Allahumma Rabban-nasi adhhibil-ba'sa, ishfi Antash-Shafi...", translationEn: "O Allah, Lord of mankind, remove the affliction and heal, for You are the Healer.", sourceAr: "متفق عليه", sourceEn: "Bukhari & Muslim", countTarget: 3)
            ]
        }
    }

    static func buildCanonicalHisnulGroups() -> [V2HisnulGroup] {
        V2HisnulGroupID.allCases
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { g in
                V2HisnulGroup(groupId: g, nameAr: g.nameAr, nameEn: g.nameEn, systemImage: g.systemImage, sortOrder: g.sortOrder, items: hisnulItems(for: g))
            }
    }

    static func hisnulItems(for groupId: V2HisnulGroupID) -> [V2AthkarItem] {
        switch groupId {
        case .morningEvening:
            return curatedItems(for: .morning) + curatedItems(for: .evening)
        case .prayerMosque:
            return curatedItems(for: .afterPrayer) + [
                V2AthkarItem(id: "hisn-mosque-enter", categoryId: groupId.rawValue, titleAr: "دعاء دخول المسجد", titleEn: "Entering the Mosque", textAr: "اللَّهُمَّ افْتَحْ لِي أَبْوَابَ رَحْمَتِكَ", transliteration: "Allahummaf-tah li abwaba rahmatik", translationEn: "O Allah, open for me the doors of Your mercy.", sourceAr: "صحيح مسلم", sourceEn: "Sahih Muslim", countTarget: 1)
            ]
        case .sleepWaking:
            return curatedItems(for: .sleep) + [
                V2AthkarItem(id: "hisn-waking", categoryId: groupId.rawValue, titleAr: "دعاء الاستيقاظ من النوم", titleEn: "Upon Waking", textAr: "الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ", transliteration: "Al-hamdu lillahil-ladhi ahyana ba'da ma amatana wa ilayhin-nushur", translationEn: "All praise is for Allah who gave us life after having taken it from us and unto Him is the resurrection.", sourceAr: "صحيح البخاري", sourceEn: "Sahih al-Bukhari", countTarget: 1)
            ]
        case .dailyHome:
            return [
                V2AthkarItem(id: "hisn-home-leave", categoryId: groupId.rawValue, titleAr: "دعاء الخروج من المنزل", titleEn: "Leaving the Home", textAr: "بِسْمِ اللَّهِ، تَوَكَّلْتُ عَلَى اللَّهِ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ", transliteration: "Bismillahi tawakkaltu 'alallah, wa la hawla wa la quwwata illa billah", translationEn: "In the name of Allah, I place my trust in Allah, and there is no might nor power except with Allah.", sourceAr: "أبو داود والترمذي", sourceEn: "Abu Dawud & At-Tirmidhi", countTarget: 1)
            ]
        case .distressRuqyah:
            return curatedItems(for: .ruqyah) + [
                V2AthkarItem(id: "hisn-distress", categoryId: groupId.rawValue, titleAr: "دعاء الكرب", titleEn: "Supplication in Distress", textAr: "لَا إِلَهَ إِلَّا أَنْتَ سُبْحَانَكَ إِنِّي كُنْتُ مِنَ الظَّالِمِينَ", transliteration: "La ilaha illa Anta subhanaka inni kuntu minaz-zalimin", translationEn: "There is no deity except You; exalted are You. Indeed, I have been of the wrongdoers.", sourceAr: "الترمذي • صحيح", sourceEn: "At-Tirmidhi • Sahih", countTarget: 3)
            ]
        case .travelWeather:
            return [
                V2AthkarItem(id: "hisn-travel", categoryId: groupId.rawValue, titleAr: "دعاء السفر", titleEn: "Supplication for Travel", textAr: "سُبْحَانَ الَّذِي سَخَّرَ لَنَا هَـٰذَا وَمَا كُنَّا لَهُ مُقْرِنِينَ وَإِنَّا إِلَىٰ رَبِّنَا لَمُنقَلِبُونَ", transliteration: "Subhanal-ladhi sakhkhara lana hadha wa ma kunna lahu muqrinin...", translationEn: "Glory is to Him Who has provided this for us though we could never have had it by our efforts.", sourceAr: "صحيح مسلم", sourceEn: "Sahih Muslim", countTarget: 1),
                V2AthkarItem(id: "hisn-rain", categoryId: groupId.rawValue, titleAr: "دعاء نزول المطر", titleEn: "When It Rains", textAr: "اللَّهُمَّ صَيِّبًا نَافِعًا", transliteration: "Allahumma sayyiban nafi'a", translationEn: "O Allah, make it a beneficial downpour.", sourceAr: "صحيح البخاري", sourceEn: "Sahih al-Bukhari", countTarget: 1)
            ]
        case .praiseIstighfar:
            return [
                V2AthkarItem(id: "hisn-sayyid-istighfar", categoryId: groupId.rawValue, titleAr: "سيد الاستغفار", titleEn: "Master of Istighfar", textAr: "اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ", transliteration: "Allahumma Anta Rabbi la ilaha illa Anta, khalaqtani wa ana 'abduka...", translationEn: "O Allah, You are my Lord, none has the right to be worshipped except You. You created me and I am Your servant.", sourceAr: "صحيح البخاري", sourceEn: "Sahih al-Bukhari", countTarget: 1),
                V2AthkarItem(id: "hisn-tahlil", categoryId: groupId.rawValue, titleAr: "التهليل والتحميد", titleEn: "Tahlil & Praise", textAr: "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", transliteration: "La ilaha illallahu wahdahu la sharika lah...", translationEn: "None has the right to be worshipped except Allah alone without partner; to Him belongs all sovereignty and praise.", sourceAr: "متفق عليه", sourceEn: "Bukhari & Muslim", countTarget: 10)
            ]
        }
    }
}
