// ============================================================================
// V2PersonalDuasAndAsmaView.swift — Wave 2.0c Personal Duas + 99 Asma Al-Husna.
// - Personal Duas (`أذكاري الخاصة`): UserDefaults/JSON CRUD store (ZERO SwiftData),
//   half-sheet Add/Edit form (Arabic text, optional transliteration, target 1...999),
//   and tap-to-count handoff to V2AthkarReaderView.
// - Asma Al-Husna (`أسماء الله الحسنى`): Complete offline 99 Names of Allah in a
//   2-column AtharTheme grid with instant Arabic/English search filter.
// ============================================================================

import Combine
import Foundation
import SwiftUI

// MARK: - Personal Duas Model & UserDefaults/JSON CRUD Store (ZERO SwiftData)

public struct V2PersonalDua: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var textAr: String
    public var transliteration: String
    public var targetCount: Int
    public var createdAtMs: Int64

    public init(
        id: String = UUID().uuidString,
        textAr: String,
        transliteration: String = "",
        targetCount: Int = 1,
        createdAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0)
    ) {
        self.id = id
        self.textAr = textAr.trimmingCharacters(in: .whitespacesAndNewlines)
        self.transliteration = transliteration.trimmingCharacters(in: .whitespacesAndNewlines)
        self.targetCount = min(max(targetCount, 1), 999)
        self.createdAtMs = createdAtMs
    }

    public func toAthkarItem() -> V2AthkarItem {
        V2AthkarItem(
            id: "personal.\(id)", categoryId: "personal_duas",
            titleAr: "أذكاري الخاصة", titleEn: "Personal Dua",
            textAr: textAr, transliteration: transliteration, translationEn: "",
            sourceAr: "ذِكر خاص", sourceEn: "Personal", countTarget: targetCount
        )
    }
}

@MainActor
public final class V2PersonalDuasStore: ObservableObject {
    public static let storageKey = "sadaqa.v2.personalDuas.v1"

    private let defaults: UserDefaults
    @Published public private(set) var duas: [V2PersonalDua]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([V2PersonalDua].self, from: data) {
            self.duas = decoded
        } else {
            self.duas = []
        }
    }

    @discardableResult
    public func add(textAr: String, transliteration: String = "", targetCount: Int = 1) -> V2PersonalDua? {
        let trimmed = textAr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let dua = V2PersonalDua(textAr: trimmed, transliteration: transliteration, targetCount: targetCount)
        duas.insert(dua, at: 0)
        persist()
        return dua
    }

    @discardableResult
    public func update(id: String, textAr: String, transliteration: String = "", targetCount: Int) -> Bool {
        let trimmed = textAr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = duas.firstIndex(where: { $0.id == id }) else { return false }
        duas[idx].textAr = trimmed
        duas[idx].transliteration = transliteration.trimmingCharacters(in: .whitespacesAndNewlines)
        duas[idx].targetCount = min(max(targetCount, 1), 999)
        persist()
        return true
    }

    public func delete(id: String) {
        duas.removeAll { $0.id == id }
        persist()
    }

    public func delete(at offsets: IndexSet) {
        duas.remove(atOffsets: offsets)
        persist()
    }

    public var athkarItems: [V2AthkarItem] { duas.map { $0.toAthkarItem() } }

    private func persist() {
        if let data = try? JSONEncoder().encode(duas) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}

// MARK: - Complete Offline 99 Asma Al-Husna Catalog

public struct V2AsmaName: Identifiable, Equatable, Sendable {
    public var id: Int { number }
    public let number: Int
    public let nameAr: String
    public let transliteration: String
    public let meaningAr: String
    public let meaningEn: String
}

public enum V2AsmaAlHusnaCatalog {
    public static let allNames: [V2AsmaName] = rawRows.enumerated().map { idx, row in
        V2AsmaName(number: idx + 1, nameAr: row.0, transliteration: row.1, meaningAr: row.2, meaningEn: row.3)
    }

    public static func search(_ query: String) -> [V2AsmaName] {
        let normalized = normalizeArabic(query).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return allNames }
        return allNames.filter { item in
            normalizeArabic(item.nameAr).lowercased().contains(normalized)
                || item.transliteration.lowercased().contains(normalized)
                || normalizeArabic(item.meaningAr).lowercased().contains(normalized)
                || item.meaningEn.lowercased().contains(normalized)
                || "\(item.number)" == normalized
        }
    }

    private static func normalizeArabic(_ text: String) -> String {
        let filtered = text.unicodeScalars.filter { s in
            let v = s.value
            return !((v >= 0x064B && v <= 0x065F) || v == 0x0670 || v == 0x0640)
        }
        return String(String.UnicodeScalarView(filtered))
            .replacingOccurrences(of: "أ", with: "ا").replacingOccurrences(of: "إ", with: "ا")
            .replacingOccurrences(of: "آ", with: "ا").replacingOccurrences(of: "ٱ", with: "ا")
    }

    private static let rawRows: [(String, String, String, String)] = [
        ("الرَّحْمَنُ", "Ar-Rahman", "ذو الرحمة الواسعة", "The Entirely Merciful"), ("الرَّحِيمُ", "Ar-Rahim", "الرحيم بعباده المؤمنين", "The Especially Merciful"),
        ("الْمَلِكُ", "Al-Malik", "المالك لكل شيء", "The Sovereign"), ("الْقُدُّوسُ", "Al-Quddus", "المنزه عن كل نقص", "The Absolutely Pure"),
        ("السَّلَامُ", "As-Salam", "السالم من كل عيب", "The Source of Peace"), ("الْمُؤْمِنُ", "Al-Mu'min", "الواهب للأمن والأمان", "The Granter of Security"),
        ("الْمُهَيْمِنُ", "Al-Muhaymin", "الرقيب الحافظ لكل شيء", "The Guardian"), ("الْعَزِيزُ", "Al-Aziz", "الغالب الذي لا يُغلب", "The Almighty"),
        ("الْجَبَّارُ", "Al-Jabbar", "القاهر الجابر للضعفاء", "The Compeller"), ("الْمُتَكَبِّرُ", "Al-Mutakabbir", "المتعالي عن صفات الخلق", "The Supreme"),
        ("الْخَالِقُ", "Al-Khaliq", "المبدع للخلق من العدم", "The Creator"), ("الْبَارِئُ", "Al-Bari'", "المصور الخالق بقدرة", "The Evolver"),
        ("الْمُصَوِّرُ", "Al-Musawwir", "المنشئ للصور والأشكال", "The Fashioner"), ("الْغَفَّارُ", "Al-Ghaffar", "كثير المغفرة والستر", "The Repeatedly Forgiving"),
        ("الْقَهَّارُ", "Al-Qahhar", "الغالب على كل شيء", "The Subduer"), ("الْوَهَّابُ", "Al-Wahhab", "كثير العطاء بلا عوض", "The Bestower"),
        ("الرَّزَّاقُ", "Ar-Razzaq", "المتكفل بأرزاق الخلق", "The Provider"), ("الْفَتَّاحُ", "Al-Fattah", "الفاتح لأبواب الرحمة", "The Opener"),
        ("الْعَلِيمُ", "Al-Alim", "المحيط علمه بكل شيء", "The All-Knowing"), ("الْقَابِضُ", "Al-Qabid", "الممسك للرزق بحكمته", "The Withholder"),
        ("الْبَاسِطُ", "Al-Basit", "الموسع في الرزق والرحمة", "The Extender"), ("الْخَافِضُ", "Al-Khafid", "المذل للمتكبرين بعدله", "The Reducer"),
        ("الرَّافِعُ", "Ar-Rafi'", "الرافع لأوليائه بفضله", "The Exalter"), ("الْمُعِزُّ", "Al-Mu'izz", "الواهب للعزة لمن يشاء", "The Honorer"),
        ("الْمُذِلُّ", "Al-Mudhill", "المذل لمن عصاه بعدله", "The Dishonorer"), ("السَّمِيعُ", "As-Sami'", "السميع لكل الأصوات", "The All-Hearing"),
        ("الْبَصِيرُ", "Al-Basir", "المبصر لكل ظاهر وخفي", "The All-Seeing"), ("الْحَكَمُ", "Al-Hakam", "الفاصل بين الحق والباطل", "The Judge"),
        ("الْعَدْلُ", "Al-Adl", "المطلق في عدله وحكمه", "The Utterly Just"), ("اللَّطِيفُ", "Al-Latif", "الرفيق بعباده الخبير", "The Subtle One"),
        ("الْخَبِيرُ", "Al-Khabir", "العالم ببواطن الأمور", "The All-Aware"), ("الْحَلِيمُ", "Al-Halim", "الذي لا يعاجل بالعقوبة", "The Forbearing"),
        ("الْعَظِيمُ", "Al-Azim", "الكبير في ذاته وصفاته", "The Magnificent"), ("الْغَفُورُ", "Al-Ghafur", "الساتر للذنوب المتجاوز", "The All-Forgiving"),
        ("الشَّكُورُ", "Ash-Shakur", "المثيب على العمل القليل", "The Appreciative"), ("الْعَلِيُّ", "Al-Aliyy", "الأعلى فوق كل شيء", "The Most High"),
        ("الْكَبِيرُ", "Al-Kabir", "الأكبر من كل شيء", "The Most Great"), ("الْحَفِيظُ", "Al-Hafiz", "الحافظ للخلق والأعمال", "The Preserver"),
        ("الْمُقِيتُ", "Al-Muqit", "المقتدر الموصل للأقوات", "The Sustainer"), ("الْحَسِيبُ", "Al-Hasib", "الكافي المحاسب لعباده", "The Reckoner"),
        ("الْجَلِيلُ", "Al-Jalil", "العظيم ذو الجلال والكمال", "The Majestic"), ("الْكَرِيمُ", "Al-Karim", "كثير الخير والفضل والعطاء", "The Generous"),
        ("الرَّقِيبُ", "Ar-Raqib", "المطلع الحافظ الذي لا يغفل", "The Watchful"), ("الْمُجِيبُ", "Al-Mujib", "المستجيب لدعاء السائلين", "The Responsive"),
        ("الْوَاسِعُ", "Al-Wasi'", "الواسع في رحمته وعلمه", "The All-Encompassing"), ("الْحَكِيمُ", "Al-Hakim", "الواضع للأشياء في مواضعها", "The All-Wise"),
        ("الْوَدُودُ", "Al-Wadud", "المحب لأوليائه المحبوب لديهم", "The Most Loving"), ("الْمَجِيدُ", "Al-Majid", "الكثير الإحسان والعظمة", "The Glorious"),
        ("الْبَاعِثُ", "Al-Ba'ith", "الباعث للخلق يوم القيامة", "The Resurrector"), ("الشَّهِيدُ", "Ash-Shahid", "الحاضر المطلع على كل شيء", "The Witness"),
        ("الْحَقُّ", "Al-Haqq", "الثابت وجوده وأمره ووعده", "The Truth"), ("الْوَكِيلُ", "Al-Wakil", "الكفيل بأمور الخلق", "The Trustee"),
        ("الْقَوِيُّ", "Al-Qawiyy", "التام القوة والقدرة", "The All-Strong"), ("الْمَتِينُ", "Al-Matin", "الشديد القوة بلا ضعف", "The Firm"),
        ("الْوَلِيُّ", "Al-Waliyy", "الناصر المحب لعباده المؤمنين", "The Protecting Friend"), ("الْحَمِيدُ", "Al-Hamid", "المستحق للحمد والثناء وحده", "The Praiseworthy"),
        ("الْمُحْصِي", "Al-Muhsi", "المحيط علماً بعدد كل شيء", "The Counter of All"), ("الْمُبْدِئُ", "Al-Mubdi'", "المنشئ للخلق أول مرة", "The Originator"),
        ("الْمُعِيدُ", "Al-Mu'id", "المعيد للخلق بعد الموت", "The Restorer"), ("الْمُحْيِي", "Al-Muhyi", "الواهب للحياة لكل حي", "The Giver of Life"),
        ("الْمُمِيتُ", "Al-Mumit", "القابض للأرواح بقدرته", "The Bringer of Death"), ("الْحَيُّ", "Al-Hayy", "الدائم الحياة الذي لا يموت", "The Ever-Living"),
        ("الْقَيُّومُ", "Al-Qayyum", "القائم بنفسه المقيم لغيره", "The Self-Sustaining"), ("الْوَاجِدُ", "Al-Wajid", "الغني الذي لا يعوزه شيء", "The Finder"),
        ("الْمَاجِدُ", "Al-Majid", "العظيم الشرف والجود", "The Noble"), ("الْوَاحِدُ", "Al-Wahid", "المتفرد في ذاته وصفاته", "The Unique"),
        ("الْأَحَدُ", "Al-Ahad", "الفرد الذي لا شريك له", "The One"), ("الصَّمَدُ", "As-Samad", "المقصود في الحوائج كلها", "The Eternal Refuge"),
        ("الْقَادِرُ", "Al-Qadir", "المتمكن من فعل ما يشاء", "The Capable"), ("الْمُقْتَدِرُ", "Al-Muqtadir", "التام القدرة والسلطان", "The Omnipotent"),
        ("الْمُقَدِّمُ", "Al-Muqaddim", "المقدم لمن يشاء بحكمته", "The Expediter"), ("الْمُؤَخِّرُ", "Al-Mu'akhkhir", "المؤخر لمن يشاء بحكمته", "The Delayer"),
        ("الْأَوَّلُ", "Al-Awwal", "الذي ليس قبله شيء", "The First"), ("الْآخِرُ", "Al-Akhir", "الباقي الذي ليس بعده شيء", "The Last"),
        ("الظَّاهِرُ", "Az-Zahir", "العالي فوق كل شيء", "The Manifest"), ("الْبَاطِنُ", "Al-Batin", "القريب العالم بالخفايا", "The Hidden"),
        ("الْوَالِي", "Al-Wali", "المالك المدبر لجميع الأمور", "The Governor"), ("الْمُتَعَالِي", "Al-Muta'ali", "المنزه العالي في عظمته", "The Most Exalted"),
        ("الْبَرُّ", "Al-Barr", "المحسن العطوف على عباده", "The Source of Goodness"), ("التَّوَّابُ", "At-Tawwab", "القابل لتوبة التائبين", "The Acceptor of Repentance"),
        ("الْمُنْتَقِمُ", "Al-Muntaqim", "المعاقب للظالمين بعدله", "The Avenger"), ("الْعَفُوُّ", "Al-Afuww", "الماحي للذنوب والخطايا", "The Pardoner"),
        ("الرَّؤُوفُ", "Ar-Ra'uf", "الشديد الرحمة والشفقة", "The Most Kind"), ("مَالِكُ الْمُلْكِ", "Malik-ul-Mulk", "المتصرف في ملكه كيف يشاء", "Owner of Sovereignty"),
        ("ذُو الْجَلَالِ وَالْإِكْرَامِ", "Dhul-Jalali wal-Ikram", "صاحب العظمة والفضل", "Lord of Majesty & Generosity"), ("الْمُقْسِطُ", "Al-Muqsit", "العادل المنصف في حكمه", "The Equitable"),
        ("الْجَامِعُ", "Al-Jami'", "الجامع للناس ليوم لا ريب فيه", "The Gatherer"), ("الْغَنِيُّ", "Al-Ghaniyy", "المستغني عن جميع خلقه", "The Self-Sufficient"),
        ("الْمُغْنِي", "Al-Mughni", "المغني لمن يشاء من عباده", "The Enricher"), ("الْمَانِعُ", "Al-Mani'", "الحامي المانع لمن يشاء", "The Preventer"),
        ("الضَّارُّ", "Ad-Darr", "المقدر للابتلاء بحكمته", "The Distresser"), ("النَّافِعُ", "An-Nafi'", "الموصل للنفع والخير", "The Propitious"),
        ("النُّورُ", "An-Nur", "نور السماوات والأرض الهادي", "The Light"), ("الْهَادِي", "Al-Hadi", "المرشد للخلق إلى الحق", "The Guide"),
        ("الْبَدِيعُ", "Al-Badi'", "المبدع للخلق على غير مثال", "The Incomparable Originator"), ("الْبَاقِي", "Al-Baqi", "الدائم الوجود الذي لا يفنى", "The Everlasting"),
        ("الْوَارِثُ", "Al-Warith", "الباقي بعد فناء الخلق", "The Inheritor"), ("الرَّشِيدُ", "Ar-Rashid", "المرشد إلى الصواب بحكمته", "The Guide to the Right Path"),
        ("الصَّبُورُ", "As-Sabur", "الحليم الذي لا يعاجل بالعقوبة", "The Patient")
    ]
}

// MARK: - Personal Duas Sheet View (CRUD + Half-Sheet Editor)

public struct V2PersonalDuasSheetView: View {
    @ObservedObject private var store: V2PersonalDuasStore
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onStartCounting: ([V2AthkarItem], Int) -> Void

    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode
    @Environment(\.dismiss) private var dismiss

    @State private var showEditorSheet: Bool = false
    @State private var editingDuaId: String?
    @State private var draftTextAr: String = ""
    @State private var draftTransliteration: String = ""
    @State private var draftTarget: Int = 3

    public init(
        store: V2PersonalDuasStore, palette: AtharTheme.Palette, useArabicIndicDigits: Bool,
        onStartCounting: @escaping ([V2AthkarItem], Int) -> Void
    ) {
        self.store = store
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onStartCounting = onStartCounting
    }

    private var language: V2AppLanguagePreference { V2AppLanguagePreference(rawValue: appLanguageCode) ?? .arabic }
    private var isArabic: Bool { language == .arabic }
    private func label(_ ar: String, _ en: String) -> String { isArabic ? ar : en }

    public var body: some View {
        NavigationStack {
            Group {
                if store.duas.isEmpty { emptyStateView } else { duasListView }
            }
            .background(palette.canvas.ignoresSafeArea())
            .environment(\.layoutDirection, language.layoutDirection)
            .navigationTitle(label("أذكاري الخاصة", "Personal Duas"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(V2L10n.text(.done, language: language)) { dismiss() }.foregroundStyle(palette.goldAccent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { openCreateForm() } label: { Image(systemName: "plus").foregroundStyle(palette.goldAccent) }
                }
            }
            .sheet(isPresented: $showEditorSheet) {
                duaEditorHalfSheet.presentationDetents([.medium, .large])
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 14) {
            Image(systemName: "hands.sparkles.fill").font(.system(size: 38)).foregroundStyle(palette.goldAccent)
            Text(label("لا توجد أذكار خاصة بعد", "No Personal Duas Yet")).font(.headline.weight(.semibold)).foregroundStyle(palette.primaryInk)
            Text(label("أضف أدعيتك وأذكارك اليومية واضغط عليها للعدّ في القارئ.", "Add your personal duas and tap any card to count in the Athkar Reader."))
                .font(.subheadline).foregroundStyle(palette.secondaryInk).multilineTextAlignment(.center).padding(.horizontal, 28)
            Button { openCreateForm() } label: {
                Label(label("إضافة دعاء", "Add Personal Dua"), systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.bold)).foregroundStyle(palette.activePrayerInk)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(palette.activePrayerHero, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var duasListView: some View {
        List {
            ForEach(Array(store.duas.enumerated()), id: \.element.id) { index, dua in
                HStack(spacing: 12) {
                    Button {
                        let items = store.athkarItems
                        dismiss()
                        onStartCounting(items, index)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(dua.textAr).font(.body.weight(.semibold)).foregroundStyle(palette.primaryInk).multilineTextAlignment(.leading)
                            if !dua.transliteration.isEmpty {
                                Text(dua.transliteration).font(.caption.italic()).foregroundStyle(palette.secondaryInk)
                            }
                            Text(label("التكرار: ", "Target: ") + DigitFormatter.format("\(dua.targetCount)", useArabicIndic: useArabicIndicDigits))
                                .font(.caption2.weight(.bold)).atharMonospacedDigits().foregroundStyle(palette.goldAccent)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)

                    Button { openEditForm(dua) } label: {
                        Image(systemName: "pencil").font(.caption.weight(.semibold)).foregroundStyle(palette.goldAccent)
                            .padding(8).background(palette.canvas, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .listRowBackground(palette.surface)
            }
            .onDelete { store.delete(at: $0) }
        }
        .scrollContentBackground(.hidden)
    }

    private func openCreateForm() {
        editingDuaId = nil; draftTextAr = ""; draftTransliteration = ""; draftTarget = 3; showEditorSheet = true
    }

    private func openEditForm(_ dua: V2PersonalDua) {
        editingDuaId = dua.id; draftTextAr = dua.textAr; draftTransliteration = dua.transliteration; draftTarget = dua.targetCount; showEditorSheet = true
    }

    private var duaEditorHalfSheet: some View {
        NavigationStack {
            Form {
                Section(label("نص الدعاء أو الذكر", "Arabic Dua Text")) {
                    TextField(label("اكتب الذكر هنا...", "Enter Arabic text..."), text: $draftTextAr, axis: .vertical).lineLimit(3...6)
                    TextField(label("النطق (اختياري)", "Transliteration (optional)"), text: $draftTransliteration)
                }
                Section(label("عدد التكرار (١ - ٩٩٩)", "Target Count (1 - 999)")) {
                    Stepper(label("الهدف: ", "Target: ") + DigitFormatter.format("\(draftTarget)", useArabicIndic: useArabicIndicDigits), value: $draftTarget, in: 1...999)
                    HStack(spacing: 8) {
                        ForEach([1, 3, 7, 33, 100], id: \.self) { preset in
                            Button(DigitFormatter.format("\(preset)", useArabicIndic: useArabicIndicDigits)) { draftTarget = preset }
                                .font(.caption.weight(.bold)).padding(.horizontal, 10).padding(.vertical, 5)
                                .background(draftTarget == preset ? palette.activePrayerHero : palette.surface, in: Capsule())
                                .foregroundStyle(draftTarget == preset ? palette.activePrayerInk : palette.primaryInk)
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            .environment(\.layoutDirection, language.layoutDirection)
            .navigationTitle(editingDuaId == nil ? label("إضافة ذكر خاص", "New Personal Dua") : label("تعديل الذكر", "Edit Personal Dua"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(V2L10n.text(.cancel, language: language)) { showEditorSheet = false } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(label("حفظ", "Save")) {
                        if let editId = editingDuaId {
                            store.update(id: editId, textAr: draftTextAr, transliteration: draftTransliteration, targetCount: draftTarget)
                        } else {
                            store.add(textAr: draftTextAr, transliteration: draftTransliteration, targetCount: draftTarget)
                        }
                        showEditorSheet = false
                    }
                    .fontWeight(.semibold)
                    .disabled(draftTextAr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - 99 Asma Al-Husna 2-Column Grid Sheet View

public struct V2AsmaAlHusnaSheetView: View {
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""

    public init(palette: AtharTheme.Palette, useArabicIndicDigits: Bool) {
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
    }

    private var language: V2AppLanguagePreference { V2AppLanguagePreference(rawValue: appLanguageCode) ?? .arabic }
    private var isArabic: Bool { language == .arabic }
    private var filteredNames: [V2AsmaName] { V2AsmaAlHusnaCatalog.search(query) }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(palette.secondaryInk)
                        TextField(isArabic ? "ابحث في أسماء الله الحسنى..." : "Search 99 Names of Allah...", text: $query)
                            .foregroundStyle(palette.primaryInk)
                        if !query.isEmpty {
                            Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(palette.secondaryInk) }.buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(filteredNames) { item in
                            VStack(spacing: 6) {
                                HStack {
                                    Text(DigitFormatter.format("\(item.number)", useArabicIndic: useArabicIndicDigits))
                                        .font(.caption2.weight(.bold)).atharMonospacedDigits().foregroundStyle(palette.goldAccent)
                                        .padding(.horizontal, 7).padding(.vertical, 2).background(palette.canvas, in: Capsule())
                                    Spacer()
                                }
                                Text(item.nameAr).font(.system(size: 22, weight: .bold, design: .serif)).foregroundStyle(palette.primaryInk)
                                    .multilineTextAlignment(.center).minimumScaleFactor(0.75).lineLimit(2)
                                if !isArabic {
                                    Text(item.transliteration).font(.caption2.weight(.semibold)).foregroundStyle(palette.goldAccent)
                                }
                                Text(isArabic ? item.meaningAr : item.meaningEn).font(.caption2).foregroundStyle(palette.secondaryInk)
                                    .multilineTextAlignment(.center).lineLimit(2)
                            }
                            .padding(12).frame(maxWidth: .infinity, minHeight: 112)
                            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                        }
                    }
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .environment(\.layoutDirection, language.layoutDirection)
            .navigationTitle(isArabic ? "أسماء الله الحسنى" : "99 Names of Allah")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(V2L10n.text(.done, language: language)) { dismiss() }.foregroundStyle(palette.goldAccent)
                }
            }
        }
    }
}
