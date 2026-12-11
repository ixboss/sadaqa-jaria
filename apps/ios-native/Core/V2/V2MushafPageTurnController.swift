// ============================================================================
// V2MushafPageTurnController.swift — 120fps UIPageViewController Mushaf Pager
// supporting 3 persisted turn modes:
//   1. Horizontal Slide (.scroll, RTL: left-to-right swipe advances N -> N+1)
//   2. Book Page Curl (.pageCurl, RTL inverted + opaque theme-matched backface)
//   3. Fast Fade (~120ms opacity cross-dissolve, auto-selected on Reduce Motion)
// ============================================================================

import Foundation
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Persisted 3-Mode Page Turn Contract

public enum V2MushafPageTurnMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case horizontalSlide = "horizontal_slide"
    case pageCurl = "page_curl"
    case fastFade = "fast_fade"

    public static let storageKey = "sadaqa.v2.mushaf.pageTurnMode"
    public static let fastFadeDuration: TimeInterval = 0.12
    public static let darkCurlBackfaceHex = "#131A15"
    public static let lightCurlBackfaceHex = AtharTheme.Hex.lightSurface

    public var id: String { rawValue }

    public var titleAr: String {
        switch self {
        case .horizontalSlide: return "تمرير أفقي"
        case .pageCurl: return "تقليب ورقي"
        case .fastFade: return "تلاشي سريع"
        }
    }

    public var titleEn: String {
        switch self {
        case .horizontalSlide: return "Horizontal Slide"
        case .pageCurl: return "Book Page Curl"
        case .fastFade: return "Fast Fade"
        }
    }

    public var subtitleAr: String {
        switch self {
        case .horizontalSlide: return "انزلاق سلس 120Hz من اليمين لليسار"
        case .pageCurl: return "طيّ صفحات المصحف بظهر داكن مريح"
        case .fastFade: return "انتقال هادئ بدون حركة جانبية (120ms)"
        }
    }

    public var subtitleEn: String {
        switch self {
        case .horizontalSlide: return "Smooth 120Hz RTL horizontal slide"
        case .pageCurl: return "Realistic curl with dark #131A15 backface"
        case .fastFade: return "120ms opacity dissolve, zero lateral shift"
        }
    }

    public var systemImage: String {
        switch self {
        case .horizontalSlide: return "arrow.left.and.right.square"
        case .pageCurl: return "book.pages.fill"
        case .fastFade: return "sparkles.rectangle.stack"
        }
    }

    /// Reduce Motion ALWAYS maps to Fast Fade (~120ms opacity cross-dissolve, zero lateral shift).
    public static func effectiveMode(preferred: V2MushafPageTurnMode, isReduceMotionEnabled: Bool) -> V2MushafPageTurnMode {
        isReduceMotionEnabled ? .fastFade : preferred
    }

    public static func effectiveModeForSystem(preferred: V2MushafPageTurnMode) -> V2MushafPageTurnMode {
        #if canImport(UIKit)
        return effectiveMode(preferred: preferred, isReduceMotionEnabled: UIAccessibility.isReduceMotionEnabled)
        #else
        return preferred
        #endif
    }

    public static func loadPersisted(defaults: UserDefaults = .standard) -> V2MushafPageTurnMode {
        defaults.string(forKey: storageKey).flatMap(V2MushafPageTurnMode.init(rawValue:)) ?? .horizontalSlide
    }

    public static func savePersisted(_ mode: V2MushafPageTurnMode, defaults: UserDefaults = .standard) {
        defaults.set(mode.rawValue, forKey: storageKey)
    }

    /// RTL Mushaf: left neighbor (`viewControllerBefore`) is NEXT page (N + 1); L->R swipe advances N -> N+1.
    public static func rtlBeforePage(from page: Int, minPage: Int = V2QPC1FontCache.minPage, maxPage: Int = V2QPC1FontCache.maxPage) -> Int? {
        let clamped = min(max(page, minPage), maxPage)
        return clamped < maxPage ? clamped + 1 : nil
    }

    /// RTL Mushaf: right neighbor (`viewControllerAfter`) is PREVIOUS page (N - 1); R->L swipe retreats N -> N-1.
    public static func rtlAfterPage(from page: Int, minPage: Int = V2QPC1FontCache.minPage, maxPage: Int = V2QPC1FontCache.maxPage) -> Int? {
        let clamped = min(max(page, minPage), maxPage)
        return clamped > minPage ? clamped - 1 : nil
    }

    /// Explicit dark curl backface tint (`#131A15`) prevents white flashes at night.
    public static func curlBackfaceHex(isDarkMode: Bool) -> String { isDarkMode ? darkCurlBackfaceHex : lightCurlBackfaceHex }

    /// Theme-aware opaque curl backface hex matching each Mushaf reading theme.
    public static func curlBackfaceHex(for palette: AtharTheme.Palette) -> String {
        if palette.canvasHex.caseInsensitiveCompare(AtharTheme.Hex.sepiaCanvas) == .orderedSame
            || palette.canvasHex.caseInsensitiveCompare(AtharTheme.Hex.oledCanvas) == .orderedSame {
            return palette.surfaceHex
        }
        return curlBackfaceHex(isDarkMode: !palette.isLightPaper)
    }
}

// MARK: - UIKit 120fps UIPageViewController Wrapper (.scroll & .pageCurl)

#if canImport(UIKit)
public struct V2MushafUIKitPagerRepresentable: UIViewControllerRepresentable {
    @ObservedObject var viewModel: V2MushafViewModel
    let mode: V2MushafPageTurnMode
    let palette: AtharTheme.Palette
    let useArabicIndicDigits: Bool
    let onToggleCleanMode: () -> Void
    let onSelectAyah: (V2MushafAyah) -> Void
    let onLongPressSpine: () -> Void

    public func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    public func makeUIViewController(context: Context) -> UIPageViewController {
        let style: UIPageViewController.TransitionStyle = (mode == .pageCurl) ? .pageCurl : .scroll
        let options: [UIPageViewController.OptionsKey: Any]? = (mode == .pageCurl)
            ? [.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)]
            : nil
        let pvc = UIPageViewController(transitionStyle: style, navigationOrientation: .horizontal, options: options)
        pvc.dataSource = context.coordinator
        pvc.delegate = context.coordinator
        pvc.isDoubleSided = (mode == .pageCurl)
        pvc.view.semanticContentAttribute = .forceLeftToRight
        let canvasColor = Self.opaqueUIColor(hex: palette.canvasHex)
        pvc.view.backgroundColor = canvasColor
        pvc.view.isOpaque = true
        pvc.view.layer.isOpaque = true
        pvc.view.layer.backgroundColor = canvasColor.cgColor
        pvc.view.clipsToBounds = true
        if mode == .pageCurl {
            // Disable UIKit's default edge-tap curl recognizer to prevent conflicts with SwiftUI
            // single-tap Clean Mode and rapid back-and-forth pan curls.
            for recognizer in pvc.gestureRecognizers where recognizer is UITapGestureRecognizer {
                recognizer.isEnabled = false
            }
        }
        context.coordinator.show(page: viewModel.currentPage, animated: false, in: pvc)
        return pvc
    }

    public func updateUIViewController(_ pvc: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        let canvasColor = Self.opaqueUIColor(hex: palette.canvasHex)
        pvc.view.backgroundColor = canvasColor
        pvc.view.isOpaque = true
        pvc.view.layer.isOpaque = true
        pvc.view.layer.backgroundColor = canvasColor.cgColor
        context.coordinator.handleSwiftUIUpdate(in: pvc)
    }

    static func opaqueUIColor(hex: String) -> UIColor {
        guard let rgb = AtharTheme.rgbComponents(hex: hex) else {
            return UIColor(red: 0.047, green: 0.094, blue: 0.075, alpha: 1.0)
        }
        return UIColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1.0)
    }

    @MainActor
    public final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        private struct RenderSignature: Equatable {
            let paletteHex: String
            let readingMode: V2MushafReadingMode
            let isHifzMode: Bool
            let revealedHifzAyahs: Set<UInt32>
            let useArabicIndicDigits: Bool
        }

        var parent: V2MushafUIKitPagerRepresentable
        private(set) var displayedPage: Int = 0
        private(set) var isUserTransitionActive: Bool = false
        private(set) var isProgrammaticTransitionActive: Bool = false
        private(set) var pendingContentRefresh: Bool = false
        private(set) var setViewControllersCallCount: Int = 0
        private var slots: [Int: V2MushafPageHostController] = [:]
        private var activeTransitionControllers: Set<ObjectIdentifier> = []
        private var lastPrefetchedSpecSize: CGSize = .zero
        let snapshotCache = V2MushafPageSnapshotCache()
        private var lastSignature: RenderSignature

        var isTransitionActive: Bool { isUserTransitionActive || isProgrammaticTransitionActive }

        init(parent: V2MushafUIKitPagerRepresentable) {
            self.parent = parent
            self.lastSignature = Self.signature(for: parent)
        }

        private static func signature(for parent: V2MushafUIKitPagerRepresentable) -> RenderSignature {
            RenderSignature(
                paletteHex: parent.palette.canvasHex, readingMode: parent.viewModel.readingMode,
                isHifzMode: parent.viewModel.isHifzMode, revealedHifzAyahs: parent.viewModel.revealedHifzAyahs,
                useArabicIndicDigits: parent.useArabicIndicDigits
            )
        }

        var curlBackfaceUIColor: UIColor {
            V2MushafUIKitPagerRepresentable.opaqueUIColor(hex: V2MushafPageTurnMode.curlBackfaceHex(for: parent.palette))
        }

        var canvasUIColor: UIColor { V2MushafUIKitPagerRepresentable.opaqueUIColor(hex: parent.palette.canvasHex) }

        private func makeRootView(for page: Int, pageData overrideData: V2MushafPageData? = nil) -> AnyView {
            let inWindow = abs(page - parent.viewModel.currentPage) <= parent.viewModel.fontCache.prefetchRadius
            let canvas = V2MushafPageCanvas(
                viewModel: parent.viewModel, pageData: overrideData ?? parent.viewModel.pageData(for: page),
                palette: parent.palette, useArabicIndicDigits: parent.useArabicIndicDigits,
                isActiveOrPrefetchWindow: inWindow,
                onToggleCleanMode: { [weak self] in self?.parent.onToggleCleanMode() },
                onSelectAyah: { [weak self] ayah in self?.parent.onSelectAyah(ayah) },
                onLongPressSpine: { [weak self] in self?.parent.onLongPressSpine() }
            )
            return AnyView(canvas.environment(\.layoutDirection, .rightToLeft))
        }

        func slot(for page: Int, excludingActiveIn pvc: UIPageViewController? = nil) -> V2MushafPageHostController {
            let clamped = V2QPC1FontCache.clampedPage(page)
            if let cached = slots[clamped] {
                let busy = activeTransitionControllers.contains(ObjectIdentifier(cached))
                    && !(pvc?.viewControllers?.contains(cached) ?? false)
                if !busy { cached.updateBackgroundColor(canvasUIColor); return cached }
            }
            let staleKeys = slots.keys.filter { key in
                guard abs(key - displayedPage) > 3, let vc = slots[key] else { return false }
                return !activeTransitionControllers.contains(ObjectIdentifier(vc))
            }
            for key in staleKeys { slots.removeValue(forKey: key) }
            let vc = V2MushafPageHostController(pageNumber: clamped, rootView: makeRootView(for: clamped), backgroundColor: canvasUIColor)
            slots[clamped] = vc
            return vc
        }

        private var usesCurlSnapshots: Bool { parent.mode == .pageCurl && parent.viewModel.readingMode == .qpc15Line }

        private func snapshotSpec(for pvc: UIPageViewController) -> V2MushafSnapshotSpec? {
            let size = pvc.view.bounds.size
            guard size.width >= 120, size.height >= 200 else { return nil }
            let scale = pvc.view.window?.screen.scale ?? pvc.traitCollection.displayScale
            return V2MushafSnapshotSpec(
                size: size, scale: scale > 0 ? scale : 2.0, palette: parent.palette,
                useArabicIndicDigits: parent.useArabicIndicDigits,
                isHifzMode: parent.viewModel.isHifzMode, revealedHifzAyahs: parent.viewModel.revealedHifzAyahs
            )
        }

        private func activateCachedSnapshotIfReady(on host: V2MushafPageHostController, pvc: UIPageViewController) {
            guard usesCurlSnapshots, let spec = snapshotSpec(for: pvc) else { return }
            if let img = snapshotCache.cachedImage(for: V2MushafSnapshotKey(page: host.pageNumber, spec: spec)) {
                host.setSnapshotMode(true, image: img)
            }
        }

        private func prepareCurlTargetSlot(for page: Int, in pvc: UIPageViewController) -> V2MushafPageHostController {
            let host = slot(for: page, excludingActiveIn: pvc)
            activateCachedSnapshotIfReady(on: host, pvc: pvc)
            return host
        }

        private func restoreLiveViews(in controllers: [UIViewController]) {
            for vc in controllers { (vc as? V2MushafPageHostController)?.setSnapshotMode(false, image: nil) }
        }

        private func prewarmAdjacentSlots(around page: Int) {
            guard !isTransitionActive else { return }
            let neighbors = [V2MushafPageTurnMode.rtlBeforePage(from: page), V2MushafPageTurnMode.rtlAfterPage(from: page)].compactMap { $0 }
            for neighbor in neighbors where slots[neighbor] == nil {
                guard let cachedData = parent.viewModel.cachedPageData(for: neighbor) else { continue }
                slots[neighbor] = V2MushafPageHostController(
                    pageNumber: neighbor, rootView: makeRootView(for: neighbor, pageData: cachedData), backgroundColor: canvasUIColor
                )
            }
        }

        func prefetchAdjacent(around page: Int, in pvc: UIPageViewController, completion: (@Sendable () -> Void)? = nil) {
            let center = V2QPC1FontCache.clampedPage(page)
            let viewModel = parent.viewModel
            viewModel.fontCache.prefetchAsync(around: center)
            guard usesCurlSnapshots, let spec = snapshotSpec(for: pvc) else {
                viewModel.prefetchAdjacentPagesAsync(around: center) { [weak self] in
                    DispatchQueue.main.async { MainActor.assumeIsolated { self?.prewarmAdjacentSlots(around: center); completion?() } }
                }
                return
            }
            lastPrefetchedSpecSize = spec.size
            let window = V2QPC1FontCache.prefetchWindow(around: center, radius: snapshotCache.prefetchRadius)
            snapshotCache.prefetchAround(
                page: center, preloadedPages: viewModel.cachedPagesSnapshot(for: window), spec: spec,
                fontCache: viewModel.fontCache, pageLoader: viewModel.makeBackgroundPageLoader(),
                onPageLoaded: { [weak viewModel] data in
                    DispatchQueue.main.async { MainActor.assumeIsolated { viewModel?.storePrefetchedPageData(data) } }
                },
                onComplete: { [weak self] in
                    DispatchQueue.main.async { MainActor.assumeIsolated { self?.prewarmAdjacentSlots(around: center); completion?() } }
                }
            )
        }

        func handleSwiftUIUpdate(in pvc: UIPageViewController) {
            refreshSlotContentIfNeeded(in: pvc)
            syncExternalPage(in: pvc)
            if !isTransitionActive, usesCurlSnapshots, let spec = snapshotSpec(for: pvc),
               abs(spec.size.width - lastPrefetchedSpecSize.width) > 1 || abs(spec.size.height - lastPrefetchedSpecSize.height) > 1 {
                prefetchAdjacent(around: displayedPage > 0 ? displayedPage : parent.viewModel.currentPage, in: pvc)
            }
        }

        func refreshSlotContentIfNeeded(in pvc: UIPageViewController? = nil) {
            let currentSig = Self.signature(for: parent)
            guard currentSig != lastSignature else { return }
            guard !isTransitionActive else { pendingContentRefresh = true; return }
            pendingContentRefresh = false
            lastSignature = currentSig
            snapshotCache.clear()
            lastPrefetchedSpecSize = .zero
            for (page, vc) in slots {
                vc.updateBackgroundColor(canvasUIColor)
                vc.setSnapshotMode(false, image: nil)
                vc.rootView = makeRootView(for: page)
            }
            if let pvc { prefetchAdjacent(around: displayedPage > 0 ? displayedPage : parent.viewModel.currentPage, in: pvc) }
        }

        func shouldSyncExternalPage(desired: Int, in pvc: UIPageViewController) -> Bool {
            guard !isTransitionActive else { return false }
            let clamped = V2QPC1FontCache.clampedPage(desired)
            let activePage = (pvc.viewControllers?.first as? V2MushafPageHostController)?.pageNumber
            return !(clamped == displayedPage && (activePage == nil || activePage == clamped))
        }

        func show(page: Int, animated: Bool, in pvc: UIPageViewController) {
            guard !isTransitionActive else { return }
            let target = V2QPC1FontCache.clampedPage(page)
            let activePage = (pvc.viewControllers?.first as? V2MushafPageHostController)?.pageNumber
            guard target != displayedPage || activePage != target else { return }
            let direction: UIPageViewController.NavigationDirection = target > displayedPage ? .reverse : .forward
            displayedPage = target
            let targetSlot = slot(for: target, excludingActiveIn: pvc)
            if pvc.isDoubleSided && animated {
                isProgrammaticTransitionActive = true
                let activeControllers = pvc.viewControllers ?? []
                activeTransitionControllers = Set((activeControllers + [targetSlot]).map(ObjectIdentifier.init))
                if usesCurlSnapshots {
                    for vc in activeControllers { if let host = vc as? V2MushafPageHostController { activateCachedSnapshotIfReady(on: host, pvc: pvc) } }
                    activateCachedSnapshotIfReady(on: targetSlot, pvc: pvc)
                }
                let backface = V2MushafCurlBackfaceViewController(beforePage: target, afterPage: target, tintColor: curlBackfaceUIColor)
                setViewControllersCallCount += 1
                pvc.setViewControllers([targetSlot, backface], direction: direction, animated: true) { [weak self, weak pvc] _ in
                    guard let self else { return }
                    self.isProgrammaticTransitionActive = false
                    self.activeTransitionControllers.removeAll()
                    self.restoreLiveViews(in: activeControllers + [targetSlot])
                    if let pvc {
                        self.prefetchAdjacent(around: target, in: pvc)
                        if self.pendingContentRefresh { self.pendingContentRefresh = false; self.refreshSlotContentIfNeeded(in: pvc) }
                        self.syncExternalPage(in: pvc)
                    }
                }
            } else {
                targetSlot.setSnapshotMode(false, image: nil)
                setViewControllersCallCount += 1
                pvc.setViewControllers([targetSlot], direction: direction, animated: animated)
                DispatchQueue.main.async { [weak self, weak pvc] in
                    guard let self, let pvc else { return }
                    self.prefetchAdjacent(around: target, in: pvc)
                }
            }
        }

        func syncExternalPage(in pvc: UIPageViewController) {
            let desired = parent.viewModel.currentPage
            guard shouldSyncExternalPage(desired: desired, in: pvc) else { return }
            show(page: desired, animated: abs(desired - displayedPage) == 1 && parent.mode != .fastFade, in: pvc)
        }

        // MARK: UIPageViewControllerDataSource (RTL: Before = N+1, After = N-1)

        public func pageViewController(_ pvc: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? {
            if let backface = vc as? V2MushafCurlBackfaceViewController { return prepareCurlTargetSlot(for: backface.beforePage, in: pvc) }
            guard let host = vc as? V2MushafPageHostController,
                  let nextPage = V2MushafPageTurnMode.rtlBeforePage(from: host.pageNumber) else { return nil }
            return pvc.isDoubleSided
                ? V2MushafCurlBackfaceViewController(beforePage: nextPage, afterPage: host.pageNumber, targetPage: nextPage, tintColor: curlBackfaceUIColor)
                : slot(for: nextPage, excludingActiveIn: pvc)
        }

        public func pageViewController(_ pvc: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? {
            if let backface = vc as? V2MushafCurlBackfaceViewController { return prepareCurlTargetSlot(for: backface.afterPage, in: pvc) }
            guard let host = vc as? V2MushafPageHostController,
                  let prevPage = V2MushafPageTurnMode.rtlAfterPage(from: host.pageNumber) else { return nil }
            return pvc.isDoubleSided
                ? V2MushafCurlBackfaceViewController(beforePage: host.pageNumber, afterPage: prevPage, targetPage: prevPage, tintColor: curlBackfaceUIColor)
                : slot(for: prevPage, excludingActiveIn: pvc)
        }

        public func pageViewController(_ pvc: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
            isUserTransitionActive = true
            let all = (pvc.viewControllers ?? []) + pendingViewControllers
            activeTransitionControllers = Set(all.map(ObjectIdentifier.init))
            guard usesCurlSnapshots else { return }
            for vc in all { if let host = vc as? V2MushafPageHostController { activateCachedSnapshotIfReady(on: host, pvc: pvc) } }
        }

        public func pageViewController(_ pvc: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            isUserTransitionActive = false
            activeTransitionControllers.removeAll()
            restoreLiveViews(in: previousViewControllers + (pvc.viewControllers ?? []))
            if completed, let host = pvc.viewControllers?.first as? V2MushafPageHostController {
                displayedPage = host.pageNumber
                if parent.viewModel.currentPage != host.pageNumber { parent.viewModel.goToPage(host.pageNumber) }
                prefetchAdjacent(around: displayedPage, in: pvc)
            }
            if pendingContentRefresh { pendingContentRefresh = false; refreshSlotContentIfNeeded(in: pvc) }
            syncExternalPage(in: pvc)
        }
    }
}
#endif
