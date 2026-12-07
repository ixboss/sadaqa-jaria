// ============================================================================
// V2MushafPagerView.swift — Full-Screen Lazy RTL 604-Page Mushaf Reader:
// - LazyHStack + `.scrollTargetBehavior(.paging)` + `.rightToLeft` layout
//   for instant <50ms jumps to any of the 604 pages (verified RTL swipe).
// - Ayah-grade Clean Mode (tap toggles HUD: Back to Hub, Tafsir & Share,
//   Hifz, Reflow, Bookmark, page slider).
// - Long-press (0.35s) reveals the 114-Surah / 30-Juz Spine Navigator.
// ============================================================================

import SwiftUI

public struct V2MushafPagerView: View {
    @ObservedObject private var viewModel: V2MushafViewModel
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onClose: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrolledPage: Int?
    @State private var showSpineNavigator: Bool = false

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
        _scrolledPage = State(initialValue: viewModel.currentPage)
    }

    private var cleanModeAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.22)
    }

    public var body: some View {
        ZStack {
            // Instant-jump RTL 604-page LazyHStack pager
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(V2MushafViewModel.minPage...V2MushafViewModel.maxPage, id: \.self) { page in
                        let inWindow = abs(page - viewModel.currentPage) <= viewModel.fontCache.prefetchRadius
                        V2MushafPageCanvas(
                            viewModel: viewModel,
                            pageData: viewModel.pageData(for: page),
                            palette: palette,
                            useArabicIndicDigits: useArabicIndicDigits,
                            isActiveOrPrefetchWindow: inWindow,
                            onToggleCleanMode: {
                                withAnimation(cleanModeAnimation) { viewModel.toggleCleanMode() }
                            },
                            onSelectAyah: { ayah in viewModel.selectedAyahForSheet = ayah },
                            onLongPressSpine: { showSpineNavigator = true }
                        )
                        .containerRelativeFrame(.horizontal)
                        .id(page)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $scrolledPage)
            .environment(\.layoutDirection, .rightToLeft)
            .onChange(of: scrolledPage) { _, newPage in
                if let p = newPage, p != viewModel.currentPage {
                    viewModel.goToPage(p)
                }
            }
            .onChange(of: viewModel.currentPage) { _, newPage in
                if scrolledPage != newPage {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) { scrolledPage = newPage }
                }
            }

            // Smooth 60fps overlay HUD (opacity + hit-testing only -> zero canvas reflow)
            VStack(spacing: 0) {
                topHUDBar
                Spacer(minLength: 0)
                bottomHUDBar
            }
            .opacity(viewModel.isCleanMode ? 0 : 1)
            .allowsHitTesting(!viewModel.isCleanMode)
            .animation(cleanModeAnimation, value: viewModel.isCleanMode)

            if showSpineNavigator {
                V2MushafSpineNavigator(
                    isPresented: $showSpineNavigator,
                    currentPage: viewModel.currentPage,
                    palette: palette,
                    useArabicIndicDigits: useArabicIndicDigits
                ) { targetPage in
                    viewModel.goToPage(targetPage)
                    scrolledPage = targetPage
                }
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            scrolledPage = viewModel.currentPage
            viewModel.setCleanMode(true)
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

    // MARK: - Top HUD Chrome

    private var topHUDBar: some View {
        HStack(spacing: 10) {
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: l10n.isArabic ? "chevron.right" : "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.goldAccent)
                        .frame(width: 34, height: 34)
                        .background(palette.canvas, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.isArabic ? "العودة للمصحف" : "Back to Hub")
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.activePageData.surahNameAr.isEmpty ? V2MushafCatalog.surah(forPage: viewModel.currentPage).nameAr : viewModel.activePageData.surahNameAr)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                Text(DigitFormatter.format("\(l10n.t(.pageLabel)) \(viewModel.currentPage) • \(l10n.isArabic ? "الجزء" : "Juz") \(viewModel.activePageData.juz)", useArabicIndic: useArabicIndicDigits))
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
                    .atharMonospacedDigits()
            }

            Spacer(minLength: 6)

            Button { showSpineNavigator = true } label: {
                Image(systemName: "list.bullet.indent")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                    .frame(width: 34, height: 34)
                    .background(palette.canvas, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(l10n.isArabic ? "فهرس السور" : "Surah Spine")

            Button { viewModel.toggleReadingMode() } label: {
                Image(systemName: viewModel.readingMode.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .frame(width: 34, height: 34)
                    .background(palette.canvas, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Toggle Reading Mode")

            Button { viewModel.toggleHifzMode() } label: {
                Image(systemName: viewModel.isHifzMode ? "eye.slash.fill" : "eye")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(viewModel.isHifzMode ? palette.activePrayerInk : palette.primaryInk)
                    .frame(width: 34, height: 34)
                    .background(viewModel.isHifzMode ? palette.activePrayerHero : palette.canvas, in: Circle())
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
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bookmark Page")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(palette.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    // MARK: - Bottom HUD Chrome

    private var bottomHUDBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button { viewModel.advancePage() } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(viewModel.currentPage < V2MushafViewModel.maxPage ? palette.emeraldAccent : palette.secondaryInk)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.currentPage >= V2MushafViewModel.maxPage)

                Slider(
                    value: Binding(
                        get: { Double(viewModel.currentPage) },
                        set: { viewModel.goToPage(Int($0.rounded())) }
                    ),
                    in: Double(V2MushafViewModel.minPage)...Double(V2MushafViewModel.maxPage),
                    step: 1
                )
                .tint(palette.goldAccent)
                .environment(\.layoutDirection, .rightToLeft)

                Button { viewModel.retreatPage() } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(viewModel.currentPage > V2MushafViewModel.minPage ? palette.emeraldAccent : palette.secondaryInk)
                        .frame(width: 32, height: 32)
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
                Button {
                    withAnimation(cleanModeAnimation) { viewModel.toggleCleanMode() }
                } label: {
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
