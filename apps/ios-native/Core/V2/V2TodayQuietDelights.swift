// ============================================================================
// V2TodayQuietDelights.swift — Pure offline domain helpers for Wave 2.2B:
// - Last Third of the Night math: (Fajr - Maghrib) * 2/3 + Maghrib
// - Circadian Night-Glare Softening window policy (Isha -> Fajr)
// - Strict Active-Window Post-Salah Check-In & Post-Prayer Athkar morph
// - Thursday Maghrib -> Friday Asr Surah Al-Kahf Jumu'ah Morph policy
// - Ephemeral Sunnah bookmark session model & Bento Drag-and-Drop delegate
// ============================================================================

import Foundation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Spatial & Gesture Constants

public enum V2TodaySpacing {
    /// Bottom scroll breathing inset so Arabic text clears iOS 26 Liquid Glass TabView.
    public static let tabBarBreathingInset: CGFloat = 104
    /// Trailing (left in RTL) inset for drag-and-drop reorder handles.
    public static let dragHandleTrailingInset: CGFloat = 16
    /// Stationary long-press duration to enter Edit Mode without hijacking vertical scroll pans.
    public static let cardLongPressDuration: TimeInterval = 0.5
    /// Tight max movement threshold so any vertical scroll pan immediately cancels long-press.
    public static let cardLongPressMaxDistance: CGFloat = 10
}

// MARK: - Night Prayer Math (Midnight & Last Third of the Night)

public enum V2NightPrayerMath {
    /// Computes Islamic Midnight offline as `(nextFajr - maghrib) / 2 + maghrib`.
    public static func midnightMs(maghribMs: Int64, nextFajrMs: Int64) -> Int64 {
        let nightDuration = max(0, nextFajrMs - maghribMs)
        return maghribMs + (nightDuration / 2)
    }

    /// Computes Last Third of the Night ("الثلث الأخير") offline as `(nextFajr - maghrib) * 2/3 + maghrib`.
    public static func lastThirdOfNightMs(maghribMs: Int64, nextFajrMs: Int64) -> Int64 {
        let nightDuration = max(0, nextFajrMs - maghribMs)
        return maghribMs + ((nightDuration * 2) / 3)
    }
}

// MARK: - Circadian Night-Glare Softening Policy (Isha -> Fajr)

public enum V2CircadianNightPolicy {
    public static let boundsStorageKey = "sadaqa.v2.circadian.nightBounds"

    private struct StoredBounds: Codable {
        let fajrMs: Int64
        let ishaMs: Int64
    }

    /// Returns `true` strictly between Isha and Fajr (`now >= isha || now < fajr`).
    public static func isNightWindow(now: Date, prayerTimes: CoreDayPrayerTimes?) -> Bool {
        guard let times = prayerTimes else {
            let hour = Calendar.current.component(.hour, from: now)
            return hour >= 20 || hour < 5
        }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        return nowMs >= times.isha || nowMs < times.fajr
    }

    /// Persists today's offline Fajr & Isha timestamps so Athkar Hub shares exact solar night bounds.
    public static func storePrayerBounds(fajrMs: Int64, ishaMs: Int64, defaults: UserDefaults = .standard) {
        if let encoded = try? JSONEncoder().encode(StoredBounds(fajrMs: fajrMs, ishaMs: ishaMs)) {
            defaults.set(encoded, forKey: boundsStorageKey)
        }
    }

    /// Evaluates the circadian night window from persisted solar bounds, falling back to Sleep Athkar window.
    public static func isNightWindow(
        now: Date = Date(),
        defaults: UserDefaults = .standard,
        fallbackKind: V2AthkarCollectionKind
    ) -> Bool {
        if let data = defaults.data(forKey: boundsStorageKey),
           let bounds = try? JSONDecoder().decode(StoredBounds.self, from: data) {
            let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
            let maxDriftMs: Int64 = 26 * 3_600_000
            if abs(nowMs - bounds.ishaMs) <= maxDriftMs || abs(nowMs - bounds.fajrMs) <= maxDriftMs {
                return nowMs >= bounds.ishaMs || nowMs < bounds.fajrMs
            }
        }
        return fallbackKind == .sleep
    }
}

// MARK: - Strict Active-Window Hero Salah Check-In & Post-Prayer Athkar Morph

public enum V2HeroSalahCheckInState: Equatable, Sendable {
    case hidden
    case prompt(V2SalahCheckInPrompt)
    case postPrayerAthkar(prayer: CoreSalahName, expiresAtMs: Int64)
}

public enum V2HeroSalahWindowEvaluator {
    /// Evaluates the Prayer Hero's inline check-in state strictly within the active/recent prayer window.
    /// - Never leaks a prior prayer (e.g. Maghrib) once the next prayer (e.g. Isha) has begun.
    /// - Morphs into `.postPrayerAthkar` when the user logs `.prayed` within the active window.
    public static func evaluate(
        now: Date,
        dayKey: String,
        prayerTimes: CoreDayPrayerTimes?,
        todayEntries: [CoreSalahLogEntry],
        dismissedPromptKeys: Set<String>,
        checkInExpiryMinutes: Int
    ) -> V2HeroSalahCheckInState {
        guard let times = prayerTimes else { return .hidden }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let windowMs = Int64(max(1, checkInExpiryMinutes)) * 60_000
        let schedule: [(CoreSalahName, Int64, Int64?)] = [
            (.fajr, times.fajr, times.sunrise),
            (.dhuhr, times.dhuhr, times.asr),
            (.asr, times.asr, times.maghrib),
            (.maghrib, times.maghrib, times.isha),
            (.isha, times.isha, nil)
        ]
        guard let (prayer, startedAtMs, nextBoundaryMs) = schedule.last(where: { nowMs >= $0.1 }) else {
            return .hidden
        }
        let hardExpiryMs = nextBoundaryMs.map { min(startedAtMs + windowMs, $0) } ?? (startedAtMs + windowMs)
        guard nowMs < hardExpiryMs else { return .hidden }

        if let activeEntry = todayEntries.last(where: { $0.prayerName == prayer && !$0.deleted }) {
            if activeEntry.status == .prayed {
                return .postPrayerAthkar(prayer: prayer, expiresAtMs: hardExpiryMs)
            }
            return .hidden
        }

        let key = "\(dayKey)-\(prayer.rawValue)"
        guard !dismissedPromptKeys.contains(key) else { return .hidden }
        return .prompt(
            V2SalahCheckInPrompt(
                dayKey: dayKey,
                prayer: prayer,
                prayerAtMs: startedAtMs,
                expiresAtMs: hardExpiryMs
            )
        )
    }
}

// MARK: - Thursday Maghrib -> Friday Asr Jumu'ah Surah Al-Kahf Policy

public enum V2JumuahKahfPolicy {
    public static let alKahfStartPage: Int = 293
    public static let alKahfSurahNumber: UInt32 = 18

    /// Offline solar/calendar detection: active from Thursday Maghrib through Friday Asr (exclusive).
    public static func isJumuahKahfWindow(
        now: Date,
        prayerTimes: CoreDayPrayerTimes?,
        timeZone: TimeZone
    ) -> Bool {
        guard let times = prayerTimes else { return false }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let weekday = cal.component(.weekday, from: now) // 1 = Sun ... 5 = Thu, 6 = Fri
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        switch weekday {
        case 5: // Thursday: begins at Maghrib (Laylat Al-Jumu'ah)
            return nowMs >= times.maghrib
        case 6: // Friday: stays active until Asr
            return nowMs < times.asr
        default:
            return false
        }
    }
}

// MARK: - Isolated Ephemeral Sunnah Reading Bookmark Slot

public struct V2EphemeralSunnahSession: Equatable, Sendable {
    public let returnWirdPage: Int
    public var sunnahPage: Int
    public let labelAr: String
    public let labelEn: String
    public var isReturnChipDismissed: Bool

    public init(
        returnWirdPage: Int,
        sunnahPage: Int,
        labelAr: String = "سورة الكهف · الجمعة",
        labelEn: String = "Surah Al-Kahf · Friday",
        isReturnChipDismissed: Bool = false
    ) {
        self.returnWirdPage = V2QPC1FontCache.clampedPage(returnWirdPage)
        self.sunnahPage = V2QPC1FontCache.clampedPage(sunnahPage)
        self.labelAr = labelAr
        self.labelEn = labelEn
        self.isReturnChipDismissed = isReturnChipDismissed
    }
}

// MARK: - Native SwiftUI Bento Drag & Drop Reorder Delegate

public struct V2BentoModuleDropDelegate: DropDelegate {
    private let targetModule: V2BentoModuleKind
    @Binding private var draggingModule: V2BentoModuleKind?
    private let orderedModulesProvider: @MainActor () -> [V2BentoModuleKind]
    private let onMove: @MainActor (_ fromIndex: Int, _ toIndex: Int) -> Void
    private let onHapticDetent: @MainActor () -> Void

    public init(
        targetModule: V2BentoModuleKind,
        draggingModule: Binding<V2BentoModuleKind?>,
        orderedModulesProvider: @escaping @MainActor () -> [V2BentoModuleKind],
        onMove: @escaping @MainActor (_ fromIndex: Int, _ toIndex: Int) -> Void,
        onHapticDetent: @escaping @MainActor () -> Void
    ) {
        self.targetModule = targetModule
        self._draggingModule = draggingModule
        self.orderedModulesProvider = orderedModulesProvider
        self.onMove = onMove
        self.onHapticDetent = onHapticDetent
    }

    public func dropEntered(info: DropInfo) {
        MainActor.assumeIsolated {
            guard let source = draggingModule, source != targetModule else { return }
            let modules = orderedModulesProvider()
            guard let fromIndex = modules.firstIndex(of: source),
                  let toIndex = modules.firstIndex(of: targetModule) else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                onMove(fromIndex, toIndex)
            }
            onHapticDetent()
        }
    }

    public func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    public func performDrop(info: DropInfo) -> Bool {
        MainActor.assumeIsolated {
            draggingModule = nil
        }
        return true
    }
}
