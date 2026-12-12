// ============================================================================
// V2MushafViewModel.swift — 604-page Mushaf Reader state, RTL paging contract,
// Clean Mode, Reflow/Dynamic Type, Hifz hide/reveal, offline Tafsir Al-Muyassar
// + EN translation lookup, and CoreAPI bookmark / Continue Reading sync.
// ============================================================================

import Combine
import CoreGraphics
import Foundation

// MARK: - Reading Modes, Swipe Contract & Page Models

public enum V2MushafReadingMode: String, CaseIterable, Codable, Sendable {
    case qpc15Line = "qpc_15_line"
    case reflowDynamicType = "reflow_dynamic_type"

    public var label: String { self == .qpc15Line ? "15-Line Mushaf" : "Reflow" }
    public var systemImage: String { self == .qpc15Line ? "book.pages" : "textformat.size" }
}

public enum V2MushafSwipeDirection: Equatable, Sendable {
    /// Physical left-to-right drag on screen: advances to next page (page + 1) in RTL Mushaf.
    case leftToRight
    /// Physical right-to-left drag on screen: retreats to previous page (page - 1) in RTL Mushaf.
    case rightToLeft
}

public enum V2MushafLineKind: String, Codable, Equatable, Sendable {
    case surahHeader = "surah_name"
    case bismillah
    case ayahLine = "text"
    case blank
}

public struct V2MushafAyah: Identifiable, Equatable, Sendable {
    public var id: UInt32 { ayahNumber }
    public let ayahNumber: UInt32
    public let surah: UInt32
    public let numberInSurah: UInt32
    public let page: Int
    public let surahNameAr: String
    public let surahNameEn: String
    /// Pure Unicode Uthmani script (`text_qpc_hafs`) — zero PUA codepoints.
    public let textQPCHafs: String
    /// Page-specific QPC1 glyph codes (`code_v1`) used only when page `.ttf` is loaded.
    public let codeV1Glyphs: String

    public init(ayahNumber: UInt32, surah: UInt32, numberInSurah: UInt32, page: Int, surahNameAr: String, surahNameEn: String, textQPCHafs: String, codeV1Glyphs: String) {
        self.ayahNumber = ayahNumber; self.surah = surah; self.numberInSurah = numberInSurah; self.page = page
        self.surahNameAr = surahNameAr; self.surahNameEn = surahNameEn; self.textQPCHafs = textQPCHafs; self.codeV1Glyphs = codeV1Glyphs
    }

    public var attributionEn: String { "\(surahNameEn) \(surah):\(numberInSurah)" }
    public var attributionAr: String { "\(surahNameAr) • آية \(DigitFormatter.toArabicIndic("\(numberInSurah)"))" }
}

public struct V2MushafLineAyahRange: Equatable, Sendable {
    public let ayahNumber: Int
    /// Exact UTF-16 range (`location..<end`) within `V2MushafLine.codeV1Glyphs`.
    public let codeV1UTF16Range: Range<Int>
    /// Exact UTF-16 range (`location..<end`) within raw `V2MushafLine.textQPCHafs`.
    public let textUTF16Range: Range<Int>

    public init(ayahNumber: Int, codeV1UTF16Range: Range<Int>, textUTF16Range: Range<Int>) {
        self.ayahNumber = ayahNumber
        self.codeV1UTF16Range = codeV1UTF16Range
        self.textUTF16Range = textUTF16Range
    }
}

public struct V2MushafLine: Identifiable, Equatable, Sendable {
    public var id: Int { lineNumber }
    public let lineNumber: Int
    public let kind: V2MushafLineKind
    public let ayahNumbers: [UInt32]
    public let codeV1Glyphs: String
    public let textQPCHafs: String
    public let surahTitleAr: String?
    /// Exact per-ayah UTF-16 ranges in logical reading order, derived directly from `mushaf_words`.
    public let ayahRanges: [V2MushafLineAyahRange]

    public init(
        lineNumber: Int,
        kind: V2MushafLineKind,
        ayahNumbers: [UInt32],
        codeV1Glyphs: String,
        textQPCHafs: String,
        surahTitleAr: String? = nil,
        ayahRanges: [V2MushafLineAyahRange] = []
    ) {
        self.lineNumber = lineNumber; self.kind = kind; self.ayahNumbers = ayahNumbers
        self.codeV1Glyphs = codeV1Glyphs; self.textQPCHafs = textQPCHafs
        self.surahTitleAr = surahTitleAr; self.ayahRanges = ayahRanges
    }
}

public struct V2MushafPageData: Identifiable, Equatable, Sendable {
    public var id: Int { pageNumber }
    public let pageNumber: Int
    public let juz: Int
    public let hizb: Int
    public let surahNumber: UInt32
    public let surahNameAr: String
    public let surahNameEn: String
    /// Always 15 lines (1...15) matching canonical Madinah 15-line QPC1 geometry.
    public let lines: [V2MushafLine]
    public let ayahs: [V2MushafAyah]
}

public struct V2AyahTafsirEntry: Equatable, Sendable {
    public let ayahNumber: UInt32
    public let surah: UInt32
    public let numberInSurah: UInt32
    public let tafsirMuyassarAr: String
    public let tafsirSourceAr: String
    public let translationEn: String
    public let translationSourceEn: String

    public init(ayahNumber: UInt32, surah: UInt32, numberInSurah: UInt32, tafsirMuyassarAr: String, tafsirSourceAr: String = "التفسير الميسر", translationEn: String, translationSourceEn: String = "Saheeh International (Offline)") {
        self.ayahNumber = ayahNumber; self.surah = surah; self.numberInSurah = numberInSurah
        self.tafsirMuyassarAr = tafsirMuyassarAr; self.tafsirSourceAr = tafsirSourceAr
        self.translationEn = translationEn; self.translationSourceEn = translationSourceEn
    }
}

// MARK: - Mushaf Reader ViewModel

@MainActor
public final class V2MushafViewModel: ObservableObject {
    public static let minPage: Int = V2QPC1FontCache.minPage
    public static let maxPage: Int = V2QPC1FontCache.maxPage
    public static let ayahHighlightsStorageKey: String = "sadaqa.v2.mushaf.ayahHighlights"

    private let core: any CoreAPI
    private let contentProvider: any V2MushafContentProvider
    private let userDefaults: UserDefaults
    public let fontCache: V2QPC1FontCache
    public let ayahNotesStore: V2AyahNotesStore
    public var onProgressSynced: (@MainActor () -> Void)?

    @Published public private(set) var currentPage: Int
    @Published public var readingMode: V2MushafReadingMode = .qpc15Line
    @Published public var isCleanMode: Bool = false
    @Published public var isHifzMode: Bool = false
    @Published public private(set) var revealedHifzAyahs: Set<UInt32> = []
    @Published public private(set) var bookmarks: [CoreBookmarkRecord] = []
    @Published public private(set) var ayahHighlights: [UInt32: String] = [:]
    @Published public var selectedAyahForSheet: V2MushafAyah?
    @Published public private(set) var activePageData: V2MushafPageData
    @Published public private(set) var ephemeralSunnahSession: V2EphemeralSunnahSession?
    @Published public private(set) var undoJumpAnchorPage: Int?

    private var pageCache: [Int: V2MushafPageData] = [:]
    private let pagePrefetchQueue = DispatchQueue(label: "app.sadaqa.v2.mushaf.pageDataPrefetch", qos: .userInitiated)
    private var undoJumpTracker = V2MushafUndoJumpTracker()
    private var notesCancellable: AnyCancellable?

    public init(
        core: any CoreAPI,
        fontCache: V2QPC1FontCache = V2QPC1FontCache(),
        contentProvider: (any V2MushafContentProvider)? = nil,
        initialPage: Int? = nil,
        userDefaults: UserDefaults = .standard,
        onProgressSynced: (@MainActor () -> Void)? = nil
    ) {
        self.core = core
        self.fontCache = fontCache
        self.userDefaults = userDefaults
        self.ayahNotesStore = V2AyahNotesStore(defaults: userDefaults)
        let resolvedProvider = contentProvider ?? V2OfflineMushafContentProvider(core: core)
        self.contentProvider = resolvedProvider
        self.onProgressSynced = onProgressSynced

        let storedPage = (try? core.getReadingProgress()).map { Int($0.page) }
        let startPage = V2QPC1FontCache.clampedPage(initialPage ?? storedPage ?? 1)
        let firstData = resolvedProvider.loadPage(startPage)

        self.currentPage = startPage
        self.activePageData = firstData
        self.pageCache[startPage] = firstData
        self.bookmarks = (try? core.listBookmarks()) ?? []
        self.ayahHighlights = Self.loadAyahHighlights(from: userDefaults)
        self.notesCancellable = self.ayahNotesStore.objectWillChange.sink { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.objectWillChange.send()
            }
        }
        prefetchAdjacentPagesAsync(around: startPage)
    }

    // MARK: - RTL Page Navigation (1...604)

    /// Advances to the next page (page + 1) — triggered by a physical left-to-right swipe in RTL Mushaf.
    public func advancePage() { goToPage(currentPage + 1) }

    /// Retreats to the previous page (page - 1) — triggered by a physical right-to-left swipe in RTL Mushaf.
    public func retreatPage() { goToPage(currentPage - 1) }

    public func handleHorizontalSwipe(_ direction: V2MushafSwipeDirection) {
        switch direction {
        case .leftToRight: advancePage()
        case .rightToLeft: retreatPage()
        }
    }

    public func handleSwipeTranslation(horizontalDelta: CGFloat, threshold: CGFloat = 44) {
        if horizontalDelta >= threshold {
            handleHorizontalSwipe(.leftToRight)
        } else if horizontalDelta <= -threshold {
            handleHorizontalSwipe(.rightToLeft)
        }
    }

    public func goToPage(_ page: Int, persistProgress: Bool = true, recordUndoAnchor: Bool = true) {
        let previousPage = currentPage
        let clamped = V2QPC1FontCache.clampedPage(page)
        let changed = clamped != previousPage
        if recordUndoAnchor && changed {
            undoJumpTracker.recordJump(from: previousPage, to: clamped)
            undoJumpAnchorPage = undoJumpTracker.anchorPage
        }
        currentPage = clamped

        let data = pageData(for: clamped)
        activePageData = data
        if changed { revealedHifzAyahs.removeAll() }

        prefetchAdjacentPagesAsync(around: clamped)
        if var sunnah = ephemeralSunnahSession {
            // Isolated ephemeral Sunnah slot: track Sunnah page locally, NEVER overwrite primary Khatmah Wird.
            sunnah.sunnahPage = clamped
            ephemeralSunnahSession = sunnah
            return
        }
        if persistProgress { syncReadingProgress(for: data) }
    }

    /// 1-tap Green Undo-Jump Back: returns to the recorded reading anchor prior to a >2 page jump.
    @discardableResult
    public func undoJump() -> Bool {
        guard let anchor = undoJumpTracker.consumeUndoJump() else { return false }
        undoJumpAnchorPage = nil
        goToPage(anchor, persistProgress: true, recordUndoAnchor: false)
        return true
    }

    public func clearUndoJumpAnchor() {
        undoJumpTracker.clear()
        undoJumpAnchorPage = nil
    }

    /// Set of currently bookmarked page numbers (used by the RTL Ruler Tick Scrubber for gold diamonds).
    public var bookmarkedPages: Set<Int> {
        Set(bookmarks.filter { !$0.deleted }.map { Int($0.page) })
    }

    /// Offline FTS5 Quran ayah search via local CoreAPI (zero network).
    public func searchAyahs(query: String, limit: UInt32 = 30) -> [CoreAyahSearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return (try? core.searchAyahs(query: trimmed, limit: limit)) ?? []
    }

    /// First 5-6 words of a page for the Floating Ayah Preview Bubble during scrubbing/browsing.
    public func ayahPreviewSnippet(forPage page: Int, maxWords: Int = 6) -> String {
        let data = pageData(for: page)
        let raw = data.lines.first(where: { $0.kind == .ayahLine && !$0.textQPCHafs.isEmpty })?.textQPCHafs
            ?? data.ayahs.first?.textQPCHafs
            ?? ""
        let words = raw.split(whereSeparator: { $0.isWhitespace })
        guard !words.isEmpty else { return data.surahNameAr }
        let prefixWords = words.prefix(max(1, maxWords)).joined(separator: " ")
        return words.count > maxWords ? "\(prefixWords)…" : prefixWords
    }

    /// Opens a Sunnah reading (e.g. Friday Surah Al-Kahf p. 293) in an isolated ephemeral bookmark slot
    /// without overwriting the user's primary daily Khatmah page.
    public func openEphemeralSunnahReading(
        page: Int = V2JumuahKahfPolicy.alKahfStartPage,
        labelAr: String = "سورة الكهف · الجمعة",
        labelEn: String = "Surah Al-Kahf · Friday"
    ) {
        let primaryPage = ephemeralSunnahSession?.returnWirdPage
            ?? (try? core.getReadingProgress()).map { Int($0.page) }
            ?? currentPage
        let targetPage = V2QPC1FontCache.clampedPage(page)
        ephemeralSunnahSession = V2EphemeralSunnahSession(
            returnWirdPage: primaryPage, sunnahPage: targetPage,
            labelAr: labelAr, labelEn: labelEn, isReturnChipDismissed: false
        )
        goToPage(targetPage, persistProgress: false)
    }

    /// Returns from the ephemeral Sunnah slot back to the untouched primary daily Khatmah page.
    public func returnToPrimaryWird() {
        guard let session = ephemeralSunnahSession else { return }
        ephemeralSunnahSession = nil
        goToPage(session.returnWirdPage, persistProgress: false)
    }

    /// Hides the floating "العودة إلى وردك" chip while keeping ephemeral bookmark isolation active.
    public func dismissEphemeralReturnChip() {
        guard var session = ephemeralSunnahSession else { return }
        session.isReturnChipDismissed = true
        ephemeralSunnahSession = session
    }

    /// Explicitly opens a primary Khatmah page, clearing any ephemeral Sunnah session first.
    public func openPrimaryWirdPage(_ page: Int) {
        ephemeralSunnahSession = nil
        goToPage(page, persistProgress: true)
    }

    public func pageData(for page: Int) -> V2MushafPageData {
        let clamped = V2QPC1FontCache.clampedPage(page)
        if let cached = pageCache[clamped] { return cached }
        let loaded = contentProvider.loadPage(clamped)
        pageCache[clamped] = loaded
        return loaded
    }

    public func cachedPageData(for page: Int) -> V2MushafPageData? {
        pageCache[V2QPC1FontCache.clampedPage(page)]
    }

    public func cachedPagesSnapshot(for pages: [Int]) -> [Int: V2MushafPageData] {
        var result: [Int: V2MushafPageData] = [:]
        result.reserveCapacity(pages.count)
        for page in pages {
            let clamped = V2QPC1FontCache.clampedPage(page)
            if let data = pageCache[clamped] { result[clamped] = data }
        }
        return result
    }

    public func storePrefetchedPageData(_ data: V2MushafPageData) {
        pageCache[data.pageNumber] = data
        if pageCache.count > 32 {
            let anchor = currentPage
            let stale = pageCache.keys.filter { abs($0 - anchor) > 8 }
            for key in stale { pageCache.removeValue(forKey: key) }
        }
    }

    public func makeBackgroundPageLoader() -> @Sendable (Int) -> V2MushafPageData {
        let provider = contentProvider
        return { page in provider.loadPage(page) }
    }

    public func prefetchAdjacentPagesAsync(
        around page: Int,
        radius: Int = V2QPC1FontCache.defaultPrefetchRadius,
        completion: (@Sendable () -> Void)? = nil
    ) {
        let center = V2QPC1FontCache.clampedPage(page)
        fontCache.prefetchAsync(around: center)
        let window = V2QPC1FontCache.prefetchWindow(around: center, radius: radius)
        let missing = window.filter { pageCache[$0] == nil }
        guard !missing.isEmpty else {
            completion?()
            return
        }
        let provider = contentProvider
        pagePrefetchQueue.async { [weak self] in
            let loaded = missing.map { provider.loadPage($0) }
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    if let self {
                        for data in loaded { self.storePrefetchedPageData(data) }
                    }
                    completion?()
                }
            }
        }
    }

    // MARK: - Reading Modes, Clean Mode & Hifz Hide/Reveal

    public func toggleCleanMode() { isCleanMode.toggle() }
    public func setCleanMode(_ enabled: Bool) { isCleanMode = enabled }
    public func toggleReadingMode() { readingMode = (readingMode == .qpc15Line) ? .reflowDynamicType : .qpc15Line }
    public func setReadingMode(_ mode: V2MushafReadingMode) { readingMode = mode }
    public func toggleHifzMode() { setHifzMode(!isHifzMode) }

    public func setHifzMode(_ enabled: Bool) {
        isHifzMode = enabled
        revealedHifzAyahs.removeAll()
    }

    public func isAyahHiddenByHifz(_ ayahNumber: UInt32) -> Bool {
        isHifzMode && !revealedHifzAyahs.contains(ayahNumber)
    }

    public func toggleHifzReveal(for ayahNumber: UInt32) {
        guard isHifzMode else { return }
        if revealedHifzAyahs.contains(ayahNumber) {
            revealedHifzAyahs.remove(ayahNumber)
        } else {
            revealedHifzAyahs.insert(ayahNumber)
        }
    }

    public func revealAllHifzAyahsOnCurrentPage() {
        guard isHifzMode else { return }
        revealedHifzAyahs.formUnion(activePageData.ayahs.map(\.ayahNumber))
    }

    public func hideAllHifzAyahs() { revealedHifzAyahs.removeAll() }

    // MARK: - Offline Tafsir, Bookmarks & Continue Reading Sync

    public func tafsirAndTranslation(for ayah: V2MushafAyah) -> V2AyahTafsirEntry {
        contentProvider.loadTafsirAndTranslation(for: ayah)
    }

    public func isBookmarked(page: Int? = nil, ayahNumber: UInt32? = nil) -> Bool {
        let targetPage = UInt32(V2QPC1FontCache.clampedPage(page ?? currentPage))
        return bookmarks.contains { bm in
            !bm.deleted && bm.page == targetPage && (ayahNumber == nil || bm.ayahNumber == ayahNumber)
        }
    }

    public func toggleBookmark(ayah: V2MushafAyah? = nil, now: Date = Date()) {
        let targetPage = UInt32(ayah?.page ?? currentPage)
        let targetAyah = ayah?.ayahNumber ?? activePageData.ayahs.first?.ayahNumber
        let uuid = targetAyah.map { "bm-p\(targetPage)-a\($0)" } ?? "bm-p\(targetPage)"
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        let existing = bookmarks.first { $0.uuid == uuid }
        let label = ayah?.attributionAr ?? activePageData.surahNameAr

        let record = CoreBookmarkRecord(
            uuid: uuid,
            page: targetPage,
            lineNumber: 1,
            ayahNumber: targetAyah,
            labelAr: label,
            createdAt: existing?.createdAt ?? nowMs,
            updatedAt: nowMs,
            deleted: existing != nil
        )
        try? core.upsertBookmark(record)
        bookmarks = (try? core.listBookmarks()) ?? []
    }

    // MARK: - Ayah Highlights (UserDefaults-persisted)

    public func ayahNote(for ayah: V2MushafAyah) -> V2AyahNote? {
        ayahNotesStore.note(for: Int(ayah.surah), ayah: Int(ayah.numberInSurah))
    }

    public func ayahNotes(onPage page: Int) -> [V2AyahNote] {
        ayahNotesStore.notes(onPage: page)
    }

    @discardableResult
    public func upsertAyahNote(for ayah: V2MushafAyah, text: String, now: Date = Date()) -> V2AyahNote? {
        ayahNotesStore.upsert(
            surah: Int(ayah.surah),
            ayah: Int(ayah.numberInSurah),
            page: ayah.page,
            text: text,
            now: now
        )
    }

    public func deleteAyahNote(for ayah: V2MushafAyah) {
        ayahNotesStore.delete(surah: Int(ayah.surah), ayah: Int(ayah.numberInSurah))
    }

    public func reloadAyahNotes() {
        ayahNotesStore.reload()
    }

    public func highlightHex(for ayahNumber: UInt32) -> String? {
        ayahHighlights[ayahNumber]
    }

    public func setHighlight(hex: String?, for ayahNumber: UInt32) {
        let trimmed = hex?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            ayahHighlights.removeValue(forKey: ayahNumber)
        } else {
            ayahHighlights[ayahNumber] = trimmed
        }
        let encoded = Dictionary(uniqueKeysWithValues: ayahHighlights.map { (String($0.key), $0.value) })
        userDefaults.set(encoded, forKey: Self.ayahHighlightsStorageKey)
    }

    private static func loadAyahHighlights(from defaults: UserDefaults) -> [UInt32: String] {
        guard let raw = defaults.dictionary(forKey: ayahHighlightsStorageKey) as? [String: String] else {
            return [:]
        }
        var parsed: [UInt32: String] = [:]
        parsed.reserveCapacity(raw.count)
        for (key, value) in raw {
            if let ayahNumber = UInt32(key), !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parsed[ayahNumber] = value
            }
        }
        return parsed
    }

    private func syncReadingProgress(for data: V2MushafPageData, now: Date = Date()) {
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        let progress = CoreUserProgress(
            uuid: "mushaf-wird-progress",
            page: UInt32(data.pageNumber),
            lineNumber: 1,
            surah: data.surahNumber,
            ayahNumber: data.ayahs.first?.ayahNumber,
            updatedAt: nowMs
        )
        try? core.saveReadingProgress(progress)
        onProgressSynced?()
    }
}
