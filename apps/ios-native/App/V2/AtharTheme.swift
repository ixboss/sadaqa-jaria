// ============================================================================
// AtharTheme.swift — Locked Deep Forest Emerald / Warm Muted Gold / Warm Paper
// visual tokens and DigitFormatter (12h Western default + 123/١٢٣ toggle).
// ============================================================================

import Foundation
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

public enum AtharTheme {
    /// Canonical hex tokens locked by docs/DESIGN.md and Master PRD.
    public enum Hex {
        // Dark Mode — Deep Forest Emerald
        public static let darkCanvas = "#0C1813"
        public static let darkSurface = "#13241C"
        public static let darkActivePrayerHero = "#A7E8B5"
        public static let darkActivePrayerInk = "#0C1813"
        public static let darkGoldAccent = "#D4B56A"
        public static let darkPrimaryInk = "#F2F4F1"
        public static let darkSecondaryInk = "#9FB3A8"
        public static let darkBorder = "#1F372C"

        // Light Mode — Warm Paper
        public static let lightCanvas = "#F7F4EC"
        public static let lightSurface = "#EFECE2"
        public static let lightEmeraldAccent = "#165E3B"
        public static let lightActivePrayerHero = "#A7E8B5"
        public static let lightActivePrayerInk = "#0C1813"
        public static let lightGoldAccent = "#85651E"
        public static let lightPrimaryInk = "#122019"
        public static let lightSecondaryInk = "#4C5E54"
        public static let lightBorder = "#DDD6C5"

        // Circadian Night-Glare Softening (Isha -> Fajr) — WCAG AAA >= 11:1
        public static let nightActiveSurface = "#18382B"
        public static let nightActiveInk = "#F6F1E3"
        public static let nightActiveBorder = "#4EA87C"
        public static let nightActiveBadgeSurface = "#24523E"
    }

    /// Context-aware active highlight surface tokens supporting daytime mint
    /// and Isha -> Fajr circadian night-glare softening (>= 7:1 warm cream contrast).
    public struct ActiveSurfaceTokens: Equatable, Sendable {
        public let backgroundHex: String
        public let foregroundHex: String
        public let borderHex: String
        public let badgeBackgroundHex: String
        public let badgeForegroundHex: String
        public let isNightSoftened: Bool

        public var background: Color { AtharTheme.color(hex: backgroundHex) }
        public var foreground: Color { AtharTheme.color(hex: foregroundHex) }
        public var border: Color { AtharTheme.color(hex: borderHex) }
        public var badgeBackground: Color {
            isNightSoftened ? AtharTheme.color(hex: badgeBackgroundHex) : AtharTheme.color(hex: badgeBackgroundHex).opacity(0.14)
        }
        public var badgeForeground: Color { AtharTheme.color(hex: badgeForegroundHex) }
    }

    public struct Palette: Equatable, Sendable {
        public let canvasHex: String
        public let surfaceHex: String
        public let activePrayerHeroHex: String
        public let activePrayerInkHex: String
        public let emeraldAccentHex: String
        public let goldAccentHex: String
        public let primaryInkHex: String
        public let secondaryInkHex: String
        public let borderHex: String

        public var canvas: Color { AtharTheme.color(hex: canvasHex) }
        public var surface: Color { AtharTheme.color(hex: surfaceHex) }
        public var activePrayerHero: Color { AtharTheme.color(hex: activePrayerHeroHex) }
        public var activePrayerInk: Color { AtharTheme.color(hex: activePrayerInkHex) }
        public var emeraldAccent: Color { AtharTheme.color(hex: emeraldAccentHex) }
        public var goldAccent: Color { AtharTheme.color(hex: goldAccentHex) }
        public var primaryInk: Color { AtharTheme.color(hex: primaryInkHex) }
        public var secondaryInk: Color { AtharTheme.color(hex: secondaryInkHex) }
        public var border: Color { AtharTheme.color(hex: borderHex) }
    }

    public static let dark = Palette(
        canvasHex: Hex.darkCanvas,
        surfaceHex: Hex.darkSurface,
        activePrayerHeroHex: Hex.darkActivePrayerHero,
        activePrayerInkHex: Hex.darkActivePrayerInk,
        emeraldAccentHex: Hex.darkActivePrayerHero,
        goldAccentHex: Hex.darkGoldAccent,
        primaryInkHex: Hex.darkPrimaryInk,
        secondaryInkHex: Hex.darkSecondaryInk,
        borderHex: Hex.darkBorder
    )

    public static let light = Palette(
        canvasHex: Hex.lightCanvas,
        surfaceHex: Hex.lightSurface,
        activePrayerHeroHex: Hex.lightActivePrayerHero,
        activePrayerInkHex: Hex.lightActivePrayerInk,
        emeraldAccentHex: Hex.lightEmeraldAccent,
        goldAccentHex: Hex.lightGoldAccent,
        primaryInkHex: Hex.lightPrimaryInk,
        secondaryInkHex: Hex.lightSecondaryInk,
        borderHex: Hex.lightBorder
    )

    public static func palette(for colorScheme: ColorScheme) -> Palette {
        colorScheme == .light ? light : dark
    }

    public static func activeSurface(for palette: Palette, isNightWindow: Bool) -> ActiveSurfaceTokens {
        if isNightWindow {
            return ActiveSurfaceTokens(
                backgroundHex: Hex.nightActiveSurface,
                foregroundHex: Hex.nightActiveInk,
                borderHex: Hex.nightActiveBorder,
                badgeBackgroundHex: Hex.nightActiveBadgeSurface,
                badgeForegroundHex: Hex.nightActiveInk,
                isNightSoftened: true
            )
        }
        return ActiveSurfaceTokens(
            backgroundHex: palette.activePrayerHeroHex,
            foregroundHex: palette.activePrayerInkHex,
            borderHex: palette.activePrayerHeroHex,
            badgeBackgroundHex: palette.activePrayerInkHex,
            badgeForegroundHex: palette.activePrayerInkHex,
            isNightSoftened: false
        )
    }

    public static func rgbComponents(hex: String) -> (r: Double, g: Double, b: Double)? {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (r, g, b)
    }

    public static func color(hex: String) -> Color {
        guard let rgb = rgbComponents(hex: hex) else {
            return .clear
        }
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1.0)
    }

    /// WCAG 2.1 relative luminance for sRGB hex color.
    public static func relativeLuminance(hex: String) -> Double {
        guard let rgb = rgbComponents(hex: hex) else { return 0 }
        func linearize(_ c: Double) -> Double {
            c <= 0.03928 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(rgb.r) + 0.7152 * linearize(rgb.g) + 0.0722 * linearize(rgb.b)
    }

    /// WCAG 2.1 contrast ratio between two sRGB hex colors (1.0 ... 21.0).
    public static func contrastRatio(foregroundHex: String, backgroundHex: String) -> Double {
        let l1 = relativeLuminance(hex: foregroundHex)
        let l2 = relativeLuminance(hex: backgroundHex)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }
}

// MARK: - DigitFormatter (Unified 12h + Global 123 / ١٢٣ Toggle)

public enum DigitFormatter {
    public static let posixLocale = Locale(identifier: "en_US_POSIX")

    private static let westernToArabicIndic: [Character: Character] = [
        "0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤",
        "5": "٥", "6": "٦", "7": "٧", "8": "٨", "9": "٩"
    ]

    private static let arabicIndicToWestern: [Character: Character] = [
        "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
        "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
        "۰": "0", "۱": "1", "۲": "2", "۳": "3", "۴": "4",
        "۵": "5", "۶": "6", "۷": "7", "۸": "8", "۹": "9"
    ]

    public static func toArabicIndic(_ input: String) -> String {
        String(input.map { westernToArabicIndic[$0] ?? $0 })
    }

    public static func toWestern(_ input: String) -> String {
        String(input.map { arabicIndicToWestern[$0] ?? $0 })
    }

    /// Formats digits in `input` according to the global `123` / `١٢٣` preference.
    public static func format(_ input: String, useArabicIndic: Bool) -> String {
        useArabicIndic ? toArabicIndic(input) : toWestern(input)
    }

    /// Formats 24-hour components into unified 12-hour `h:mm AM/PM` with Western
    /// digits by default or Arabic-Indic digits when `useArabicIndic` is true.
    public static func format12h(hour24: Int, minute: Int, useArabicIndic: Bool = false) -> String {
        let normalizedHour = ((hour24 % 24) + 24) % 24
        let clampedMinute = min(max(minute, 0), 59)
        let isPM = normalizedHour >= 12
        let hour12 = normalizedHour % 12 == 0 ? 12 : normalizedHour % 12
        let base = String(
            format: "%d:%02d %@",
            locale: posixLocale,
            hour12,
            clampedMinute,
            isPM ? "PM" : "AM"
        )
        return format(base, useArabicIndic: useArabicIndic)
    }

    /// Formats an epoch-millisecond timestamp in `timeZoneIdentifier` as 12-hour `h:mm AM/PM`.
    public static func formatEpochMs12h(
        _ epochMs: Int64,
        timeZoneIdentifier: String,
        useArabicIndic: Bool = false
    ) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = posixLocale
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        let date = Date(timeIntervalSince1970: TimeInterval(epochMs) / 1000.0)
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return format12h(
            hour24: components.hour ?? 0,
            minute: components.minute ?? 0,
            useArabicIndic: useArabicIndic
        )
    }
}

public extension View {
    /// Applies tabular monospaced digits for jitter-free prayer times and countdowns.
    func atharMonospacedDigits() -> some View {
        monospacedDigit()
    }
}
