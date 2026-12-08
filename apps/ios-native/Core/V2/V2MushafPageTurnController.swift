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
private final class V2MushafPageHostController: UIViewController {
    let pageNumber: Int
    private let hostingController: UIHostingController<AnyView>
    private let snapshotImageView: UIImageView

    var rootView: AnyView {
        get { hostingController.rootView }
        set { hostingController.rootView = newValue }
    }

    init(pageNumber: Int, rootView: AnyView, backgroundColor: UIColor) {
        self.pageNumber = pageNumber
        self.hostingController = UIHostingController(rootView: rootView)
        self.snapshotImageView = UIImageView()
        super.init(nibName: nil, bundle: nil)
        self.view.backgroundColor = backgroundColor
        self.hostingController.view.backgroundColor = backgroundColor
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(hostingController)
        hostingController.view.frame = view.bounds
        hostingController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)

        snapshotImageView.frame = view.bounds
        snapshotImageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        snapshotImageView.contentMode = .scaleToFill
        snapshotImageView.isUserInteractionEnabled = false
        snapshotImageView.isHidden = true
        view.addSubview(snapshotImageView)
    }

    func updateBackgroundColor(_ color: UIColor) {
        view.backgroundColor = color
        hostingController.view.backgroundColor = color
    }

    /// Swaps between flat snapshot UIImageView (zero live CoreText/SwiftUI redraw during `.pageCurl`)
    /// and live interactive CoreText hosting view when settled.
    func setSnapshotMode(_ enabled: Bool, image: UIImage?) {
        if enabled, let image {
            snapshotImageView.image = image
            snapshotImageView.isHidden = false
            hostingController.view.isHidden = true
        } else {
            hostingController.view.isHidden = false
            snapshotImageView.isHidden = true
            snapshotImageView.image = nil
        }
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
        private let snapshotCache = V2MushafPageSnapshotCache()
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
            !parent.palette.isLightPaper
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
                cached.updateBackgroundColor(canvasUIColor)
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

        private var usesCurlSnapshots: Bool {
            parent.mode == .pageCurl && parent.viewModel.readingMode == .qpc15Line
        }

        private func snapshotSpec(for pvc: UIPageViewController) -> V2MushafSnapshotSpec? {
            let size = pvc.view.bounds.size
            guard size.width >= 120, size.height >= 200 else { return nil }
            let scale = pvc.view.window?.screen.scale ?? pvc.traitCollection.displayScale
            return V2MushafSnapshotSpec(
                size: size,
                scale: scale > 0 ? scale : 2.0,
                palette: parent.palette,
                useArabicIndicDigits: parent.useArabicIndicDigits,
                isHifzMode: parent.viewModel.isHifzMode,
                revealedHifzAyahs: parent.viewModel.revealedHifzAyahs
            )
        }

        private func activateSnapshot(on host: V2MushafPageHostController, pvc: UIPageViewController) {
            guard usesCurlSnapshots, let spec = snapshotSpec(for: pvc) else { return }
            let key = V2MushafSnapshotKey(page: host.pageNumber, spec: spec)
            let img = snapshotCache.cachedImage(for: key)
                ?? snapshotCache.snapshot(for: parent.viewModel.pageData(for: host.pageNumber), spec: spec, fontCache: parent.viewModel.fontCache)
            host.setSnapshotMode(img != nil, image: img)
        }

        private func restoreLiveViews(in controllers: [UIViewController]) {
            for vc in controllers {
                (vc as? V2MushafPageHostController)?.setSnapshotMode(false, image: nil)
            }
        }

        private func prefetchSnapshots(around page: Int, in pvc: UIPageViewController) {
            guard usesCurlSnapshots, let spec = snapshotSpec(for: pvc) else { return }
            let pages = V2QPC1FontCache.prefetchWindow(around: page, radius: snapshotCache.prefetchRadius)
                .map { parent.viewModel.pageData(for: $0) }
            snapshotCache.prefetch(pages: pages, spec: spec, fontCache: parent.viewModel.fontCache)
        }

        /// Rebuilds cached page hosting views ONLY when content-affecting state changes.
        /// HUD visibility toggles never touch the hosting controllers (zero canvas reflow).
        func refreshSlotContentIfNeeded() {
            let currentSig = Self.signature(for: parent)
            guard currentSig != lastSignature else { return }
            lastSignature = currentSig
            snapshotCache.clear()
            for (page, vc) in slots {
                vc.updateBackgroundColor(canvasUIColor)
                vc.setSnapshotMode(false, image: nil)
                vc.rootView = makeRootView(for: page)
            }
        }

        func show(page: Int, animated: Bool, in pvc: UIPageViewController) {
            let target = V2QPC1FontCache.clampedPage(page)
            guard target != displayedPage else { return }
            let direction: UIPageViewController.NavigationDirection = target > displayedPage ? .reverse : .forward
            displayedPage = target
            let targetSlot = slot(for: target)
            if pvc.isDoubleSided && animated {
                let activeControllers = pvc.viewControllers ?? []
                if usesCurlSnapshots {
                    for vc in activeControllers {
                        if let host = vc as? V2MushafPageHostController { activateSnapshot(on: host, pvc: pvc) }
                    }
                    activateSnapshot(on: targetSlot, pvc: pvc)
                }
                let backface = V2MushafCurlBackfaceViewController(targetPage: target, tintColor: curlBackfaceUIColor)
                pvc.setViewControllers([targetSlot, backface], direction: direction, animated: true) { [weak self, weak pvc] _ in
                    guard let self else { return }
                    self.restoreLiveViews(in: activeControllers + [targetSlot])
                    if let pvc { self.prefetchSnapshots(around: target, in: pvc) }
                }
            } else {
                targetSlot.setSnapshotMode(false, image: nil)
                pvc.setViewControllers([targetSlot], direction: direction, animated: animated)
                DispatchQueue.main.async { [weak self, weak pvc] in
                    guard let self, let pvc else { return }
                    self.prefetchSnapshots(around: target, in: pvc)
                }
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

        public func pageViewController(_ pvc: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
            guard usesCurlSnapshots else { return }
            for vc in (pvc.viewControllers ?? []) + pendingViewControllers {
                if let host = vc as? V2MushafPageHostController {
                    activateSnapshot(on: host, pvc: pvc)
                }
            }
        }

        public func pageViewController(_ pvc: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            restoreLiveViews(in: previousViewControllers + (pvc.viewControllers ?? []))
            guard completed, let host = pvc.viewControllers?.first as? V2MushafPageHostController else { return }
            displayedPage = host.pageNumber
            if parent.viewModel.currentPage != host.pageNumber { parent.viewModel.goToPage(host.pageNumber) }
            prefetchSnapshots(around: displayedPage, in: pvc)
        }
    }
}
#endif

// MARK: - Live Compact Mushaf Reading Settings Sheet (.height(310))

public struct V2MushafSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: V2MushafViewModel
    @ObservedObject var l10n: V2L10n
    @Binding var preferredTurnModeRaw: String
    @Binding var readingThemeRaw: String
    @Binding var keepScreenAwake: Bool
    let isReduceMotionEnabled: Bool
    let palette: AtharTheme.Palette

    private var preferredMode: V2MushafPageTurnMode {
        V2MushafPageTurnMode(rawValue: preferredTurnModeRaw) ?? .horizontalSlide
    }

    private var activeTheme: V2MushafReadingTheme {
        V2MushafReadingTheme.resolved(rawValue: readingThemeRaw, fallbackPalette: palette)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(l10n.isArabic ? "إعدادات القراءة" : "Reading Settings")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Button(l10n.t(.done)) { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
            }

            // 1. Live Reader Themes: Emerald Dark / OLED Pitch / Warm Paper / Sepia
            HStack(spacing: 8) {
                ForEach(V2MushafReadingTheme.allCases) { theme in
                    let isSelected = (activeTheme == theme)
                    Button {
                        readingThemeRaw = theme.rawValue
                    } label: {
                        VStack(spacing: 5) {
                            Circle()
                                .fill(AtharTheme.color(hex: theme.swatchHex))
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Circle().strokeBorder(
                                        isSelected ? palette.goldAccent : palette.border,
                                        lineWidth: isSelected ? 2.2 : 1
                                    )
                                )
                            Text(l10n.isArabic ? theme.titleAr : theme.titleEn)
                                .font(.caption2.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? palette.goldAccent : palette.secondaryInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? palette.surface : palette.canvas.opacity(0.6),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isSelected ? palette.goldAccent.opacity(0.75) : palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // 2. Clean 15-Line vs Dynamic Reflow Mode
            HStack(spacing: 8) {
                Text(l10n.isArabic ? "نمط العرض" : "Layout")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                Spacer()
                Picker(
                    l10n.isArabic ? "نمط العرض" : "Layout",
                    selection: Binding(
                        get: { viewModel.readingMode },
                        set: { viewModel.setReadingMode($0) }
                    )
                ) {
                    Text(l10n.isArabic ? "مصحف ١٥ سطراً" : "15-Line").tag(V2MushafReadingMode.qpc15Line)
                    Text(l10n.isArabic ? "نص متجاوب" : "Reflow").tag(V2MushafReadingMode.reflowDynamicType)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 210)
            }

            // 3. Page Turn Mode
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(l10n.isArabic ? "تقليب الصفحات" : "Page Turn")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                    Spacer()
                    Picker(
                        l10n.isArabic ? "تقليب الصفحات" : "Page Turn",
                        selection: Binding(
                            get: { preferredMode },
                            set: { preferredTurnModeRaw = $0.rawValue }
                        )
                    ) {
                        Text(l10n.isArabic ? "أفقي" : "Slide").tag(V2MushafPageTurnMode.horizontalSlide)
                        Text(l10n.isArabic ? "ورقي" : "Curl").tag(V2MushafPageTurnMode.pageCurl)
                        Text(l10n.isArabic ? "تلاشي" : "Fade").tag(V2MushafPageTurnMode.fastFade)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 210)
                }
                if isReduceMotionEnabled {
                    Text(l10n.t(.mushafReduceMotionNotice))
                        .font(.caption2)
                        .foregroundStyle(palette.goldAccent)
                        .lineLimit(1)
                }
            }

            // 4. Keep Screen Awake
            Toggle(isOn: $keepScreenAwake) {
                Label(
                    l10n.isArabic ? "إبقاء الشاشة مضاءة" : "Keep Screen Awake",
                    systemImage: "sun.max.fill"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
            }
            .tint(palette.emeraldAccent)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(palette.canvas.ignoresSafeArea())
        .environment(\.layoutDirection, l10n.layoutDirection)
        .presentationDetents([.height(310)])
        .presentationDragIndicator(.visible)
        .presentationBackgroundInteraction(.enabled(upThrough: .height(310)))
    }
}
