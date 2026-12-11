// ============================================================================
// V2MushafTypesetter.swift — CoreText 15-Line QPC1 / Uthmani Mushaf Typesetter
// & 120fps pure SwiftUI `MushafCTLineCanvasView` CoreText renderer.
// - Primary path (QPC1): uses page-specific `V2QPC1ResolvedFont` (`CGFont` ->
//   `CTFontCreateWithGraphicsFont`) + `code_v1` line glyphs with explicit RTL
//   writing direction (`CTWritingDirection.rightToLeft`) and ONE uniform
//   per-page font size fitted edge-to-edge with zero clipping.
// - Fallback path (Unicode): uniform-page `UthmanicHafs1Ver18` + `GeezaPro`
//   rosettes when `code_v1` or page QPC1 font is unavailable (e.g. MockCoreAPI).
// ============================================================================

import CoreGraphics
import CoreText
import Foundation
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

public struct MushafLineVerticalBounds: Equatable, Sendable {
    public let baselineFromBottom: CGFloat
    public let minYInSlot: CGFloat
    public let maxYInSlot: CGFloat
    public let ascent: CGFloat
    public let descent: CGFloat
}

public struct MushafAyahVisualSpan: Equatable, Sendable {
    public let ayahNumber: Int
    /// Physical left edge (LTR X coordinate in `0...targetWidth`, matching `CTLine` + `xOffset` and UIKit touch X).
    public let minX: CGFloat
    /// Physical right edge (LTR X coordinate in `0...targetWidth`, matching `CTLine` + `xOffset` and UIKit touch X).
    public let maxX: CGFloat

    public init(ayahNumber: Int, minX: CGFloat, maxX: CGFloat) {
        self.ayahNumber = ayahNumber
        self.minX = minX
        self.maxX = maxX
    }

    public var width: CGFloat { max(0, maxX - minX) }
    public var midX: CGFloat { (minX + maxX) * 0.5 }
}

public struct MushafLineHighlight: Equatable, Sendable {
    public let ayahNumber: Int
    public let minX: CGFloat
    public let maxX: CGFloat
    public let hex: String
    public let alpha: CGFloat

    public init(ayahNumber: Int, minX: CGFloat, maxX: CGFloat, hex: String, alpha: CGFloat) {
        self.ayahNumber = ayahNumber
        self.minX = minX
        self.maxX = maxX
        self.hex = hex
        self.alpha = alpha
    }
}

public struct MushafTypesetLine: @unchecked Sendable {
    public let lineNumber: Int
    public let ctLine: CTLine
    public let naturalWidth: CGFloat
    public let renderedWidth: CGFloat
    public let xOffset: CGFloat
    public let fillRatio: CGFloat
    public let isJustified: Bool
    public let isCentered: Bool
    public let isQPC1Glyphs: Bool
    public let fontSize: CGFloat
    public let ascent: CGFloat
    public let descent: CGFloat
    public let plainText: String
    /// Exact per-ayah horizontal visual spans in physical LTR `CGContext` coordinates (`0...targetWidth`).
    public let ayahSpans: [MushafAyahVisualSpan]

    public init(
        lineNumber: Int, ctLine: CTLine, naturalWidth: CGFloat, renderedWidth: CGFloat,
        xOffset: CGFloat = 0, fillRatio: CGFloat, isJustified: Bool, isCentered: Bool,
        isQPC1Glyphs: Bool = false, fontSize: CGFloat, ascent: CGFloat = 0, descent: CGFloat = 0,
        plainText: String, ayahSpans: [MushafAyahVisualSpan] = []
    ) {
        self.lineNumber = lineNumber; self.ctLine = ctLine
        self.naturalWidth = naturalWidth; self.renderedWidth = renderedWidth
        self.xOffset = xOffset; self.fillRatio = fillRatio; self.isJustified = isJustified
        self.isCentered = isCentered; self.isQPC1Glyphs = isQPC1Glyphs
        self.fontSize = fontSize; self.ascent = ascent; self.descent = descent
        self.plainText = plainText; self.ayahSpans = ayahSpans
    }
}

public final class MushafTypesetPage: NSObject, @unchecked Sendable {
    public let pageNumber: Int
    public let uniformFontSize: CGFloat
    public let targetWidth: CGFloat
    public let slotHeight: CGFloat
    public let isCeremonial: Bool
    public let usesQPC1Glyphs: Bool
    public let lines: [Int: MushafTypesetLine]

    public init(
        pageNumber: Int, uniformFontSize: CGFloat, targetWidth: CGFloat, slotHeight: CGFloat,
        isCeremonial: Bool, usesQPC1Glyphs: Bool = false, lines: [Int: MushafTypesetLine]
    ) {
        self.pageNumber = pageNumber; self.uniformFontSize = uniformFontSize
        self.targetWidth = targetWidth; self.slotHeight = slotHeight
        self.isCeremonial = isCeremonial; self.usesQPC1Glyphs = usesQPC1Glyphs; self.lines = lines
    }
}

/// CoreText uniform-page 15-line Mushaf typesetter.
/// Probes all body lines on a page and computes ONE uniform CTFont size per page
/// (snapped to 0.5pt, clamped by both widest-line width and vertical `slotHeight * 0.62`
/// so harakat never clip). Renders QPC1 `code_v1` lines natively with their per-page
/// KFGQPC glyph font and explicit RTL direction, keeping zero synthetic U+0640 kashida.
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

    /// Optically centers a `CTLine` inside its 1/15th row slot using actual typographic `ascent` and `descent`
    /// so descenders stay strictly inside `[0, slotHeight]` and never bleed into a Surah banner below.
    public static func verticalBoundsInSlot(slotHeight: CGFloat, ascent: CGFloat, descent: CGFloat) -> MushafLineVerticalBounds {
        let safeSlot = max(0, slotHeight), safeAsc = max(0, ascent), safeDesc = max(0, descent)
        let centered = (safeSlot - (safeAsc - safeDesc)) * 0.5
        let baseline = (safeAsc + safeDesc <= safeSlot)
            ? min(max(centered, safeDesc), safeSlot - safeAsc)
            : min(safeSlot, max(safeDesc, centered))
        let baselineFromTop = safeSlot - baseline
        return MushafLineVerticalBounds(
            baselineFromBottom: baseline,
            minYInSlot: baselineFromTop - safeAsc,
            maxYInSlot: baselineFromTop + safeDesc,
            ascent: safeAsc,
            descent: safeDesc
        )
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

        if !useQPCGlyphs {
            V2MushafTypography.ensureUthmaniFontRegistered()
        }

        let maxVerticalSize = min(
            max(Self.snapHalfPoint(safeSlot * Self.verticalHeightFactor), Self.minFontSize),
            Self.maxFontSize
        )
        let bodyLines = pageData.lines.filter { $0.kind == .ayahLine }
        let preparedTexts: [(line: V2MushafLine, text: String, isQPC: Bool, ayahUTF16Ranges: [(ayahNumber: Int, range: Range<Int>)])] = bodyLines.map { line in
            if useQPCGlyphs && !line.codeV1Glyphs.isEmpty {
                let codeLen = (line.codeV1Glyphs as NSString).length
                let ranges: [(ayahNumber: Int, range: Range<Int>)] = line.ayahRanges.compactMap { r in
                    let lo = max(0, min(codeLen, r.codeV1UTF16Range.lowerBound))
                    let hi = max(lo, min(codeLen, r.codeV1UTF16Range.upperBound))
                    guard hi > lo else { return nil }
                    return (r.ayahNumber, lo..<hi)
                }
                return (line, line.codeV1Glyphs, true, ranges)
            }
            return Self.prepareUnicodeLine(line)
        }

        let inkCG = Self.cgColor(hex: inkHex)
        let rosetteCG = Self.cgColor(hex: rosetteHex)

        // Pass 1: Probe all body lines at maxVerticalSize for widest line AND tallest typographic ascent+descent.
        var maxNaturalAtProbe: CGFloat = 0
        var maxTypoHeightAtProbe: CGFloat = 0
        for entry in preparedTexts {
            let attr = Self.makeAttributedString(
                text: entry.text, fontSize: maxVerticalSize, inkColor: inkCG,
                rosetteColor: rosetteCG, resolvedQPCFont: entry.isQPC ? resolvedQPCFont : nil
            )
            let ct = CTLineCreateWithAttributedString(attr)
            var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
            let w = CGFloat(CTLineGetTypographicBounds(ct, &asc, &desc, &lead))
            if w > maxNaturalAtProbe { maxNaturalAtProbe = w }
            let typoH = max(0, asc) + max(0, desc)
            if typoH > maxTypoHeightAtProbe { maxTypoHeightAtProbe = typoH }
        }

        // Compute ONE uniform font size for the entire page fitting both horizontal width and vertical slot.
        let widthScale = (maxNaturalAtProbe > safeWidth && maxNaturalAtProbe > 0) ? (safeWidth / maxNaturalAtProbe) : 1.0
        let heightScale = (maxTypoHeightAtProbe > safeSlot && maxTypoHeightAtProbe > 0) ? (safeSlot / maxTypoHeightAtProbe) : 1.0
        let combinedScale = min(widthScale, heightScale)
        var uniformSize = maxVerticalSize
        if combinedScale < 1.0 {
            uniformSize = min(max(Self.snapHalfPoint(maxVerticalSize * combinedScale), Self.minFontSize), maxVerticalSize)
        }

        // Verify zero horizontal AND vertical typographic overflow across ALL body lines at uniformSize.
        var guardIterations = 0
        while uniformSize > Self.minFontSize && guardIterations < 24 {
            guardIterations += 1
            var overflows = false
            for entry in preparedTexts {
                let attr = Self.makeAttributedString(
                    text: entry.text, fontSize: uniformSize, inkColor: inkCG,
                    rosetteColor: rosetteCG, resolvedQPCFont: entry.isQPC ? resolvedQPCFont : nil
                )
                let ct = CTLineCreateWithAttributedString(attr)
                var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
                let w = CGFloat(CTLineGetTypographicBounds(ct, &asc, &desc, &lead))
                if w > safeWidth + 0.5 || (max(0, asc) + max(0, desc)) > safeSlot + 0.01 {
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
                resolvedQPCFont: entry.isQPC ? resolvedQPCFont : nil
            )
            let baseLine = CTLineCreateWithAttributedString(attr)
            let naturalWidth = CGFloat(CTLineGetTypographicBounds(baseLine, nil, nil, nil))
            let fillRatio = safeWidth > 0 ? (naturalWidth / safeWidth) : 1.0
            let shouldCenter = isCeremonial || fillRatio < Self.shortLineFillThreshold

            var finalLine: CTLine = baseLine
            var renderedWidth: CGFloat = naturalWidth
            var isJustified = false

            // QPC1 per-page glyphs are already pre-justified by KFGQPC to exact Medina column width;
            // only apply CoreText space justification on Unicode fallback lines.
            if !entry.isQPC && !shouldCenter && naturalWidth < safeWidth - 0.5 {
                if let justified = CTLineCreateJustifiedLine(baseLine, 1.0, Double(safeWidth)) {
                    let jWidth = CGFloat(CTLineGetTypographicBounds(justified, nil, nil, nil))
                    if jWidth <= safeWidth + 0.5 && jWidth >= naturalWidth {
                        finalLine = justified
                        renderedWidth = jWidth
                        isJustified = true
                    }
                }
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

            var finalAsc: CGFloat = 0, finalDesc: CGFloat = 0, finalLead: CGFloat = 0
            _ = CTLineGetTypographicBounds(finalLine, &finalAsc, &finalDesc, &finalLead)
            let xOffset = max(0, (safeWidth - renderedWidth) * 0.5)
            let ayahSpans = Self.computeAyahVisualSpans(
                ctLine: finalLine,
                renderedWidth: renderedWidth,
                xOffset: xOffset,
                ayahUTF16Ranges: entry.ayahUTF16Ranges,
                fallbackAyahNumbers: entry.line.ayahNumbers
            )
            typesetLines[entry.line.lineNumber] = MushafTypesetLine(
                lineNumber: entry.line.lineNumber, ctLine: finalLine,
                naturalWidth: naturalWidth, renderedWidth: renderedWidth, xOffset: xOffset,
                fillRatio: fillRatio, isJustified: isJustified,
                isCentered: entry.isQPC ? shouldCenter : !isJustified,
                isQPC1Glyphs: entry.isQPC, fontSize: uniformSize,
                ascent: max(0, finalAsc), descent: max(0, finalDesc),
                plainText: entry.text, ayahSpans: ayahSpans
            )
        }

        let result = MushafTypesetPage(
            pageNumber: pageData.pageNumber,
            uniformFontSize: uniformSize,
            targetWidth: safeWidth,
            slotHeight: safeSlot,
            isCeremonial: isCeremonial,
            usesQPC1Glyphs: useQPCGlyphs,
            lines: typesetLines
        )
        cache.setObject(result, forKey: cacheKey)
        return result
    }

    /// Counts `.notdef` (glyph ID 0) glyphs produced when shaping `text` with `ctFont`.
    /// Useful for QPC1 font <-> `code_v1` parity regression tests.
    public static func countMissingGlyphs(in text: String, ctFont: CTFont) -> Int {
        let filtered = text.unicodeScalars.filter { !$0.properties.isWhitespace }
        guard !filtered.isEmpty else { return 0 }
        let utf16 = Array(String(String.UnicodeScalarView(filtered)).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: utf16.count)
        _ = CTFontGetGlyphsForCharacters(ctFont, utf16, &glyphs, utf16.count)
        return glyphs.filter { $0 == 0 }.count
    }

    private static func makeAttributedString(
        text: String,
        fontSize: CGFloat,
        inkColor: CGColor,
        rosetteColor: CGColor,
        resolvedQPCFont: V2QPC1ResolvedFont?
    ) -> NSMutableAttributedString {
        let baseCTFont: CTFont
        if let resolvedQPCFont {
            baseCTFont = resolvedQPCFont.ctFont(atSize: fontSize)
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

        // Apply AAT GeezaPro gold rosettes strictly to \u{06DD}<arabic-indic-digits> clusters on Unicode fallback.
        if resolvedQPCFont == nil {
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

    private static func prepareUnicodeLine(
        _ line: V2MushafLine
    ) -> (line: V2MushafLine, text: String, isQPC: Bool, ayahUTF16Ranges: [(ayahNumber: Int, range: Range<Int>)]) {
        guard !line.ayahRanges.isEmpty, !line.textQPCHafs.isEmpty else {
            return (line, V2MushafTypography.formatOrnamentalLine(line.textQPCHafs), false, [])
        }
        let nsRaw = line.textQPCHafs as NSString
        let rawLen = nsRaw.length
        var formattedParts: [String] = []
        var ranges: [(ayahNumber: Int, range: Range<Int>)] = []
        var cursor = 0
        for r in line.ayahRanges {
            let lo = max(0, min(rawLen, r.textUTF16Range.lowerBound))
            let hi = max(lo, min(rawLen, r.textUTF16Range.upperBound))
            guard hi > lo else { continue }
            let rawSlice = nsRaw.substring(with: NSRange(location: lo, length: hi - lo))
            let formattedSlice = V2MushafTypography.formatOrnamentalLine(rawSlice)
            let sliceLen = (formattedSlice as NSString).length
            guard sliceLen > 0 else { continue }
            if !formattedParts.isEmpty {
                cursor += 1
            }
            let start = cursor
            cursor += sliceLen
            formattedParts.append(formattedSlice)
            ranges.append((r.ayahNumber, start..<cursor))
        }
        guard !formattedParts.isEmpty else {
            return (line, V2MushafTypography.formatOrnamentalLine(line.textQPCHafs), false, [])
        }
        return (line, formattedParts.joined(separator: " "), false, ranges)
    }

    /// Computes exact per-ayah horizontal visual spans `[MushafAyahVisualSpan]` directly from
    /// the final `CTLine` glyph runs and `CTLineGetOffsetForStringIndex`, shifted by `xOffset`
    /// into physical LTR `0...targetWidth` coordinates with zero overlap or adjacent-ayah bleed.
    private static func computeAyahVisualSpans(
        ctLine: CTLine,
        renderedWidth: CGFloat,
        xOffset: CGFloat,
        ayahUTF16Ranges: [(ayahNumber: Int, range: Range<Int>)],
        fallbackAyahNumbers: [UInt32]
    ) -> [MushafAyahVisualSpan] {
        let safeRendered = max(0, renderedWidth)
        if ayahUTF16Ranges.count == 1 {
            return [MushafAyahVisualSpan(
                ayahNumber: ayahUTF16Ranges[0].ayahNumber,
                minX: xOffset,
                maxX: xOffset + safeRendered
            )]
        }
        if ayahUTF16Ranges.isEmpty {
            guard !fallbackAyahNumbers.isEmpty else { return [] }
            if fallbackAyahNumbers.count == 1 {
                return [MushafAyahVisualSpan(
                    ayahNumber: Int(fallbackAyahNumbers[0]),
                    minX: xOffset,
                    maxX: xOffset + safeRendered
                )]
            }
            let count = fallbackAyahNumbers.count
            let slice = safeRendered / CGFloat(count)
            return fallbackAyahNumbers.enumerated().map { idx, num in
                let maxX = xOffset + safeRendered - (CGFloat(idx) * slice)
                let minX = max(xOffset, maxX - slice)
                return MushafAyahVisualSpan(ayahNumber: Int(num), minX: minX, maxX: maxX)
            }
        }

        // Pre-extract glyph string indices, origins, and advances across all CTRuns on the final CTLine.
        let runs = (CTLineGetGlyphRuns(ctLine) as? [CTRun]) ?? []
        var runData: [(indices: [CFIndex], positions: [CGPoint], advances: [CGSize])] = []
        runData.reserveCapacity(runs.count)
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            var indices = [CFIndex](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            var advances = [CGSize](repeating: .zero, count: count)
            let full = CFRange(location: 0, length: count)
            CTRunGetStringIndices(run, full, &indices)
            CTRunGetPositions(run, full, &positions)
            CTRunGetAdvances(run, full, &advances)
            runData.append((indices, positions, advances))
        }

        var spans: [MushafAyahVisualSpan] = []
        spans.reserveCapacity(ayahUTF16Ranges.count)
        for entry in ayahUTF16Ranges {
            let lo = entry.range.lowerBound
            let hi = entry.range.upperBound
            let xStart = CGFloat(CTLineGetOffsetForStringIndex(ctLine, lo, nil))
            let xEnd = CGFloat(CTLineGetOffsetForStringIndex(ctLine, hi, nil))
            var rawMin = min(xStart, xEnd)
            var rawMax = max(xStart, xEnd)

            // Tightly clamp to actual CTRun glyph bounds for this UTF-16 range (exact on pure RTL
            // QPC1 runs and immune to AN/RTL bidi caret-affinity jumps on Unicode fallback rosettes).
            var glyphMin = CGFloat.greatestFiniteMagnitude
            var glyphMax = -CGFloat.greatestFiniteMagnitude
            var foundGlyph = false
            for rd in runData {
                for g in 0..<rd.indices.count {
                    let sIdx = rd.indices[g]
                    if sIdx >= lo && sIdx < hi {
                        let gx0 = rd.positions[g].x
                        let gx1 = gx0 + max(0, rd.advances[g].width)
                        if gx0 < glyphMin { glyphMin = gx0 }
                        if gx1 > glyphMax { glyphMax = gx1 }
                        foundGlyph = true
                    }
                }
            }
            if foundGlyph && glyphMax >= glyphMin {
                rawMin = glyphMin
                rawMax = glyphMax
            }

            let clampedMin = max(0, min(safeRendered, rawMin))
            let clampedMax = max(clampedMin, min(safeRendered, rawMax))
            spans.append(MushafAyahVisualSpan(
                ayahNumber: entry.ayahNumber,
                minX: xOffset + clampedMin,
                maxX: xOffset + clampedMax
            ))
        }

        // Enforce strict non-overlap in RTL visual order (earlier ayah on RIGHT, later ayah on LEFT).
        if spans.count >= 2 {
            for idx in 1..<spans.count {
                let prev = spans[idx - 1]
                let cur = spans[idx]
                if cur.maxX > prev.minX {
                    let mid = (prev.minX + cur.maxX) * 0.5
                    spans[idx - 1] = MushafAyahVisualSpan(
                        ayahNumber: prev.ayahNumber,
                        minX: min(prev.maxX, max(prev.minX, mid)),
                        maxX: prev.maxX
                    )
                    spans[idx] = MushafAyahVisualSpan(
                        ayahNumber: cur.ayahNumber,
                        minX: cur.minX,
                        maxX: max(cur.minX, min(cur.maxX, mid))
                    )
                }
            }
        }
        return spans
    }

    public static func cgColor(hex: String, alpha: CGFloat = 1.0) -> CGColor {
        guard let rgb = AtharTheme.rgbComponents(hex: hex) else {
            return CGColor(srgbRed: 0.95, green: 0.94, blue: 0.91, alpha: alpha)
        }
        return CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: alpha)
    }
}

// MARK: - Pure SwiftUI CoreText Line Canvas View (Zero UIKit wrapper, Metal layerEffect-safe)

public struct MushafCTLineCanvasView: View {
    /// Vertical overdraw bleed (pt) above & below the 1/15th row slot so tall diacritics and
    /// descenders (e.g. Page 76 Line 14) render unclipped while layout stays strictly `slotHeight`.
    public static let verticalOverflowBleed: CGFloat = 12.0

    public let typesetLine: MushafTypesetLine
    public let highlights: [MushafLineHighlight]

    public init(typesetLine: MushafTypesetLine, highlights: [MushafLineHighlight] = []) {
        self.typesetLine = typesetLine
        self.highlights = highlights
    }

    public var body: some View {
        let bleed = Self.verticalOverflowBleed
        Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { context, size in
            guard size.width > 0, size.height > bleed * 2 else { return }
            let slotSize = CGSize(width: size.width, height: size.height - (bleed * 2))
            context.withCGContext { ctx in
                Self.draw(
                    typesetLine: typesetLine,
                    in: ctx,
                    slotSize: slotSize,
                    verticalBleed: bleed,
                    highlights: highlights
                )
            }
        }
        .padding(.vertical, -bleed)
        .allowsHitTesting(false)
    }

    /// Draws optional per-ayah rounded highlight rects and `typesetLine.ctLine` into the exact
    /// same `CGContext` coordinate space (flipped internally for CoreText) so RTL layoutDirection,
    /// justification, and short-line centering can never flip or desync highlights from glyphs.
    nonisolated public static func draw(
        typesetLine line: MushafTypesetLine,
        in ctx: CGContext,
        slotSize: CGSize,
        verticalBleed: CGFloat = 0,
        highlights: [MushafLineHighlight] = []
    ) {
        let canvasHeight = slotSize.height + (verticalBleed * 2)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.translateBy(x: 0, y: canvasHeight)
        ctx.scaleBy(x: 1.0, y: -1.0)
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line.ctLine, &ascent, &descent, &leading))
        let xOffset = max(0, (slotSize.width - width) * 0.5)
        let vBounds = MushafTypesetter.verticalBoundsInSlot(slotHeight: slotSize.height, ascent: ascent, descent: descent)

        if !highlights.isEmpty, slotSize.height > 2 {
            let deltaX = xOffset - line.xOffset
            let rectY = verticalBleed + 1.0
            let rectH = max(0, slotSize.height - 2.0)
            for highlight in highlights {
                let xMin = max(0, highlight.minX + deltaX)
                let xMax = min(slotSize.width, highlight.maxX + deltaX)
                let rectW = xMax - xMin
                guard rectW > 0.5 else { continue }
                let cornerRadius = min(6.0, min(rectW, rectH) * 0.5)
                let rect = CGRect(x: xMin, y: rectY, width: rectW, height: rectH)
                let path = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
                ctx.setFillColor(MushafTypesetter.cgColor(hex: highlight.hex, alpha: highlight.alpha))
                ctx.addPath(path)
                ctx.fillPath()
            }
        }

        ctx.textPosition = CGPoint(x: xOffset, y: verticalBleed + vBounds.baselineFromBottom)
        CTLineDraw(line.ctLine, ctx)
        ctx.restoreGState()
    }
}

public typealias MushafCTLineView = MushafCTLineCanvasView

#if canImport(UIKit)
public final class MushafCTLineUIView: UIView {
    public var typesetLine: MushafTypesetLine? {
        didSet {
            if let old = oldValue, let current = typesetLine,
               old.ctLine === current.ctLine,
               old.lineNumber == current.lineNumber,
               old.fontSize == current.fontSize {
                return
            }
            setNeedsDisplay()
        }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear; isOpaque = false; clipsToBounds = false; contentMode = .redraw
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func draw(_ rect: CGRect) {
        guard let line = typesetLine, let ctx = UIGraphicsGetCurrentContext() else { return }
        MushafCTLineCanvasView.draw(typesetLine: line, in: ctx, slotSize: rect.size, verticalBleed: 0)
    }
}
#endif
