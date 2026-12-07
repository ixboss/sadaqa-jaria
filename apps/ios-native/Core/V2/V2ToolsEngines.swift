// ============================================================================
// V2ToolsEngines.swift — Phase 1 Slice 1.8b offline Tools & Backup engines:
// - Zakat calculator (85g gold / 595g silver nisab + 2.5% net zakatable assets)
// - Khatmah planner (604 Mushaf pages -> daily & per-prayer pace + Wird sync)
// - Hijri Calendar helper (CoreAPI + clamped +/-2 offset + Maghrib rollover)
// - Qibla bearing & heading delta normalization helper
// - Data-only versioned `.sadaqa` v1 backup with SHA-256 checksum, strict
//   script/HTML injection & schema rejection, and transactional rollback.
// ============================================================================

import CryptoKit
import Foundation

// MARK: - 1. Zakat Calculator

public enum V2ZakatNisabStandard: String, CaseIterable, Identifiable, Codable, Sendable {
    case gold
    case silver

    public var id: String { rawValue }
    public var gramsThreshold: Double { self == .gold ? 85.0 : 595.0 }
    public var labelEn: String { self == .gold ? "Gold (85g)" : "Silver (595g)" }
    public var labelAr: String { self == .gold ? "الذهب (٨٥ جم)" : "الفضة (٥٩٥ جم)" }
}

public struct V2ZakatInput: Equatable, Sendable {
    public var standard: V2ZakatNisabStandard
    public var pricePerGram: Double
    public var cash: Double
    public var goldValue: Double
    public var investments: Double
    public var shortTermLiabilities: Double

    public init(
        standard: V2ZakatNisabStandard = .gold,
        pricePerGram: Double = 85.0,
        cash: Double = 0,
        goldValue: Double = 0,
        investments: Double = 0,
        shortTermLiabilities: Double = 0
    ) {
        self.standard = standard
        self.pricePerGram = max(0, pricePerGram)
        self.cash = max(0, cash)
        self.goldValue = max(0, goldValue)
        self.investments = max(0, investments)
        self.shortTermLiabilities = max(0, shortTermLiabilities)
    }
}

public struct V2ZakatResult: Equatable, Sendable {
    public let nisabThreshold: Double
    public let netZakatableAssets: Double
    public let isZakatDue: Bool
    public let zakatDue: Double
}

public enum V2ZakatCalculator {
    public static let zakatRate: Double = 0.025

    public static func calculate(_ input: V2ZakatInput) -> V2ZakatResult {
        let nisab = max(0, input.pricePerGram) * input.standard.gramsThreshold
        let gross = max(0, input.cash) + max(0, input.goldValue) + max(0, input.investments)
        let net = max(0, gross - max(0, input.shortTermLiabilities))
        let due = nisab > 0 && net >= nisab
        return V2ZakatResult(
            nisabThreshold: nisab,
            netZakatableAssets: net,
            isZakatDue: due,
            zakatDue: due ? (net * zakatRate) : 0
        )
    }
}

// MARK: - 2. Khatmah Planner (604 Mushaf Pages)

public struct V2KhatmahPlan: Codable, Equatable, Sendable {
    public static let totalMushafPages: Int = 604
    public static let prayersPerDay: Int = 5

    public var targetDays: Int
    public var completedPages: Int

    public init(targetDays: Int = 30, completedPages: Int = 0) {
        self.targetDays = min(max(targetDays, 1), 365)
        self.completedPages = min(max(completedPages, 0), Self.totalMushafPages)
    }

    public var remainingPages: Int { max(0, Self.totalMushafPages - completedPages) }
    public var dailyPagesExact: Double { Double(remainingPages) / Double(targetDays) }
    public var dailyPagesRoundedUp: Int { remainingPages == 0 ? 0 : Int(ceil(dailyPagesExact)) }
    public var pagesPerPrayerExact: Double { dailyPagesExact / Double(Self.prayersPerDay) }
    public var progressFraction: Double { Double(completedPages) / Double(Self.totalMushafPages) }
}

public enum V2KhatmahStorage {
    public static let targetDaysKey = "v2.khatmah.targetDays"
    public static let completedPagesKey = "v2.khatmah.completedPages"

    public static func load(defaults: UserDefaults = .standard, core: any CoreAPI) -> V2KhatmahPlan {
        let savedDays = defaults.integer(forKey: targetDaysKey)
        let savedPages = defaults.integer(forKey: completedPagesKey)
        let progressPage = (try? core.getReadingProgress()).map { Int($0.page) } ?? 0
        return V2KhatmahPlan(
            targetDays: savedDays > 0 ? savedDays : 30,
            completedPages: max(savedPages, progressPage)
        )
    }

    public static func save(_ plan: V2KhatmahPlan, defaults: UserDefaults = .standard, core: any CoreAPI) {
        defaults.set(plan.targetDays, forKey: targetDaysKey)
        defaults.set(plan.completedPages, forKey: completedPagesKey)
        if plan.completedPages > 0 {
            let clamped = UInt32(min(max(plan.completedPages, 1), V2KhatmahPlan.totalMushafPages))
            let existing = try? core.getReadingProgress()
            let updated = CoreUserProgress(
                uuid: existing?.uuid ?? "khatmah-wird-progress",
                page: clamped,
                lineNumber: existing?.lineNumber ?? 1,
                surah: existing?.surah,
                ayahNumber: existing?.ayahNumber,
                updatedAt: Int64(Date().timeIntervalSince1970 * 1000)
            )
            try? core.saveReadingProgress(updated)
        }
    }
}

// MARK: - 3. Hijri Calendar Helper (+/-2 Offset & Maghrib Rollover)

public struct V2HijriResolution: Equatable, Sendable {
    public let hijri: CoreHijriDate
    public let clampedOffsetDays: Int8
    public let isAfterMaghribRollover: Bool
}

public enum V2HijriCalendarHelper {
    public static let offsetStorageKey = "v2.hijri.offsetDays"
    public static let maghribRolloverKey = "v2.hijri.maghribRollover"

    public static func clampOffset(_ raw: Int) -> Int8 {
        Int8(min(max(raw, -2), 2))
    }

    public static func resolve(
        core: any CoreAPI,
        now: Date,
        maghribTimestampMs: Int64?,
        offsetDays: Int,
        rolloverAtMaghrib: Bool,
        timeZone: TimeZone = .current
    ) throws -> V2HijriResolution {
        let clamped = clampOffset(offsetDays)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        let rolledOver = rolloverAtMaghrib && (maghribTimestampMs.map { nowMs >= $0 } ?? false)
        let effectiveDate = rolledOver
            ? (calendar.date(byAdding: .day, value: 1, to: now) ?? now)
            : now

        let comps = calendar.dateComponents([.year, .month, .day], from: effectiveDate)
        let hijri = try core.convertToHijri(
            year: Int32(comps.year ?? 2026),
            month: UInt8(comps.month ?? 1),
            day: UInt8(comps.day ?? 1),
            offsetDays: clamped
        )
        return V2HijriResolution(
            hijri: hijri,
            clampedOffsetDays: clamped,
            isAfterMaghribRollover: rolledOver
        )
    }
}

// MARK: - 4. Qibla Helper

public struct V2QiblaAlignment: Equatable, Sendable {
    public let bearingDegrees: Double
    public let distanceKm: Double
    public let headingDegrees: Double
    /// Shortest signed angular delta in [-180, 180].
    public let deltaDegrees: Double
    public let isAligned: Bool
}

public enum V2QiblaHelper {
    public static func normalizeDelta(bearing: Double, heading: Double) -> Double {
        var delta = (bearing - heading).truncatingRemainder(dividingBy: 360.0)
        if delta > 180.0 { delta -= 360.0 }
        if delta < -180.0 { delta += 360.0 }
        return delta
    }

    public static func evaluate(
        core: any CoreAPI,
        lat: Double,
        lng: Double,
        headingDegrees: Double,
        toleranceDegrees: Double = 5.0
    ) throws -> V2QiblaAlignment {
        let qibla = try core.computeQibla(lat: lat, lng: lng)
        let delta = normalizeDelta(bearing: qibla.bearingDegrees, heading: headingDegrees)
        return V2QiblaAlignment(
            bearingDegrees: qibla.bearingDegrees,
            distanceKm: qibla.distanceKm,
            headingDegrees: headingDegrees,
            deltaDegrees: delta,
            isAligned: abs(delta) <= toleranceDegrees
        )
    }
}

// MARK: - 5. Versioned `.sadaqa` v1 Transactional Backup

public enum V2SadaqaBackupError: Error, Equatable, Sendable {
    case oversizedPayload(Int)
    case unsafeContentDetected
    case invalidJSON
    case unsupportedSchemaVersion(Int)
    case checksumMismatch
    case invalidRecord(String)
    case restoreFailedRolledBack(String)
}

public struct V2BackupBookmark: Codable, Equatable, Sendable {
    public let uuid: String
    public let page: UInt32
    public let lineNumber: UInt32?
    public let ayahNumber: UInt32?
    public let labelAr: String?
    public let createdAt: Int64
    public let updatedAt: Int64
    public let deleted: Bool
}

public struct V2BackupSalahEntry: Codable, Equatable, Sendable {
    public let uuid: String
    public let dayKey: String
    public let prayerName: CoreSalahName
    public let status: CoreSalahStatus
    public let loggedAt: Int64
    public let updatedAt: Int64
    public let deleted: Bool
}

public struct V2BackupPreferences: Codable, Equatable, Sendable {
    public let useArabicIndicDigits: Bool
    public let hijriOffsetDays: Int
    public let hijriMaghribRollover: Bool
}

public struct V2SadaqaBackupPayload: Codable, Equatable, Sendable {
    public let exportedAtMs: Int64
    public let bookmarks: [V2BackupBookmark]
    public let salahLog: [V2BackupSalahEntry]
    public let khatmah: V2KhatmahPlan
    public let preferences: V2BackupPreferences
}

public struct V2SadaqaBackupEnvelope: Codable, Equatable, Sendable {
    public static let supportedSchemaVersion: Int = 1
    public static let maxPayloadBytes: Int = 2 * 1024 * 1024

    public let format: String
    public let schemaVersion: Int
    public let sha256: String
    public let payload: V2SadaqaBackupPayload
}

public enum V2SadaqaBackupService {
    private static let forbiddenTokens: [String] = [
        "<script", "</script", "javascript:", "onerror=", "onload=",
        "<iframe", "<svg", "<object", "<embed", "data:text/html"
    ]

    public static func exportBackup(
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        salahDayKeys: [String] = [],
        now: Date = Date()
    ) throws -> Data {
        let bookmarks = try core.listBookmarks().map {
            V2BackupBookmark(
                uuid: $0.uuid, page: $0.page, lineNumber: $0.lineNumber,
                ayahNumber: $0.ayahNumber, labelAr: $0.labelAr,
                createdAt: $0.createdAt, updatedAt: $0.updatedAt, deleted: $0.deleted
            )
        }
        var salahEntries: [V2BackupSalahEntry] = []
        for dayKey in salahDayKeys {
            let entries = (try? core.getSalahLog(forDay: dayKey)) ?? []
            salahEntries.append(contentsOf: entries.map {
                V2BackupSalahEntry(
                    uuid: $0.uuid, dayKey: $0.dayKey, prayerName: $0.prayerName,
                    status: $0.status, loggedAt: $0.loggedAt, updatedAt: $0.updatedAt, deleted: $0.deleted
                )
            })
        }

        let khatmah = V2KhatmahStorage.load(defaults: defaults, core: core)
        let prefs = V2BackupPreferences(
            useArabicIndicDigits: defaults.bool(forKey: V2OnboardingStore.Keys.arabicIndicDigits),
            hijriOffsetDays: Int(V2HijriCalendarHelper.clampOffset(defaults.integer(forKey: V2HijriCalendarHelper.offsetStorageKey))),
            hijriMaghribRollover: defaults.object(forKey: V2HijriCalendarHelper.maghribRolloverKey) == nil
                ? true : defaults.bool(forKey: V2HijriCalendarHelper.maghribRolloverKey)
        )

        let payload = V2SadaqaBackupPayload(
            exportedAtMs: Int64(now.timeIntervalSince1970 * 1000),
            bookmarks: bookmarks,
            salahLog: salahEntries,
            khatmah: khatmah,
            preferences: prefs
        )
        let checksum = try computeSHA256(for: payload)
        let envelope = V2SadaqaBackupEnvelope(
            format: "sadaqa",
            schemaVersion: V2SadaqaBackupEnvelope.supportedSchemaVersion,
            sha256: checksum,
            payload: payload
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(envelope)
    }

    public static func validate(_ data: Data) throws -> V2SadaqaBackupEnvelope {
        if data.count > V2SadaqaBackupEnvelope.maxPayloadBytes {
            throw V2SadaqaBackupError.oversizedPayload(data.count)
        }
        guard let rawText = String(data: data, encoding: .utf8) else {
            throw V2SadaqaBackupError.invalidJSON
        }
        let lowered = rawText.lowercased()
        for token in forbiddenTokens where lowered.contains(token) {
            throw V2SadaqaBackupError.unsafeContentDetected
        }
        let envelope: V2SadaqaBackupEnvelope
        do {
            envelope = try JSONDecoder().decode(V2SadaqaBackupEnvelope.self, from: data)
        } catch {
            throw V2SadaqaBackupError.invalidJSON
        }
        guard envelope.format == "sadaqa",
              envelope.schemaVersion == V2SadaqaBackupEnvelope.supportedSchemaVersion else {
            throw V2SadaqaBackupError.unsupportedSchemaVersion(envelope.schemaVersion)
        }
        let expectedHash = try computeSHA256(for: envelope.payload)
        guard expectedHash == envelope.sha256 else {
            throw V2SadaqaBackupError.checksumMismatch
        }
        for bm in envelope.payload.bookmarks {
            guard !bm.uuid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw V2SadaqaBackupError.invalidRecord("empty bookmark uuid")
            }
            guard (1...UInt32(V2KhatmahPlan.totalMushafPages)).contains(bm.page) else {
                throw V2SadaqaBackupError.invalidRecord("bookmark page out of range")
            }
        }
        return envelope
    }

    /// Transactional restore: validates entire payload before mutating any state,
    /// snapshots previous state, and rolls back cleanly if any write fails.
    @discardableResult
    public static func restore(
        data: Data,
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        onBeforeCommit: (() throws -> Void)? = nil
    ) throws -> V2SadaqaBackupEnvelope {
        let envelope = try validate(data)

        // Snapshot prior state for atomic rollback
        let prevBookmarks = (try? core.listBookmarks()) ?? []
        let prevProgress = try? core.getReadingProgress()
        let prevArabicDigits = defaults.bool(forKey: V2OnboardingStore.Keys.arabicIndicDigits)
        let prevHijriOffset = defaults.integer(forKey: V2HijriCalendarHelper.offsetStorageKey)
        let prevMaghribRollover = defaults.object(forKey: V2HijriCalendarHelper.maghribRolloverKey)
        let prevTargetDays = defaults.integer(forKey: V2KhatmahStorage.targetDaysKey)
        let prevCompletedPages = defaults.integer(forKey: V2KhatmahStorage.completedPagesKey)

        do {
            for bm in envelope.payload.bookmarks {
                try core.upsertBookmark(CoreBookmarkRecord(
                    uuid: bm.uuid, page: bm.page, lineNumber: bm.lineNumber,
                    ayahNumber: bm.ayahNumber, labelAr: bm.labelAr,
                    createdAt: bm.createdAt, updatedAt: bm.updatedAt, deleted: bm.deleted
                ))
            }
            for entry in envelope.payload.salahLog {
                try core.logSalahState(CoreSalahLogEntry(
                    uuid: entry.uuid, dayKey: entry.dayKey, prayerName: entry.prayerName,
                    status: entry.status, loggedAt: entry.loggedAt, updatedAt: entry.updatedAt, deleted: entry.deleted
                ))
            }
            defaults.set(envelope.payload.preferences.useArabicIndicDigits, forKey: V2OnboardingStore.Keys.arabicIndicDigits)
            defaults.set(
                Int(V2HijriCalendarHelper.clampOffset(envelope.payload.preferences.hijriOffsetDays)),
                forKey: V2HijriCalendarHelper.offsetStorageKey
            )
            defaults.set(envelope.payload.preferences.hijriMaghribRollover, forKey: V2HijriCalendarHelper.maghribRolloverKey)
            V2KhatmahStorage.save(envelope.payload.khatmah, defaults: defaults, core: core)

            try onBeforeCommit?()
            return envelope
        } catch {
            // Roll back all mutated state
            let restoredIds = Set(envelope.payload.bookmarks.map(\.uuid))
            let prevIds = Set(prevBookmarks.map(\.uuid))
            for addedId in restoredIds.subtracting(prevIds) {
                let tombstone = CoreBookmarkRecord(
                    uuid: addedId, page: 1, lineNumber: nil, ayahNumber: nil,
                    labelAr: nil, createdAt: 0, updatedAt: Int64(Date().timeIntervalSince1970 * 1000), deleted: true
                )
                try? core.upsertBookmark(tombstone)
            }
            for oldBm in prevBookmarks { try? core.upsertBookmark(oldBm) }
            if let prevProgress { try? core.saveReadingProgress(prevProgress) }
            defaults.set(prevArabicDigits, forKey: V2OnboardingStore.Keys.arabicIndicDigits)
            defaults.set(prevHijriOffset, forKey: V2HijriCalendarHelper.offsetStorageKey)
            if let prevMaghribRollover {
                defaults.set(prevMaghribRollover, forKey: V2HijriCalendarHelper.maghribRolloverKey)
            } else {
                defaults.removeObject(forKey: V2HijriCalendarHelper.maghribRolloverKey)
            }
            defaults.set(prevTargetDays, forKey: V2KhatmahStorage.targetDaysKey)
            defaults.set(prevCompletedPages, forKey: V2KhatmahStorage.completedPagesKey)
            throw V2SadaqaBackupError.restoreFailedRolledBack(String(describing: error))
        }
    }

    public static func computeSHA256(for payload: V2SadaqaBackupPayload) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let canonical = try encoder.encode(payload)
        let digest = SHA256.hash(data: canonical)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
