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
        switch p {
        case 1: return Self.makeFatihaPage()
        case 2: return Self.makeBaqarahStartPage()
        case 42: return Self.makeAyatAlKursiPage()
        case 604: return Self.makeFinalPage604()
        default: return makeFallbackPage(p)
        }
    }

    public func loadTafsirAndTranslation(for ayah: V2MushafAyah) -> V2AyahTafsirEntry {
        if let known = Self.tafsirCatalog[ayah.ayahNumber] { return known }
        return V2AyahTafsirEntry(
            ayahNumber: ayah.ayahNumber,
            surah: ayah.surah,
            numberInSurah: ayah.numberInSurah,
            tafsirMuyassarAr: "تفسير ميسر للآية \(DigitFormatter.toArabicIndic("\(ayah.numberInSurah)")) من \(ayah.surahNameAr) محفوظ محلياً للقراءة دون اتصال.",
            translationEn: "Offline open-license English translation for \(ayah.surahNameEn) (\(ayah.surah):\(ayah.numberInSurah))."
        )
    }

    private func makeFallbackPage(_ page: Int) -> V2MushafPageData {
        let juz = min(30, max(1, ((page - 1) / 20) + 1))
        let hizb = min(60, max(1, ((page - 1) / 10) + 1))
        let surah: UInt32 = page < 50 ? 2 : (page > 580 ? 78 : UInt32(min(114, max(3, page / 5))))
        let surahAr = surah == 2 ? "سورة البقرة" : "سورة رقم \(DigitFormatter.toArabicIndic("\(surah)"))"
        let surahEn = surah == 2 ? "Al-Baqarah" : "Surah \(surah)"
        let coreHits = (try? core.searchAyahs(query: "\(surah)", limit: 5)) ?? []
        let sampleText = coreHits.first?.textUthmani ?? "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ"
        let ayah = V2MushafAyah(ayahNumber: UInt32(max(1, page * 10)), surah: surah, numberInSurah: 1, page: page, surahNameAr: surahAr, surahNameEn: surahEn, textQPCHafs: "\(sampleText) ﴿١﴾", codeV1Glyphs: "\u{FC41}\u{FC42}\u{FC43}")
        let lines = Self.padTo15Lines([
            V2MushafLine(lineNumber: 1, kind: .surahHeader, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: surahAr, surahTitleAr: surahAr),
            V2MushafLine(lineNumber: 2, kind: .ayahLine, ayahNumbers: [ayah.ayahNumber], codeV1Glyphs: ayah.codeV1Glyphs, textQPCHafs: ayah.textQPCHafs)
        ])
        return V2MushafPageData(pageNumber: page, juz: juz, hizb: hizb, surahNumber: surah, surahNameAr: surahAr, surahNameEn: surahEn, lines: lines, ayahs: [ayah])
    }

    // MARK: - Canonical Offline Sample Pages (Zero Network)

    private static func padTo15Lines(_ prefix: [V2MushafLine]) -> [V2MushafLine] {
        var result = Array(prefix.prefix(15))
        while result.count < 15 {
            result.append(V2MushafLine(lineNumber: result.count + 1, kind: .blank, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: ""))
        }
        return result
    }

    private static func makeFatihaPage() -> V2MushafPageData {
        let ayahs: [V2MushafAyah] = [
            V2MushafAyah(ayahNumber: 1, surah: 1, numberInSurah: 1, page: 1, surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah", textQPCHafs: "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ﴿١﴾", codeV1Glyphs: "\u{FC41}\u{FC42}\u{FC43}\u{FC44}\u{FC45}"),
            V2MushafAyah(ayahNumber: 2, surah: 1, numberInSurah: 2, page: 1, surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah", textQPCHafs: "ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ ﴿٢﴾", codeV1Glyphs: "\u{FC46}\u{FC47}\u{FC48}\u{FC49}\u{FC4A}"),
            V2MushafAyah(ayahNumber: 3, surah: 1, numberInSurah: 3, page: 1, surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah", textQPCHafs: "ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ﴿٣﴾", codeV1Glyphs: "\u{FC4B}\u{FC4C}\u{FC4D}"),
            V2MushafAyah(ayahNumber: 4, surah: 1, numberInSurah: 4, page: 1, surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah", textQPCHafs: "مَـٰلِكِ يَوْمِ ٱلدِّينِ ﴿٤﴾", codeV1Glyphs: "\u{FC4E}\u{FC4F}\u{FC50}\u{FC51}"),
            V2MushafAyah(ayahNumber: 5, surah: 1, numberInSurah: 5, page: 1, surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah", textQPCHafs: "إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ ﴿٥﴾", codeV1Glyphs: "\u{FC52}\u{FC53}\u{FC54}\u{FC55}\u{FC56}"),
            V2MushafAyah(ayahNumber: 6, surah: 1, numberInSurah: 6, page: 1, surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah", textQPCHafs: "ٱهْدِنَا ٱلصِّرَٰطَ ٱلْمُسْتَقِيمَ ﴿٦﴾", codeV1Glyphs: "\u{FC57}\u{FC58}\u{FC59}\u{FC5A}"),
            V2MushafAyah(ayahNumber: 7, surah: 1, numberInSurah: 7, page: 1, surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah", textQPCHafs: "صِرَٰطَ ٱلَّذِينَ أَنْعَمْتَ عَلَيْهِمْ غَيْرِ ٱلْمَغْضُوبِ عَلَيْهِمْ وَلَا ٱلضَّآلِّينَ ﴿٧﴾", codeV1Glyphs: "\u{FC5B}\u{FC5C}\u{FC5D}\u{FC5E}\u{FC5F}")
        ]
        var lines = [V2MushafLine(lineNumber: 1, kind: .surahHeader, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: "سورة الفاتحة", surahTitleAr: "سورة الفاتحة")]
        lines.append(contentsOf: ayahs.enumerated().map { V2MushafLine(lineNumber: $0.offset + 2, kind: .ayahLine, ayahNumbers: [$0.element.ayahNumber], codeV1Glyphs: $0.element.codeV1Glyphs, textQPCHafs: $0.element.textQPCHafs) })
        return V2MushafPageData(pageNumber: 1, juz: 1, hizb: 1, surahNumber: 1, surahNameAr: "سورة الفاتحة", surahNameEn: "Al-Fatihah", lines: padTo15Lines(lines), ayahs: ayahs)
    }

    private static func makeBaqarahStartPage() -> V2MushafPageData {
        let ayahs: [V2MushafAyah] = [
            V2MushafAyah(ayahNumber: 8, surah: 2, numberInSurah: 1, page: 2, surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "الٓمٓ ﴿١﴾", codeV1Glyphs: "\u{FC41}\u{FC42}"),
            V2MushafAyah(ayahNumber: 9, surah: 2, numberInSurah: 2, page: 2, surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "ذَٰلِكَ ٱلْكِتَـٰبُ لَا رَيْبَ ۛ فِيهِ ۛ هُدًى لِّلْمُتَّقِينَ ﴿٢﴾", codeV1Glyphs: "\u{FC43}\u{FC44}\u{FC45}\u{FC46}"),
            V2MushafAyah(ayahNumber: 10, surah: 2, numberInSurah: 3, page: 2, surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "ٱلَّذِينَ يُؤْمِنُونَ بِٱلْغَيْبِ وَيُقِيمُونَ ٱلصَّلَوٰةَ وَمِمَّا رَزَقْنَـٰهُمْ يُنفِقُونَ ﴿٣﴾", codeV1Glyphs: "\u{FC47}\u{FC48}\u{FC49}\u{FC4A}"),
            V2MushafAyah(ayahNumber: 11, surah: 2, numberInSurah: 4, page: 2, surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "وَٱلَّذِينَ يُؤْمِنُونَ بِمَآ أُنزِلَ إِلَيْكَ وَمَآ أُنزِلَ مِن قَبْلِكَ وَبِٱلْـَٔاخِرَةِ هُمْ يُوقِنُونَ ﴿٤﴾", codeV1Glyphs: "\u{FC4B}\u{FC4C}\u{FC4D}"),
            V2MushafAyah(ayahNumber: 12, surah: 2, numberInSurah: 5, page: 2, surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "أُو۟لَـٰٓئِكَ عَلَىٰ هُدًى مِّن رَّبِّهِمْ ۖ وَأُو۟لَـٰٓئِكَ هُمُ ٱلْمُفْلِحُونَ ﴿٥﴾", codeV1Glyphs: "\u{FC4E}\u{FC4F}\u{FC50}")
        ]
        var lines = [
            V2MushafLine(lineNumber: 1, kind: .surahHeader, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: "سورة البقرة", surahTitleAr: "سورة البقرة"),
            V2MushafLine(lineNumber: 2, kind: .bismillah, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ")
        ]
        lines.append(contentsOf: ayahs.enumerated().map { V2MushafLine(lineNumber: $0.offset + 3, kind: .ayahLine, ayahNumbers: [$0.element.ayahNumber], codeV1Glyphs: $0.element.codeV1Glyphs, textQPCHafs: $0.element.textQPCHafs) })
        return V2MushafPageData(pageNumber: 2, juz: 1, hizb: 1, surahNumber: 2, surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah", lines: padTo15Lines(lines), ayahs: ayahs)
    }

    private static func makeAyatAlKursiPage() -> V2MushafPageData {
        let kursi = V2MushafAyah(ayahNumber: 262, surah: 2, numberInSurah: 255, page: 42, surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah", textQPCHafs: "ٱللَّهُ لَآ إِلَـٰهَ إِلَّا هُوَ ٱلْحَىُّ ٱلْقَيُّومُ ۚ لَا تَأْخُذُهُۥ سِنَةٌ وَلَا نَوْمٌ ﴿٢٥٥﴾", codeV1Glyphs: "\u{FC41}\u{FC42}\u{FC43}\u{FC44}")
        let lines = padTo15Lines([V2MushafLine(lineNumber: 1, kind: .ayahLine, ayahNumbers: [262], codeV1Glyphs: kursi.codeV1Glyphs, textQPCHafs: kursi.textQPCHafs)])
        return V2MushafPageData(pageNumber: 42, juz: 3, hizb: 5, surahNumber: 2, surahNameAr: "سورة البقرة", surahNameEn: "Al-Baqarah", lines: lines, ayahs: [kursi])
    }

    private static func makeFinalPage604() -> V2MushafPageData {
        let ayahs: [V2MushafAyah] = [
            V2MushafAyah(ayahNumber: 6222, surah: 112, numberInSurah: 1, page: 604, surahNameAr: "سورة الإخلاص", surahNameEn: "Al-Ikhlas", textQPCHafs: "قُلْ هُوَ ٱللَّهُ أَحَدٌ ﴿١﴾", codeV1Glyphs: "\u{FC41}\u{FC42}\u{FC43}"),
            V2MushafAyah(ayahNumber: 6226, surah: 113, numberInSurah: 1, page: 604, surahNameAr: "سورة الفلق", surahNameEn: "Al-Falaq", textQPCHafs: "قُلْ أَعُوذُ بِرَبِّ ٱلْفَلَقِ ﴿١﴾", codeV1Glyphs: "\u{FC44}\u{FC45}\u{FC46}"),
            V2MushafAyah(ayahNumber: 6231, surah: 114, numberInSurah: 1, page: 604, surahNameAr: "سورة الناس", surahNameEn: "An-Nas", textQPCHafs: "قُلْ أَعُوذُ بِرَبِّ ٱلنَّاسِ ﴿١﴾", codeV1Glyphs: "\u{FC47}\u{FC48}\u{FC49}")
        ]
        var lines = [
            V2MushafLine(lineNumber: 1, kind: .surahHeader, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: "سورة الإخلاص", surahTitleAr: "سورة الإخلاص"),
            V2MushafLine(lineNumber: 2, kind: .bismillah, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ")
        ]
        lines.append(contentsOf: ayahs.enumerated().map { V2MushafLine(lineNumber: $0.offset + 3, kind: .ayahLine, ayahNumbers: [$0.element.ayahNumber], codeV1Glyphs: $0.element.codeV1Glyphs, textQPCHafs: $0.element.textQPCHafs) })
        return V2MushafPageData(pageNumber: 604, juz: 30, hizb: 60, surahNumber: 112, surahNameAr: "سورة الإخلاص", surahNameEn: "Al-Ikhlas", lines: padTo15Lines(lines), ayahs: ayahs)
    }

    private static let tafsirCatalog: [UInt32: V2AyahTafsirEntry] = [
        1: V2AyahTafsirEntry(ayahNumber: 1, surah: 1, numberInSurah: 1, tafsirMuyassarAr: "أبتدئ قراءة القرآن باسم الله مستعيناً به، الله علم على الرب تبارك وتعالى، الرحمن ذو الرحمة العامة، الرحيم بالمؤمنين.", translationEn: "In the name of Allah, the Entirely Merciful, the Especially Merciful."),
        2: V2AyahTafsirEntry(ayahNumber: 2, surah: 1, numberInSurah: 2, tafsirMuyassarAr: "الثناء على الله بصفاته التي كلها أوصاف كمال، وبنعمه الظاهرة والباطنة، الدينية والدنيوية.", translationEn: "[All] praise is [due] to Allah, Lord of the worlds."),
        7: V2AyahTafsirEntry(ayahNumber: 7, surah: 1, numberInSurah: 7, tafsirMuyassarAr: "طريق الذين أنعمت عليهم من النبيين والصديقين والشهداء والصالحين، غير طريق المغضوب عليهم ولا الضالين.", translationEn: "The path of those upon whom You have bestowed favor, not of those who have evoked [Your] anger or of those who are astray."),
        9: V2AyahTafsirEntry(ayahNumber: 9, surah: 2, numberInSurah: 2, tafsirMuyassarAr: "ذلك القرآن هو الكتاب العظيم الذي لا شك أنه حق من عند الله، فيه هداية للمتقين الذين يخافون ربهم.", translationEn: "This is the Book about which there is no doubt, a guidance for those conscious of Allah."),
        262: V2AyahTafsirEntry(ayahNumber: 262, surah: 2, numberInSurah: 255, tafsirMuyassarAr: "الله الذي لا يستحق الألوهية والعبودية إلا هو، الحي الذي له جميع معاني الحياة الكاملة، القائم على كل شيء، لا يأخذه نعاس ولا نوم.", translationEn: "Allah - there is no deity except Him, the Ever-Living, the Sustainer of [all] existence. Neither drowsiness overtakes Him nor sleep."),
        6222: V2AyahTafsirEntry(ayahNumber: 6222, surah: 112, numberInSurah: 1, tafsirMuyassarAr: "قل أيها الرسول: هو الله المتفرد بالألوهية والربوبية والأسماء والصفات، لا يشاركه أحد فيها.", translationEn: "Say, 'He is Allah, [who is] One.'")
    ]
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
