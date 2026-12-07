// ============================================================================
// V2TasbihStore.swift — Phase 1 Slice 1.8a Haptic Tasbih persistence & engine.
// Supports SubhanAllah (33), Alhamdulillah (33), AllahuAkbar (33),
// Istighfar (100), and Custom dhikr presets with milestone pulses (33/66/99/100)
// and persistent session, cycle, today, and lifetime totals.
// ============================================================================

import Combine
import Foundation

public struct V2TasbihPreset: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let phraseAr: String
    public let phraseEn: String
    public let meaningEn: String
    public let defaultTarget: Int
    public let isCustom: Bool

    public init(
        id: String,
        phraseAr: String,
        phraseEn: String,
        meaningEn: String,
        defaultTarget: Int,
        isCustom: Bool = false
    ) {
        self.id = id
        self.phraseAr = phraseAr
        self.phraseEn = phraseEn
        self.meaningEn = meaningEn
        self.defaultTarget = max(1, defaultTarget)
        self.isCustom = isCustom
    }

    public static let subhanAllah = V2TasbihPreset(
        id: "subhanallah",
        phraseAr: "سُبْحَانَ اللَّهِ",
        phraseEn: "SubhanAllah",
        meaningEn: "Glory be to Allah",
        defaultTarget: 33
    )

    public static let alhamdulillah = V2TasbihPreset(
        id: "alhamdulillah",
        phraseAr: "الْحَمْدُ لِلَّهِ",
        phraseEn: "Alhamdulillah",
        meaningEn: "All praise is due to Allah",
        defaultTarget: 33
    )

    public static let allahuAkbar = V2TasbihPreset(
        id: "allahuakbar",
        phraseAr: "اللَّهُ أَكْبَرُ",
        phraseEn: "Allahu Akbar",
        meaningEn: "Allah is the Greatest",
        defaultTarget: 33
    )

    public static let istighfar = V2TasbihPreset(
        id: "istighfar",
        phraseAr: "أَسْتَغْفِرُ اللَّهَ الْعَظِيمَ",
        phraseEn: "Istighfar",
        meaningEn: "I seek forgiveness from Allah",
        defaultTarget: 100
    )

    public static let custom = V2TasbihPreset(
        id: "custom",
        phraseAr: "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ",
        phraseEn: "Custom",
        meaningEn: "Custom Dhikr",
        defaultTarget: 33,
        isCustom: true
    )

    public static let allPresets: [V2TasbihPreset] = [
        .subhanAllah,
        .alhamdulillah,
        .allahuAkbar,
        .istighfar,
        .custom
    ]
}

public enum V2TasbihHapticPulse: Equatable, Sendable {
    case softTap
    case milestone(Int)
}

@MainActor
public final class V2TasbihStore: ObservableObject {
    public static let canonicalMilestones: Set<Int> = [33, 66, 99, 100]

    private enum StorageKey {
        static let selectedPresetId = "v2.tasbih.selectedPresetId"
        static let customPhraseAr = "v2.tasbih.customPhraseAr"
        static let customPhraseEn = "v2.tasbih.customPhraseEn"
        static let customTarget = "v2.tasbih.customTarget"
        static let sessionCount = "v2.tasbih.sessionCount"
        static let completedCycles = "v2.tasbih.completedCycles"
        static let todayTotal = "v2.tasbih.todayTotal"
        static let todayDayKey = "v2.tasbih.todayDayKey"
        static let lifetimeTotal = "v2.tasbih.lifetimeTotal"
    }

    private let defaults: UserDefaults
    private let dayKey: String

    @Published public private(set) var selectedPresetId: String
    @Published public private(set) var customPhraseAr: String
    @Published public private(set) var customPhraseEn: String
    @Published public private(set) var customTarget: Int
    @Published public private(set) var sessionCount: Int
    @Published public private(set) var completedCycles: Int
    @Published public private(set) var todayTotal: Int
    @Published public private(set) var lifetimeTotal: Int
    @Published public private(set) var lastPulse: V2TasbihHapticPulse?

    public init(
        defaults: UserDefaults = .standard,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        self.defaults = defaults
        let resolvedDayKey = Self.makeDayKey(for: now, calendar: calendar)
        self.dayKey = resolvedDayKey

        self.selectedPresetId = defaults.string(forKey: StorageKey.selectedPresetId)
            ?? V2TasbihPreset.subhanAllah.id
        self.customPhraseAr = defaults.string(forKey: StorageKey.customPhraseAr)
            ?? V2TasbihPreset.custom.phraseAr
        self.customPhraseEn = defaults.string(forKey: StorageKey.customPhraseEn)
            ?? "Custom Dhikr"
        let storedTarget = defaults.integer(forKey: StorageKey.customTarget)
        self.customTarget = storedTarget > 0 ? storedTarget : 33

        self.sessionCount = max(0, defaults.integer(forKey: StorageKey.sessionCount))
        self.completedCycles = max(0, defaults.integer(forKey: StorageKey.completedCycles))
        self.lifetimeTotal = max(0, defaults.integer(forKey: StorageKey.lifetimeTotal))

        let savedDay = defaults.string(forKey: StorageKey.todayDayKey)
        if savedDay == resolvedDayKey {
            self.todayTotal = max(0, defaults.integer(forKey: StorageKey.todayTotal))
        } else {
            self.todayTotal = 0
            defaults.set(resolvedDayKey, forKey: StorageKey.todayDayKey)
            defaults.set(0, forKey: StorageKey.todayTotal)
        }
    }

    public var activePreset: V2TasbihPreset {
        V2TasbihPreset.allPresets.first { $0.id == selectedPresetId } ?? .subhanAllah
    }

    public var activePhraseAr: String {
        activePreset.isCustom ? customPhraseAr : activePreset.phraseAr
    }

    public var activePhraseEn: String {
        activePreset.isCustom ? customPhraseEn : activePreset.phraseEn
    }

    public var activeTarget: Int {
        activePreset.isCustom ? max(1, customTarget) : activePreset.defaultTarget
    }

    public var cycleProgress: Double {
        let target = activeTarget
        guard target > 0 else { return 0 }
        let mod = sessionCount % target
        if sessionCount > 0 && mod == 0 {
            return 1.0
        }
        return Double(mod) / Double(target)
    }

    public func selectPreset(_ preset: V2TasbihPreset) {
        selectedPresetId = preset.id
        sessionCount = 0
        completedCycles = 0
        persist()
    }

    public func configureCustom(phraseAr: String, phraseEn: String, target: Int) {
        let trimmedAr = phraseAr.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEn = phraseEn.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedAr.isEmpty {
            customPhraseAr = trimmedAr
        }
        if !trimmedEn.isEmpty {
            customPhraseEn = trimmedEn
        }
        customTarget = min(max(target, 1), 1000)
        selectedPresetId = V2TasbihPreset.custom.id
        persist()
    }

    @discardableResult
    public func increment() -> V2TasbihHapticPulse {
        sessionCount += 1
        todayTotal += 1
        lifetimeTotal += 1

        let target = activeTarget
        let hitCycleBoundary = sessionCount % target == 0
        if hitCycleBoundary {
            completedCycles += 1
        }

        let pulse: V2TasbihHapticPulse
        if Self.canonicalMilestones.contains(sessionCount) || hitCycleBoundary {
            pulse = .milestone(sessionCount)
        } else {
            pulse = .softTap
        }

        lastPulse = pulse
        persist()
        return pulse
    }

    public func resetSession() {
        sessionCount = 0
        completedCycles = 0
        lastPulse = nil
        persist()
    }

    public func resetToday() {
        sessionCount = 0
        completedCycles = 0
        todayTotal = 0
        lastPulse = nil
        persist()
    }

    public func formatted(_ value: Int, useArabicIndic: Bool) -> String {
        DigitFormatter.format("\(value)", useArabicIndic: useArabicIndic)
    }

    private func persist() {
        defaults.set(selectedPresetId, forKey: StorageKey.selectedPresetId)
        defaults.set(customPhraseAr, forKey: StorageKey.customPhraseAr)
        defaults.set(customPhraseEn, forKey: StorageKey.customPhraseEn)
        defaults.set(customTarget, forKey: StorageKey.customTarget)
        defaults.set(sessionCount, forKey: StorageKey.sessionCount)
        defaults.set(completedCycles, forKey: StorageKey.completedCycles)
        defaults.set(todayTotal, forKey: StorageKey.todayTotal)
        defaults.set(dayKey, forKey: StorageKey.todayDayKey)
        defaults.set(lifetimeTotal, forKey: StorageKey.lifetimeTotal)
    }

    private static func makeDayKey(for date: Date, calendar: Calendar) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            locale: DigitFormatter.posixLocale,
            comps.year ?? 2026,
            comps.month ?? 1,
            comps.day ?? 1
        )
    }
}
