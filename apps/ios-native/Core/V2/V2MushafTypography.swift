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

import CoreGraphics
import CoreText
import Foundation
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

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

// MARK: - CoreText Uniform-Page 15-Line Mushaf Typesetter (NSCache + Zero Kashida)

public struct MushafTypesetLine: @unchecked Sendable {
    public let lineNumber: Int
    public let ctLine: CTLine
    public let naturalWidth: CGFloat
    public let renderedWidth: CGFloat
    public let fillRatio: CGFloat
    public let isJustified: Bool
    public let isCentered: Bool
    public let fontSize: CGFloat
    public let plainText: String

    public init(
        lineNumber: Int,
        ctLine: CTLine,
        naturalWidth: CGFloat,
        renderedWidth: CGFloat,
        fillRatio: CGFloat,
        isJustified: Bool,
        isCentered: Bool,
        fontSize: CGFloat,
        plainText: String
    ) {
        self.lineNumber = lineNumber
        self.ctLine = ctLine
        self.naturalWidth = naturalWidth
        self.renderedWidth = renderedWidth
        self.fillRatio = fillRatio
        self.isJustified = isJustified
        self.isCentered = isCentered
        self.fontSize = fontSize
        self.plainText = plainText
    }
}

public final class MushafTypesetPage: NSObject, @unchecked Sendable {
    public let pageNumber: Int
    public let uniformFontSize: CGFloat
    public let targetWidth: CGFloat
    public let slotHeight: CGFloat
    public let isCeremonial: Bool
    public let lines: [Int: MushafTypesetLine]

    public init(
        pageNumber: Int,
        uniformFontSize: CGFloat,
        targetWidth: CGFloat,
        slotHeight: CGFloat,
        isCeremonial: Bool,
        lines: [Int: MushafTypesetLine]
    ) {
        self.pageNumber = pageNumber
        self.uniformFontSize = uniformFontSize
        self.targetWidth = targetWidth
        self.slotHeight = slotHeight
        self.isCeremonial = isCeremonial
        self.lines = lines
    }
}

/// CoreText uniform-page 15-line Mushaf typesetter.
/// Probes all body lines on a page and computes ONE uniform CTFont size per page
/// (snapped to 0.5pt, clamped by both widest-line width and vertical `slotHeight * 0.62`
/// so harakat never clip). Justifies full body lines via `CTLineCreateJustifiedLine`
/// with space-only `kCTKernAttributeName` fallback and strictly ZERO U+0640 kashida.
public final class MushafTypesetter: @unchecked Sendable {
    public static let shared = MushafTypesetter()
    public static let verticalHeightFactor: CGFloat = 0.62
    public static let shortLineFillThreshold: CGFloat = 0.72
    public static let minFontSize: CGFloat = 11.0
    public static let maxFontSize: CGFloat = 30.0
    public static let halfPointStep: CGFloat = 0.5

    private let cache: NSCache<NSString, MushafTypesetPage>
    private static let endOfAyahScalar = Unicode.Scalar(0x06DD)!

    public init(cacheLimit: Int = 48) {
        let c = NSCache<NSString, MushafTypesetPage>()
        c.countLimit = max(4, cacheLimit)
        self.cache = c
    }

    public func clearCache() {
        cache.removeAllObjects()
    }

    /// Snaps down to the nearest 0.5pt increment so uniform sizing never overflows width or vertical bounds.
    public static func snapHalfPoint(_ value: CGFloat) -> CGFloat {
        (value * 2.0).rounded(.down) / 2.0
    }

    public func typesetPage(
        _ pageData: V2MushafPageData,
        targetWidth: CGFloat,
        slotHeight: CGFloat,
        inkHex: String,
        rosetteHex: String,
        resolvedQPCFont: V2QPC1ResolvedFont? = nil
    ) -> MushafTypesetPage {
        let safeWidth = max(targetWidth, 120.0)
        let safeSlot = max(slotHeight, 20.0)
        let isCeremonial = V2MushafLayoutMetrics.isCeremonialPage(pageData.pageNumber)
        let useQPCGlyphs = (resolvedQPCFont?.isQPC1GlyphFont == true)
            && pageData.lines.contains(where: { $0.kind == .ayahLine && !$0.codeV1Glyphs.isEmpty })

        let cacheKey = "\(pageData.pageNumber)-\(Int(safeWidth.rounded()))x\(Int(safeSlot.rounded()))-\(isCeremonial ? 1 : 0)-\(inkHex)-\(rosetteHex)-\(useQPCGlyphs ? 1 : 0)" as NSString
        if let cached = cache.object(forKey: cacheKey) {
            return cached
        }

        V2MushafTypography.ensureUthmaniFontRegistered()

        let maxVerticalSize = min(
            max(Self.snapHalfPoint(safeSlot * Self.verticalHeightFactor), Self.minFontSize),
            Self.maxFontSize
        )
        let bodyLines = pageData.lines.filter { $0.kind == .ayahLine }
        let preparedTexts: [(line: V2MushafLine, text: String)] = bodyLines.map { line in
            let raw = (useQPCGlyphs && !line.codeV1Glyphs.isEmpty)
                ? line.codeV1Glyphs
                : V2MushafTypography.formatOrnamentalLine(line.textQPCHafs)
            return (line, raw)
        }

        let inkCG = Self.cgColor(hex: inkHex)
        let rosetteCG = Self.cgColor(hex: rosetteHex)

        // Pass 1: Probe all body lines at maxVerticalSize to find widest line width.
        var maxNaturalAtProbe: CGFloat = 0
        for entry in preparedTexts {
            let attr = Self.makeAttributedString(
                text: entry.text,
                fontSize: maxVerticalSize,
                inkColor: inkCG,
                rosetteColor: rosetteCG,
                qpcFont: useQPCGlyphs ? resolvedQPCFont?.ctFont : nil
            )
            let ct = CTLineCreateWithAttributedString(attr)
            let w = CGFloat(CTLineGetTypographicBounds(ct, nil, nil, nil))
            if w > maxNaturalAtProbe { maxNaturalAtProbe = w }
        }

        // Compute ONE uniform font size for the entire page, snapped to 0.5pt.
        var uniformSize = maxVerticalSize
        if maxNaturalAtProbe > safeWidth && maxNaturalAtProbe > 0 {
            let scaled = Self.snapHalfPoint(maxVerticalSize * (safeWidth / maxNaturalAtProbe))
            uniformSize = min(max(scaled, Self.minFontSize), maxVerticalSize)
        }

        // Verify zero width overflow across ALL body lines at uniformSize (handles non-linear hinting/shaping).
        var guardIterations = 0
        while uniformSize > Self.minFontSize && guardIterations < 20 {
            guardIterations += 1
            var overflows = false
            for entry in preparedTexts {
                let attr = Self.makeAttributedString(
                    text: entry.text,
                    fontSize: uniformSize,
                    inkColor: inkCG,
                    rosetteColor: rosetteCG,
                    qpcFont: useQPCGlyphs ? resolvedQPCFont?.ctFont : nil
                )
                let ct = CTLineCreateWithAttributedString(attr)
                let w = CGFloat(CTLineGetTypographicBounds(ct, nil, nil, nil))
                if w > safeWidth + 0.5 {
                    overflows = true
                    break
                }
            }
            if !overflows { break }
            uniformSize = max(Self.minFontSize, Self.snapHalfPoint(uniformSize - Self.halfPointStep))
        }

        // Pass 2: Typeset every body line at the uniform page font size.
        var typesetLines: [Int: MushafTypesetLine] = [:]
        typesetLines.reserveCapacity(preparedTexts.count)

        for entry in preparedTexts {
            let attr = Self.makeAttributedString(
                text: entry.text,
                fontSize: uniformSize,
                inkColor: inkCG,
                rosetteColor: rosetteCG,
                qpcFont: useQPCGlyphs ? resolvedQPCFont?.ctFont : nil
            )
            let baseLine = CTLineCreateWithAttributedString(attr)
            let naturalWidth = CGFloat(CTLineGetTypographicBounds(baseLine, nil, nil, nil))
            let fillRatio = safeWidth > 0 ? (naturalWidth / safeWidth) : 1.0
            let shouldCenter = isCeremonial || fillRatio < Self.shortLineFillThreshold

            var finalLine: CTLine = baseLine
            var renderedWidth: CGFloat = naturalWidth
            var isJustified = false

            if !shouldCenter && naturalWidth < safeWidth - 0.5 {
                if let justified = CTLineCreateJustifiedLine(baseLine, 1.0, Double(safeWidth)) {
                    let jWidth = CGFloat(CTLineGetTypographicBounds(justified, nil, nil, nil))
                    if jWidth <= safeWidth + 0.5 && jWidth >= naturalWidth {
                        finalLine = justified
                        renderedWidth = jWidth
                        isJustified = true
                    }
                }
                // Space-only kCTKernAttributeName fallback if CoreText justification left a noticeable gap (ZERO U+0640 kashida).
                if !isJustified || renderedWidth < safeWidth - 1.5 {
                    if let kerned = Self.spaceKernJustifiedLine(
                        baseAttr: attr,
                        plainText: entry.text,
                        naturalWidth: naturalWidth,
                        targetWidth: safeWidth
                    ) {
                        let kWidth = CGFloat(CTLineGetTypographicBounds(kerned, nil, nil, nil))
                        if kWidth <= safeWidth + 0.5 && kWidth > renderedWidth {
                            finalLine = kerned
                            renderedWidth = kWidth
                            isJustified = true
                        }
                    }
                }
            }

            typesetLines[entry.line.lineNumber] = MushafTypesetLine(
                lineNumber: entry.line.lineNumber,
                ctLine: finalLine,
                naturalWidth: naturalWidth,
                renderedWidth: renderedWidth,
                fillRatio: fillRatio,
                isJustified: isJustified,
                isCentered: !isJustified,
                fontSize: uniformSize,
                plainText: entry.text
            )
        }

        let result = MushafTypesetPage(
            pageNumber: pageData.pageNumber,
            uniformFontSize: uniformSize,
            targetWidth: safeWidth,
            slotHeight: safeSlot,
            isCeremonial: isCeremonial,
            lines: typesetLines
        )
        cache.setObject(result, forKey: cacheKey)
        return result
    }

    private static func makeAttributedString(
        text: String,
        fontSize: CGFloat,
        inkColor: CGColor,
        rosetteColor: CGColor,
        qpcFont: CTFont?
    ) -> NSMutableAttributedString {
        let baseCTFont: CTFont
        if let qpcFont {
            baseCTFont = CTFontCreateCopyWithAttributes(qpcFont, fontSize, nil, nil)
        } else {
            baseCTFont = CTFontCreateWithName(V2MushafTypography.uthmaniPostScriptName as CFString, fontSize, nil)
        }

        var writingDirection = CTWritingDirection.rightToLeft
        let paragraphStyle: CTParagraphStyle = withUnsafePointer(to: &writingDirection) { dirPtr in
            var setting = CTParagraphStyleSetting(
                spec: .baseWritingDirection,
                valueSize: MemoryLayout<CTWritingDirection>.size,
                value: dirPtr
            )
            return CTParagraphStyleCreate(&setting, 1)
        }

        let baseAttrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): baseCTFont,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): inkColor,
            NSAttributedString.Key(rawValue: kCTParagraphStyleAttributeName as String): paragraphStyle
        ]
        let mutable = NSMutableAttributedString(string: text, attributes: baseAttrs)

        // Apply AAT GeezaPro gold rosettes strictly to \u{06DD}<arabic-indic-digits> clusters when not using QPC1 glyphs.
        if qpcFont == nil {
            let rosetteCTFont = CTFontCreateWithName(
                V2MushafTypography.rosettePostScriptName as CFString,
                max(11.0, fontSize * 0.96),
                nil
            )
            let nsString = text as NSString
            let scalars = text.unicodeScalars
            var cursor = scalars.startIndex
            while cursor < scalars.endIndex {
                if scalars[cursor] == endOfAyahScalar {
                    let start = cursor
                    var end = scalars.index(after: cursor)
                    while end < scalars.endIndex, V2MushafTypography.isArabicIndicDigit(scalars[end]) {
                        end = scalars.index(after: end)
                    }
                    let nsRange = NSRange(start..<end, in: text)
                    if nsRange.location != NSNotFound && NSMaxRange(nsRange) <= nsString.length {
                        mutable.addAttributes([
                            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): rosetteCTFont,
                            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): rosetteColor
                        ], range: nsRange)
                    }
                    cursor = end
                } else {
                    cursor = scalars.index(after: cursor)
                }
            }
        }
        return mutable
    }

    /// Distributes remaining horizontal slack strictly across inter-word ASCII space characters via `kCTKernAttributeName`.
    /// Strictly ZERO U+0640 synthetic kashida characters are ever inserted.
    private static func spaceKernJustifiedLine(
        baseAttr: NSMutableAttributedString,
        plainText: String,
        naturalWidth: CGFloat,
        targetWidth: CGFloat
    ) -> CTLine? {
        let delta = targetWidth - naturalWidth
        guard delta > 0.5 else { return nil }
        let nsText = plainText as NSString
        var spaceLocations: [Int] = []
        let length = nsText.length
        for idx in 1..<max(1, length - 1) {
            if nsText.character(at: idx) == 0x0020 {
                spaceLocations.append(idx)
            }
        }
        guard !spaceLocations.isEmpty else { return nil }
        let extraPerSpace = delta / CGFloat(spaceLocations.count)
        let copy = NSMutableAttributedString(attributedString: baseAttr)
        let kernKey = NSAttributedString.Key(rawValue: kCTKernAttributeName as String)
        let kernValue = NSNumber(value: Double(extraPerSpace))
        for loc in spaceLocations {
            copy.addAttribute(kernKey, value: kernValue, range: NSRange(location: loc, length: 1))
        }
        return CTLineCreateWithAttributedString(copy)
    }

    private static func cgColor(hex: String) -> CGColor {
        guard let rgb = AtharTheme.rgbComponents(hex: hex) else {
            return CGColor(srgbRed: 0.95, green: 0.94, blue: 0.91, alpha: 1.0)
        }
        return CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
    }
}

// MARK: - CoreText Line Canvas View (Zero .minimumScaleFactor, 120fps)

#if canImport(UIKit)
public final class MushafCTLineUIView: UIView {
    public var typesetLine: MushafTypesetLine? {
        didSet { setNeedsDisplay() }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func draw(_ rect: CGRect) {
        guard let line = typesetLine, let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.translateBy(x: 0, y: rect.height)
        ctx.scaleBy(x: 1.0, y: -1.0)

        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line.ctLine, &ascent, &descent, &leading))
        let xOffset = max(0, (rect.width - width) * 0.5)
        let baselineY = (rect.height - (ascent - descent)) * 0.5
        ctx.textPosition = CGPoint(x: xOffset, y: baselineY)
        CTLineDraw(line.ctLine, ctx)
        ctx.restoreGState()
    }
}

public struct MushafCTLineView: UIViewRepresentable {
    public let typesetLine: MushafTypesetLine

    public init(typesetLine: MushafTypesetLine) {
        self.typesetLine = typesetLine
    }

    public func makeUIView(context: Context) -> MushafCTLineUIView {
        let view = MushafCTLineUIView(frame: .zero)
        view.typesetLine = typesetLine
        return view
    }

    public func updateUIView(_ uiView: MushafCTLineUIView, context: Context) {
        uiView.typesetLine = typesetLine
    }
}
#endif
