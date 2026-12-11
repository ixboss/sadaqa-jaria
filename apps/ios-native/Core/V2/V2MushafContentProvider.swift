// ============================================================================
// V2MushafContentProvider.swift — Offline Mushaf Page & Tafsir Content Loader
// (Zero Network): loads canonical 15-line QPC1 pages, ayahs, Basmalah synthesis,
// and Tafsir Al-Muyassar + Saheeh International translation from CoreAPI.
// ============================================================================

import Foundation
import SQLite3

public protocol V2MushafContentProvider: Sendable {
    func loadPage(_ page: Int) -> V2MushafPageData
    func loadTafsirAndTranslation(for ayah: V2MushafAyah) -> V2AyahTafsirEntry
}

public struct V2OfflineMushafContentProvider: V2MushafContentProvider {
    private let core: any CoreAPI
    private let contentDbPath: String?

    public init(core: any CoreAPI, contentDbPath: String? = nil) {
        self.core = core
        self.contentDbPath = contentDbPath ?? (core as? RustCoreAPI)?.contentDbPath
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

        let dbLineAyahRanges: [Int: [V2MushafLineAyahRange]] = contentDbPath
            .map { Self.loadLineAyahRangesFromSQLite(dbPath: $0, page: Int(record.pageNumber)) } ?? [:]
        let mappedLines = Self.buildCanonicalLines(
            from: record,
            ayahs: ayahs,
            fallbackSurahAr: surahNameAr,
            lineAyahRanges: dbLineAyahRanges
        )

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

    /// Builds exact per-ayah UTF-16 ranges for a single line from its `mushaf_words` rows
    /// ordered by `line_position ASC`. Excludes the single space separating adjacent ayahs so
    /// highlight spans never overlap or bleed across ayah boundaries.
    public static func buildAyahRanges(
        from words: [(ayahNumber: Int, codeV1: String, text: String)]
    ) -> [V2MushafLineAyahRange] {
        guard !words.isEmpty else { return [] }
        var ranges: [V2MushafLineAyahRange] = []
        var codeCursor = 0
        var textCursor = 0
        var i = 0
        while i < words.count {
            let ayah = words[i].ayahNumber
            let codeStart = codeCursor
            let textStart = textCursor
            var j = i
            while j < words.count && words[j].ayahNumber == ayah {
                if j > i {
                    codeCursor += 1
                    textCursor += 1
                }
                codeCursor += (words[j].codeV1 as NSString).length
                textCursor += (words[j].text as NSString).length
                j += 1
            }
            ranges.append(V2MushafLineAyahRange(
                ayahNumber: ayah,
                codeV1UTF16Range: codeStart..<codeCursor,
                textUTF16Range: textStart..<textCursor
            ))
            if j < words.count {
                codeCursor += 1
                textCursor += 1
            }
            i = j
        }
        return ranges
    }

    /// Queries `mushaf_words` for a page from a read-only SQLite `content.db` path and returns
    /// exact per-ayah UTF-16 ranges keyed by `line_number`.
    public static func loadLineAyahRangesFromSQLite(dbPath: String, page: Int) -> [Int: [V2MushafLineAyahRange]] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let openDB = db else {
            if let db { sqlite3_close(db) }
            return [:]
        }
        defer { sqlite3_close(openDB) }
        return loadLineAyahRangesFromSQLite(db: openDB, page: page)
    }

    /// Queries `mushaf_words` for a page using an already-open SQLite handle and returns
    /// exact per-ayah UTF-16 ranges keyed by `line_number`.
    public static func loadLineAyahRangesFromSQLite(db: OpaquePointer, page: Int) -> [Int: [V2MushafLineAyahRange]] {
        let sql = """
            SELECT line_number, ayah_number, glyphs_qpc, text_uthmani
            FROM mushaf_words
            WHERE page_number = ?1
            ORDER BY line_number ASC, line_position ASC;
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return [:]
        }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(page))

        var wordsByLine: [Int: [(ayahNumber: Int, codeV1: String, text: String)]] = [:]
        while sqlite3_step(stmt) == SQLITE_ROW {
            let lineNum = Int(sqlite3_column_int(stmt, 0))
            let ayahNum = Int(sqlite3_column_int(stmt, 1))
            let codeV1 = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? ""
            let text = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? ""
            wordsByLine[lineNum, default: []].append((ayahNumber: ayahNum, codeV1: codeV1, text: text))
        }

        var result: [Int: [V2MushafLineAyahRange]] = [:]
        result.reserveCapacity(wordsByLine.count)
        for (lineNum, words) in wordsByLine {
            result[lineNum] = buildAyahRanges(from: words)
        }
        return result
    }

    static func buildCanonicalLines(
        from record: CoreMushafPageRecord,
        ayahs: [V2MushafAyah],
        fallbackSurahAr: String,
        lineAyahRanges: [Int: [V2MushafLineAyahRange]] = [:]
    ) -> [V2MushafLine] {
        var ayahById: [UInt32: V2MushafAyah] = [:]
        var indexById: [UInt32: Int] = [:]
        var bySurahNum: [UInt32: [UInt32: V2MushafAyah]] = [:]
        for (i, a) in ayahs.enumerated() {
            ayahById[a.ayahNumber] = a; indexById[a.ayahNumber] = i
            bySurahNum[a.surah, default: [:]][a.numberInSurah] = a
        }
        var headerIndex = 0
        var activeAyah: V2MushafAyah?
        var currentSurah: UInt32? = ayahs.first?.surah
        var endedAtMarker = false

        var mapped: [V2MushafLine] = record.lines.map { line in
            let kind = V2MushafLineKind(rawValue: line.kind) ?? .ayahLine
            var titleAr: String?
            if kind == .surahHeader {
                if headerIndex < record.surahHeaders.count {
                    titleAr = record.surahHeaders[headerIndex]; headerIndex += 1
                } else {
                    titleAr = line.textQpcHafs.isEmpty ? fallbackSurahAr : line.textQpcHafs
                }
                if let s = line.surah {
                    currentSurah = s
                    if activeAyah?.surah != s { activeAyah = nil; endedAtMarker = false }
                }
            }
            guard kind == .ayahLine else {
                return V2MushafLine(lineNumber: Int(line.lineNumber), kind: kind, ayahNumbers: [], codeV1Glyphs: line.codeV1, textQPCHafs: line.textQpcHafs, surahTitleAr: titleAr)
            }

            let exactRanges = lineAyahRanges[Int(line.lineNumber)] ?? []
            if !exactRanges.isEmpty {
                var orderedIds: [UInt32] = []
                for r in exactRanges {
                    let id = UInt32(max(0, r.ayahNumber))
                    if id > 0 && !orderedIds.contains(id) { orderedIds.append(id) }
                }
                if let lastId = orderedIds.last, let m = ayahById[lastId] {
                    activeAyah = m; currentSurah = m.surah; endedAtMarker = false
                }
                return V2MushafLine(
                    lineNumber: Int(line.lineNumber),
                    kind: kind,
                    ayahNumbers: orderedIds,
                    codeV1Glyphs: line.codeV1,
                    textQPCHafs: line.textQpcHafs,
                    surahTitleAr: titleAr,
                    ayahRanges: exactRanges
                )
            }

            var ayahIds: [UInt32] = []
            func add(_ id: UInt32) { if !ayahIds.contains(id) { ayahIds.append(id) } }

            if let explicit = line.ayahNumber {
                add(explicit)
                if let m = ayahById[explicit] { activeAyah = m; currentSurah = m.surah }
                else if let s = line.surah { currentSurah = s }
                endedAtMarker = false
            } else {
                if endedAtMarker, let prev = activeAyah, let idx = indexById[prev.ayahNumber], idx + 1 < ayahs.count {
                    let next = ayahs[idx + 1]
                    if line.surah == nil || next.surah == line.surah { activeAyah = next; currentSurah = next.surah }
                }
                endedAtMarker = false
                if let a = activeAyah, line.surah == nil || a.surah == line.surah {
                    add(a.ayahNumber)
                } else if let m = (line.surah.flatMap { s in ayahs.first(where: { $0.surah == s }) } ?? ayahs.first) {
                    activeAyah = m; currentSurah = m.surah; add(m.ayahNumber)
                }
            }

            let markers = Self.extractAyahEndMarkers(from: line.textQpcHafs)
            if !markers.numbers.isEmpty {
                var lastMatched: V2MushafAyah?
                for num in markers.numbers {
                    let s = line.surah ?? activeAyah?.surah ?? currentSurah ?? ayahs.first?.surah
                    let m = (s.flatMap { bySurahNum[$0]?[num] }) ?? ayahs.first(where: { $0.numberInSurah == num && $0.ayahNumber >= (activeAyah?.ayahNumber ?? 0) })
                    if let m { add(m.ayahNumber); activeAyah = m; currentSurah = m.surah; lastMatched = m }
                }
                if let last = lastMatched, let idx = indexById[last.ayahNumber], idx + 1 < ayahs.count {
                    let next = ayahs[idx + 1]
                    if markers.hasTrailingArabic && next.surah == last.surah {
                        add(next.ayahNumber); activeAyah = next; currentSurah = next.surah; endedAtMarker = false
                    } else if !markers.hasTrailingArabic {
                        endedAtMarker = true
                    }
                }
            }

            if ayahIds.isEmpty, let fb = activeAyah ?? ayahs.first {
                ayahIds = [fb.ayahNumber]; activeAyah = fb; currentSurah = fb.surah
            }
            // Ayahs on a Mushaf line always appear in strictly ascending global ayahNumber reading order.
            if ayahIds.count > 1 {
                ayahIds.sort()
            }
            return V2MushafLine(lineNumber: Int(line.lineNumber), kind: kind, ayahNumbers: ayahIds, codeV1Glyphs: line.codeV1, textQPCHafs: line.textQpcHafs, surahTitleAr: titleAr)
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
                    surahTitleAr: ln.surahTitleAr,
                    ayahRanges: ln.ayahRanges
                )
            }
        }
        return mapped
    }

    private static func extractAyahEndMarkers(from text: String) -> (numbers: [UInt32], hasTrailingArabic: Bool) {
        var numbers: [UInt32] = []
        var lastEnd = text.startIndex
        var idx = text.startIndex
        while idx < text.endIndex {
            let sc = text.unicodeScalars[idx]
            let prefixed = sc == "\u{FD3F}" || sc == "\u{06DD}"
            if prefixed || (sc.value >= 0x0660 && sc.value <= 0x0669) {
                var scan = prefixed ? text.index(after: idx) : idx
                var val: UInt32 = 0, digits = 0
                while scan < text.endIndex {
                    let s = text.unicodeScalars[scan]
                    if s.value >= 0x0660 && s.value <= 0x0669 {
                        val = val &* 10 &+ (s.value - 0x0660); digits += 1; scan = text.index(after: scan)
                    } else if prefixed && s.value >= 0x0030 && s.value <= 0x0039 {
                        val = val &* 10 &+ (s.value - 0x0030); digits += 1; scan = text.index(after: scan)
                    } else { break }
                }
                if digits > 0 && val > 0 {
                    numbers.append(val)
                    if scan < text.endIndex && text.unicodeScalars[scan] == "\u{FD3E}" { scan = text.index(after: scan) }
                    lastEnd = scan; idx = scan; continue
                }
            }
            idx = text.index(after: idx)
        }
        let trailing = !numbers.isEmpty && text[lastEnd...].unicodeScalars.contains {
            ($0.value >= 0x0621 && $0.value <= 0x064A) || ($0.value >= 0x0671 && $0.value <= 0x06D3)
        }
        return (numbers, trailing)
    }

    private static func padTo15Lines(_ prefix: [V2MushafLine]) -> [V2MushafLine] {
        var result = Array(prefix.prefix(15))
        while result.count < 15 {
            result.append(V2MushafLine(lineNumber: result.count + 1, kind: .blank, ayahNumbers: [], codeV1Glyphs: "", textQPCHafs: ""))
        }
        return result
    }
}
