// ============================================================================
// V2MushafPageTurnController.swift — Wave 2.2A 120fps UIPageViewController
// Mushaf Pager supporting 3 persisted turn modes:
//   1. Horizontal Slide (.scroll, RTL: left-to-right swipe advances N -> N+1)
//   2. Book Page Curl (.pageCurl, RTL inverted + dark backface #131A15)
//   3. Fast Fade (~120ms opacity cross-dissolve, zero lateral translation;
//      auto-selected whenever UIAccessibility.isReduceMotionEnabled is true)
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
}

// MARK: - UIKit 120fps UIPageViewController Wrapper (.scroll & .pageCurl)

#if canImport(UIKit)
private final class V2MushafPageHostController: UIHostingController<AnyView> {
    let pageNumber: Int

    init(pageNumber: Int, rootView: AnyView, backgroundColor: UIColor) {
        self.pageNumber = pageNumber
        super.init(rootView: rootView)
        self.view.backgroundColor = backgroundColor
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Matte backface controller used with `isDoubleSided = true` during `.pageCurl`
/// transitions so night readers see `#131A15` instead of UIKit's default white glare.
private final class V2MushafCurlBackfaceViewController: UIViewController {
    let targetPage: Int

    init(targetPage: Int, tintColor: UIColor) {
        self.targetPage = targetPage
        super.init(nibName: nil, bundle: nil)
        self.view.backgroundColor = tintColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

public struct V2MushafUIKitPagerRepresentable: UIViewControllerRepresentable {
    @ObservedObject var viewModel: V2MushafViewModel
    let mode: V2MushafPageTurnMode
    let palette: AtharTheme.Palette
    let useArabicIndicDigits: Bool
    let onToggleCleanMode: () -> Void
    let onSelectAyah: (V2MushafAyah) -> Void
    let onLongPressSpine: () -> Void

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeUIViewController(context: Context) -> UIPageViewController {
        let style: UIPageViewController.TransitionStyle = (mode == .pageCurl) ? .pageCurl : .scroll
        let options: [UIPageViewController.OptionsKey: Any]? = (mode == .pageCurl)
            ? [.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)]
            : nil
        let pvc = UIPageViewController(
            transitionStyle: style,
            navigationOrientation: .horizontal,
            options: options
        )
        pvc.dataSource = context.coordinator
        pvc.delegate = context.coordinator
        pvc.isDoubleSided = (mode == .pageCurl)
        pvc.view.semanticContentAttribute = .forceLeftToRight
        pvc.view.backgroundColor = Self.uiColor(hex: palette.canvasHex)
        context.coordinator.show(page: viewModel.currentPage, animated: false, in: pvc)
        return pvc
    }

    public func updateUIViewController(_ pvc: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        pvc.view.backgroundColor = Self.uiColor(hex: palette.canvasHex)
        context.coordinator.refreshSlotContentIfNeeded()
        context.coordinator.syncExternalPage(in: pvc)
    }

    fileprivate static func uiColor(hex: String) -> UIColor {
        guard let rgb = AtharTheme.rgbComponents(hex: hex) else { return .clear }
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
        private var displayedPage: Int = 0
        private var slots: [Int: V2MushafPageHostController] = [:]
        private var lastSignature: RenderSignature

        init(parent: V2MushafUIKitPagerRepresentable) {
            self.parent = parent
            self.lastSignature = Self.signature(for: parent)
        }

        private static func signature(for parent: V2MushafUIKitPagerRepresentable) -> RenderSignature {
            RenderSignature(
                paletteHex: parent.palette.canvasHex,
                readingMode: parent.viewModel.readingMode,
                isHifzMode: parent.viewModel.isHifzMode,
                revealedHifzAyahs: parent.viewModel.revealedHifzAyahs,
                useArabicIndicDigits: parent.useArabicIndicDigits
            )
        }

        private var isDarkMode: Bool {
            parent.palette.canvasHex.caseInsensitiveCompare(AtharTheme.Hex.darkCanvas) == .orderedSame
        }

        private var curlBackfaceUIColor: UIColor {
            V2MushafUIKitPagerRepresentable.uiColor(hex: V2MushafPageTurnMode.curlBackfaceHex(isDarkMode: isDarkMode))
        }

        private var canvasUIColor: UIColor {
            V2MushafUIKitPagerRepresentable.uiColor(hex: parent.palette.canvasHex)
        }

        private func makeRootView(for page: Int) -> AnyView {
            let inWindow = abs(page - parent.viewModel.currentPage) <= parent.viewModel.fontCache.prefetchRadius
            let canvas = V2MushafPageCanvas(
                viewModel: parent.viewModel,
                pageData: parent.viewModel.pageData(for: page),
                palette: parent.palette,
                useArabicIndicDigits: parent.useArabicIndicDigits,
                isActiveOrPrefetchWindow: inWindow,
                onToggleCleanMode: { [weak self] in self?.parent.onToggleCleanMode() },
                onSelectAyah: { [weak self] ayah in self?.parent.onSelectAyah(ayah) },
                onLongPressSpine: { [weak self] in self?.parent.onLongPressSpine() }
            )
            return AnyView(canvas.environment(\.layoutDirection, .rightToLeft))
        }

        private func slot(for page: Int) -> V2MushafPageHostController {
            let clamped = V2QPC1FontCache.clampedPage(page)
            if let cached = slots[clamped] {
                cached.view.backgroundColor = canvasUIColor
                return cached
            }
            let staleKeys = slots.keys.filter { abs($0 - displayedPage) > 3 }
            for key in staleKeys { slots.removeValue(forKey: key) }
            let vc = V2MushafPageHostController(
                pageNumber: clamped,
                rootView: makeRootView(for: clamped),
                backgroundColor: canvasUIColor
            )
            slots[clamped] = vc
            return vc
        }

        /// Rebuilds cached page hosting views ONLY when content-affecting state changes.
        /// HUD visibility toggles never touch the hosting controllers (zero canvas reflow).
        func refreshSlotContentIfNeeded() {
            let currentSig = Self.signature(for: parent)
            guard currentSig != lastSignature else { return }
            lastSignature = currentSig
            for (page, vc) in slots {
                vc.view.backgroundColor = canvasUIColor
                vc.rootView = makeRootView(for: page)
            }
        }

        func show(page: Int, animated: Bool, in pvc: UIPageViewController) {
            let target = V2QPC1FontCache.clampedPage(page)
            guard target != displayedPage else { return }
            let direction: UIPageViewController.NavigationDirection = target > displayedPage ? .reverse : .forward
            displayedPage = target
            if pvc.isDoubleSided && animated {
                let backface = V2MushafCurlBackfaceViewController(targetPage: target, tintColor: curlBackfaceUIColor)
                pvc.setViewControllers([slot(for: target), backface], direction: direction, animated: true)
            } else {
                pvc.setViewControllers([slot(for: target)], direction: direction, animated: animated)
            }
        }

        func syncExternalPage(in pvc: UIPageViewController) {
            let desired = parent.viewModel.currentPage
            guard desired != displayedPage else { return }
            let isAdjacent = abs(desired - displayedPage) == 1
            show(page: desired, animated: isAdjacent && parent.mode != .fastFade, in: pvc)
        }

        // MARK: UIPageViewControllerDataSource (RTL: Before = N+1, After = N-1)

        public func pageViewController(_ pvc: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? {
            if let backface = vc as? V2MushafCurlBackfaceViewController { return slot(for: backface.targetPage) }
            guard let host = vc as? V2MushafPageHostController, let nextPage = V2MushafPageTurnMode.rtlBeforePage(from: host.pageNumber) else { return nil }
            return pvc.isDoubleSided ? V2MushafCurlBackfaceViewController(targetPage: nextPage, tintColor: curlBackfaceUIColor) : slot(for: nextPage)
        }

        public func pageViewController(_ pvc: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? {
            if let backface = vc as? V2MushafCurlBackfaceViewController { return slot(for: backface.targetPage) }
            guard let host = vc as? V2MushafPageHostController, let prevPage = V2MushafPageTurnMode.rtlAfterPage(from: host.pageNumber) else { return nil }
            return pvc.isDoubleSided ? V2MushafCurlBackfaceViewController(targetPage: prevPage, tintColor: curlBackfaceUIColor) : slot(for: prevPage)
        }

        public func pageViewController(_ pvc: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            guard completed, let host = pvc.viewControllers?.first as? V2MushafPageHostController else { return }
            displayedPage = host.pageNumber
            if parent.viewModel.currentPage != host.pageNumber { parent.viewModel.goToPage(host.pageNumber) }
        }
    }
}
#endif

// MARK: - Mushaf Reader Settings Sheet (3 Turn Modes + Reading Mode + Hifz)

public struct V2MushafSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: V2MushafViewModel
    @ObservedObject var l10n: V2L10n
    @Binding var preferredTurnModeRaw: String
    let isReduceMotionEnabled: Bool
    let palette: AtharTheme.Palette

    private var preferredMode: V2MushafPageTurnMode {
        V2MushafPageTurnMode(rawValue: preferredTurnModeRaw) ?? .horizontalSlide
    }

    public var body: some View {
        NavigationStack {
            List {
                Section(l10n.t(.mushafPageTurnSection)) {
                    ForEach(V2MushafPageTurnMode.allCases) { mode in
                        Button {
                            preferredTurnModeRaw = mode.rawValue
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: mode.systemImage)
                                    .foregroundStyle(palette.goldAccent)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l10n.isArabic ? mode.titleAr : mode.titleEn)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(palette.primaryInk)
                                    Text(l10n.isArabic ? mode.subtitleAr : mode.subtitleEn)
                                        .font(.caption)
                                        .foregroundStyle(palette.secondaryInk)
                                }
                                Spacer()
                                if preferredMode == mode {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(palette.emeraldAccent)
                                }
                            }
                        }
                        .listRowBackground(palette.surface)
                    }

                    if isReduceMotionEnabled {
                        Label(
                            l10n.t(.mushafReduceMotionNotice),
                            systemImage: "figure.walk.motion"
                        )
                        .font(.caption)
                        .foregroundStyle(palette.goldAccent)
                        .listRowBackground(palette.surface)
                    }
                }

                Section(l10n.t(.mushafDisplaySection)) {
                    Toggle(
                        l10n.isArabic ? "وضع الحفظ (إخفاء الآيات)" : "Hifz Mode (Hide Ayahs)",
                        isOn: Binding(get: { viewModel.isHifzMode }, set: { viewModel.setHifzMode($0) })
                    )
                    .tint(palette.emeraldAccent)
                    .listRowBackground(palette.surface)

                    Button { viewModel.toggleReadingMode() } label: {
                        HStack {
                            Label(l10n.isArabic ? "نمط العرض" : "Reading Layout", systemImage: viewModel.readingMode.systemImage)
                                .foregroundStyle(palette.primaryInk)
                            Spacer()
                            Text(viewModel.readingMode == .qpc15Line
                                ? (l10n.isArabic ? "مصحف ١٥ سطراً" : "15-Line Mushaf")
                                : (l10n.isArabic ? "نص متجاوب" : "Dynamic Reflow"))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.goldAccent)
                        }
                    }
                    .listRowBackground(palette.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle(l10n.t(.mushafSettingsTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.t(.done)) { dismiss() }
                        .foregroundStyle(palette.goldAccent)
                }
            }
        }
        .environment(\.layoutDirection, l10n.layoutDirection)
        .presentationDetents([.medium])
    }
}
