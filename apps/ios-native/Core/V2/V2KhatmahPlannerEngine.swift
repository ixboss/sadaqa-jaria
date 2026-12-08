// ============================================================================
// V2KhatmahPlannerEngine.swift — Wave 2.7B Nonisolated 3-Mode Khatmah Engine:
// - Mode 1 (By Duration): 7/15/30/60d presets or 1...365d -> 604p pace
// - Mode 2 (By Daily Target): pages/hizb/juz per day -> Hijri + Gregorian ETA
// - Mode 3 (Per-Prayer Split): 5 prayers + per-date completion toggles
// - Smart Auto-Rebalance + backward-compatible V2KhatmahStorage migration
// ============================================================================

import Foundation

public enum V2KhatmahMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case byDuration = "duration", byDailyTarget = "daily_target", perPrayer = "per_prayer"
    public var id: String { rawValue }
    public func label(isArabic: Bool) -> String {
        switch self {
        case .byDuration: return isArabic ? "بالمدة" : "Duration"
        case .byDailyTarget: return isArabic ? "بالورد اليومي" : "Daily Target"
        case .perPrayer: return isArabic ? "على الصلوات" : "Per Prayer"
        }
    }
}

public enum V2KhatmahTargetUnit: String, CaseIterable, Identifiable, Codable, Sendable {
    case pages, hizb, juz
    public var id: String { rawValue }
    public var pagesPerUnit: Double {
        self == .pages ? 1.0 : Double(V2KhatmahPlan.totalMushafPages) / (self == .hizb ? 60.0 : 30.0)
    }
    public var presets: [Int] { self == .pages ? [4, 10, 20] : [1, 2] }
    public var maxAmount: Int { self == .pages ? V2KhatmahPlan.totalMushafPages : (self == .hizb ? 60 : 30) }
    public func label(isArabic: Bool) -> String {
        switch self {
        case .pages: return isArabic ? "صفحة" : "Pages"
        case .hizb: return isArabic ? "حزب" : "Hizb"
        case .juz: return isArabic ? "جزء" : "Juz"
        }
    }
}

public enum V2KhatmahPrayerSlot: String, CaseIterable, Identifiable, Codable, Sendable {
    case fajr, dhuhr, asr, maghrib, isha
    public var id: String { rawValue }
    public func label(isArabic: Bool) -> String {
        switch self {
        case .fajr: return isArabic ? "الفجر" : "Fajr"
        case .dhuhr: return isArabic ? "الظهر" : "Dhuhr"
        case .asr: return isArabic ? "العصر" : "Asr"
        case .maghrib: return isArabic ? "المغرب" : "Maghrib"
        case .isha: return isArabic ? "العشاء" : "Isha"
        }
    }
}

public enum V2KhatmahPaceStatus: Equatable, Sendable {
    case completed, onTrack
    case ahead(pages: Int), behind(pages: Int)
}

public struct V2KhatmahPlannerState: Codable, Equatable, Sendable {
    public static let durationPresets: [Int] = [7, 15, 30, 60]
    public var mode: V2KhatmahMode
    public var targetDays: Int
    public var targetUnit: V2KhatmahTargetUnit
    public var targetAmount: Int
    public var perPrayerDailyPages: Int
    public var completedPages: Int
    public var startDateEpochSec: TimeInterval
    public var completedPrayersByDate: [String: [V2KhatmahPrayerSlot]]

    public init(
        mode: V2KhatmahMode = .byDuration, targetDays: Int = 30,
        targetUnit: V2KhatmahTargetUnit = .pages, targetAmount: Int = 20,
        perPrayerDailyPages: Int = 20, completedPages: Int = 0,
        startDateEpochSec: TimeInterval = Date().timeIntervalSince1970,
        completedPrayersByDate: [String: [V2KhatmahPrayerSlot]] = [:]
    ) {
        self.mode = mode
        self.targetDays = min(max(targetDays, 1), 365)
        self.targetUnit = targetUnit
        self.targetAmount = min(max(targetAmount, 1), targetUnit.maxAmount)
        self.perPrayerDailyPages = min(max(perPrayerDailyPages, 1), V2KhatmahPlan.totalMushafPages)
        self.completedPages = min(max(completedPages, 0), V2KhatmahPlan.totalMushafPages)
        self.startDateEpochSec = startDateEpochSec
        self.completedPrayersByDate = completedPrayersByDate
    }

    public var startDate: Date { Date(timeIntervalSince1970: startDateEpochSec) }
    public var remainingPages: Int { max(0, V2KhatmahPlan.totalMushafPages - completedPages) }
    public var progressFraction: Double { Double(completedPages) / Double(V2KhatmahPlan.totalMushafPages) }

    public var baseDailyPagesExact: Double {
        switch mode {
        case .byDuration: return Double(V2KhatmahPlan.totalMushafPages) / Double(targetDays)
        case .byDailyTarget: return Double(targetAmount) * targetUnit.pagesPerUnit
        case .perPrayer: return Double(perPrayerDailyPages)
        }
    }

    public var effectiveTargetDays: Int {
        if mode == .byDuration { return targetDays }
        return min(365, max(1, Int(ceil(Double(V2KhatmahPlan.totalMushafPages) / max(0.01, baseDailyPagesExact)))))
    }

    public func completedSlots(forDayKey dayKey: String) -> Set<V2KhatmahPrayerSlot> {
        Set(completedPrayersByDate[dayKey] ?? [])
    }

    public mutating func togglePrayer(_ slot: V2KhatmahPrayerSlot, dayKey: String, slotPages: Int) {
        var set = Set(completedPrayersByDate[dayKey] ?? [])
        let delta = max(0, slotPages)
        if set.contains(slot) { set.remove(slot); completedPages = max(0, completedPages - delta) }
        else { set.insert(slot); completedPages = min(V2KhatmahPlan.totalMushafPages, completedPages + delta) }
        completedPrayersByDate[dayKey] = V2KhatmahPrayerSlot.allCases.filter { set.contains($0) }
    }
}

public struct V2KhatmahPrayerAllocation: Identifiable, Equatable, Sendable {
    public let prayer: V2KhatmahPrayerSlot
    public let pages: Int
    public var id: String { prayer.rawValue }
}

public struct V2KhatmahScheduleSnapshot: Equatable, Sendable {
    public let remainingPages, elapsedDays, remainingDays, baseDailyPages, adjustedDailyPages: Int
    public let baseDailyPagesExact, adjustedDailyPagesExact: Double
    public let isRebalanced: Bool
    public let paceStatus: V2KhatmahPaceStatus
    public let prayerSplit: [V2KhatmahPrayerAllocation]
    public let projectedFinishDate: Date
    public let projectedFinishGregorianAr, projectedFinishGregorianEn: String
    public let projectedFinishHijriAr, projectedFinishHijriEn: String

    public func statusMessage(isArabic: Bool, useArabicIndic: Bool) -> String {
        let raw: String
        switch paceStatus {
        case .completed: raw = isArabic ? "أتممت الختمة بحمد الله" : "Khatmah complete — Alhamdulillah"
        case .ahead(let p): raw = isArabic ? "متقدم بـ \(p) صفحة — وتيرة مباركة" : "\(p) pages ahead — steady pace"
        case .onTrack: raw = isArabic ? "على المسار المخطط — واصل بهدوء" : "Right on schedule — keep going"
        case .behind: raw = isArabic ? "إعادة توزيع ذكية: \(adjustedDailyPages) صفحة/يوم" : "Smart rebalance: \(adjustedDailyPages) pages/day"
        }
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    public func projectedFinishLabel(isArabic: Bool, useArabicIndic: Bool) -> String {
        let g = isArabic ? projectedFinishGregorianAr : projectedFinishGregorianEn
        let h = isArabic ? projectedFinishHijriAr : projectedFinishHijriEn
        return DigitFormatter.format("\(h) · \(g)", useArabicIndic: useArabicIndic)
    }
}

public enum V2KhatmahPlannerEngine {
    public static func dayKey(for date: Date, timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", locale: DigitFormatter.posixLocale, c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    public static func splitAcrossPrayers(dailyPages: Int) -> [V2KhatmahPrayerAllocation] {
        let total = max(0, dailyPages), base = total / 5, rem = total % 5
        return V2KhatmahPrayerSlot.allCases.enumerated().map { idx, slot in
            V2KhatmahPrayerAllocation(prayer: slot, pages: base + (idx < rem ? 1 : 0))
        }
    }

    public static func evaluate(_ state: V2KhatmahPlannerState, now: Date = Date(), timeZone: TimeZone = .current) -> V2KhatmahScheduleSnapshot {
        var greg = Calendar(identifier: .gregorian); greg.timeZone = timeZone
        let elapsed = max(0, greg.dateComponents([.day], from: greg.startOfDay(for: state.startDate), to: greg.startOfDay(for: now)).day ?? 0)
        let today = greg.startOfDay(for: now), remaining = state.remainingPages
        let baseExact = state.baseDailyPagesExact, baseRounded = remaining == 0 ? 0 : Int(ceil(baseExact))
        let remDays: Int, adjDaily: Int, projDays: Int
        let adjExact: Double
        let status: V2KhatmahPaceStatus

        if remaining == 0 {
            remDays = 0; adjExact = 0; adjDaily = 0; projDays = 0; status = .completed
        } else {
            remDays = max(1, state.effectiveTargetDays - elapsed)
            let expected = min(V2KhatmahPlan.totalMushafPages, Int((Double(elapsed) * baseExact).rounded()))
            let delta = state.completedPages - expected
            if state.mode == .byDuration {
                adjExact = Double(remaining) / Double(remDays); adjDaily = Int(ceil(adjExact)); projDays = remDays
            } else {
                let natDays = max(1, Int(ceil(Double(remaining) / max(0.01, baseExact))))
                adjExact = delta < 0 ? (Double(remaining) / Double(remDays)) : baseExact
                adjDaily = Int(ceil(adjExact)); projDays = delta < 0 ? remDays : natDays
            }
            status = delta > 0 ? .ahead(pages: delta) : (delta < 0 ? .behind(pages: abs(delta)) : .onTrack)
        }

        let finish = greg.date(byAdding: .day, value: projDays, to: today) ?? today
        let dates = formatDates(finish, timeZone: timeZone)
        return V2KhatmahScheduleSnapshot(
            remainingPages: remaining, elapsedDays: elapsed, remainingDays: remDays,
            baseDailyPages: baseRounded, adjustedDailyPages: adjDaily,
            baseDailyPagesExact: baseExact, adjustedDailyPagesExact: adjExact,
            isRebalanced: adjDaily != baseRounded && remaining > 0, paceStatus: status,
            prayerSplit: splitAcrossPrayers(dailyPages: adjDaily), projectedFinishDate: finish,
            projectedFinishGregorianAr: dates.gAr, projectedFinishGregorianEn: dates.gEn,
            projectedFinishHijriAr: dates.hAr, projectedFinishHijriEn: dates.hEn
        )
    }

    public static func compactModeSummary(state: V2KhatmahPlannerState, snapshot: V2KhatmahScheduleSnapshot, isArabic: Bool, useArabicIndic: Bool) -> String {
        let raw: String
        if snapshot.remainingPages == 0 {
            raw = isArabic ? "ختمة مكتملة" : "Khatmah complete"
        } else {
            switch state.mode {
            case .perPrayer:
                let p = snapshot.prayerSplit.first?.pages ?? 0
                raw = isArabic ? "\(p) صفحات/صلاة" : "\(p) pages/prayer"
            case .byDailyTarget:
                let u = state.targetUnit.label(isArabic: isArabic)
                raw = isArabic ? "\(state.targetAmount) \(u)/يوم" : "\(state.targetAmount) \(u)/day"
            case .byDuration:
                raw = isArabic ? "\(snapshot.adjustedDailyPages) صفحة/يوم" : "\(snapshot.adjustedDailyPages) pages/day"
            }
        }
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    private static func formatDates(_ date: Date, timeZone: TimeZone) -> (gAr: String, gEn: String, hAr: String, hEn: String) {
        var gCal = Calendar(identifier: .gregorian); gCal.timeZone = timeZone
        let gc = gCal.dateComponents([.day, .month, .year], from: date)
        let gArM = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]
        let gEnM = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let gm = min(max((gc.month ?? 1) - 1, 0), 11)
        var hCal = Calendar(identifier: .islamicUmmAlQura); hCal.timeZone = timeZone
        let hc = hCal.dateComponents([.day, .month, .year], from: date)
        let hArM = ["محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة", "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة"]
        let hEnM = ["Muharram", "Safar", "Rabi' I", "Rabi' II", "Jumada I", "Jumada II", "Rajab", "Sha'ban", "Ramadan", "Shawwal", "Dhul Qi'dah", "Dhul Hijjah"]
        let hm = min(max((hc.month ?? 1) - 1, 0), 11)
        return ("\(gc.day ?? 1) \(gArM[gm]) \(gc.year ?? 2026)", "\(gc.day ?? 1) \(gEnM[gm]) \(gc.year ?? 2026)",
                "\(hc.day ?? 1) \(hArM[hm]) \(hc.year ?? 1447) هـ", "\(hc.day ?? 1) \(hEnM[hm]) \(hc.year ?? 1447) AH")
    }
}

public enum V2KhatmahPlannerStorage {
    public static let stateStorageKey = "v2.khatmah.planner.v2"

    public static func load(defaults: UserDefaults = .standard, core: (any CoreAPI)? = nil, fallbackCompletedPages: Int = 0) -> V2KhatmahPlannerState {
        let corePage = core.flatMap { (try? $0.getReadingProgress()).map { Int($0.page) } } ?? 0
        let bestPages = max(corePage, max(defaults.integer(forKey: V2KhatmahStorage.completedPagesKey), fallbackCompletedPages))
        if let data = defaults.data(forKey: stateStorageKey),
           var decoded = try? JSONDecoder().decode(V2KhatmahPlannerState.self, from: data) {
            decoded.completedPages = min(V2KhatmahPlan.totalMushafPages, max(decoded.completedPages, bestPages))
            return decoded
        }
        let legacyDays = defaults.integer(forKey: V2KhatmahStorage.targetDaysKey)
        return V2KhatmahPlannerState(mode: .byDuration, targetDays: legacyDays > 0 ? legacyDays : 30, completedPages: bestPages)
    }

    public static func save(_ state: V2KhatmahPlannerState, defaults: UserDefaults = .standard, core: (any CoreAPI)? = nil) {
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: stateStorageKey) }
        let legacy = V2KhatmahPlan(targetDays: state.effectiveTargetDays, completedPages: state.completedPages)
        if let core { V2KhatmahStorage.save(legacy, defaults: defaults, core: core) }
        else { defaults.set(legacy.targetDays, forKey: V2KhatmahStorage.targetDaysKey); defaults.set(legacy.completedPages, forKey: V2KhatmahStorage.completedPagesKey) }
    }
}
