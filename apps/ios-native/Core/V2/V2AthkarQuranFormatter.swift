// ============================================================================
// V2AthkarQuranFormatter.swift — Wave 2.2A Athkar Data Safety, Hub Badge
// Policy & Uthmani Quranic Passage Formatter:
// 1. V2AthkarCategoryFilter: guarantees Sleep Athkar (`أذكار النوم`) NEVER
//    contains Waking Athkar (`أذكار الاستيقاظ من النوم`, `cat-1`).
// 2. V2AthkarHubBadgePolicy: hides "0%" badges on unstarted cards and shows
//    the completion checkmark strictly at 100% (never beside 0%).
// 3. V2AthkarQuranFormatter: detects long Quranic passages (Ayat Al-Kursi,
//    Al-Baqarah 285-286, Al-Imran 190-200, Al-Mu'awwidhat), renders them in
//    `UthmanicHafs1Ver18.ttf` wrapped in ornate `﴿ ... ﴾` parentheses with
//    gold rosettes and zero raw "(190)" ASCII parentheses.
// ============================================================================

import Foundation
import SwiftUI

// MARK: - 1. Strict Sleep vs Waking Athkar Category Filter (P0 Fix)

public enum V2AthkarCategoryFilter {
    /// Removes Arabic diacritics (tashkeel) and tatweel for deterministic Arabic matching.
    public static func stripArabicDiacritics(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        out.reserveCapacity(text.unicodeScalars.count)
        for s in text.unicodeScalars {
            let v = s.value
            if (v >= 0x064B && v <= 0x065F) || v == 0x0670 || v == 0x0640 {
                continue
            }
            out.append(s)
        }
        return String(out)
    }

    public static func isWakingAthkar(categoryId: String, titleAr: String, textAr: String) -> Bool {
        let cid = categoryId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if cid == "cat-1" || cid.contains("waking") || cid.contains("wake") {
            return true
        }
        let normTitle = stripArabicDiacritics(titleAr)
        if normTitle.contains("الاستيقاظ") || normTitle.contains("استيقاظ") {
            return true
        }
        let normText = stripArabicDiacritics(textAr)
        if normText.contains("احيانا بعدما اماتنا") || normText.contains("عافاني في جسدي ورد علي روحي") {
            return true
        }
        return false
    }

    public static func isWakingAthkar(_ record: CoreAthkarItemRecord) -> Bool {
        isWakingAthkar(categoryId: record.categoryId, titleAr: record.categoryNameAr, textAr: record.textAr)
    }

    public static func isWakingAthkar(_ item: V2AthkarItem) -> Bool {
        isWakingAthkar(categoryId: item.categoryId, titleAr: item.titleAr, textAr: item.textAr)
    }

    private static func isNightmareOrPanic(_ record: CoreAthkarItemRecord) -> Bool {
        let cid = record.categoryId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if cid == "cat-31" { return true }
        return stripArabicDiacritics(record.categoryNameAr).contains("الفزع")
    }

    private static func isCanonicalSleepCategory(_ record: CoreAthkarItemRecord) -> Bool {
        let cid = record.categoryId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if cid == "sleep" || cid == "cat-29" { return true }
        let normTitle = stripArabicDiacritics(record.categoryNameAr).trimmingCharacters(in: .whitespacesAndNewlines)
        return normTitle == "اذكار النوم" || normTitle == "أذكار النوم"
    }

    /// Filters raw CoreAPI records for a given `categoryKey`.
    /// For `"sleep"`, strictly strips Waking (`cat-1` / الاستيقاظ) and panic (`cat-31`) records
    /// and prefers canonical bedtime Sleep Athkar (`cat-29` / `sleep`).
    public static func filterRecords(_ records: [CoreAthkarItemRecord], for categoryKey: String) -> [CoreAthkarItemRecord] {
        guard categoryKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "sleep" else {
            return records
        }
        let nonWaking = records.filter { !isWakingAthkar($0) && !isNightmareOrPanic($0) }
        let canonicalSleep = nonWaking.filter { isCanonicalSleepCategory($0) }
        return canonicalSleep.isEmpty ? nonWaking : canonicalSleep
    }
}

// MARK: - 2. Athkar Hub Badge & Completion Checkmark Policy

public enum V2AthkarHubBadgePolicy {
    public static func progressPercent(progress: Double) -> Int {
        let clamped = min(max(progress, 0.0), 1.0)
        return Int((clamped * 100.0).rounded())
    }

    /// Never display noisy "0%" badges on unstarted Athkar cards.
    public static func shouldShowProgressBadge(progress: Double) -> Bool {
        progressPercent(progress: progress) > 0
    }

    /// Show completion checkmark strictly at 100% (never beside 0%).
    public static func shouldShowCompletionCheckmark(progress: Double, itemCount: Int) -> Bool {
        itemCount > 0 && progressPercent(progress: progress) >= 100
    }
}

// MARK: - 3. Uthmani Quranic Passage Detector & Formatter for Athkar Reader

public enum V2AthkarQuranFormatter {
    private static let ornateOpen = "\u{FD3F}"   // ﴿
    private static let ornateClose = "\u{FD3E}"  // ﴾
    private static let endOfAyah = "\u{06DD}"    // ۝

    private static let canonicalLongSignatures: [String] = [
        "الحي القيوم لا تاخذه سنة",
        "امن الرسول بما انزل اليه",
        "ان في خلق السماوات والارض",
        "قل هو الله احد",
        "قل اعوذ برب الفلق",
        "قل اعوذ برب الناس"
    ]

    public static func isLongQuranicPassage(_ item: V2AthkarItem) -> Bool {
        isLongQuranicText(item.textAr)
    }

    /// Identifies long Quranic recitations (Ayat Al-Kursi, Al-Baqarah 285-286, Al-Imran 190-200,
    /// Al-Mu'awwidhat, or any braced Quranic passage >= 180 chars) for Uthmani typography and
    /// disabling auto-advance on completion.
    public static func isLongQuranicText(_ rawText: String) -> Bool {
        let stripped = V2AthkarCategoryFilter.stripArabicDiacritics(rawText)
            .replacingOccurrences(of: "أ", with: "ا")
            .replacingOccurrences(of: "إ", with: "ا")
            .replacingOccurrences(of: "آ", with: "ا")
            .replacingOccurrences(of: "ٱ", with: "ا")
        if canonicalLongSignatures.contains(where: { stripped.contains($0) }) {
            return true
        }
        guard rawText.contains("{") && rawText.contains("}") else { return false }
        let quranCharCount = extractQuranicBodyLength(rawText)
        return quranCharCount >= 180
    }

    public static func containsQuranicBlock(_ rawText: String) -> Bool {
        (rawText.contains("{") && rawText.contains("}")) || isLongQuranicText(rawText)
    }

    /// Normalizes a raw Athkar string containing Quranic `{...}` passages:
    /// - Replaces `{` / `}` with ornate Quranic parentheses `﴿` / `﴾`.
    /// - Replaces raw ASCII `(190)` ayah numbers with `\u{06DD}<arabic-indic-digits>` (zero raw "(190)").
    /// - Replaces raw `*` ayah separators inside Quranic blocks with clean `\u{06DD}` ornamental stops.
    public static func formattedPlainText(_ rawText: String) -> String {
        let normalizedNewlines = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        guard normalizedNewlines.contains("{") && normalizedNewlines.contains("}") else {
            if isLongQuranicText(normalizedNewlines) {
                let cleaned = sanitizeQuranicInner(normalizedNewlines.trimmingCharacters(in: .whitespacesAndNewlines))
                return "\(ornateOpen) \(cleaned) \(ornateClose)"
            }
            return normalizedNewlines
        }

        var result = ""
        var cursor = normalizedNewlines.startIndex
        while cursor < normalizedNewlines.endIndex {
            guard let openIdx = normalizedNewlines[cursor...].firstIndex(of: "{"),
                  let closeIdx = normalizedNewlines[normalizedNewlines.index(after: openIdx)...].firstIndex(of: "}") else {
                result += normalizedNewlines[cursor...]
                break
            }
            result += normalizedNewlines[cursor..<openIdx]
            let innerRaw = String(normalizedNewlines[normalizedNewlines.index(after: openIdx)..<closeIdx])
            let cleanedInner = sanitizeQuranicInner(innerRaw)
            result += "\(ornateOpen) \(cleanedInner) \(ornateClose)"
            cursor = normalizedNewlines.index(after: closeIdx)
        }
        return result
    }

    /// Builds a styled `AttributedString`:
    /// - Quranic `﴿ ... ﴾` passages render in `UthmanicHafs1Ver18.ttf` (`quranFontSize`),
    ///   with gold `#D4B56A` ornate parentheses and gold AAT-enclosed `\u{06DD}<digits>` rosettes.
    /// - Surrounding narrator/Hadith/dua text renders in SF Arabic (`hadithFontSize`).
    public static func attributedDhikrText(
        _ rawText: String,
        quranFontSize: CGFloat = 25,
        hadithFontSize: CGFloat = 22,
        inkColor: Color,
        secondaryInkColor: Color,
        goldColor: Color = AtharTheme.color(hex: V2MushafTypography.ayahRosetteHex)
    ) -> AttributedString {
        let formatted = formattedPlainText(rawText)
        var attributed = AttributedString(formatted)
        attributed.font = .system(size: hadithFontSize, weight: .semibold)
        attributed.foregroundColor = inkColor

        guard formatted.contains(ornateOpen) else { return attributed }

        let quranFont = V2MushafTypography.uthmaniFont(size: quranFontSize)
        let rosetteFont = V2MushafTypography.rosetteFont(size: quranFontSize)
        let parenFont = Font.custom(V2MushafTypography.rosettePostScriptName, size: quranFontSize * 1.02)

        // Subtle distinction for non-Quranic narrator/attribution lines around long Quranic blocks
        attributed.font = .system(size: max(16, hadithFontSize - 4), weight: .medium)
        attributed.foregroundColor = secondaryInkColor

        var searchStart = formatted.startIndex
        while searchStart < formatted.endIndex,
              let openRange = formatted.range(of: ornateOpen, range: searchStart..<formatted.endIndex),
              let closeRange = formatted.range(of: ornateClose, range: openRange.upperBound..<formatted.endIndex) {
            if let attrOpen = Range(openRange, in: attributed) {
                attributed[attrOpen].font = parenFont
                attributed[attrOpen].foregroundColor = goldColor
            }
            if let attrBody = Range(openRange.upperBound..<closeRange.lowerBound, in: attributed) {
                attributed[attrBody].font = quranFont
                attributed[attrBody].foregroundColor = inkColor
            }
            if let attrClose = Range(closeRange, in: attributed) {
                attributed[attrClose].font = parenFont
                attributed[attrClose].foregroundColor = goldColor
            }
            styleRosettes(in: &attributed, source: formatted, range: openRange.upperBound..<closeRange.lowerBound, font: rosetteFont, color: goldColor)
            searchStart = closeRange.upperBound
        }
        return attributed
    }

    private static func sanitizeQuranicInner(_ inner: String) -> String {
        // 1. Replace raw ASCII / Arabic-Indic parenthesized ayah numbers like "(190)" -> "\u{06DD}١٩٠"
        var out = replaceParenthesizedNumbersWithRosettes(inner)
        // 2. Replace raw "*" verse separators with ornamental "\u{06DD}" stop markers
        out = out.replacingOccurrences(of: " * ", with: " \(endOfAyah) ")
        out = out.replacingOccurrences(of: "*", with: " \(endOfAyah) ")
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func replaceParenthesizedNumbersWithRosettes(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\(\s*([0-9٠-٩]+)\s*\)"#) else {
            return text
        }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        var mutable = text
        for match in matches.reversed() {
            guard match.numberOfRanges >= 2,
                  let fullRange = Range(match.range(at: 0), in: mutable),
                  let digitsRange = Range(match.range(at: 1), in: mutable) else { continue }
            let arabicDigits = DigitFormatter.toArabicIndic(String(mutable[digitsRange]))
            mutable.replaceSubrange(fullRange, with: "\(endOfAyah)\(arabicDigits)")
        }
        return mutable
    }

    private static func styleRosettes(
        in attributed: inout AttributedString,
        source: String,
        range: Range<String.Index>,
        font: Font,
        color: Color
    ) {
        let scalars = source.unicodeScalars
        var cursor = range.lowerBound
        let endBound = range.upperBound
        while cursor < endBound {
            if scalars[cursor] == Unicode.Scalar(0x06DD)! {
                let start = cursor
                var end = scalars.index(after: cursor)
                while end < endBound, V2MushafTypography.isArabicIndicDigit(scalars[end]) {
                    end = scalars.index(after: end)
                }
                if let attrRange = Range(start..<end, in: attributed) {
                    attributed[attrRange].font = font
                    attributed[attrRange].foregroundColor = color
                }
                cursor = end
            } else {
                cursor = scalars.index(after: cursor)
            }
        }
    }

    private static func extractQuranicBodyLength(_ rawText: String) -> Int {
        var total = 0
        var cursor = rawText.startIndex
        while cursor < rawText.endIndex,
              let openIdx = rawText[cursor...].firstIndex(of: "{"),
              let closeIdx = rawText[rawText.index(after: openIdx)...].firstIndex(of: "}") {
            total += rawText.distance(from: rawText.index(after: openIdx), to: closeIdx)
            cursor = rawText.index(after: closeIdx)
        }
        return total
    }
}

// MARK: - 4. 50ms Anti-Pocket Debounce, 450ms Post-Completion Lockout & Haptic Ramp

public struct V2TapDebounceGuard: Sendable {
    public static let defaultMinimumInterval: TimeInterval = 0.05
    public static let defaultPostCompletionLockout: TimeInterval = 0.45
    /// 1µs epsilon absorbs IEEE-754 binary64 subtraction drift at exact boundary timestamps
    /// (e.g. `10.450 - 10.000 == 0.4499999999999993 < 0.45`) and real Unix epoch ULPs.
    private static let boundaryEpsilon: TimeInterval = 1e-6

    public let minimumInterval: TimeInterval
    public let postCompletionLockout: TimeInterval
    public private(set) var lastAcceptedTimestamp: TimeInterval?
    public private(set) var lastCompletionTimestamp: TimeInterval?

    public init(
        minimumInterval: TimeInterval = defaultMinimumInterval,
        postCompletionLockout: TimeInterval = defaultPostCompletionLockout
    ) {
        self.minimumInterval = max(0, minimumInterval)
        self.postCompletionLockout = max(0, postCompletionLockout)
    }

    public mutating func shouldAcceptTap(at timestamp: TimeInterval, isAppActive: Bool = true) -> Bool {
        guard isAppActive else { return false }
        if let completedAt = lastCompletionTimestamp, (timestamp - completedAt) + Self.boundaryEpsilon < postCompletionLockout {
            return false
        }
        if let last = lastAcceptedTimestamp, (timestamp - last) + Self.boundaryEpsilon < minimumInterval {
            return false
        }
        lastAcceptedTimestamp = timestamp
        return true
    }

    public mutating func recordCompletion(at timestamp: TimeInterval) {
        lastCompletionTimestamp = timestamp
    }

    public mutating func reset() {
        lastAcceptedTimestamp = nil
        lastCompletionTimestamp = nil
    }
}

public enum V2ProgressionalHapticTier: Equatable, Sendable {
    case lightGentle      // remaining >= 4 -> light 0.55
    case lightFirm        // remaining == 3 -> light 0.75
    case mediumRising     // remaining == 2 -> medium 0.85
    case heavyCrescendo   // remaining == 1 -> heavy 0.95
    case completedSuccess // remaining == 0 -> .success

    public static func tier(forRemaining remaining: Int) -> V2ProgressionalHapticTier {
        switch remaining {
        case ...0: return .completedSuccess
        case 1: return .heavyCrescendo
        case 2: return .mediumRising
        case 3: return .lightFirm
        default: return .lightGentle
        }
    }

    public var intensity: Double {
        switch self {
        case .lightGentle: return 0.55
        case .lightFirm: return 0.75
        case .mediumRising: return 0.85
        case .heavyCrescendo: return 0.95
        case .completedSuccess: return 1.0
        }
    }

    public var sensoryFeedback: SensoryFeedback {
        switch self {
        case .lightGentle: return .impact(weight: .light, intensity: 0.55)
        case .lightFirm: return .impact(weight: .light, intensity: 0.75)
        case .mediumRising: return .impact(weight: .medium, intensity: 0.85)
        case .heavyCrescendo: return .impact(weight: .heavy, intensity: 0.95)
        case .completedSuccess: return .success
        }
    }
}
