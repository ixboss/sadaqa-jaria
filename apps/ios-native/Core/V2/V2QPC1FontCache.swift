// ============================================================================
// V2QPC1FontCache.swift — Lazy 604-page QPC1 CoreText font cache.
// - Loads page fonts lazily from Bundle.main QPC1Fonts/ via
//   CGDataProvider(url:) -> CGFont(provider) -> CTFontCreateWithGraphicsFont
//   with ZERO global font-manager registration so LRU eviction reclaims RAM.
// - Thread-safe strict LRU capacity (default 6 pages) + background
//   (.userInitiated) +/-2 prefetch window clamped to 1...604.
// - Automatically evicts all cached fonts on UIApplication memory warning.
// ============================================================================

import CoreGraphics
import CoreText
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Result of resolving a Mushaf page font for a given page number and point size.
public struct V2QPC1ResolvedFont: @unchecked Sendable {
    public let page: Int
    public let size: CGFloat
    public let ctFont: CTFont
    /// Backing `CGFont` when loaded from a per-page QPC1 `.ttf` file (nil for fallback).
    public let cgFont: CGFont?
    /// `true` when backed by a page-specific QPC1 `.ttf` file loaded via CGDataProvider -> CGFont.
    /// `false` when using the graceful Uthmani / Arabic system fallback font.
    public let isQPC1GlyphFont: Bool

    public init(page: Int, size: CGFloat, ctFont: CTFont, cgFont: CGFont? = nil, isQPC1GlyphFont: Bool) {
        self.page = page
        self.size = size
        self.ctFont = ctFont
        self.cgFont = cgFont
        self.isQPC1GlyphFont = isQPC1GlyphFont
    }

    public var swiftUIFont: Font {
        Font(ctFont)
    }

    /// Creates a `CTFont` at `newSize` preserving the exact unregistered `CGFont` backing.
    public func ctFont(atSize newSize: CGFloat) -> CTFont {
        let clamped = max(10, newSize)
        if abs(clamped - size) <= 0.01 { return ctFont }
        if let cgFont {
            return CTFontCreateWithGraphicsFont(cgFont, clamped, nil, nil)
        }
        return CTFontCreateCopyWithAttributes(ctFont, clamped, nil, nil)
    }
}

/// Thread-safe, strict-LRU CoreText font cache for 604-page QPC1 Mushaf rendering.
public final class V2QPC1FontCache: @unchecked Sendable {
    public typealias FontURLResolver = @Sendable (Int) -> URL?

    public static let minPage: Int = 1
    public static let maxPage: Int = 604
    public static let defaultCapacity: Int = 6
    public static let defaultPrefetchRadius: Int = 2
    public static let qpc1FontsFolderName: String = "QPC1Fonts"
    /// Raw name of `UIApplication.didReceiveMemoryWarningNotification`; avoids touching the
    /// `@MainActor` UIApplication static from this nonisolated cache (and from sync XCTest methods).
    public static let memoryWarningNotificationName = Notification.Name("UIApplicationDidReceiveMemoryWarningNotification")

    private struct CacheEntry {
        let cgFont: CGFont?
        let isQPC1: Bool
        var cachedSize: CGFloat
        var ctFont: CTFont
    }

    public let maxCapacity: Int
    public let prefetchRadius: Int

    private let urlResolver: FontURLResolver
    private let notificationCenter: NotificationCenter
    private let lock = NSLock()
    private let prefetchQueue = DispatchQueue(label: "app.sadaqa.v2.qpc1.prefetch", qos: .userInitiated)
    private var memoryWarningObserver: NSObjectProtocol?

    /// Stored page entries keyed by clamped page number (1...604).
    private var entries: [Int: CacheEntry] = [:]
    /// Strict recency list: index 0 is least-recently used (next to evict),
    /// last index is most-recently used.
    private var recencyOrder: [Int] = []
    /// Cumulative eviction counter for diagnostics & contract verification.
    private var evictionCounter: Int = 0

    public init(
        maxCapacity: Int = V2QPC1FontCache.defaultCapacity,
        prefetchRadius: Int = V2QPC1FontCache.defaultPrefetchRadius,
        notificationCenter: NotificationCenter = .default,
        urlResolver: @escaping FontURLResolver = V2QPC1FontCache.defaultBundleFontURL(forPage:)
    ) {
        self.maxCapacity = max(1, maxCapacity)
        self.prefetchRadius = max(0, prefetchRadius)
        self.notificationCenter = notificationCenter
        self.urlResolver = urlResolver

        #if canImport(UIKit)
        self.memoryWarningObserver = notificationCenter.addObserver(
            forName: V2QPC1FontCache.memoryWarningNotificationName,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.clear()
        }
        #endif
    }

    deinit {
        if let observer = memoryWarningObserver {
            notificationCenter.removeObserver(observer)
        }
    }

    // MARK: - Deterministic Page Clamping & Prefetch Window

    public static func clampedPage(_ page: Int) -> Int {
        min(max(page, minPage), maxPage)
    }

    /// Returns the deterministic sorted +/-radius prefetch window clamped to 1...604.
    public static func prefetchWindow(around page: Int, radius: Int = defaultPrefetchRadius) -> [Int] {
        let center = clampedPage(page)
        let r = max(0, radius)
        let lower = max(minPage, center - r)
        let upper = min(maxPage, center + r)
        return Array(lower...upper)
    }

    // MARK: - Default Bundle Font URL Resolver (Zero Network)

    /// Single-label resolver; matches `FontURLResolver` (`(Int) -> URL?`) for use as a function reference.
    /// (A defaulted `bundle:` parameter would change the unapplied name to `defaultBundleFontURL(forPage:bundle:)`.)
    public static func defaultBundleFontURL(forPage page: Int) -> URL? {
        defaultBundleFontURL(forPage: page, bundle: .main)
    }

    public static func defaultBundleFontURL(forPage page: Int, bundle: Bundle) -> URL? {
        let p = clampedPage(page)
        let padded = String(format: "%03d", p)
        let candidates: [(name: String, ext: String)] = [
            ("p\(p)", "ttf"),
            ("QCF_P\(padded)", "ttf"),
            ("QPC1_P\(padded)", "ttf")
        ]
        let subdirs: [String?] = [
            qpc1FontsFolderName,
            "Resources/\(qpc1FontsFolderName)",
            "Resources/fonts/qpc1",
            "fonts/qpc1",
            "Resources/fonts",
            "fonts",
            nil
        ]
        for subdir in subdirs {
            for candidate in candidates {
                if let url = bundle.url(forResource: candidate.name, withExtension: candidate.ext, subdirectory: subdir) {
                    return url
                }
            }
        }
        return nil
    }

    // MARK: - Public Cache API

    /// Lazily resolves and caches the CoreText font for `page` at `size`.
    /// Updates LRU recency and evicts the least-recently-used page if capacity is exceeded.
    public func font(forPage page: Int, size: CGFloat = 24) -> V2QPC1ResolvedFont {
        let clamped = Self.clampedPage(page)
        let targetSize = max(10, size)

        return lock.withLock {
            if var existing = entries[clamped] {
                if abs(existing.cachedSize - targetSize) > 0.25 {
                    let resized: CTFont
                    if let cgFont = existing.cgFont {
                        resized = CTFontCreateWithGraphicsFont(cgFont, targetSize, nil, nil)
                    } else {
                        resized = Self.makeFallbackCTFont(size: targetSize)
                    }
                    existing.cachedSize = targetSize
                    existing.ctFont = resized
                    entries[clamped] = existing
                }
                touchUnlocked(clamped)
                return V2QPC1ResolvedFont(
                    page: clamped,
                    size: targetSize,
                    ctFont: existing.ctFont,
                    cgFont: existing.cgFont,
                    isQPC1GlyphFont: existing.isQPC1
                )
            }

            let loaded = loadEntry(forPage: clamped, size: targetSize)
            entries[clamped] = loaded
            touchUnlocked(clamped)
            evictIfNeededUnlocked()

            return V2QPC1ResolvedFont(
                page: clamped,
                size: targetSize,
                ctFont: loaded.ctFont,
                cgFont: loaded.cgFont,
                isQPC1GlyphFont: loaded.isQPC1
            )
        }
    }

    /// Synchronously prefetches the +/-`prefetchRadius` window around `page`, keeping `page`
    /// as the most-recently-used entry so it is never evicted before its neighbors.
    @discardableResult
    public func prefetch(around page: Int, size: CGFloat = 24) -> [Int] {
        let center = Self.clampedPage(page)
        let window = Self.prefetchWindow(around: center, radius: prefetchRadius)
        for neighbor in window where neighbor != center {
            _ = font(forPage: neighbor, size: size)
        }
        _ = font(forPage: center, size: size)
        return window
    }

    /// Asynchronously prefetches `page +/- prefetchRadius` on a `.userInitiated` background queue
    /// so main-thread 120fps paging never blocks on disk I/O.
    public func prefetchAsync(around page: Int, size: CGFloat = 24) {
        let center = Self.clampedPage(page)
        prefetchQueue.async { [weak self] in
            _ = self?.prefetch(around: center, size: size)
        }
    }

    /// Returns cached page numbers ordered from least-recently-used (first) to most-recently-used (last).
    public var cachedPagesLRUOrder: [Int] {
        lock.withLock { recencyOrder }
    }

    public var cachedCount: Int {
        lock.withLock { entries.count }
    }

    public var evictionCount: Int {
        lock.withLock { evictionCounter }
    }

    public func isPageCached(_ page: Int) -> Bool {
        let clamped = Self.clampedPage(page)
        return lock.withLock { entries[clamped] != nil }
    }

    public func clear() {
        lock.withLock {
            entries.removeAll()
            recencyOrder.removeAll()
        }
    }

    // MARK: - Private CoreText Loader & LRU Maintenance

    private func loadEntry(forPage page: Int, size: CGFloat) -> CacheEntry {
        if let url = urlResolver(page),
           let provider = CGDataProvider(url: url as CFURL),
           let cgFont = CGFont(provider) {
            let ctFont = CTFontCreateWithGraphicsFont(cgFont, size, nil, nil)
            return CacheEntry(cgFont: cgFont, isQPC1: true, cachedSize: size, ctFont: ctFont)
        }
        let fallback = Self.makeFallbackCTFont(size: size)
        return CacheEntry(cgFont: nil, isQPC1: false, cachedSize: size, ctFont: fallback)
    }

    private static func makeFallbackCTFont(size: CGFloat) -> CTFont {
        let preferredNames = ["KFGQPCHAFSUthmanicScript-Regula", "KFGQPCUthmanicScriptHAFS", "UthmanicHafs1Ver18", "GeezaPro"]
        for name in preferredNames {
            let candidate = CTFontCreateWithName(name as CFString, size, nil)
            let postScript = CTFontCopyPostScriptName(candidate) as String
            if postScript.localizedCaseInsensitiveContains(name)
                || postScript.localizedCaseInsensitiveContains("Uthman")
                || postScript.localizedCaseInsensitiveContains("Geeza") {
                return candidate
            }
        }
        if let arabicUI = CTFontCreateUIFontForLanguage(.system, size, "ar" as CFString) {
            return arabicUI
        }
        return CTFontCreateWithName("HelveticaNeue" as CFString, size, nil)
    }

    private func touchUnlocked(_ page: Int) {
        if let idx = recencyOrder.firstIndex(of: page) {
            recencyOrder.remove(at: idx)
        }
        recencyOrder.append(page)
    }

    private func evictIfNeededUnlocked() {
        while recencyOrder.count > maxCapacity {
            let victim = recencyOrder.removeFirst()
            entries.removeValue(forKey: victim)
            evictionCounter += 1
        }
    }
}
