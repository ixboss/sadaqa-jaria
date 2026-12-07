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

public struct V2AthkarCompletionSummary: Equatable, Sendable {
    public let sessionId: String
    public let titleAr: String
    public let titleEn: String
    public let completedItemsCount: Int
    public let totalRecitationsCount: Int

    public init(
        sessionId: String,
        titleAr: String,
        titleEn: String,
        completedItemsCount: Int,
        totalRecitationsCount: Int
    ) {
        self.sessionId = sessionId
        self.titleAr = titleAr
        self.titleEn = titleEn
        self.completedItemsCount = completedItemsCount
        self.totalRecitationsCount = totalRecitationsCount
    }
}

// MARK: - ViewModel

@MainActor
public final class V2AthkarViewModel: ObservableObject {
    /// Checkmark bounce beat duration (350-450ms) before RTL spring auto-advance.
    public static let completionBeatDuration: TimeInterval = 0.40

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
    private var collectionItemsCache: [String: [V2AthkarItem]] = [:]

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
    @Published public private(set) var isPresentingCompletionSummary: Bool = false
    @Published public private(set) var completionSummary: V2AthkarCompletionSummary?
    @Published public private(set) var pendingAutoAdvanceItemId: String?
    @Published public private(set) var pendingCompletionSummary: Bool = false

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
        self.hisnulGroups = Self.loadHisnulGroups(from: core)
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
        let key = collection.rawValue
        if let cached = collectionItemsCache[key] { return cached }
        let loaded = Self.loadItems(from: core, categoryKey: key, fallbackTitleEn: collection.titleEn)
        collectionItemsCache[key] = loaded
        return loaded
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
        isPresentingCompletionSummary = false
        completionSummary = nil
        pendingAutoAdvanceItemId = nil
        pendingCompletionSummary = false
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

    public var isActiveSessionCompleted: Bool {
        guard let session = activeSession, !session.items.isEmpty else { return false }
        return session.items.allSatisfy { isItemCompleted($0) }
    }

    @discardableResult
    public func tapCurrentItem(deferAutoAdvance: Bool = false) -> V2AthkarHapticEvent? {
        guard let session = activeSession, session.items.indices.contains(currentIndex) else { return nil }
        let item = session.items[currentIndex]
        let current = completedCount(for: item)
        guard current < item.countTarget else {
            if session.items.allSatisfy({ isItemCompleted($0) }) {
                presentCompletionSummary(for: session)
            } else {
                advanceToNextIncomplete(in: session)
            }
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
                if deferAutoAdvance {
                    pendingAutoAdvanceItemId = item.id
                    pendingCompletionSummary = true
                } else {
                    presentCompletionSummary(for: session)
                }
            } else {
                event = .itemCompleted
                if deferAutoAdvance {
                    pendingAutoAdvanceItemId = item.id
                    pendingCompletionSummary = false
                } else {
                    advanceToNextIncomplete(in: session)
                }
            }
        } else {
            event = .tap
        }
        lastHapticEvent = event
        return event
    }

    /// Commits a deferred completion beat transition across ALL cards (including Quranic):
    /// advances to the next incomplete dhikr or enters Peak-End completion without clearing `activeSession`.
    @discardableResult
    public func commitPendingAutoAdvance() -> Bool {
        guard let session = activeSession else {
            cancelPendingAutoAdvance()
            return false
        }
        if pendingCompletionSummary {
            cancelPendingAutoAdvance()
            presentCompletionSummary(for: session)
            return true
        }
        guard pendingAutoAdvanceItemId != nil else { return false }
        pendingAutoAdvanceItemId = nil
        if session.items.allSatisfy({ isItemCompleted($0) }) {
            presentCompletionSummary(for: session)
        } else {
            advanceToNextIncomplete(in: session)
        }
        return true
    }

    public func cancelPendingAutoAdvance() {
        pendingAutoAdvanceItemId = nil
        pendingCompletionSummary = false
    }

    private func presentCompletionSummary(for session: V2AthkarActiveSession) {
        let totalRecitations = session.items.reduce(0) { $0 + $1.countTarget }
        completionSummary = V2AthkarCompletionSummary(
            sessionId: session.id,
            titleAr: session.titleAr,
            titleEn: session.titleEn,
            completedItemsCount: session.items.count,
            totalRecitationsCount: totalRecitations
        )
        isPresentingCompletionSummary = true
    }

    public func resetCurrentItem() {
        guard let item = currentItem, let session = activeSession else { return }
        tapCounts[item.id] = 0
        completedCollectionIds.remove(session.id)
        cancelPendingAutoAdvance()
        isPresentingCompletionSummary = false
        completionSummary = nil
        persistTapCounts()
        persistCompletedCollections()
    }

    public func resetActiveSession() {
        guard let session = activeSession else { return }
        for item in session.items { tapCounts[item.id] = 0 }
        completedCollectionIds.remove(session.id)
        currentIndex = 0
        cancelPendingAutoAdvance()
        isPresentingCompletionSummary = false
        completionSummary = nil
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

// MARK: - Live CoreAPI Corpus Mapping (Daily Collections + 7 Hisnul Muslim Groups)

private extension V2AthkarViewModel {
    static func mapRecord(_ rec: CoreAthkarItemRecord, fallbackTitleEn: String) -> V2AthkarItem {
        let source = rec.sourceAr?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let fadl = rec.fadlAr?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return V2AthkarItem(
            id: rec.itemId,
            categoryId: rec.categoryId,
            titleAr: rec.categoryNameAr.isEmpty ? "ذكر" : rec.categoryNameAr,
            titleEn: fallbackTitleEn,
            textAr: rec.textAr,
            transliteration: "",
            translationEn: fadl,
            sourceAr: source.isEmpty ? "حصن المسلم" : source,
            sourceEn: source.isEmpty ? "Hisnul Muslim" : "",
            countTarget: max(1, Int(rec.countTarget))
        )
    }

    static func loadItems(from core: any CoreAPI, categoryKey: String, fallbackTitleEn: String) -> [V2AthkarItem] {
        let records = (try? core.listAthkarByCategory(categoryKey: categoryKey)) ?? []
        let filtered = V2AthkarCategoryFilter.filterRecords(records, for: categoryKey)
        return filtered.map { mapRecord($0, fallbackTitleEn: fallbackTitleEn) }
    }

    static func loadHisnulGroups(from core: any CoreAPI) -> [V2HisnulGroup] {
        let coreGroups = (try? core.listAthkarGroups()) ?? []
        if !coreGroups.isEmpty {
            let mapped: [V2HisnulGroup] = coreGroups
                .sorted { $0.sortOrder < $1.sortOrder }
                .compactMap { g in
                    guard let gid = V2HisnulGroupID(rawValue: g.groupId) else { return nil }
                    let items = loadItems(from: core, categoryKey: g.groupId, fallbackTitleEn: g.nameEn)
                    return V2HisnulGroup(
                        groupId: gid,
                        nameAr: g.nameAr,
                        nameEn: g.nameEn,
                        systemImage: gid.systemImage,
                        sortOrder: Int(g.sortOrder),
                        items: items
                    )
                }
            if !mapped.isEmpty { return mapped }
        }
        return V2HisnulGroupID.allCases
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { gid in
                V2HisnulGroup(
                    groupId: gid,
                    nameAr: gid.nameAr,
                    nameEn: gid.nameEn,
                    systemImage: gid.systemImage,
                    sortOrder: gid.sortOrder,
                    items: loadItems(from: core, categoryKey: gid.rawValue, fallbackTitleEn: gid.nameEn)
                )
            }
    }
}
