// ============================================================================
// V2MushafContentProvider.swift — Offline Mushaf Page & Tafsir Content Loader
// (Zero Network): loads canonical 15-line QPC1 pages, ayahs, Basmalah synthesis,
// and Tafsir Al-Muyassar + Saheeh International translation from CoreAPI.
// ============================================================================

import Foundation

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
