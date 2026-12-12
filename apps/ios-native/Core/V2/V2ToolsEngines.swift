// ============================================================================
// V2ToolsEngines.swift — Phase 1 Slice 1.8b offline Tools & Backup engines:
// - Zakat calculator (85g gold / 595g silver nisab + 2.5% net zakatable assets)
// - Khatmah planner (604 Mushaf pages -> daily & per-prayer pace + Wird sync)
// - Hijri Calendar helper (CoreAPI + clamped +/-2 offset + Maghrib rollover)
// - Qibla bearing & heading delta normalization helper
// - Data-only versioned `.sadaqa` v1 backup with SHA-256 checksum, strict
//   script/HTML injection & schema rejection, and transactional rollback.
// ============================================================================

import Compression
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
    case archiveEntryLimitExceeded(Int)
    case pathTraversalDetected(String)
    case invalidArchive(String)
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
    public let ayahNotes: [V2AyahNote]?

    public init(
        exportedAtMs: Int64,
        bookmarks: [V2BackupBookmark],
        salahLog: [V2BackupSalahEntry],
        khatmah: V2KhatmahPlan,
        preferences: V2BackupPreferences,
        ayahNotes: [V2AyahNote]? = nil
    ) {
        self.exportedAtMs = exportedAtMs
        self.bookmarks = bookmarks
        self.salahLog = salahLog
        self.khatmah = khatmah
        self.preferences = preferences
        self.ayahNotes = ayahNotes
    }
}

public struct V2SadaqaBackupEnvelope: Codable, Equatable, Sendable {
    public static let supportedSchemaVersion: Int = 1
    public static let maxDecompressedBytes: Int = 50 * 1024 * 1024
    public static let maxPayloadBytes: Int = maxDecompressedBytes
    public static let maxArchiveEntryCount: Int = 64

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

        let ayahNotes = V2AyahNotesStore.loadAll(from: defaults)
        let payload = V2SadaqaBackupPayload(
            exportedAtMs: Int64(now.timeIntervalSince1970 * 1000),
            bookmarks: bookmarks,
            salahLog: salahEntries,
            khatmah: khatmah,
            preferences: prefs,
            ayahNotes: ayahNotes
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

    public static func validateArchiveEntryPath(_ rawPath: String) throws {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw V2SadaqaBackupError.pathTraversalDetected(rawPath)
        }
        if rawPath.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
            throw V2SadaqaBackupError.pathTraversalDetected(rawPath)
        }
        if rawPath.hasPrefix("/") || rawPath.hasPrefix("\\") || rawPath.contains(":") {
            throw V2SadaqaBackupError.pathTraversalDetected(rawPath)
        }
        let lowered = rawPath.lowercased()
        if lowered.contains("%2e%2e") || lowered.contains("%2f") || lowered.contains("%5c") {
            throw V2SadaqaBackupError.pathTraversalDetected(rawPath)
        }
        let segments = rawPath.components(separatedBy: CharacterSet(charactersIn: "/\\"))
        if segments.contains("..") {
            throw V2SadaqaBackupError.pathTraversalDetected(rawPath)
        }
    }

    private static func validateRecordIdentifier(_ value: String) throws {
        if value.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
            throw V2SadaqaBackupError.pathTraversalDetected(value)
        }
        if value.hasPrefix("/") || value.hasPrefix("\\") || value.contains("../") || value.contains("..\\") {
            throw V2SadaqaBackupError.pathTraversalDetected(value)
        }
        if value.components(separatedBy: CharacterSet(charactersIn: "/\\")).contains("..") {
            throw V2SadaqaBackupError.pathTraversalDetected(value)
        }
    }

    public static func isZipArchive(_ data: Data) -> Bool {
        guard data.count >= 4 else { return false }
        let b0 = data[data.startIndex]
        let b1 = data[data.startIndex + 1]
        let b2 = data[data.startIndex + 2]
        let b3 = data[data.startIndex + 3]
        return b0 == 0x50 && b1 == 0x4B && ((b2 == 0x03 && b3 == 0x04) || (b2 == 0x05 && b3 == 0x06))
    }

    /// Packages one or more entries into a standard Stored (method 0) ZIP archive.
    public static func packageEntriesAsZip(_ entries: [(name: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDir = Data()

        func appendLE16(_ target: inout Data, _ value: UInt16) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { target.append(contentsOf: $0) }
        }
        func appendLE32(_ target: inout Data, _ value: UInt32) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { target.append(contentsOf: $0) }
        }

        for entry in entries {
            let nameData = Data(entry.name.utf8)
            let localOffset = UInt32(archive.count)
            let crc = crc32(entry.data)
            let size = UInt32(entry.data.count)

            // Local File Header
            appendLE32(&archive, 0x04034b50)
            appendLE16(&archive, 20)
            appendLE16(&archive, 0)
            appendLE16(&archive, 0) // Stored
            appendLE16(&archive, 0)
            appendLE16(&archive, 0)
            appendLE32(&archive, crc)
            appendLE32(&archive, size)
            appendLE32(&archive, size)
            appendLE16(&archive, UInt16(nameData.count))
            appendLE16(&archive, 0)
            archive.append(nameData)
            archive.append(entry.data)

            // Central Directory Header
            appendLE32(&centralDir, 0x02014b50)
            appendLE16(&centralDir, 20)
            appendLE16(&centralDir, 20)
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE32(&centralDir, crc)
            appendLE32(&centralDir, size)
            appendLE32(&centralDir, size)
            appendLE16(&centralDir, UInt16(nameData.count))
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE16(&centralDir, 0)
            appendLE32(&centralDir, 0)
            appendLE32(&centralDir, localOffset)
            centralDir.append(nameData)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDir.count)
        archive.append(centralDir)

        // End of Central Directory
        appendLE32(&archive, 0x06054b50)
        appendLE16(&archive, 0)
        appendLE16(&archive, 0)
        appendLE16(&archive, UInt16(entries.count))
        appendLE16(&archive, UInt16(entries.count))
        appendLE32(&archive, cdSize)
        appendLE32(&archive, cdOffset)
        appendLE16(&archive, 0)

        return archive
    }

    public static func packageBackupAsZip(_ jsonData: Data, entryName: String = "backup.json") -> Data {
        packageEntriesAsZip([(name: entryName, data: jsonData)])
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                let mask = UInt32(bitPattern: -Int32(crc & 1))
                crc = (crc >> 1) ^ (0xEDB8_8320 & mask)
            }
        }
        return ~crc
    }

    private static func readLE16(_ data: Data, at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= data.count else { return nil }
        let base = data.startIndex + offset
        return UInt16(data[base]) | (UInt16(data[base + 1]) << 8)
    }

    private static func readLE32(_ data: Data, at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= data.count else { return nil }
        let base = data.startIndex + offset
        return UInt32(data[base])
            | (UInt32(data[base + 1]) << 8)
            | (UInt32(data[base + 2]) << 16)
            | (UInt32(data[base + 3]) << 24)
    }

    private static func inflateRawDeflate(_ compressed: Data, maxOutputBytes: Int) throws -> Data {
        let scratch = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        defer { scratch.deallocate() }
        var stream = compression_stream(
            dst_ptr: scratch,
            dst_size: 0,
            src_ptr: UnsafePointer(scratch),
            src_size: 0,
            state: nil
        )
        let initStatus = compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB)
        guard initStatus == COMPRESSION_STATUS_OK else {
            throw V2SadaqaBackupError.invalidArchive("deflate decoder init failed")
        }
        defer { compression_stream_destroy(&stream) }

        let chunkSize = 64 * 1024
        var outBuffer = [UInt8](repeating: 0, count: chunkSize)
        var result = Data()

        return try compressed.withUnsafeBytes { rawBuf -> Data in
            guard let basePtr = rawBuf.bindMemory(to: UInt8.self).baseAddress else {
                return Data()
            }
            stream.src_ptr = basePtr
            stream.src_size = compressed.count

            while true {
                let status: compression_status = outBuffer.withUnsafeMutableBufferPointer { dstBuf in
                    stream.dst_ptr = dstBuf.baseAddress!
                    stream.dst_size = chunkSize
                    let flags = stream.src_size == 0 ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
                    return compression_stream_process(&stream, flags)
                }
                let produced = chunkSize - stream.dst_size
                if produced > 0 {
                    if result.count + produced > maxOutputBytes {
                        throw V2SadaqaBackupError.oversizedPayload(result.count + produced)
                    }
                    result.append(contentsOf: outBuffer[0..<produced])
                }
                if status == COMPRESSION_STATUS_END {
                    return result
                }
                if status == COMPRESSION_STATUS_ERROR {
                    throw V2SadaqaBackupError.invalidArchive("corrupt deflate stream")
                }
                if produced == 0 && stream.src_size == 0 {
                    throw V2SadaqaBackupError.invalidArchive("incomplete deflate stream")
                }
            }
        }
    }

    /// Secure ZIP archive extractor with Zip Bomb guards (50 MB decompressed cap,
    /// <=64 entries), strict path traversal rejection, and optional manifest SHA-256 check.
    public static func extractVerifiedZipPayload(_ rawData: Data) throws -> Data {
        let data = Data(rawData)
        guard data.count <= V2SadaqaBackupEnvelope.maxDecompressedBytes else {
            throw V2SadaqaBackupError.oversizedPayload(data.count)
        }
        guard data.count >= 22 else {
            throw V2SadaqaBackupError.invalidArchive("truncated archive")
        }

        // Locate End of Central Directory (EOCD) scanning backwards
        let minEocdOffset = max(0, data.count - 22 - 65_535)
        var eocdOffset: Int?
        for pos in stride(from: data.count - 22, through: minEocdOffset, by: -1) {
            if readLE32(data, at: pos) == 0x06054b50 {
                eocdOffset = pos
                break
            }
        }
        guard let eocd = eocdOffset,
              let entryCount16 = readLE16(data, at: eocd + 10),
              let cdSize32 = readLE32(data, at: eocd + 12),
              let cdOffset32 = readLE32(data, at: eocd + 16) else {
            throw V2SadaqaBackupError.invalidArchive("missing EOCD")
        }

        let entryCount = Int(entryCount16)
        guard entryCount > 0 else {
            throw V2SadaqaBackupError.invalidArchive("empty archive")
        }
        guard entryCount <= V2SadaqaBackupEnvelope.maxArchiveEntryCount else {
            throw V2SadaqaBackupError.archiveEntryLimitExceeded(entryCount)
        }

        let cdOffset = Int(cdOffset32)
        let cdEnd = cdOffset + Int(cdSize32)
        guard cdOffset >= 0, cdEnd <= eocd, cdEnd >= cdOffset else {
            throw V2SadaqaBackupError.invalidArchive("invalid central directory bounds")
        }

        var cursor = cdOffset
        var declaredTotal = 0
        var actualTotal = 0
        var extractedFiles: [String: Data] = [:]

        for _ in 0..<entryCount {
            guard cursor + 46 <= cdEnd,
                  readLE32(data, at: cursor) == 0x02014b50,
                  let method = readLE16(data, at: cursor + 10),
                  let compSize32 = readLE32(data, at: cursor + 20),
                  let uncompSize32 = readLE32(data, at: cursor + 24),
                  let nameLen16 = readLE16(data, at: cursor + 28),
                  let extraLen16 = readLE16(data, at: cursor + 30),
                  let commentLen16 = readLE16(data, at: cursor + 32),
                  let lfhOffset32 = readLE32(data, at: cursor + 42) else {
                throw V2SadaqaBackupError.invalidArchive("malformed central directory header")
            }

            let nameLen = Int(nameLen16)
            let nextCursor = cursor + 46 + nameLen + Int(extraLen16) + Int(commentLen16)
            guard nextCursor <= cdEnd else {
                throw V2SadaqaBackupError.invalidArchive("central directory entry out of bounds")
            }

            let nameSlice = data.subdata(in: (cursor + 46)..<(cursor + 46 + nameLen))
            guard let entryName = String(data: nameSlice, encoding: .utf8) else {
                throw V2SadaqaBackupError.invalidArchive("non-UTF8 entry name")
            }
            try validateArchiveEntryPath(entryName)

            let declUncomp = Int(uncompSize32)
            if declUncomp > V2SadaqaBackupEnvelope.maxDecompressedBytes {
                throw V2SadaqaBackupError.oversizedPayload(declUncomp)
            }
            declaredTotal += declUncomp
            if declaredTotal > V2SadaqaBackupEnvelope.maxDecompressedBytes {
                throw V2SadaqaBackupError.oversizedPayload(declaredTotal)
            }

            if !entryName.hasSuffix("/") {
                let lfhOffset = Int(lfhOffset32)
                guard lfhOffset >= 0,
                      lfhOffset + 30 <= data.count,
                      readLE32(data, at: lfhOffset) == 0x04034b50,
                      let lfhNameLen = readLE16(data, at: lfhOffset + 26),
                      let lfhExtraLen = readLE16(data, at: lfhOffset + 28) else {
                    throw V2SadaqaBackupError.invalidArchive("invalid local file header")
                }

                let lfhNameStart = lfhOffset + 30
                let lfhNameEnd = lfhNameStart + Int(lfhNameLen)
                guard lfhNameEnd <= data.count else {
                    throw V2SadaqaBackupError.invalidArchive("truncated local header name")
                }
                let lfhName = String(data: data.subdata(in: lfhNameStart..<lfhNameEnd), encoding: .utf8)
                guard lfhName == entryName else {
                    throw V2SadaqaBackupError.invalidArchive("header filename mismatch")
                }

                let dataStart = lfhNameEnd + Int(lfhExtraLen)
                let dataEnd = dataStart + Int(compSize32)
                guard dataEnd <= data.count, dataEnd >= dataStart else {
                    throw V2SadaqaBackupError.invalidArchive("truncated entry payload")
                }

                let compressedSlice = data.subdata(in: dataStart..<dataEnd)
                let remainingBudget = V2SadaqaBackupEnvelope.maxDecompressedBytes - actualTotal
                let decompressed: Data
                switch method {
                case 0: // Stored
                    guard compressedSlice.count <= remainingBudget else {
                        throw V2SadaqaBackupError.oversizedPayload(actualTotal + compressedSlice.count)
                    }
                    guard compressedSlice.count == declUncomp else {
                        throw V2SadaqaBackupError.invalidArchive("stored size mismatch")
                    }
                    decompressed = compressedSlice
                case 8: // Deflate
                    decompressed = try inflateRawDeflate(compressedSlice, maxOutputBytes: remainingBudget)
                default:
                    throw V2SadaqaBackupError.invalidArchive("unsupported compression method \(method)")
                }

                actualTotal += decompressed.count
                if actualTotal > V2SadaqaBackupEnvelope.maxDecompressedBytes {
                    throw V2SadaqaBackupError.oversizedPayload(actualTotal)
                }
                extractedFiles[entryName] = decompressed
            }

            cursor = nextCursor
        }

        // If manifest.json + payload.json exist, verify manifest SHA-256 against payload.json bytes
        if let manifestData = extractedFiles["manifest.json"],
           let payloadData = extractedFiles["payload.json"] {
            if let manifestObj = try? JSONSerialization.jsonObject(with: manifestData) as? [String: Any],
               let expectedDigest = (manifestObj["integrity"] as? String) ?? (manifestObj["sha256"] as? String) {
                let actualDigest = sha256Hex(of: payloadData)
                guard actualDigest == expectedDigest.lowercased() else {
                    throw V2SadaqaBackupError.checksumMismatch
                }
            }
            return payloadData
        }

        for preferred in ["backup.sadaqa", "backup.json", "payload.json"] {
            if let found = extractedFiles[preferred] {
                return found
            }
        }
        if let firstJSON = extractedFiles.first(where: { $0.key.hasSuffix(".json") || $0.key.hasSuffix(".sadaqa") }) {
            return firstJSON.value
        }
        throw V2SadaqaBackupError.invalidArchive("missing backup JSON entry")
    }

    public static func validate(_ data: Data) throws -> V2SadaqaBackupEnvelope {
        if data.count > V2SadaqaBackupEnvelope.maxDecompressedBytes {
            throw V2SadaqaBackupError.oversizedPayload(data.count)
        }
        let jsonBytes: Data
        if isZipArchive(data) {
            jsonBytes = try extractVerifiedZipPayload(data)
        } else {
            jsonBytes = data
        }
        if jsonBytes.count > V2SadaqaBackupEnvelope.maxDecompressedBytes {
            throw V2SadaqaBackupError.oversizedPayload(jsonBytes.count)
        }
        guard let rawText = String(data: jsonBytes, encoding: .utf8) else {
            throw V2SadaqaBackupError.invalidJSON
        }
        let lowered = rawText.lowercased()
        for token in forbiddenTokens where lowered.contains(token) {
            throw V2SadaqaBackupError.unsafeContentDetected
        }
        let envelope: V2SadaqaBackupEnvelope
        do {
            envelope = try JSONDecoder().decode(V2SadaqaBackupEnvelope.self, from: jsonBytes)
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
            try validateRecordIdentifier(bm.uuid)
            guard (1...UInt32(V2KhatmahPlan.totalMushafPages)).contains(bm.page) else {
                throw V2SadaqaBackupError.invalidRecord("bookmark page out of range")
            }
        }
        for entry in envelope.payload.salahLog {
            guard !entry.uuid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw V2SadaqaBackupError.invalidRecord("empty salah uuid")
            }
            try validateRecordIdentifier(entry.uuid)
            try validateRecordIdentifier(entry.dayKey)
        }
        if let ayahNotes = envelope.payload.ayahNotes {
            for note in ayahNotes {
                guard !note.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw V2SadaqaBackupError.invalidRecord("empty ayah note id")
                }
                try validateRecordIdentifier(note.id)
                guard (1...114).contains(note.surahNumber), note.ayahNumber >= 1 else {
                    throw V2SadaqaBackupError.invalidRecord("ayah note surah/ayah out of range")
                }
                guard (1...V2KhatmahPlan.totalMushafPages).contains(note.pageNumber) else {
                    throw V2SadaqaBackupError.invalidRecord("ayah note page out of range")
                }
                guard !note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw V2SadaqaBackupError.invalidRecord("empty ayah note text")
                }
            }
        }
        return envelope
    }

    /// Transactional restore: validates entire payload before mutating any state,
    /// snapshots previous state (bookmarks, salah log, progress, prefs), and rolls back cleanly on error.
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
        let affectedDayKeys = Set(envelope.payload.salahLog.map(\.dayKey))
        var prevSalahEntries: [CoreSalahLogEntry] = []
        for dayKey in affectedDayKeys {
            prevSalahEntries.append(contentsOf: (try? core.getSalahLog(forDay: dayKey)) ?? [])
        }
        let prevProgress = try? core.getReadingProgress()
        let prevArabicDigits = defaults.bool(forKey: V2OnboardingStore.Keys.arabicIndicDigits)
        let prevHijriOffset = defaults.integer(forKey: V2HijriCalendarHelper.offsetStorageKey)
        let prevMaghribRollover = defaults.object(forKey: V2HijriCalendarHelper.maghribRolloverKey)
        let prevTargetDays = defaults.integer(forKey: V2KhatmahStorage.targetDaysKey)
        let prevCompletedPages = defaults.integer(forKey: V2KhatmahStorage.completedPagesKey)
        let prevAyahNotesData = defaults.data(forKey: V2AyahNotesStore.storageKey)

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
            if let restoredNotes = envelope.payload.ayahNotes {
                V2AyahNotesStore.saveAll(restoredNotes, to: defaults)
            }

            try onBeforeCommit?()
            return envelope
        } catch {
            // Roll back all mutated state (bookmarks, salah log, progress, prefs)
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

            let prevSalahIds = Set(prevSalahEntries.map(\.uuid))
            for addedSalah in envelope.payload.salahLog where !prevSalahIds.contains(addedSalah.uuid) {
                let tombstone = CoreSalahLogEntry(
                    uuid: addedSalah.uuid, dayKey: addedSalah.dayKey, prayerName: addedSalah.prayerName,
                    status: addedSalah.status, loggedAt: addedSalah.loggedAt,
                    updatedAt: Int64(Date().timeIntervalSince1970 * 1000), deleted: true
                )
                try? core.logSalahState(tombstone)
            }
            for oldSalah in prevSalahEntries { try? core.logSalahState(oldSalah) }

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
            if let prevAyahNotesData {
                defaults.set(prevAyahNotesData, forKey: V2AyahNotesStore.storageKey)
            } else {
                defaults.removeObject(forKey: V2AyahNotesStore.storageKey)
            }
            throw V2SadaqaBackupError.restoreFailedRolledBack(String(describing: error))
        }
    }

    public static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func computeSHA256(for payload: V2SadaqaBackupPayload) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let canonical = try encoder.encode(payload)
        return sha256Hex(of: canonical)
    }
}
