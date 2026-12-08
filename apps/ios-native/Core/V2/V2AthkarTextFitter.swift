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

public struct V2AthkarTextFitCacheKey: Hashable, Sendable {
    public let thikrID: String
    public let widthBucket: Int
    public let heightBucket: Int
    public let isQuranic: Bool
    public let axScaleBucket: Int

    public init(
        thikrID: String,
        availableSize: CGSize,
        isQuranic: Bool,
        dynamicTypeSize: DynamicTypeSize = .large
    ) {
        self.thikrID = thikrID
        self.widthBucket = Int((max(120.0, availableSize.width) / 8.0).rounded()) * 8
        self.heightBucket = Int((max(80.0, availableSize.height) / 8.0).rounded()) * 8
        self.isQuranic = isQuranic
        self.axScaleBucket = Int((V2AthkarTextFitter.accessibilityScale(for: dynamicTypeSize) * 100.0).rounded())
    }
}

private final class V2AthkarFitMemoStore: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [V2AthkarTextFitCacheKey: V2AthkarTextFitResult] = [:]
    private var insertionOrder: [V2AthkarTextFitCacheKey] = []
    private let maxEntries: Int = 256

    func get(_ key: V2AthkarTextFitCacheKey) -> V2AthkarTextFitResult? {
        lock.lock()
        defer { lock.unlock() }
        return entries[key]
    }

    func set(_ value: V2AthkarTextFitResult, for key: V2AthkarTextFitCacheKey) {
        lock.lock()
        defer { lock.unlock() }
        if entries[key] == nil {
            insertionOrder.append(key)
            if insertionOrder.count > maxEntries, let evicted = insertionOrder.first {
                insertionOrder.removeFirst()
                entries.removeValue(forKey: evicted)
            }
        }
        entries[key] = value
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        entries.removeAll(keepingCapacity: false)
        insertionOrder.removeAll(keepingCapacity: false)
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return entries.count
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
    private static let cache = V2AthkarFitMemoStore()

    public static var cacheCount: Int { cache.count }

    public static func clearCache() { cache.clear() }

    public static func fitArea(
        for containerSize: CGSize,
        hasExpandedFooter: Bool,
        horizontalPadding: CGFloat = 24
    ) -> CGSize {
        let footerReserve: CGFloat = hasExpandedFooter ? 148 : 88
        return CGSize(
            width: max(140, containerSize.width - horizontalPadding * 2),
            height: max(120, containerSize.height - footerReserve)
        )
    }

    public static func cachedFit(
        thikrID: String,
        isQuranic: Bool,
        availableSize: CGSize,
        dynamicTypeSize: DynamicTypeSize = .large
    ) -> V2AthkarTextFitResult? {
        let key = V2AthkarTextFitCacheKey(
            thikrID: thikrID,
            availableSize: availableSize,
            isQuranic: isQuranic,
            dynamicTypeSize: dynamicTypeSize
        )
        return cache.get(key)
    }

    /// Memoized CoreText fit keyed by `(thikrID, widthBucket, heightBucket, isQuranic, axScale)`
    /// so 120fps swipe/counter frames never rerun synchronous binary-search layout on cache hits.
    public static func fitCached(
        thikrID: String,
        text: String,
        isQuranic: Bool,
        availableSize: CGSize,
        dynamicTypeSize: DynamicTypeSize = .large
    ) -> V2AthkarTextFitResult {
        let key = V2AthkarTextFitCacheKey(
            thikrID: thikrID,
            availableSize: availableSize,
            isQuranic: isQuranic,
            dynamicTypeSize: dynamicTypeSize
        )
        if let hit = cache.get(key) { return hit }
        let bucketSize = CGSize(width: CGFloat(key.widthBucket), height: CGFloat(key.heightBucket))
        let computed = fit(text: text, isQuranic: isQuranic, availableSize: bucketSize, dynamicTypeSize: dynamicTypeSize)
        cache.set(computed, for: key)
        return computed
    }

    /// Pre-warms adjacent `index +/- 1` Athkar font fits off the critical swipe frame.
    public static func prefetchAdjacent(
        items: [V2AthkarItem],
        around index: Int,
        containerSize: CGSize,
        dynamicTypeSize: DynamicTypeSize = .large,
        showTranslation: Bool = false,
        showTransliteration: Bool = false
    ) {
        guard containerSize.width > 0, containerSize.height > 0 else { return }
        let targets: [(id: String, text: String, isQuranic: Bool, area: CGSize)] = [index - 1, index + 1].compactMap { idx in
            guard items.indices.contains(idx) else { return nil }
            let item = items[idx]
            let isQuranic = V2AthkarQuranFormatter.containsQuranicBlock(item.textAr)
            let expanded = (showTranslation && !item.translationEn.isEmpty)
                || (showTransliteration && !item.transliteration.isEmpty)
            let area = fitArea(for: containerSize, hasExpandedFooter: expanded)
            guard cachedFit(thikrID: item.id, isQuranic: isQuranic, availableSize: area, dynamicTypeSize: dynamicTypeSize) == nil else {
                return nil
            }
            return (item.id, item.textAr, isQuranic, area)
        }
        guard !targets.isEmpty else { return }
        Task.detached(priority: .utility) {
            for target in targets {
                _ = fitCached(
                    thikrID: target.id,
                    text: target.text,
                    isQuranic: target.isQuranic,
                    availableSize: target.area,
                    dynamicTypeSize: dynamicTypeSize
                )
            }
        }
    }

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
