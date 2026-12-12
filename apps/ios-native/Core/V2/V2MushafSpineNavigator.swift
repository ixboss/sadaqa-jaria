// ============================================================================
// V2MushafSpineNavigator.swift — Canonical 114-Surah & 30-Juz Catalog plus
// Long-Press Translucent Spine Navigator with `.ultraThinMaterial` Floating
// Preview Bubble and Instant (`.animation(.none)`) Page Jump.
// ============================================================================

import SwiftUI

public struct V2SurahMeta: Identifiable, Equatable, Sendable {
    public var id: Int { number }
    public let number: Int
    public let nameAr: String
    public let nameEn: String
    public let isMeccan: Bool
    public let ayahCount: Int
    public let startPage: Int

    public init(number: Int, nameAr: String, nameEn: String, isMeccan: Bool, ayahCount: Int, startPage: Int) {
        self.number = number
        self.nameAr = nameAr
        self.nameEn = nameEn
        self.isMeccan = isMeccan
        self.ayahCount = ayahCount
        self.startPage = startPage
    }
}

public struct V2SajdahAyahRef: Hashable, Sendable {
    public let surah: Int
    public let ayah: Int

    public init(surah: Int, ayah: Int) {
        self.surah = surah
        self.ayah = ayah
    }
}

public enum V2MushafRubQuarter: Int, CaseIterable, Equatable, Sendable {
    case hizbStart = 1
    case rub = 2
    case nisf = 3
    case thalathatArba = 4

    public var labelAr: String {
        switch self {
        case .hizbStart: return "بداية الحزب"
        case .rub: return "ربع الحزب"
        case .nisf: return "نصف الحزب"
        case .thalathatArba: return "ثلاثة أرباع الحزب"
        }
    }

    public var labelEn: String {
        switch self {
        case .hizbStart: return "Hizb Start"
        case .rub: return "Rub'"
        case .nisf: return "Nisf"
        case .thalathatArba: return "Thalathat Arba'"
        }
    }
}

public enum V2MushafCatalog {
    /// Canonical offline 15 Tilawah Sajdah Surah:Ayah pairs.
    public static let sajdahAyahs: [V2SajdahAyahRef] = [
        .init(surah: 7, ayah: 206),
        .init(surah: 13, ayah: 15),
        .init(surah: 16, ayah: 50),
        .init(surah: 17, ayah: 109),
        .init(surah: 19, ayah: 58),
        .init(surah: 22, ayah: 18),
        .init(surah: 22, ayah: 77),
        .init(surah: 25, ayah: 60),
        .init(surah: 27, ayah: 26),
        .init(surah: 32, ayah: 15),
        .init(surah: 38, ayah: 24),
        .init(surah: 41, ayah: 38),
        .init(surah: 53, ayah: 62),
        .init(surah: 84, ayah: 21),
        .init(surah: 96, ayah: 19)
    ]

    private static let sajdahAyahSet: Set<V2SajdahAyahRef> = Set(sajdahAyahs)

    public static func isSajdahAyah(surah: Int, ayah: Int) -> Bool {
        sajdahAyahSet.contains(.init(surah: surah, ayah: ayah))
    }

    public static func isSajdahAyah(_ ayah: V2MushafAyah) -> Bool {
        isSajdahAyah(surah: Int(ayah.surah), ayah: Int(ayah.numberInSurah))
    }

    public static func pageContainsSajdah(_ pageData: V2MushafPageData) -> Bool {
        pageData.ayahs.contains(where: { isSajdahAyah($0) })
    }
    /// Canonical 30-Juz start pages in the 604-page Madina Mushaf.
    public static let juzStartPages: [Int] = [
        1, 22, 42, 62, 82, 102, 121, 142, 162, 182,
        201, 222, 242, 262, 282, 302, 322, 342, 362, 382,
        402, 422, 442, 462, 482, 502, 522, 542, 562, 582
    ]

    /// Canonical 114-Surah catalog aligned with bundled `content.db`.
    public static let surahs: [V2SurahMeta] = rawTuples.map {
        V2SurahMeta(number: $0.0, nameAr: $0.1, nameEn: $0.2, isMeccan: $0.3, ayahCount: $0.4, startPage: $0.5)
    }

    public static func startPage(forJuz juz: Int) -> Int {
        let clamped = min(max(juz, 1), 30)
        return juzStartPages[clamped - 1]
    }

    public static func juz(forPage page: Int) -> Int {
        let p = V2QPC1FontCache.clampedPage(page)
        var resolved = 1
        for (idx, start) in juzStartPages.enumerated() where p >= start { resolved = idx + 1 }
        return resolved
    }

    public static func surah(forPage page: Int) -> V2SurahMeta {
        let p = V2QPC1FontCache.clampedPage(page)
        return surahs.last(where: { $0.startPage <= p }) ?? surahs[0]
    }

    public static func surah(number: Int) -> V2SurahMeta {
        let clamped = min(max(number, 1), surahs.count)
        return surahs[clamped - 1]
    }

    /// Canonical Madina Mushaf Juz (1...30), Hizb (1...60), and Quarter (1...4) metadata for a page.
    public static func hizbAndQuarter(forPage page: Int, overrideHizb: Int? = nil) -> (juz: Int, hizb: Int, quarter: Int) {
        let p = V2QPC1FontCache.clampedPage(page)
        let resolvedJuz = juz(forPage: p)
        let juzStart = juzStartPages[resolvedJuz - 1]
        let nextJuzStart = resolvedJuz < 30 ? juzStartPages[resolvedJuz] : 605
        let span = max(1, nextJuzStart - juzStart)
        let offset = max(0, p - juzStart)
        let eighth = min(7, (offset * 8) / span)
        let computedHizb = (resolvedJuz - 1) * 2 + (eighth / 4) + 1
        let resolvedHizb = (overrideHizb ?? 0) > 0 ? min(60, max(1, overrideHizb!)) : computedHizb
        let quarter = (eighth % 4) + 1
        return (resolvedJuz, resolvedHizb, quarter)
    }

    /// Exact Rub' al-Hizb quarter (Hizb Start / Rub' / Nisf / Thalathat Arba') derived offline.
    public static func rubQuarter(forPage page: Int, overrideHizb: Int? = nil) -> (juz: Int, hizb: Int, rubQuarter: V2MushafRubQuarter) {
        let meta = hizbAndQuarter(forPage: page, overrideHizb: overrideHizb)
        let rub = V2MushafRubQuarter(rawValue: meta.quarter) ?? .hizbStart
        return (meta.juz, meta.hizb, rub)
    }

    /// Concise bilingual Hizb & Rub' al-Hizb metadata label for Mushaf header/footer pills.
    public static func formattedHizbQuarterLabel(
        forPage page: Int,
        overrideHizb: Int? = nil,
        isArabic: Bool,
        useArabicIndicDigits: Bool
    ) -> String {
        let meta = rubQuarter(forPage: page, overrideHizb: overrideHizb)
        let raw: String
        if isArabic {
            raw = "\(meta.rubQuarter.labelAr) \(meta.hizb)"
        } else {
            raw = meta.rubQuarter == .hizbStart
                ? "Hizb \(meta.hizb) · Start"
                : "Hizb \(meta.hizb) · \(meta.rubQuarter.labelEn)"
        }
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndicDigits)
    }

    private static let rawTuples: [(Int, String, String, Bool, Int, Int)] = [
        (1,"سُورَةُ ٱلْفَاتِحَةِ","Al-Faatiha",true,7,1), (2,"سُورَةُ البَقَرَةِ","Al-Baqara",false,286,2), (3,"سُورَةُ آلِ عِمۡرَانَ","Aal-i-Imraan",false,200,50),
        (4,"سُورَةُ النِّسَاءِ","An-Nisaa",false,176,76), (5,"سُورَةُ المَائـِدَةِ","Al-Maaida",false,120,106), (6,"سُورَةُ الأَنۡعَامِ","Al-An'aam",true,165,128),
        (7,"سُورَةُ الأَعۡرَافِ","Al-A'raaf",true,206,151), (8,"سُورَةُ الأَنفَالِ","Al-Anfaal",false,75,177), (9,"سُورَةُ التَّوۡبَةِ","At-Tawba",false,129,187),
        (10,"سُورَةُ يُونُسَ","Yunus",true,109,207), (11,"سُورَةُ هُودٍ","Hud",true,123,221), (12,"سُورَةُ يُوسُفَ","Yusuf",true,111,235),
        (13,"سُورَةُ الرَّعۡدِ","Ar-Ra'd",false,43,249), (14,"سُورَةُ إِبۡرَاهِيمَ","Ibrahim",true,52,255), (15,"سُورَةُ الحِجۡرِ","Al-Hijr",true,99,262),
        (16,"سُورَةُ النَّحۡلِ","An-Nahl",true,128,267), (17,"سُورَةُ الإِسۡرَاءِ","Al-Israa",true,111,282), (18,"سُورَةُ الكَهۡفِ","Al-Kahf",true,110,293),
        (19,"سُورَةُ مَرۡيَمَ","Maryam",true,98,305), (20,"سُورَةُ طه","Taa-Haa",true,135,312), (21,"سُورَةُ الأَنبِيَاءِ","Al-Anbiyaa",true,112,322),
        (22,"سُورَةُ الحَجِّ","Al-Hajj",false,78,331), (23,"سُورَةُ المُؤۡمِنُونَ","Al-Muminoon",true,118,341), (24,"سُورَةُ النُّورِ","An-Noor",false,64,349),
        (25,"سُورَةُ الفُرۡقَانِ","Al-Furqaan",true,77,359), (26,"سُورَةُ الشُّعَرَاءِ","Ash-Shu'araa",true,227,366), (27,"سُورَةُ النَّمۡلِ","An-Naml",true,93,376),
        (28,"سُورَةُ القَصَصِ","Al-Qasas",true,88,385), (29,"سُورَةُ العَنكَبُوتِ","Al-Ankaboot",true,69,396), (30,"سُورَةُ الرُّومِ","Ar-Room",true,60,404),
        (31,"سُورَةُ لُقۡمَانَ","Luqman",true,34,411), (32,"سُورَةُ السَّجۡدَةِ","As-Sajda",true,30,414), (33,"سُورَةُ الأَحۡزَابِ","Al-Ahzaab",false,73,417),
        (34,"سُورَةُ سَبَإٍ","Saba",true,54,428), (35,"سُورَةُ فَاطِرٍ","Faatir",true,45,434), (36,"سُورَةُ يسٓ","Yaseen",true,83,440),
        (37,"سُورَةُ الصَّافَّاتِ","As-Saaffaat",true,182,445), (38,"سُورَةُ صٓ","Saad",true,88,452), (39,"سُورَةُ الزُّمَرِ","Az-Zumar",true,75,458),
        (40,"سُورَةُ غَافِرٍ","Ghafir",true,85,467), (41,"سُورَةُ فُصِّلَتۡ","Fussilat",true,54,477), (42,"سُورَةُ الشُّورَىٰ","Ash-Shura",true,53,483),
        (43,"سُورَةُ الزُّخۡرُفِ","Az-Zukhruf",true,89,489), (44,"سُورَةُ الدُّخَانِ","Ad-Dukhaan",true,59,496), (45,"سُورَةُ الجَاثِيَةِ","Al-Jaathiya",true,37,498),
        (46,"سُورَةُ الأَحۡقَافِ","Al-Ahqaf",true,35,502), (47,"سُورَةُ مُحَمَّدٍ","Muhammad",false,38,506), (48,"سُورَةُ الفَتۡحِ","Al-Fath",false,29,511),
        (49,"سُورَةُ الحُجُرَاتِ","Al-Hujuraat",false,18,515), (50,"سُورَةُ قٓ","Qaaf",true,45,518), (51,"سُورَةُ الذَّارِيَاتِ","Adh-Dhaariyat",true,60,520),
        (52,"سُورَةُ الطُّورِ","At-Tur",true,49,523), (53,"سُورَةُ النَّجۡمِ","An-Najm",true,62,525), (54,"سُورَةُ القَمَرِ","Al-Qamar",true,55,528),
        (55,"سُورَةُ الرَّحۡمَٰن","Ar-Rahmaan",false,78,531), (56,"سُورَةُ الوَاقِعَةِ","Al-Waaqia",true,96,534), (57,"سُورَةُ الحَدِيدِ","Al-Hadid",false,29,537),
        (58,"سُورَةُ المُجَادلَةِ","Al-Mujaadila",false,22,542), (59,"سُورَةُ الحَشۡرِ","Al-Hashr",false,24,545), (60,"سُورَةُ المُمۡتَحنَةِ","Al-Mumtahana",false,13,548),
        (61,"سُورَةُ الصَّفِّ","As-Saff",false,14,551), (62,"سُورَةُ الجُمُعَةِ","Al-Jumu'a",false,11,553), (63,"سُورَةُ المُنَافِقُونَ","Al-Munaafiqoon",false,11,554),
        (64,"سُورَةُ التَّغَابُنِ","At-Taghaabun",false,18,555), (65,"سُورَةُ الطَّلَاقِ","At-Talaaq",false,12,557), (66,"سُورَةُ التَّحۡرِيمِ","At-Tahrim",false,12,560),
        (67,"سُورَةُ المُلۡكِ","Al-Mulk",true,30,562), (68,"سُورَةُ القَلَمِ","Al-Qalam",true,52,564), (69,"سُورَةُ الحَاقَّةِ","Al-Haaqqa",true,52,566),
        (70,"سُورَةُ المَعَارِجِ","Al-Ma'aarij",true,44,568), (71,"سُورَةُ نُوحٍ","Nooh",true,28,570), (72,"سُورَةُ الجِنِّ","Al-Jinn",true,28,572),
        (73,"سُورَةُ المُزَّمِّلِ","Al-Muzzammil",true,20,574), (74,"سُورَةُ المُدَّثِّرِ","Al-Muddaththir",true,56,575), (75,"سُورَةُ القِيَامَةِ","Al-Qiyaama",true,40,577),
        (76,"سُورَةُ الإِنسَانِ","Al-Insaan",false,31,578), (77,"سُورَةُ المُرۡسَلَاتِ","Al-Mursalaat",true,50,580), (78,"سُورَةُ النَّبَإِ","An-Naba",true,40,582),
        (79,"سُورَةُ النَّازِعَاتِ","An-Naazi'aat",true,46,583), (80,"سُورَةُ عَبَسَ","Abasa",true,42,584), (81,"سُورَةُ التَّكۡوِيرِ","At-Takwir",true,29,586),
        (82,"سُورَةُ الانفِطَارِ","Al-Infitaar",true,19,586), (83,"سُورَةُ المُطَفِّفِينَ","Al-Mutaffifin",true,36,587), (84,"سُورَةُ الانشِقَاقِ","Al-Inshiqaaq",true,25,589),
        (85,"سُورَةُ البُرُوجِ","Al-Burooj",true,22,590), (86,"سُورَةُ الطَّارِقِ","At-Taariq",true,17,590), (87,"سُورَةُ الأَعۡلَىٰ","Al-A'laa",true,19,591),
        (88,"سُورَةُ الغَاشِيَةِ","Al-Ghaashiya",true,26,592), (89,"سُورَةُ الفَجۡرِ","Al-Fajr",true,30,593), (90,"سُورَةُ البَلَدِ","Al-Balad",true,20,594),
        (91,"سُورَةُ الشَّمۡسِ","Ash-Shams",true,15,594), (92,"سُورَةُ اللَّيۡلِ","Al-Lail",true,21,595), (93,"سُورَةُ الضُّحَىٰ","Ad-Dhuhaa",true,11,596),
        (94,"سُورَةُ الشَّرۡحِ","Ash-Sharh",true,8,596), (95,"سُورَةُ التِّينِ","At-Tin",true,8,597), (96,"سُورَةُ العَلَقِ","Al-Alaq",true,19,597),
        (97,"سُورَةُ القَدۡرِ","Al-Qadr",true,5,598), (98,"سُورَةُ البَيِّنَةِ","Al-Bayyina",false,8,598), (99,"سُورَةُ الزَّلۡزَلَةِ","Az-Zalzala",false,8,599),
        (100,"سُورَةُ العَادِيَاتِ","Al-Aadiyaat",true,11,599), (101,"سُورَةُ القَارِعَةِ","Al-Qaari'a",true,11,600), (102,"سُورَةُ التَّكَاثُرِ","At-Takaathur",true,8,600),
        (103,"سُورَةُ العَصۡرِ","Al-Asr",true,3,601), (104,"سُورَةُ الهُمَزَةِ","Al-Humaza",true,9,601), (105,"سُورَةُ الفِيلِ","Al-Fil",true,5,601),
        (106,"سُورَةُ قُرَيۡشٍ","Quraish",true,4,602), (107,"سُورَةُ المَاعُونِ","Al-Maa'un",true,7,602), (108,"سُورَةُ الكَوۡثَرِ","Al-Kawthar",true,3,602),
        (109,"سُورَةُ الكَافِرُونَ","Al-Kaafiroon",true,6,603), (110,"سُورَةُ النَّصۡرِ","An-Nasr",false,3,603), (111,"سُورَةُ المَسَدِ","Al-Masad",true,5,603),
        (112,"سُورَةُ الإِخۡلَاصِ","Al-Ikhlaas",true,4,604), (113,"سُورَةُ الفَلَقِ","Al-Falaq",true,5,604), (114,"سُورَةُ النَّاسِ","An-Naas",true,6,604)
    ]
}

// MARK: - Spine Fraction-to-Index Math

public enum V2MushafSpineMode: String, CaseIterable, Identifiable, Sendable {
    case surah
    case juz
    public var id: String { rawValue }
}

public enum V2MushafSpineMath {
    public static func clampedIndex(forFraction fraction: Double, count: Int) -> Int {
        guard count > 1 else { return 0 }
        let clamped = min(max(fraction, 0.0), 1.0)
        return min(max(Int((clamped * Double(count - 1)).rounded()), 0), count - 1)
    }

    public static func surah(forFraction fraction: Double) -> V2SurahMeta {
        V2MushafCatalog.surahs[clampedIndex(forFraction: fraction, count: V2MushafCatalog.surahs.count)]
    }

    public static func juz(forFraction fraction: Double) -> Int {
        clampedIndex(forFraction: fraction, count: 30) + 1
    }

    public static func targetPage(forFraction fraction: Double, mode: V2MushafSpineMode) -> Int {
        switch mode {
        case .surah: return surah(forFraction: fraction).startPage
        case .juz: return V2MushafCatalog.startPage(forJuz: juz(forFraction: fraction))
        }
    }
}

/// Pure, testable Juz Spine synchronization for `V2MushafHubView` (1...30 rail).
/// Syncs active Juz strictly to the top-most currently visible Surah in the list
/// instead of sticking on a previously saved reading page.
public enum V2MushafHubJuzSync {
    public static func activeJuz(
        visibleSurahNumbers: Set<Int>,
        filteredSurahs: [V2SurahMeta] = V2MushafCatalog.surahs
    ) -> Int {
        let topSurahNumber: Int
        if let minVisible = visibleSurahNumbers.min(),
           filteredSurahs.contains(where: { $0.number == minVisible }) {
            topSurahNumber = minVisible
        } else if let first = filteredSurahs.first {
            topSurahNumber = first.number
        } else {
            return 1
        }
        return juz(forSurahNumber: topSurahNumber)
    }

    public static func juz(forSurahNumber surahNumber: Int) -> Int {
        let clamped = min(max(surahNumber, 1), V2MushafCatalog.surahs.count)
        return V2MushafCatalog.juz(forPage: V2MushafCatalog.surahs[clamped - 1].startPage)
    }

    public static func firstSurahNumber(forJuz juz: Int) -> Int {
        V2MushafCatalog.surah(forPage: V2MushafCatalog.startPage(forJuz: juz)).number
    }
}

// MARK: - Long-Press Translucent Spine Navigator Overlay

public struct V2MushafSpineNavigator: View {
    @Binding var isPresented: Bool
    let currentPage: Int
    let palette: AtharTheme.Palette
    let useArabicIndicDigits: Bool
    let onJumpToPage: (Int) -> Void

    @State private var mode: V2MushafSpineMode = .surah
    @State private var dragFraction: Double = 0.0
    @State private var isDragging: Bool = false

    public init(
        isPresented: Binding<Bool>, currentPage: Int, palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool, onJumpToPage: @escaping (Int) -> Void
    ) {
        _isPresented = isPresented
        self.currentPage = currentPage
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onJumpToPage = onJumpToPage
    }

    private var previewTitle: String {
        if mode == .surah {
            return V2MushafSpineMath.surah(forFraction: dragFraction).nameAr
        }
        let j = V2MushafSpineMath.juz(forFraction: dragFraction)
        return DigitFormatter.format("الجزء \(j)", useArabicIndic: useArabicIndicDigits)
    }

    private var previewPage: Int {
        V2MushafSpineMath.targetPage(forFraction: dragFraction, mode: mode)
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { isPresented = false }

            HStack(spacing: 14) {
                spinePanel
                if isDragging {
                    floatingPreviewBubble
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 36)
        }
        .onAppear {
            let surah = V2MushafCatalog.surah(forPage: currentPage)
            dragFraction = Double(surah.number - 1) / 113.0
        }
    }

    private var spinePanel: some View {
        VStack(spacing: 8) {
            Picker("", selection: $mode) {
                Text("السور").tag(V2MushafSpineMode.surah)
                Text("الأجزاء").tag(V2MushafSpineMode.juz)
            }
            .pickerStyle(.segmented)
            .frame(width: 112)

            GeometryReader { geo in
                let markers = mode == .surah
                    ? stride(from: 0, to: 114, by: 6).map { V2MushafCatalog.surahs[$0].nameAr }
                    : (1...30).filter { $0 == 1 || $0 % 3 == 0 }.map { DigitFormatter.format("ج \($0)", useArabicIndic: useArabicIndicDigits) }

                ZStack(alignment: .top) {
                    VStack(spacing: 0) {
                        ForEach(Array(markers.enumerated()), id: \.offset) { _, label in
                            Text(label)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.primaryInk.opacity(0.85))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .padding(.vertical, 6)

                    Capsule()
                        .fill(palette.goldAccent)
                        .frame(width: 104, height: 3)
                        .offset(y: max(4, min(geo.size.height - 8, CGFloat(dragFraction) * geo.size.height)))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDragging = true
                            let h = max(geo.size.height, 1)
                            dragFraction = min(max(Double(value.location.y / h), 0.0), 1.0)
                        }
                        .onEnded { value in
                            let h = max(geo.size.height, 1)
                            let finalFraction = min(max(Double(value.location.y / h), 0.0), 1.0)
                            let target = V2MushafSpineMath.targetPage(forFraction: finalFraction, mode: mode)
                            isDragging = false
                            isPresented = false
                            var transaction = Transaction()
                            transaction.disablesAnimations = true
                            withTransaction(transaction) {
                                onJumpToPage(target)
                            }
                        }
                )
            }
        }
        .padding(10)
        .frame(width: 128)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(palette.goldAccent.opacity(0.45), lineWidth: 1))
    }

    private var floatingPreviewBubble: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(previewTitle)
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.goldAccent)
                .lineLimit(1)
            Text(DigitFormatter.format("صفحة \(previewPage)", useArabicIndic: useArabicIndicDigits))
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                .atharMonospacedDigits()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.goldAccent.opacity(0.55), lineWidth: 1))
    }
}
