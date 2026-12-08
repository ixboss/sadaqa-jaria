// ============================================================================
// V2AthkarTextFitter.swift — Wave 2.6B CoreText Dynamic Type-Fitting Engine
// & 20pt Edge-Exclusion Tap Zone Policy for Full-Bleed Athkar Reader.
// Pure nonisolated helpers (Swift 5/6 actor-isolation safe, zero UIKit lock-in).
// ============================================================================

import CoreGraphics
import CoreText
import Foundation
import SwiftUI

// MARK: - CoreText Dynamic Type-Fitting Engine

public struct V2AthkarTextFitResult: Equatable, Sendable {
    public let fontSize: CGFloat
    public let lineSpacing: CGFloat
    public let measuredHeight: CGFloat
    public let requiresVerticalScroll: Bool

    public init(fontSize: CGFloat, lineSpacing: CGFloat, measuredHeight: CGFloat, requiresVerticalScroll: Bool) {
        self.fontSize = fontSize
        self.lineSpacing = lineSpacing
        self.measuredHeight = measuredHeight
        self.requiresVerticalScroll = requiresVerticalScroll
    }
}

public enum V2AthkarTextFitter {
    /// Strict legibility floor (22pt) so ~95% of Athkar fit without scrolling
    /// and only genuine long-tail / AX items fall back to vertical scroll.
    public static let minFontSize: CGFloat = 22.0
    public static let maxRegularFontSize: CGFloat = 34.0
    public static let maxQuranicFontSize: CGFloat = 30.0
    /// Vertical headroom for Arabic tashkeel ascenders/descenders.
    private static let tashkeelVerticalBuffer: CGFloat = 10.0

    public static func snapHalfPoint(_ value: CGFloat) -> CGFloat {
        (value * 2.0).rounded() / 2.0
    }

    public static func lineSpacing(for fontSize: CGFloat, isQuranic: Bool) -> CGFloat {
        isQuranic ? max(10.0, (fontSize * 0.44).rounded()) : max(8.0, (fontSize * 0.34).rounded())
    }

    public static func accessibilityScale(for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        switch dynamicTypeSize {
        case .accessibility1: return 1.12
        case .accessibility2: return 1.22
        case .accessibility3: return 1.32
        case .accessibility4: return 1.44
        case .accessibility5: return 1.56
        default: return 1.0
        }
    }

    /// Binary-searches Arabic font size via CoreText `CTFramesetterSuggestFrameSizeWithConstraints`
    /// down to the 22pt legibility floor (scaled for AX accessibility sizes).
    public static func fit(
        text: String,
        isQuranic: Bool,
        availableSize: CGSize,
        dynamicTypeSize: DynamicTypeSize = .large
    ) -> V2AthkarTextFitResult {
        let floorSize = max(minFontSize, snapHalfPoint(minFontSize * accessibilityScale(for: dynamicTypeSize)))
        let ceilingSize = max(floorSize, isQuranic ? maxQuranicFontSize : maxRegularFontSize)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty, availableSize.width > 0, availableSize.height > 0 else {
            let spacing = lineSpacing(for: floorSize, isQuranic: isQuranic)
            return V2AthkarTextFitResult(fontSize: floorSize, lineSpacing: spacing, measuredHeight: 0, requiresVerticalScroll: false)
        }

        let safeWidth = max(120.0, availableSize.width)
        let safeHeight = max(80.0, availableSize.height)
        let measureText = isQuranic ? V2AthkarQuranFormatter.formattedPlainText(trimmed) : trimmed

        // Check floor first: if text overflows even at the legibility floor, enable graceful vertical scroll.
        let floorSpacing = lineSpacing(for: floorSize, isQuranic: isQuranic)
        let floorHeight = measureHeight(
            text: measureText,
            fontSize: floorSize,
            lineSpacing: floorSpacing,
            isQuranic: isQuranic,
            maxWidth: safeWidth
        )
        if floorHeight > safeHeight {
            return V2AthkarTextFitResult(
                fontSize: floorSize,
                lineSpacing: floorSpacing,
                measuredHeight: floorHeight,
                requiresVerticalScroll: true
            )
        }

        // Fast-path check at ceiling so short Athkar avoid redundant CoreText passes.
        let ceilingSpacing = lineSpacing(for: ceilingSize, isQuranic: isQuranic)
        let ceilingHeight = measureHeight(
            text: measureText,
            fontSize: ceilingSize,
            lineSpacing: ceilingSpacing,
            isQuranic: isQuranic,
            maxWidth: safeWidth
        )
        if ceilingHeight <= safeHeight {
            return V2AthkarTextFitResult(
                fontSize: ceilingSize,
                lineSpacing: ceilingSpacing,
                measuredHeight: ceilingHeight,
                requiresVerticalScroll: false
            )
        }

        // Binary search in 0.5pt increments between floorSize and ceilingSize.
        var low = floorSize
        var high = ceilingSize
        var bestSize = floorSize
        var bestSpacing = floorSpacing
        var bestHeight = floorHeight

        for _ in 0..<8 {
            let mid = snapHalfPoint((low + high) * 0.5)
            if mid <= low || mid >= high { break }
            let spacing = lineSpacing(for: mid, isQuranic: isQuranic)
            let height = measureHeight(
                text: measureText,
                fontSize: mid,
                lineSpacing: spacing,
                isQuranic: isQuranic,
                maxWidth: safeWidth
            )
            if height <= safeHeight {
                bestSize = mid
                bestSpacing = spacing
                bestHeight = height
                low = mid
            } else {
                high = mid
            }
        }

        return V2AthkarTextFitResult(
            fontSize: bestSize,
            lineSpacing: bestSpacing,
            measuredHeight: bestHeight,
            requiresVerticalScroll: false
        )
    }

    public static func measureHeight(
        text: String,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        isQuranic: Bool,
        maxWidth: CGFloat
    ) -> CGFloat {
        let font = makeCTFont(size: fontSize, isQuranic: isQuranic)
        var alignment: CTTextAlignment = .center
        var spacingValue = lineSpacing
        var writingDirection: CTWritingDirection = .rightToLeft

        let paragraphStyle: CTParagraphStyle = withUnsafePointer(to: &alignment) { alignPtr in
            withUnsafePointer(to: &spacingValue) { spacingPtr in
                withUnsafePointer(to: &writingDirection) { dirPtr in
                    let settings: [CTParagraphStyleSetting] = [
                        CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: alignPtr),
                        CTParagraphStyleSetting(spec: .lineSpacingAdjustment, valueSize: MemoryLayout<CGFloat>.size, value: spacingPtr),
                        CTParagraphStyleSetting(spec: .baseWritingDirection, valueSize: MemoryLayout<CTWritingDirection>.size, value: dirPtr)
                    ]
                    return CTParagraphStyleCreate(settings, settings.count)
                }
            }
        }

        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraphStyle
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let constraints = CGSize(width: max(1.0, maxWidth), height: .greatestFiniteMagnitude)
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRange(location: 0, length: 0),
            nil,
            constraints,
            nil
        )
        return ceil(suggested.height) + tashkeelVerticalBuffer
    }

    private static func makeCTFont(size: CGFloat, isQuranic: Bool) -> CTFont {
        if isQuranic {
            V2MushafTypography.ensureUthmaniFontRegistered()
            return CTFontCreateWithName(V2MushafTypography.uthmaniPostScriptName as CFString, size, nil)
        }
        if let arabicUI = CTFontCreateUIFontForLanguage(.system, size, "ar" as CFString) {
            return arabicUI
        }
        return CTFontCreateWithName("GeezaPro" as CFString, size, nil)
    }
}

// MARK: - 20pt Edge-Exclusion Tap Zone Policy

public enum V2AthkarTapZonePolicy {
    /// Leading & trailing horizontal edge gutter excluded from tap-to-count
    /// so iOS system back-swipe works cleanly in both Arabic RTL and English LTR.
    public static let horizontalEdgeExclusion: CGFloat = 20.0

    public static func isCountTapAllowed(locationX: CGFloat, containerWidth: CGFloat) -> Bool {
        guard containerWidth > horizontalEdgeExclusion * 2 else { return true }
        return locationX >= horizontalEdgeExclusion && locationX <= (containerWidth - horizontalEdgeExclusion)
    }
}
