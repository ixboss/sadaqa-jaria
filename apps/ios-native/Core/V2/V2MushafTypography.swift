// ============================================================================
// V2MushafTypography.swift — KFGQPC Uthmani Font Registration, AAT-Enclosed
// Gold (#D4B56A) Ayah Rosettes, and Width-Safe 15-Line / Ceremonial p1-2 Metrics.
//
// Why `GeezaPro` is applied strictly to `\u{06DD}<digits>` rosette clusters:
// `UthmanicHafs1Ver18.ttf` has zero GPOS rules and zero AAT `morx` enclosing
// tables for `U+06DD` (`uni06DD`), and its single-digit `rlig` ligatures are
// skipped by iOS CoreText on `Bidi_Class=AN` runs — causing bare digits on iOS.
// Applying `GeezaPro` (native Apple AAT `morx` enclosing rosette) to each
// `\u{06DD}<arabic-indic-digits>` cluster renders every ayah number centered
// inside a gold (#D4B56A) ornamental rosette while keeping Quranic script in
// authentic `KFGQPCHAFSUthmanicScript-Regula`.
// ============================================================================

import CoreText
import Foundation
import SwiftUI

public enum V2MushafLayoutMetrics {
    public static let ceremonialPages: Set<Int> = [1, 2]
    public static let ceremonialGoldHairlineHex = AtharTheme.Hex.darkGoldAccent

    public static func isCeremonialPage(_ pageNumber: Int) -> Bool {
        ceremonialPages.contains(pageNumber)
    }

    public static func horizontalSafeMargin(forWidth width: CGFloat) -> CGFloat {
        width <= 375 ? 10 : 12
    }

    public static func fittedFontSize(containerSize: CGSize, isCeremonial: Bool) -> CGFloat {
        let safeW = max(containerSize.width, 320)
        let safeH = max(containerSize.height, 480)
        if isCeremonial {
            let usableHeight = max(240, safeH - 24 - 26 - 28 - 12 - 8)
            let lineHeight = min(usableHeight / 10.5, 48)
            let heightDriven = min(max(lineHeight * 0.56, 17), 25)
            let usableWidth = max(220, safeW - 72)
            let widthDriven = min(max(usableWidth / 14.5, 17), 25)
            return min(heightDriven, widthDriven)
        }
        let usableHeight = max(240, safeH - 24 - 26 - 20 - 12 - 8)
        let lineHeight = usableHeight / 15.0
        let heightDriven = min(max(lineHeight * 0.56, 14), 24)
        let outerMargin = horizontalSafeMargin(forWidth: safeW)
        let usableLineWidth = max(220, safeW - (outerMargin * 2) - 28 - 8)
        let widthDriven = min(max(usableLineWidth / 17.6, 15.5), 24.5)
        return min(heightDriven, widthDriven)
    }
}

public enum V2MushafTypography {
    public static let uthmaniPostScriptName = "KFGQPCHAFSUthmanicScript-Regula"
    /// Native iOS AAT `morx` font that encloses 1..3 Arabic-Indic digits cleanly inside `U+06DD`.
    public static let rosettePostScriptName = "GeezaPro"
    public static let usesVerticalScrollIn15LineMode: Bool = false
    public static let usesVerticalScrollInReflowMode: Bool = true
    public static let ayahRosetteHex = AtharTheme.Hex.darkGoldAccent

    private static let registrationLock = NSLock()
    private static var hasAttemptedRegistration = false
    private static let endOfAyahScalar = Unicode.Scalar(0x06DD)!

    /// Ensures `UthmanicHafs1Ver18.ttf` is process-registered even when bundled under folder-reference `Resources/fonts/`.
    public static func ensureUthmaniFontRegistered(bundle: Bundle = .main) {
        registrationLock.withLock {
            guard !hasAttemptedRegistration else { return }
            hasAttemptedRegistration = true
            let subdirs: [String?] = ["Resources/fonts", "fonts", "Resources", nil]
            for subdir in subdirs {
                if let url = bundle.url(forResource: "UthmanicHafs1Ver18", withExtension: "ttf", subdirectory: subdir) {
                    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                    return
                }
            }
        }
    }

    public static func uthmaniFont(size: CGFloat) -> Font {
        ensureUthmaniFontRegistered()
        return .custom(uthmaniPostScriptName, size: size)
    }

    public static func rosetteFont(size: CGFloat) -> Font {
        .custom(rosettePostScriptName, size: max(12, size * 0.96))
    }

    /// Authentic Quranic ornamental end-of-ayah rosette (`\u{06DD}`) + Arabic-Indic digits (zero space).
    public static func ornamentalAyahMarker(number: UInt32) -> String {
        "\u{06DD}\(DigitFormatter.toArabicIndic("\(number)"))"
    }

    /// Normalizes `﴿N﴾`, `\u{06DD} N`, and bare Arabic-Indic ayah numbers (` ١`, ` ١٦`) from `mushaf_lines`
    /// into canonical `\u{06DD}<arabic-indic-digits>` rosette clusters (never bare floating digits).
    public static func formatOrnamentalLine(_ text: String, fallbackAyahNumber: UInt32? = nil) -> String {
        guard !text.isEmpty else { return text }
        var out = text
        while let open = out.range(of: "﴿"), let close = out.range(of: "﴾", range: open.upperBound..<out.endIndex) {
            let inner = String(out[open.upperBound..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let digits = DigitFormatter.toArabicIndic(inner)
            out.replaceSubrange(open.lowerBound..<close.upperBound, with: "\u{06DD}\(digits)")
        }
        out = compactOrnamentalMarkers(out)
        out = wrapBareArabicIndicAyahDigits(out)
        if !out.unicodeScalars.contains(endOfAyahScalar), let num = fallbackAyahNumber, num > 0 {
            out += " \(ornamentalAyahMarker(number: num))"
        }
        return out
    }

    /// Builds ONE `AttributedString` with `UthmanicHafs1Ver18` for Quranic text and AAT-enclosed
    /// `GeezaPro` gold (`#D4B56A`) ornamental rosettes for every `\u{06DD}<arabic-indic-digits>` cluster.
    public static func attributedAyahText(
        _ rawText: String,
        fallbackAyahNumber: UInt32? = nil,
        fontSize: CGFloat,
        inkColor: Color,
        rosetteColor: Color = AtharTheme.color(hex: ayahRosetteHex)
    ) -> AttributedString {
        let normalized = formatOrnamentalLine(rawText, fallbackAyahNumber: fallbackAyahNumber)
        var attributed = AttributedString(normalized)
        let baseFont = uthmaniFont(size: fontSize)
        let markerFont = rosetteFont(size: fontSize)
        attributed.font = baseFont
        attributed.foregroundColor = inkColor

        let scalars = normalized.unicodeScalars
        var cursor = scalars.startIndex
        while cursor < scalars.endIndex {
            if scalars[cursor] == endOfAyahScalar {
                let start = cursor
                var end = scalars.index(after: cursor)
                while end < scalars.endIndex, isArabicIndicDigit(scalars[end]) {
                    end = scalars.index(after: end)
                }
                if let attrRange = Range(start..<end, in: attributed) {
                    attributed[attrRange].foregroundColor = rosetteColor
                    attributed[attrRange].font = markerFont
                }
                cursor = end
            } else {
                cursor = scalars.index(after: cursor)
            }
        }
        return attributed
    }

    /// Clean Arabic VoiceOver label (`الآية <n>`) avoiding raw `\u{06DD}` announcements.
    public static func ayahAccessibilityLabel(ayahNumbers: [UInt32], fallback: UInt32? = nil) -> String {
        let nums = ayahNumbers.isEmpty ? (fallback.map { [$0] } ?? []) : ayahNumbers
        guard let first = nums.first else { return "" }
        if nums.count == 1 { return "الآية \(first)" }
        if let last = nums.last, last != first { return "الآية \(first) إلى \(last)" }
        return "الآية \(first)"
    }

    static func isArabicIndicDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 0x0660 && scalar.value <= 0x0669
    }

    static func isAsciiDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value >= 0x0030 && scalar.value <= 0x0039
    }

    private static func isMarkerWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        scalar == " " || scalar == "\u{00A0}" || scalar == "\u{2009}" || scalar == "\u{202F}"
    }

    /// Operates on `unicodeScalars` because `U+06DD` has `Grapheme_Cluster_Break = Prepend`.
    private static func compactOrnamentalMarkers(_ text: String) -> String {
        let scalars = text.unicodeScalars
        guard scalars.contains(endOfAyahScalar) else { return text }
        var outScalars = String.UnicodeScalarView()
        outScalars.reserveCapacity(scalars.count)
        var i = scalars.startIndex
        while i < scalars.endIndex {
            let scalar = scalars[i]
            if scalar == endOfAyahScalar {
                outScalars.append(scalar)
                var j = scalars.index(after: i)
                while j < scalars.endIndex && isMarkerWhitespace(scalars[j]) {
                    j = scalars.index(after: j)
                }
                while j < scalars.endIndex {
                    let digit = scalars[j]
                    if isArabicIndicDigit(digit) {
                        outScalars.append(digit)
                    } else if isAsciiDigit(digit), let converted = Unicode.Scalar(0x0660 + (digit.value - 0x0030)) {
                        outScalars.append(converted)
                    } else {
                        break
                    }
                    j = scalars.index(after: j)
                }
                i = j
            } else {
                outScalars.append(scalar)
                i = scalars.index(after: i)
            }
        }
        return String(outScalars)
    }

    /// Wraps bare Arabic-Indic ayah-end digit runs (e.g. `مُهْتَدِينَ ١٦` in `content.db`) in `\u{06DD}<digits>`.
    private static func wrapBareArabicIndicAyahDigits(_ text: String) -> String {
        let scalars = text.unicodeScalars
        var out = String.UnicodeScalarView()
        out.reserveCapacity(scalars.count + 4)
        var i = scalars.startIndex
        var prevScalar: Unicode.Scalar? = nil
        while i < scalars.endIndex {
            let s = scalars[i]
            if s == endOfAyahScalar {
                out.append(s)
                var j = scalars.index(after: i)
                while j < scalars.endIndex && isArabicIndicDigit(scalars[j]) {
                    out.append(scalars[j])
                    prevScalar = scalars[j]
                    j = scalars.index(after: j)
                }
                i = j
                continue
            }
            if isArabicIndicDigit(s), (prevScalar == nil || isMarkerWhitespace(prevScalar!)) {
                out.append(endOfAyahScalar)
                var j = i
                while j < scalars.endIndex && isArabicIndicDigit(scalars[j]) {
                    out.append(scalars[j])
                    prevScalar = scalars[j]
                    j = scalars.index(after: j)
                }
                i = j
                continue
            }
            out.append(s)
            prevScalar = s
            i = scalars.index(after: i)
        }
        return String(out)
    }
}
