// ============================================================================
// V2MushafPagerView.swift — 120fps Full-Screen RTL 604-Page Mushaf Reader:
// - Backed by UIKit `UIPageViewController` (`V2MushafUIKitPagerRepresentable`)
//   for Horizontal Slide (.scroll) and Book Page Curl (.pageCurl with dark
//   #131A15 backface), plus ~120ms Fast Fade (auto-selected on Reduce Motion).
// - Zero-reflow HUD overlay: single tap on center toggles top bar (Surah name
//   | Juz, Hizb, Quarter + settings) and bottom floating RTL scrubber without
//   mutating Mushaf canvas layout constraints.
// ============================================================================

import SwiftUI

public struct V2MushafPagerView: View {
    @ObservedObject private var viewModel: V2MushafViewModel
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onClose: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage(V2MushafPageTurnMode.storageKey) private var preferredTurnModeRaw: String = V2MushafPageTurnMode.horizontalSlide.rawValue
    @State private var showSpineNavigator: Bool = false
    @State private var showMushafSettings: Bool = false

    @MainActor
    public init(
        viewModel: V2MushafViewModel,
        l10n: V2L10n? = nil,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onClose: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.l10n = l10n ?? V2L10n()
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onClose = onClose
    }

    private var preferredTurnMode: V2MushafPageTurnMode {
        V2MushafPageTurnMode(rawValue: preferredTurnModeRaw) ?? .horizontalSlide
    }

    private var effectiveTurnMode: V2MushafPageTurnMode {
        V2MushafPageTurnMode.effectiveMode(preferred: preferredTurnMode, isReduceMotionEnabled: reduceMotion)
    }

    private var cleanModeAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.20)
    }

    private var hudLocationSubtitle: String {
        let meta = V2MushafCatalog.hizbAndQuarter(
            forPage: viewModel.currentPage,
            overrideHizb: viewModel.activePageData.hizb
        )
        let raw = l10n.isArabic
            ? "\(l10n.t(.mushafJuzLabel)) \(meta.juz) · \(l10n.t(.mushafHizbLabel)) \(meta.hizb) · \(l10n.t(.mushafQuarterLabel)) \(meta.quarter)"
            : "\(l10n.t(.mushafJuzLabel)) \(meta.juz) · \(l10n.t(.mushafHizbLabel)) \(meta.hizb) · \(l10n.t(.mushafQuarterLabel))\(meta.quarter)"
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndicDigits)
    }

    public var body: some View {
        GeometryReader { geo in
            let spreadMode = V2AdaptiveLayout.mushafSpreadMode(
                horizontalSizeClass: horizontalSizeClass,
                containerWidth: geo.size.width
            )
            let isTwoPageSpread = (spreadMode == .twoPageSpread)

            adaptivePagerSurface(spreadMode: spreadMode)
                .frame(width: geo.size.width, height: geo.size.height)
                .overlay {
                    // Zero-reflow overlay HUD (opacity + hit-testing only -> canvas constraints never mutate)
                    VStack(spacing: 0) {
                        topHUDBar
                        Spacer(minLength: 0)
                        bottomHUDBar(isTwoPageSpread: isTwoPageSpread)
                    }
                    .opacity(viewModel.isCleanMode ? 0 : 1)
                    .allowsHitTesting(!viewModel.isCleanMode)
                    .animation(cleanModeAnimation, value: viewModel.isCleanMode)
                }
                .overlay(alignment: .top) {
                    if let session = viewModel.ephemeralSunnahSession, !session.isReturnChipDismissed {
                        ephemeralWirdReturnChip(session: session)
                            .padding(.top, viewModel.isCleanMode ? 12 : 82)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                            .animation(cleanModeAnimation, value: viewModel.isCleanMode)
                    }
                }
                .overlay {
                    if showSpineNavigator {
                        V2MushafSpineNavigator(
                            isPresented: $showSpineNavigator,
                            currentPage: viewModel.currentPage,
                            palette: palette,
                            useArabicIndicDigits: useArabicIndicDigits
                        ) { targetPage in
                            viewModel.goToPage(targetPage)
                        }
                    }
                }
        }
        .background(palette.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear { viewModel.setCleanMode(true) }
        .sheet(isPresented: $showMushafSettings) {
            V2MushafSettingsSheet(
                viewModel: viewModel,
                l10n: l10n,
                preferredTurnModeRaw: $preferredTurnModeRaw,
                isReduceMotionEnabled: reduceMotion,
                palette: palette
            )
        }
        .sheet(item: $viewModel.selectedAyahForSheet) { ayah in
            V2MushafTafsirAndShareView(
                ayah: ayah,
                tafsir: viewModel.tafsirAndTranslation(for: ayah),
                isBookmarked: viewModel.isBookmarked(page: ayah.page, ayahNumber: ayah.ayahNumber),
                palette: palette,
                useArabicIndicDigits: useArabicIndicDigits,
                onToggleBookmark: { viewModel.toggleBookmark(ayah: ayah) }
            )
        }
    }

    // MARK: - Adaptive Surface (Compact / Regular <=840 Centered / Regular >=840 2-Page RTL Spread)

    @ViewBuilder
    private func adaptivePagerSurface(spreadMode: V2MushafSpreadMode) -> some View {
        switch spreadMode {
        case .singleCompact:
            pagerContent
        case .singleCentered(let maxWidth):
            ZStack {
                palette.canvas.ignoresSafeArea()
                pagerContent
                    .frame(maxWidth: maxWidth, maxHeight: .infinity)
            }
        case .twoPageSpread:
            twoPageSpreadBody
        }
    }

    private var twoPageSpreadBody: some View {
        let pair = V2AdaptiveLayout.spreadPagePair(for: viewModel.currentPage)
        let rightData = viewModel.pageData(for: pair.rightPage)
        let leftData = viewModel.pageData(for: pair.leftPage)

        return HStack(spacing: 0) {
            V2MushafPageCanvas(
                viewModel: viewModel,
                pageData: rightData,
                palette: palette,
                useArabicIndicDigits: useArabicIndicDigits,
                isActiveOrPrefetchWindow: true,
                onToggleCleanMode: toggleHUD,
                onSelectAyah: { ayah in viewModel.selectedAyahForSheet = ayah },
                onLongPressSpine: { showSpineNavigator = true }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle()
                .fill(palette.border.opacity(0.85))
                .frame(width: 1)
                .padding(.vertical, 12)

            if pair.leftPage != pair.rightPage {
                V2MushafPageCanvas(
                    viewModel: viewModel,
                    pageData: leftData,
                    palette: palette,
                    useArabicIndicDigits: useArabicIndicDigits,
                    isActiveOrPrefetchWindow: true,
                    onToggleCleanMode: toggleHUD,
                    onSelectAyah: { ayah in viewModel.selectedAyahForSheet = ayah },
                    onLongPressSpine: { showSpineNavigator = true }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                palette.canvas
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .id(pair.rightPage)
        .transition(.opacity)
        .animation(reduceMotion ? nil : .easeInOut(duration: V2MushafPageTurnMode.fastFadeDuration), value: pair.rightPage)
        .simultaneousGesture(
            DragGesture(minimumDistance: 28, coordinateSpace: .local)
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height),
                          abs(value.translation.width) >= 40 else { return }
                    if value.translation.width > 0 {
                        // RTL L->R swipe advances spread (+2 pages)
                        viewModel.goToPage(min(V2MushafViewModel.maxPage, pair.rightPage + 2))
                    } else {
                        // RTL R->L swipe retreats spread (-2 pages)
                        viewModel.goToPage(max(V2MushafViewModel.minPage, pair.rightPage - 2))
                    }
                }
        )
    }

    // MARK: - 3-Mode 120fps Pager Content

    @ViewBuilder
    private var pagerContent: some View {
        #if canImport(UIKit)
        if effectiveTurnMode == .fastFade {
            fastFadePagerBody
        } else {
            V2MushafUIKitPagerRepresentable(
                viewModel: viewModel,
                mode: effectiveTurnMode,
                palette: palette,
                useArabicIndicDigits: useArabicIndicDigits,
                onToggleCleanMode: toggleHUD,
                onSelectAyah: { ayah in viewModel.selectedAyahForSheet = ayah },
                onLongPressSpine: { showSpineNavigator = true }
            )
            .id(effectiveTurnMode)
        }
        #else
        fastFadePagerBody
        #endif
    }

    /// ~120ms opacity cross-dissolve with zero lateral translation (also auto-used for Reduce Motion).
    private var fastFadePagerBody: some View {
        ZStack {
            V2MushafPageCanvas(
                viewModel: viewModel,
                pageData: viewModel.activePageData,
                palette: palette,
                useArabicIndicDigits: useArabicIndicDigits,
                isActiveOrPrefetchWindow: true,
                onToggleCleanMode: toggleHUD,
                onSelectAyah: { ayah in viewModel.selectedAyahForSheet = ayah },
                onLongPressSpine: { showSpineNavigator = true }
            )
            .id(viewModel.currentPage)
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: V2MushafPageTurnMode.fastFadeDuration), value: viewModel.currentPage)
        .simultaneousGesture(
            DragGesture(minimumDistance: 28, coordinateSpace: .local)
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    viewModel.handleSwipeTranslation(horizontalDelta: value.translation.width, threshold: 40)
                }
        )
    }

    private func toggleHUD() {
        withAnimation(cleanModeAnimation) { viewModel.toggleCleanMode() }
    }

    // MARK: - Ephemeral Sunnah Return Chip ("العودة إلى وردك")

    private func ephemeralWirdReturnChip(session: V2EphemeralSunnahSession) -> some View {
        let pageText = DigitFormatter.format("\(session.returnWirdPage)", useArabicIndic: useArabicIndicDigits)
        let returnTitle = l10n.isArabic
            ? "\(l10n.t(.returnToWird)) (\(l10n.t(.pageLabel)) \(pageText))"
            : "\(l10n.t(.returnToWird)) (p. \(pageText))"
        return HStack(spacing: 8) {
            Button {
                viewModel.returnToPrimaryWird()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.goldAccent)
                    Text(returnTitle)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                        .atharMonospacedDigits()
                }
            }
            .buttonStyle(.plain)

            Button {
                viewModel.dismissEphemeralReturnChip()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.secondaryInk)
                    .frame(width: 22, height: 22)
                    .background(palette.canvas, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(l10n.t(.cancel))
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 7)
        .background(palette.surface.opacity(0.96), in: Capsule())
        .overlay(Capsule().strokeBorder(palette.goldAccent.opacity(0.5), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.18), radius: 8, y: 2)
        .environment(\.layoutDirection, l10n.layoutDirection)
    }

    // MARK: - Top HUD Chrome (Surah Name | Juz, Hizb, Quarter)

    private var topHUDBar: some View {
        let surahTitle = viewModel.activePageData.surahNameAr.isEmpty
            ? V2MushafCatalog.surah(forPage: viewModel.currentPage).nameAr
            : viewModel.activePageData.surahNameAr

        return HStack(spacing: 4) {
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: l10n.isArabic ? "chevron.right" : "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.goldAccent)
                        .frame(width: 34, height: 34)
                        .background(palette.canvas, in: Circle())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.isArabic ? "العودة للمصحف" : "Back to Hub")
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(surahTitle)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                Text(hudLocationSubtitle)
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                    .atharMonospacedDigits()
            }

            Spacer(minLength: 4)

            Button { showSpineNavigator = true } label: {
                Image(systemName: "list.bullet.indent")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                    .frame(width: 34, height: 34)
                    .background(palette.canvas, in: Circle())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(l10n.isArabic ? "فهرس السور" : "Surah Spine")

            Button { showMushafSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .frame(width: 34, height: 34)
                    .background(palette.canvas, in: Circle())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(l10n.t(.mushafSettingsTitle))

            Button { viewModel.toggleHifzMode() } label: {
                Image(systemName: viewModel.isHifzMode ? "eye.slash.fill" : "eye")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(viewModel.isHifzMode ? palette.activePrayerInk : palette.primaryInk)
                    .frame(width: 34, height: 34)
                    .background(viewModel.isHifzMode ? palette.activePrayerHero : palette.canvas, in: Circle())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Toggle Hifz Mode")

            Button { viewModel.toggleBookmark() } label: {
                let marked = viewModel.isBookmarked(page: viewModel.currentPage)
                Image(systemName: marked ? "bookmark.fill" : "bookmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(marked ? palette.goldAccent : palette.primaryInk)
                    .frame(width: 34, height: 34)
                    .background(palette.canvas, in: Circle())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bookmark Page")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(palette.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    // MARK: - Bottom Floating RTL Scrubber HUD

    private func bottomHUDBar(isTwoPageSpread: Bool) -> some View {
        let step = isTwoPageSpread ? 2 : 1
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    viewModel.goToPage(min(V2MushafViewModel.maxPage, viewModel.currentPage + step))
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(viewModel.currentPage < V2MushafViewModel.maxPage ? palette.emeraldAccent : palette.secondaryInk)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.currentPage >= V2MushafViewModel.maxPage)

                V2MushafScrubberView(
                    currentPage: viewModel.currentPage,
                    l10n: l10n,
                    palette: palette,
                    useArabicIndicDigits: useArabicIndicDigits
                ) { targetPage in
                    viewModel.goToPage(targetPage)
                }

                Button {
                    viewModel.goToPage(max(V2MushafViewModel.minPage, viewModel.currentPage - step))
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(viewModel.currentPage > V2MushafViewModel.minPage ? palette.emeraldAccent : palette.secondaryInk)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.currentPage <= V2MushafViewModel.minPage)
            }

            HStack(spacing: 10) {
                if let firstAyah = viewModel.activePageData.ayahs.first {
                    Button { viewModel.selectedAyahForSheet = firstAyah } label: {
                        Label(l10n.isArabic ? "تفسير ومشاركة" : "Tafsir & Share", systemImage: "text.book.closed.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(palette.canvas, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 4)
                if viewModel.isHifzMode {
                    Button { viewModel.revealAllHifzAyahsOnCurrentPage() } label: {
                        Text(l10n.isArabic ? "إظهار الكل" : "Reveal All")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.goldAccent)
                    }
                    .buttonStyle(.plain)
                }
                Button(action: toggleHUD) {
                    Label(l10n.isArabic ? "قراءة صافية" : "Clean", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(palette.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }
}
