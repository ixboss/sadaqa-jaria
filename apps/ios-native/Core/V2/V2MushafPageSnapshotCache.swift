// ============================================================================
// V2MushafPageSnapshotCache.swift — Wave 2.6A Off-Main-Thread QPC1 Page
// Snapshot LRU Cache for 120fps `.pageCurl` ("ورقي") Transitions:
// - Renders QPC1 CoreText Mushaf pages off the main thread into a bounded LRU
//   UIImage cache (default 5 pages = current +/- 2) at exact device scale/rect.
// - Pure CoreGraphics + CoreText drawing matching V2MushafPageCanvas geometry.
// - Automatically clears all cached bitmaps on UIApplication memory warning.
// ============================================================================

import CoreGraphics
import CoreText
import Foundation
#if canImport(UIKit)
import UIKit
#endif

public struct V2MushafSnapshotSpec: Equatable, Hashable, Sendable {
    public let widthPt: Int
    public let heightPt: Int
    public let scale: CGFloat
    public let canvasHex: String
    public let surfaceHex: String
    public let inkHex: String
    public let rosetteHex: String
    public let goldHex: String
    public let secondaryInkHex: String
    public let borderHex: String
    public let useArabicIndicDigits: Bool
    public let isHifzMode: Bool
    public let revealedHifzAyahs: Set<UInt32>
    public var size: CGSize { CGSize(width: CGFloat(widthPt), height: CGFloat(heightPt)) }

    public init(size: CGSize, scale: CGFloat, palette: AtharTheme.Palette, useArabicIndicDigits: Bool, isHifzMode: Bool = false, revealedHifzAyahs: Set<UInt32> = []) {
        self.widthPt = max(120, Int(size.width.rounded()))
        self.heightPt = max(200, Int(size.height.rounded()))
        self.scale = min(max(scale, 1.0), 4.0)
        self.canvasHex = palette.canvasHex; self.surfaceHex = palette.surfaceHex
        self.inkHex = palette.mushafInkHex; self.rosetteHex = palette.mushafRosetteHex
        self.goldHex = palette.goldAccentHex; self.secondaryInkHex = palette.secondaryInkHex
        self.borderHex = palette.borderHex; self.useArabicIndicDigits = useArabicIndicDigits
        self.isHifzMode = isHifzMode; self.revealedHifzAyahs = revealedHifzAyahs
    }
}

public struct V2MushafSnapshotKey: Hashable, Sendable {
    public let page: Int
    public let spec: V2MushafSnapshotSpec
    public init(page: Int, spec: V2MushafSnapshotSpec) { self.page = V2QPC1FontCache.clampedPage(page); self.spec = spec }
}

#if canImport(UIKit)
public final class V2MushafPageSnapshotCache: @unchecked Sendable {
    public static let defaultCapacity: Int = 5 // current +/- 2 pages
    public static let defaultPrefetchRadius: Int = 2

    public let maxCapacity: Int
    public let prefetchRadius: Int

    private let notificationCenter: NotificationCenter
    private let lock = NSLock()
    private let renderQueue = DispatchQueue(label: "app.sadaqa.v2.mushaf.snapshot", qos: .userInitiated)
    private var memoryWarningObserver: NSObjectProtocol?
    private var entries: [V2MushafSnapshotKey: UIImage] = [:]
    private var recencyOrder: [V2MushafSnapshotKey] = []
    private var evictionCounter: Int = 0
    private var prefetchGeneration: UInt64 = 0

    public init(maxCapacity: Int = defaultCapacity, prefetchRadius: Int = defaultPrefetchRadius, notificationCenter: NotificationCenter = .default) {
        self.maxCapacity = max(1, maxCapacity)
        self.prefetchRadius = max(0, prefetchRadius)
        self.notificationCenter = notificationCenter
        self.memoryWarningObserver = notificationCenter.addObserver(forName: V2QPC1FontCache.memoryWarningNotificationName, object: nil, queue: nil) { [weak self] _ in
            self?.clear()
        }
    }

    deinit {
        if let observer = memoryWarningObserver { notificationCenter.removeObserver(observer) }
    }

    public var cachedCount: Int { lock.withLock { entries.count } }
    public var evictionCount: Int { lock.withLock { evictionCounter } }
    public var cachedPagesLRUOrder: [Int] { lock.withLock { recencyOrder.map(\.page) } }

    public func clear() {
        lock.withLock {
            prefetchGeneration &+= 1
            entries.removeAll(keepingCapacity: false)
            recencyOrder.removeAll(keepingCapacity: false)
        }
    }

    public func hasCachedSnapshot(for page: Int, spec: V2MushafSnapshotSpec) -> Bool {
        let key = V2MushafSnapshotKey(page: page, spec: spec)
        return lock.withLock { entries[key] != nil }
    }

    /// Priority order for curl responsiveness: current page first, then immediate +/-1, then +/-2.
    public static func priorityPrefetchPages(around page: Int, radius: Int = defaultPrefetchRadius) -> [Int] {
        let center = V2QPC1FontCache.clampedPage(page)
        let r = max(0, radius)
        var ordered: [Int] = [center]
        ordered.reserveCapacity(r * 2 + 1)
        if r > 0 {
            for step in 1...r {
                let next = center + step
                let prev = center - step
                if next <= V2QPC1FontCache.maxPage { ordered.append(next) }
                if prev >= V2QPC1FontCache.minPage { ordered.append(prev) }
            }
        }
        return ordered
    }

    public func cachedImage(for key: V2MushafSnapshotKey) -> UIImage? {
        lock.withLock {
            guard let img = entries[key] else { return nil }
            touchKeyLocked(key)
            return img
        }
    }

    public func store(_ image: UIImage, for key: V2MushafSnapshotKey) {
        lock.withLock {
            entries[key] = image
            touchKeyLocked(key)
            while recencyOrder.count > maxCapacity {
                let oldest = recencyOrder.removeFirst()
                entries.removeValue(forKey: oldest)
                evictionCounter += 1
            }
        }
    }

    public func snapshot(for pageData: V2MushafPageData, spec: V2MushafSnapshotSpec, fontCache: V2QPC1FontCache) -> UIImage? {
        let key = V2MushafSnapshotKey(page: pageData.pageNumber, spec: spec)
        if let hit = cachedImage(for: key) { return hit }
        guard let rendered = Self.renderImage(pageData: pageData, spec: spec, fontCache: fontCache) else { return nil }
        store(rendered, for: key)
        return rendered
    }

    public func prefetch(pages: [V2MushafPageData], spec: V2MushafSnapshotSpec, fontCache: V2QPC1FontCache) {
        let gen = nextPrefetchGeneration()
        renderQueue.async { [weak self] in
            guard let self else { return }
            for pageData in pages {
                guard self.isCurrentGeneration(gen) else { return }
                let key = V2MushafSnapshotKey(page: pageData.pageNumber, spec: spec)
                if self.cachedImage(for: key) != nil { continue }
                if let img = Self.renderImage(pageData: pageData, spec: spec, fontCache: fontCache) { self.store(img, for: key) }
            }
        }
    }

    /// Off-main-thread prefetch pipeline: loads missing page data, warms QPC1 fonts & CoreText
    /// typesetter cache, and rasterizes opaque RGBX snapshots for `page +/- prefetchRadius`.
    public func prefetchAround(
        page: Int,
        preloadedPages: [Int: V2MushafPageData],
        spec: V2MushafSnapshotSpec,
        fontCache: V2QPC1FontCache,
        pageLoader: @escaping @Sendable (Int) -> V2MushafPageData,
        onPageLoaded: (@Sendable (V2MushafPageData) -> Void)? = nil,
        onComplete: (@Sendable () -> Void)? = nil
    ) {
        let gen = nextPrefetchGeneration()
        let orderedPages = Self.priorityPrefetchPages(around: page, radius: prefetchRadius)
        renderQueue.async { [weak self] in
            defer { onComplete?() }
            guard let self else { return }
            for p in orderedPages {
                guard self.isCurrentGeneration(gen) else { return }
                let key = V2MushafSnapshotKey(page: p, spec: spec)
                let data: V2MushafPageData
                if let existing = preloadedPages[p] {
                    data = existing
                } else {
                    let loaded = pageLoader(p)
                    onPageLoaded?(loaded)
                    data = loaded
                }
                if self.cachedImage(for: key) != nil { continue }
                guard self.isCurrentGeneration(gen) else { return }
                if let img = Self.renderImage(pageData: data, spec: spec, fontCache: fontCache) {
                    self.store(img, for: key)
                }
            }
        }
    }

    private func nextPrefetchGeneration() -> UInt64 {
        lock.withLock {
            prefetchGeneration &+= 1
            return prefetchGeneration
        }
    }

    private func isCurrentGeneration(_ gen: UInt64) -> Bool {
        lock.withLock { prefetchGeneration == gen }
    }

    private func touchKeyLocked(_ key: V2MushafSnapshotKey) {
        if let idx = recencyOrder.firstIndex(of: key) { recencyOrder.remove(at: idx) }
        recencyOrder.append(key)
    }

    // MARK: - Thread-Safe Off-Main-Thread CoreGraphics + CoreText Page Renderer

    public static func renderImage(pageData: V2MushafPageData, spec: V2MushafSnapshotSpec, fontCache: V2QPC1FontCache) -> UIImage? {
        let size = spec.size
        let pixelW = max(1, Int((size.width * spec.scale).rounded()))
        let pixelH = max(1, Int((size.height * spec.scale).rounded()))
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let ctx = CGContext(data: nil, width: pixelW, height: pixelH, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo.rawValue) else { return nil }

        ctx.scaleBy(x: spec.scale, y: spec.scale)
        ctx.setFillColor(cgColor(hex: spec.canvasHex))
        ctx.fill(CGRect(origin: .zero, size: size))

        let isCeremonial = V2MushafLayoutMetrics.isCeremonialPage(pageData.pageNumber)
        let headerH: CGFloat = 24, footerH: CGFloat = 26, outerPad: CGFloat = 4
        let hMargin = V2MushafLayoutMetrics.horizontalSafeMargin(forWidth: size.width)
        let usableH = max(240, size.height - headerH - footerH - (outerPad * 2) - 8)
        let fittedFont = V2MushafPageCanvas.fullBleedFontSize(containerSize: size, isCeremonial: isCeremonial)
        let resolvedFont = fontCache.font(forPage: pageData.pageNumber, size: fittedFont)
        let lineH = V2MushafPageCanvas.standardSlotHeight(forContainerHeight: size.height), stdWidth = max(160, size.width - (hMargin * 2))
        let cerNonBlank = pageData.lines.filter { $0.kind != .blank }
        let cerLines = cerNonBlank.isEmpty ? pageData.lines : cerNonBlank
        let cerRowH = min(max(usableH / CGFloat(max(cerLines.count + 2, 10)), 34), 48)
        let cerWidth = max(160, size.width - (hMargin * 2) - 32)
        let typeset = MushafTypesetter.shared.typesetPage(
            pageData, targetWidth: isCeremonial ? cerWidth : stdWidth, slotHeight: isCeremonial ? cerRowH : lineH,
            inkHex: spec.inkHex, rosetteHex: spec.rosetteHex, resolvedQPCFont: resolvedFont
        )

        let surahTitle = pageData.surahNameAr.isEmpty ? V2MushafCatalog.surah(forPage: pageData.pageNumber).nameAr : pageData.surahNameAr
        let headerRect = CGRect(x: hMargin, y: size.height - outerPad - headerH, width: size.width - hMargin * 2, height: headerH)
        drawText(surahTitle, in: headerRect, fontSize: 12, bold: true, color: cgColor(hex: spec.goldHex), align: .right, ctx: ctx)
        drawText(DigitFormatter.format("الجزء \(pageData.juz)", useArabicIndic: spec.useArabicIndicDigits), in: headerRect, fontSize: 11, bold: true, color: cgColor(hex: spec.secondaryInkHex), align: .left, ctx: ctx)

        let bodyTop = outerPad + headerH + 4
        if isCeremonial {
            let blockH = CGFloat(cerLines.count) * cerRowH + CGFloat(max(0, cerLines.count - 1)) * 4 + 40
            let plateTop = bodyTop + max(0, (usableH - blockH) * 0.5)
            let plateRect = CGRect(x: hMargin, y: size.height - plateTop - blockH, width: size.width - hMargin * 2, height: blockH)
            drawRect(plateRect, radius: 20, fill: nil, stroke: cgColor(hex: spec.rosetteHex, alpha: 0.68), lineWidth: 1.0, ctx: ctx)
            drawRect(plateRect.insetBy(dx: 5, dy: 5), radius: 15, fill: nil, stroke: cgColor(hex: spec.rosetteHex, alpha: 0.35), lineWidth: 0.75, ctx: ctx)
            for (idx, line) in cerLines.enumerated() {
                let rect = CGRect(x: hMargin + 16, y: size.height - (plateTop + 20 + CGFloat(idx) * (cerRowH + 4)) - cerRowH, width: cerWidth, height: cerRowH)
                drawLine(line, in: rect, typeset: typeset, spec: spec, fallbackSurah: surahTitle, ctx: ctx)
            }
        } else {
            for (idx, line) in pageData.lines.enumerated() {
                let rect = CGRect(x: hMargin, y: size.height - (bodyTop + CGFloat(idx) * lineH) - lineH, width: stdWidth, height: lineH)
                drawLine(line, in: rect, typeset: typeset, spec: spec, fallbackSurah: surahTitle, ctx: ctx)
            }
        }

        let footerRect = CGRect(x: hMargin, y: outerPad, width: size.width - hMargin * 2, height: footerH)
        drawText(DigitFormatter.format("الحزب \(pageData.hizb)", useArabicIndic: spec.useArabicIndicDigits), in: footerRect, fontSize: 11, bold: false, color: cgColor(hex: spec.secondaryInkHex), align: .right, ctx: ctx)
        let pillRect = CGRect(x: footerRect.minX, y: footerRect.midY - 10, width: 44, height: 20)
        drawRect(pillRect, radius: 10, fill: cgColor(hex: spec.surfaceHex), stroke: cgColor(hex: spec.goldHex, alpha: 0.35), lineWidth: 1.0, ctx: ctx)
        drawText(DigitFormatter.format("\(pageData.pageNumber)", useArabicIndic: spec.useArabicIndicDigits), in: pillRect, fontSize: 11, bold: true, color: cgColor(hex: spec.goldHex), align: .center, ctx: ctx)

        guard let cgImage = ctx.makeImage() else { return nil }
        return UIImage(cgImage: cgImage, scale: spec.scale, orientation: .up)
    }

    private enum TextAlign { case left, center, right }

    private static func drawLine(_ line: V2MushafLine, in rect: CGRect, typeset: MushafTypesetPage, spec: V2MushafSnapshotSpec, fallbackSurah: String, ctx: CGContext) {
        switch line.kind {
        case .blank: return
        case .surahHeader:
            let bannerH = V2MushafPageCanvas.surahBannerHeight(forSlotHeight: rect.height)
            let topInset = V2MushafPageCanvas.surahBannerTopInset(forSlotHeight: rect.height, lineNumber: line.lineNumber)
            let banner = CGRect(x: rect.minX, y: rect.maxY - topInset - bannerH, width: rect.width, height: bannerH)
            let radius = min(11.0, bannerH * 0.34)
            let innerInset: CGFloat = bannerH < 26 ? 2.0 : 2.5
            let titleFontSize = min(14.5, max(10.5, bannerH * 0.45))
            drawRect(banner, radius: radius, fill: cgColor(hex: spec.surfaceHex), stroke: cgColor(hex: spec.goldHex, alpha: 0.55), lineWidth: 1.2, ctx: ctx)
            drawRect(banner.insetBy(dx: innerInset, dy: innerInset), radius: max(2.0, radius - innerInset), fill: nil, stroke: cgColor(hex: spec.goldHex, alpha: 0.24), lineWidth: 0.7, ctx: ctx)
            drawText(line.surahTitleAr ?? fallbackSurah, in: banner, fontSize: titleFontSize, bold: true, color: cgColor(hex: spec.goldHex), align: .center, ctx: ctx)
        case .bismillah:
            let text = line.textQPCHafs.isEmpty ? "بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ" : line.textQPCHafs
            drawText(text, in: rect, fontSize: min(max(typeset.uniformFontSize * 0.96, 15), 25), bold: false, color: cgColor(hex: spec.inkHex), align: .center, ctx: ctx)
        case .ayahLine:
            if spec.isHifzMode, let firstAyah = line.ayahNumbers.first, !spec.revealedHifzAyahs.contains(firstAyah) {
                drawRect(rect.insetBy(dx: 0, dy: 2), radius: 8, fill: cgColor(hex: spec.surfaceHex, alpha: 0.92), stroke: cgColor(hex: spec.borderHex), lineWidth: 1.0, ctx: ctx)
                return
            }
            if let layoutLine = typeset.lines[line.lineNumber] { drawCTLine(layoutLine.ctLine, in: rect, align: .center, ctx: ctx) }
        }
    }

    private static func drawCTLine(_ ctLine: CTLine, in rect: CGRect, align: TextAlign, ctx: CGContext) {
        ctx.saveGState()
        ctx.textMatrix = .identity
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(ctLine, &ascent, &descent, &leading))
        let x: CGFloat = align == .left ? rect.minX : (align == .right ? max(rect.minX, rect.maxX - width) : rect.minX + max(0, (rect.width - width) * 0.5))
        let vBounds = MushafTypesetter.verticalBoundsInSlot(slotHeight: rect.height, ascent: ascent, descent: descent)
        ctx.textPosition = CGPoint(x: x, y: rect.minY + vBounds.baselineFromBottom)
        CTLineDraw(ctLine, ctx)
        ctx.restoreGState()
    }

    private static func drawText(_ text: String, in rect: CGRect, fontSize: CGFloat, bold: Bool, color: CGColor, align: TextAlign, ctx: CGContext) {
        let font = UIFont.systemFont(ofSize: fontSize, weight: bold ? .semibold : .regular) as CTFont
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): font,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): color
        ]
        drawCTLine(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs)), in: rect, align: align, ctx: ctx)
    }

    private static func drawRect(_ rect: CGRect, radius: CGFloat, fill: CGColor?, stroke: CGColor?, lineWidth: CGFloat, ctx: CGContext) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.saveGState()
        if let fill { ctx.setFillColor(fill); ctx.addPath(path); ctx.fillPath() }
        if let stroke { ctx.setStrokeColor(stroke); ctx.setLineWidth(lineWidth); ctx.addPath(path); ctx.strokePath() }
        ctx.restoreGState()
    }

    private static func cgColor(hex: String, alpha: CGFloat = 1.0) -> CGColor {
        guard let rgb = AtharTheme.rgbComponents(hex: hex) else { return CGColor(srgbRed: 0.95, green: 0.94, blue: 0.91, alpha: alpha) }
        return CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: alpha)
    }
}
#endif
