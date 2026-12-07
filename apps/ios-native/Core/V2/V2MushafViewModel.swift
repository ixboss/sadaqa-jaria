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
        self.ayahNumber = ayahNumber
        self.surah = surah
        self.numberInSurah = numberInSurah
        self.page = page
        self.surahNameAr = surahNameAr
        self.surahNameEn = surahNameEn
        self.textQPCHafs = textQPCHafs
        self.codeV1Glyphs = codeV1Glyphs
    }

    public var attributionEn: String { "\(surahNameEn) \(surah):\(numberInSurah)" }
    public var attributionAr: String { "\(surahNameAr) • آية \(DigitFormatter.toArabicIndic("\(numberInSurah)"))" }
}

public struct V2MushafLine: Identifiable, Equatable, Sendable {
    public var id: Int { lineNumber }
    public let lineNumber: Int
    public let kind: V2MushafLineKind
    public let ayahNumbers: [UInt32]
    public let codeV1Glyphs: String
    public let textQPCHafs: String
    public let surahTitleAr: String?

    public init(lineNumber: Int, kind: V2MushafLineKind, ayahNumbers: [UInt32], codeV1Glyphs: String, textQPCHafs: String, surahTitleAr: String? = nil) {
        self.lineNumber = lineNumber
        self.kind = kind
        self.ayahNumbers = ayahNumbers
        self.codeV1Glyphs = codeV1Glyphs
        self.textQPCHafs = textQPCHafs
        self.surahTitleAr = surahTitleAr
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
        self.ayahNumber = ayahNumber
        self.surah = surah
        self.numberInSurah = numberInSurah
        self.tafsirMuyassarAr = tafsirMuyassarAr
        self.tafsirSourceAr = tafsirSourceAr
        self.translationEn = translationEn
        self.translationSourceEn = translationSourceEn
    }
}

// MARK: - Offline Content Provider Protocol (Zero Network)

public protocol V2MushafContentProvider: Sendable {
    func loadPage(_ page: Int) -> V2MushafPageData
    func loadTafsirAndTranslation(for ayah: V2MushafAyah) -> V2AyahTafsirEntry
}

public struct V2OfflineMushafContentProvider: V2MushafContentProvider {
    private let core: any CoreAPI

    public init(core: any CoreAPI) {
        self.core = core
    }

    public func loadPage(_ page: Int) -> V2MushafPageData {
        let p = V2QPC1FontCache.clampedPage(page)
        guard let record = try? core.getMushafPage(page: UInt32(p)) else {
            return V2MushafPageData(
                pageNumber: p,
                juz: min(30, max(1, ((p - 1) / 20) + 1)),
                hizb: min(60, max(1, ((p - 1) / 10) + 1)),
                surahNumber: 1,
                surahNameAr: "",
                surahNameEn: "",
                lines: Self.padTo15Lines([]),
                ayahs: []
            )
        }

        let codeByAyah = Dictionary(
            record.lines.compactMap { line -> (UInt32, String)? in
                guard let num = line.ayahNumber, !line.codeV1.isEmpty else { return nil }
                return (num, line.codeV1)
            },
            uniquingKeysWith: { first, second in first + " " + second }
        )

        let ayahs: [V2MushafAyah] = record.ayahs.map { a in
            let marker = " ﴿\(DigitFormatter.toArabicIndic("\(a.numberInSurah)"))﴾"
            let textWithMarker = a.textQpcHafs.contains("﴿") ? a.textQpcHafs : a.textQpcHafs + marker
            return V2MushafAyah(
                ayahNumber: a.ayahNumber,
                surah: a.surah,
                numberInSurah: a.numberInSurah,
                page: Int(a.page),
                surahNameAr: a.surahNameAr,
                surahNameEn: a.surahNameEn,
                textQPCHafs: textWithMarker,
                codeV1Glyphs: codeByAyah[a.ayahNumber] ?? ""
            )
        }

        let firstAyah = ayahs.first
        let surahNumber = firstAyah?.surah ?? record.lines.compactMap(\.surah).first ?? 1
        let surahNameAr = firstAyah?.surahNameAr ?? record.surahHeaders.first ?? ""
        let surahNameEn = firstAyah?.surahNameEn ?? ""

        let mappedLines = Self.buildCanonicalLines(from: record, ayahs: ayahs, fallbackSurahAr: surahNameAr)

        return V2MushafPageData(
            pageNumber: Int(record.pageNumber),
            juz: Int(record.juz),
            hizb: Int(record.hizb),
            surahNumber: surahNumber,
            surahNameAr: surahNameAr,
            surahNameEn: surahNameEn,
            lines: Self.padTo15Lines(mappedLines),
            ayahs: ayahs
        )
    }

    public func loadTafsirAndTranslation(for ayah: V2MushafAyah) -> V2AyahTafsirEntry {
        if let record = try? core.getAyahTafsir(surah: ayah.surah, ayah: ayah.numberInSurah) {
            return V2AyahTafsirEntry(
                ayahNumber: record.ayahNumber,
                surah: record.surah,
                numberInSurah: record.numberInSurah,
                tafsirMuyassarAr: record.tafsirMuyassarAr,
                translationEn: record.translationEn
            )
        }
        return V2AyahTafsirEntry(
            ayahNumber: ayah.ayahNumber,
            surah: ayah.surah,
            numberInSurah: ayah.numberInSurah,
            tafsirMuyassarAr: "",
            translationEn: ""
        )
    }

    private static func buildCanonicalLines(
        from record: CoreMushafPageRecord,
        ayahs: [V2MushafAyah],
        fallbackSurahAr: String
    ) -> [V2MushafLine] {
        var headerIndex = 0
        var mapped: [V2MushafLine] = record.lines.map { line in
            let kind = V2MushafLineKind(rawValue: line.kind) ?? .ayahLine
            var titleAr: String?
            if kind == .surahHeader {
                if headerIndex < record.surahHeaders.count {
                    titleAr = record.surahHeaders[headerIndex]
                    headerIndex += 1
                } else {
                    titleAr = line.textQpcHafs.isEmpty ? fallbackSurahAr : line.textQpcHafs
                }
            }
            let ayahIds = line.ayahNumber.map { [$0] } ?? []
            return V2MushafLine(
                lineNumber: Int(line.lineNumber),
                kind: kind,
                ayahNumbers: ayahIds,
                codeV1Glyphs: line.codeV1,
                textQPCHafs: line.textQpcHafs,
                surahTitleAr: titleAr
            )
        }

        // Synthesize Basmalah line if ayah 1 begins a Surah (except Surah 1 & 9) and layout omitted it
        if let opener = ayahs.first, opener.numberInSurah == 1, opener.surah != 1, opener.surah != 9,
           !mapped.contains(where: { $0.kind == .bismillah }) {
            let insertAt = mapped.firstIndex(where: { $0.kind == .ayahLine }) ?? mapped.count
            mapped.insert(
                V2MushafLine(
                    lineNumber: insertAt + 1,
                    kind: .bismillah,
                    ayahNumbers: [],
                    codeV1Glyphs: "",
                    textQPCHafs: "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ"
                ),
                at: insertAt
            )
            mapped = mapped.prefix(15).enumerated().map { idx, ln in
                V2MushafLine(
                    lineNumber: idx + 1,
                    kind: ln.kind,
                    ayahNumbers: ln.ayahNumbers,
                    codeV1Glyphs: ln.codeV1Glyphs,
                    textQPCHafs: ln.textQPCHafs,
                    surahTitleAr: ln.surahTitleAr
                )
            }
        }
        return mapped
    }

    private static func padTo15Lines(_ prefix: [V2MushafLine]) -> [V2MushafLine] {
        var result = Array(prefix.prefix(15))
        while result.count < 15 {
            result.append(V2MushafLine(lineNumber: result.count + 1, kind: .blank, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: ""))
        }
        return result
    }
}

// MARK: - Mushaf Reader ViewModel

@MainActor
public final class V2MushafViewModel: ObservableObject {
    public static let minPage: Int = V2QPC1FontCache.minPage
    public static let maxPage: Int = V2QPC1FontCache.maxPage

    private let core: any CoreAPI
    private let contentProvider: any V2MushafContentProvider
    public let fontCache: V2QPC1FontCache
    public var onProgressSynced: (@MainActor () -> Void)?

    @Published public private(set) var currentPage: Int
    @Published public var readingMode: V2MushafReadingMode = .qpc15Line
    @Published public var isCleanMode: Bool = false
    @Published public var isHifzMode: Bool = false
    @Published public private(set) var revealedHifzAyahs: Set<UInt32> = []
    @Published public private(set) var bookmarks: [CoreBookmarkRecord] = []
    @Published public var selectedAyahForSheet: V2MushafAyah?
    @Published public private(set) var activePageData: V2MushafPageData

    private var pageCache: [Int: V2MushafPageData] = [:]

    public init(
        core: any CoreAPI,
        fontCache: V2QPC1FontCache = V2QPC1FontCache(),
        contentProvider: (any V2MushafContentProvider)? = nil,
        initialPage: Int? = nil,
        onProgressSynced: (@MainActor () -> Void)? = nil
    ) {
        self.core = core
        self.fontCache = fontCache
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
        _ = fontCache.prefetch(around: startPage)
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

    public func goToPage(_ page: Int, persistProgress: Bool = true) {
        let clamped = V2QPC1FontCache.clampedPage(page)
        let changed = clamped != currentPage
        currentPage = clamped

        let data = pageData(for: clamped)
        activePageData = data
        if changed { revealedHifzAyahs.removeAll() }

        _ = fontCache.prefetch(around: clamped)
        if persistProgress { syncReadingProgress(for: data) }
    }

    public func pageData(for page: Int) -> V2MushafPageData {
        let clamped = V2QPC1FontCache.clampedPage(page)
        if let cached = pageCache[clamped] { return cached }
        let loaded = contentProvider.loadPage(clamped)
        pageCache[clamped] = loaded
        return loaded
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
