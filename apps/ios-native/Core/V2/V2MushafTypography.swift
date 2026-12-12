// ============================================================================
// V2MushafTypography.swift — KFGQPC Uthmani Font Registration, AAT-Enclosed
// Gold (#D4B56A) Ayah Rosettes, Mushaf Reading Themes, and Width-Safe Metrics.
// ============================================================================

import CoreGraphics
import CoreText
import Foundation
import SwiftUI

// MARK: - Mushaf Light/Dark High-Contrast Ink, Rosette & Reading Theme Tokens

public extension AtharTheme.Hex {
    /// Deep charcoal ink on Light `#F7F4EC` paper (>= 15:1 WCAG AAA).
    static let lightMushafInk = "#1E1A14"
    /// Warm off-white Quran ink on Dark `#0C1813` / OLED canvas to reduce halation.
    static let darkMushafInk = "#F2EFE9"
    /// OLED Pitch black canvas for night reading.
    static let oledCanvas = "#000000"
    static let oledSurface = "#0E1411"
    static let oledBorder = "#1E2A24"
    /// Warm Sepia parchment canvas.
    static let sepiaCanvas = "#F4ECD8"
    static let sepiaSurface = "#EAE0C8"
    static let sepiaBorder = "#D4C6A8"
    static let sepiaSecondaryInk = "#5B4D3D"
}

/// Reader-specific Mushaf themes selectable live from the Bottom Reading Settings sheet.
public enum V2MushafReadingTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case emeraldDark = "emerald_dark"
    case oledPitch = "oled_pitch"
    case warmPaper = "warm_paper"
    case sepia = "sepia"

    public static let storageKey = "sadaqa.v2.mushaf.readingTheme"

    public var id: String { rawValue }

    public var titleAr: String {
        switch self {
        case .emeraldDark: return "زمردي داكن"
        case .oledPitch: return "أسود OLED"
        case .warmPaper: return "ورق دافئ"
        case .sepia: return "سيبيا"
        }
    }

    public var titleEn: String {
        switch self {
        case .emeraldDark: return "Emerald Dark"
        case .oledPitch: return "OLED Pitch"
        case .warmPaper: return "Warm Paper"
        case .sepia: return "Sepia"
        }
    }

    public var swatchHex: String {
        switch self {
        case .emeraldDark: return AtharTheme.Hex.darkCanvas
        case .oledPitch: return AtharTheme.Hex.oledCanvas
        case .warmPaper: return AtharTheme.Hex.lightCanvas
        case .sepia: return AtharTheme.Hex.sepiaCanvas
        }
    }

    public var isDark: Bool {
        self == .emeraldDark || self == .oledPitch
    }

    public var colorScheme: ColorScheme {
        isDark ? .dark : .light
    }

    /// Explicit high-contrast (>= 4.5:1 WCAG AA) control tokens for the Reading Settings sheet
    /// so Warm Paper and Sepia never inherit dark-mode white pills or invisible OFF toggle tracks.
    public var settingsStyle: V2MushafSettingsStyle {
        switch self {
        case .emeraldDark:
            return V2MushafSettingsStyle(
                colorScheme: .dark,
                sheetBackgroundHex: AtharTheme.Hex.darkCanvas,
                cardSurfaceHex: AtharTheme.Hex.darkSurface,
                primaryInkHex: AtharTheme.Hex.darkPrimaryInk,
                sectionLabelHex: AtharTheme.Hex.darkSecondaryInk,
                goldAccentHex: AtharTheme.Hex.darkGoldAccent,
                borderHex: AtharTheme.Hex.darkBorder,
                segmentedTrackHex: AtharTheme.Hex.darkSurface,
                segmentedSelectedBackgroundHex: AtharTheme.Hex.darkActivePrayerHero,
                segmentedSelectedForegroundHex: AtharTheme.Hex.darkActivePrayerInk,
                segmentedUnselectedForegroundHex: "#C7D6CE",
                toggleOnTrackHex: AtharTheme.Hex.darkActivePrayerHero,
                toggleOffTrackHex: "#243B30",
                toggleOffBorderHex: "#3A5A4A",
                toggleThumbOnHex: AtharTheme.Hex.darkActivePrayerInk,
                toggleThumbOffHex: AtharTheme.Hex.darkPrimaryInk
            )
        case .oledPitch:
            return V2MushafSettingsStyle(
                colorScheme: .dark,
                sheetBackgroundHex: AtharTheme.Hex.oledCanvas,
                cardSurfaceHex: AtharTheme.Hex.oledSurface,
                primaryInkHex: AtharTheme.Hex.darkPrimaryInk,
                sectionLabelHex: AtharTheme.Hex.darkSecondaryInk,
                goldAccentHex: AtharTheme.Hex.darkGoldAccent,
                borderHex: AtharTheme.Hex.oledBorder,
                segmentedTrackHex: "#121A16",
                segmentedSelectedBackgroundHex: AtharTheme.Hex.darkActivePrayerHero,
                segmentedSelectedForegroundHex: "#000000",
                segmentedUnselectedForegroundHex: "#C7D6CE",
                toggleOnTrackHex: AtharTheme.Hex.darkActivePrayerHero,
                toggleOffTrackHex: "#25322B",
                toggleOffBorderHex: "#3E5247",
                toggleThumbOnHex: "#000000",
                toggleThumbOffHex: AtharTheme.Hex.darkPrimaryInk
            )
        case .warmPaper:
            return V2MushafSettingsStyle(
                colorScheme: .light,
                sheetBackgroundHex: AtharTheme.Hex.lightCanvas,
                cardSurfaceHex: AtharTheme.Hex.lightSurface,
                primaryInkHex: AtharTheme.Hex.lightPrimaryInk,
                sectionLabelHex: AtharTheme.Hex.lightSecondaryInk,
                goldAccentHex: AtharTheme.Hex.lightGoldAccent,
                borderHex: AtharTheme.Hex.lightBorder,
                segmentedTrackHex: "#E3DDD0",
                segmentedSelectedBackgroundHex: AtharTheme.Hex.lightEmeraldAccent,
                segmentedSelectedForegroundHex: "#FFFFFF",
                segmentedUnselectedForegroundHex: "#1E2B24",
                toggleOnTrackHex: AtharTheme.Hex.lightEmeraldAccent,
                toggleOffTrackHex: "#6B6558",
                toggleOffBorderHex: "#555045",
                toggleThumbOnHex: "#FFFFFF",
                toggleThumbOffHex: "#FFFFFF"
            )
        case .sepia:
            return V2MushafSettingsStyle(
                colorScheme: .light,
                sheetBackgroundHex: AtharTheme.Hex.sepiaCanvas,
                cardSurfaceHex: AtharTheme.Hex.sepiaSurface,
                primaryInkHex: AtharTheme.Hex.lightMushafInk,
                sectionLabelHex: AtharTheme.Hex.sepiaSecondaryInk,
                goldAccentHex: AtharTheme.Hex.lightGoldAccent,
                borderHex: AtharTheme.Hex.sepiaBorder,
                segmentedTrackHex: "#E0D4B7",
                segmentedSelectedBackgroundHex: AtharTheme.Hex.lightEmeraldAccent,
                segmentedSelectedForegroundHex: "#FFFFFF",
                segmentedUnselectedForegroundHex: "#2B2319",
                toggleOnTrackHex: AtharTheme.Hex.lightEmeraldAccent,
                toggleOffTrackHex: "#6E614C",
                toggleOffBorderHex: "#574C3A",
                toggleThumbOnHex: "#FFFFFF",
                toggleThumbOffHex: "#FFFDF8"
            )
        }
    }

    public var palette: AtharTheme.Palette {
        switch self {
        case .emeraldDark:
            return AtharTheme.dark
        case .oledPitch:
            return AtharTheme.Palette(
                canvasHex: AtharTheme.Hex.oledCanvas,
                surfaceHex: AtharTheme.Hex.oledSurface,
                activePrayerHeroHex: AtharTheme.Hex.darkActivePrayerHero,
                activePrayerInkHex: AtharTheme.Hex.darkActivePrayerInk,
                emeraldAccentHex: AtharTheme.Hex.darkActivePrayerHero,
                goldAccentHex: AtharTheme.Hex.darkGoldAccent,
                primaryInkHex: AtharTheme.Hex.darkPrimaryInk,
                secondaryInkHex: AtharTheme.Hex.darkSecondaryInk,
                borderHex: AtharTheme.Hex.oledBorder
            )
        case .warmPaper:
            return AtharTheme.light
        case .sepia:
            return AtharTheme.Palette(
                canvasHex: AtharTheme.Hex.sepiaCanvas,
                surfaceHex: AtharTheme.Hex.sepiaSurface,
                activePrayerHeroHex: AtharTheme.Hex.lightActivePrayerHero,
                activePrayerInkHex: AtharTheme.Hex.lightActivePrayerInk,
                emeraldAccentHex: AtharTheme.Hex.lightEmeraldAccent,
                goldAccentHex: AtharTheme.Hex.lightGoldAccent,
                primaryInkHex: AtharTheme.Hex.lightMushafInk,
                secondaryInkHex: AtharTheme.Hex.sepiaSecondaryInk,
                borderHex: AtharTheme.Hex.sepiaBorder
            )
        }
    }

    public static func resolved(rawValue: String, fallbackPalette: AtharTheme.Palette) -> V2MushafReadingTheme {
        if let explicit = V2MushafReadingTheme(rawValue: rawValue) {
            return explicit
        }
        return fallbackPalette.isLightPaper ? .warmPaper : .emeraldDark
    }
}

public struct V2MushafSettingsStyle: Equatable, Sendable {
    public let colorScheme: ColorScheme
    public let sheetBackgroundHex: String
    public let cardSurfaceHex: String
    public let primaryInkHex: String
    public let sectionLabelHex: String
    public let goldAccentHex: String
    public let borderHex: String
    public let segmentedTrackHex: String
    public let segmentedSelectedBackgroundHex: String
    public let segmentedSelectedForegroundHex: String
    public let segmentedUnselectedForegroundHex: String
    public let toggleOnTrackHex: String
    public let toggleOffTrackHex: String
    public let toggleOffBorderHex: String
    public let toggleThumbOnHex: String
    public let toggleThumbOffHex: String

    public var sheetBackground: Color { AtharTheme.color(hex: sheetBackgroundHex) }
    public var cardSurface: Color { AtharTheme.color(hex: cardSurfaceHex) }
    public var primaryInk: Color { AtharTheme.color(hex: primaryInkHex) }
    public var sectionLabel: Color { AtharTheme.color(hex: sectionLabelHex) }
    public var goldAccent: Color { AtharTheme.color(hex: goldAccentHex) }
    public var border: Color { AtharTheme.color(hex: borderHex) }
    public var segmentedTrack: Color { AtharTheme.color(hex: segmentedTrackHex) }
    public var segmentedSelectedBackground: Color { AtharTheme.color(hex: segmentedSelectedBackgroundHex) }
    public var segmentedSelectedForeground: Color { AtharTheme.color(hex: segmentedSelectedForegroundHex) }
    public var segmentedUnselectedForeground: Color { AtharTheme.color(hex: segmentedUnselectedForegroundHex) }
    public var toggleOnTrack: Color { AtharTheme.color(hex: toggleOnTrackHex) }
    public var toggleOffTrack: Color { AtharTheme.color(hex: toggleOffTrackHex) }
    public var toggleOffBorder: Color { AtharTheme.color(hex: toggleOffBorderHex) }
    public var toggleThumbOn: Color { AtharTheme.color(hex: toggleThumbOnHex) }
    public var toggleThumbOff: Color { AtharTheme.color(hex: toggleThumbOffHex) }
}

public extension AtharTheme.Palette {
    var isLightPaper: Bool {
        canvasHex.caseInsensitiveCompare(AtharTheme.Hex.lightCanvas) == .orderedSame
            || canvasHex.caseInsensitiveCompare(AtharTheme.Hex.sepiaCanvas) == .orderedSame
    }

    /// Quran script ink: `#1E1A14` in Light/Sepia Mode, warm off-white `#F2EFE9` in Dark/OLED Mode.
    var mushafInkHex: String {
        isLightPaper ? AtharTheme.Hex.lightMushafInk : AtharTheme.Hex.darkMushafInk
    }

    var mushafInk: Color { AtharTheme.color(hex: mushafInkHex) }

    /// Verse rosette color: Dark Antique Gold `#85651E` (>=4.8:1) on Light/Sepia, `#D4B56A` on Dark/OLED.
    var mushafRosetteHex: String {
        isLightPaper ? AtharTheme.Hex.lightGoldAccent : AtharTheme.Hex.darkGoldAccent
    }

    var mushafRosette: Color { AtharTheme.color(hex: mushafRosetteHex) }
}

// MARK: - Layout Metrics & Uthmani Unicode Typography (Reflow / Share / Basmalah)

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

    /// Ensures `UthmanicHafs1Ver18.ttf` is process-registered regardless of bundle subpath.
    public static func ensureUthmaniFontRegistered(bundle: Bundle = .main) {
        registrationLock.withLock {
            guard !hasAttemptedRegistration else { return }
            hasAttemptedRegistration = true
            let subdirs: [String?] = [nil, "Resources/fonts", "fonts", "Resources"]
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

    public static func ornamentalAyahMarker(number: UInt32) -> String {
        "\u{06DD}\(DigitFormatter.toArabicIndic("\(number)"))"
    }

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
