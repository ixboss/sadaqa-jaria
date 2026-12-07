// ============================================================================
// V2MushafPagerView.swift — Verified RTL 604-page Mushaf Reader container:
// - Verified RTL paging (.environment(\.layoutDirection, .rightToLeft) where
//   left-to-right swipe advances to page + 1 and right-to-left retreats).
// - Smooth 60fps Clean Mode overlay toggle (hides/shows top & bottom HUD chrome
//   without resizing or jumping the page canvas).
// - Hifz hide/reveal controls, Reflow/Dynamic Type toggle, bookmarks, and
//   offline Tafsir Al-Muyassar + Share Card sheet presentation.
// ============================================================================

import SwiftUI

public struct V2MushafPagerView: View {
    @ObservedObject private var viewModel: V2MushafViewModel
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        viewModel: V2MushafViewModel,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool
    ) {
        self.viewModel = viewModel
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
    }

    private var pageSelectionBinding: Binding<Int> {
        Binding(
            get: { viewModel.currentPage },
            set: { newPage in
                viewModel.goToPage(newPage)
            }
        )
    }

    private var cleanModeAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.22)
    }

    public var body: some View {
        ZStack {
            // Base full-bleed RTL 604-page pager (fixed geometry -> zero layout jump in Clean Mode)
            TabView(selection: pageSelectionBinding) {
                ForEach(V2MushafViewModel.minPage...V2MushafViewModel.maxPage, id: \.self) { page in
                    let inWindow = abs(page - viewModel.currentPage) <= viewModel.fontCache.prefetchRadius
                    V2MushafPageCanvas(
                        viewModel: viewModel,
                        pageData: viewModel.pageData(for: page),
                        palette: palette,
                        useArabicIndicDigits: useArabicIndicDigits,
                        isActiveOrPrefetchWindow: inWindow,
                        onToggleCleanMode: {
                            withAnimation(cleanModeAnimation) {
                                viewModel.toggleCleanMode()
                            }
                        },
                        onSelectAyah: { ayah in
                            viewModel.selectedAyahForSheet = ayah
                        }
                    )
                    .tag(page)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .environment(\.layoutDirection, .rightToLeft)
            .ignoresSafeArea(.container, edges: viewModel.isCleanMode ? [.top, .bottom] : [])

            // Smooth 60fps overlay HUD (opacity + hit-testing only -> zero canvas reflow)
            VStack(spacing: 0) {
                topHUDBar
                Spacer(minLength: 0)
                bottomHUDBar
            }
            .opacity(viewModel.isCleanMode ? 0 : 1)
            .allowsHitTesting(!viewModel.isCleanMode)
            .animation(cleanModeAnimation, value: viewModel.isCleanMode)
        }
        .background(palette.canvas.ignoresSafeArea())
        .toolbar(viewModel.isCleanMode ? .hidden : .visible, for: .navigationBar)
        .toolbar(viewModel.isCleanMode ? .hidden : .visible, for: .tabBar)
        .sheet(item: $viewModel.selectedAyahForSheet) { ayah in
            V2MushafTafsirAndShareView(
                ayah: ayah,
                tafsir: viewModel.tafsirAndTranslation(for: ayah),
                isBookmarked: viewModel.isBookmarked(page: ayah.page, ayahNumber: ayah.ayahNumber),
                palette: palette,
                useArabicIndicDigits: useArabicIndicDigits,
                onToggleBookmark: {
                    viewModel.toggleBookmark(ayah: ayah)
                }
            )
        }
    }

    // MARK: - Top HUD Chrome

    private var topHUDBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.activePageData.surahNameAr)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                Text(
                    DigitFormatter.format(
                        "Page \(viewModel.currentPage) • Juz \(viewModel.activePageData.juz)",
                        useArabicIndic: useArabicIndicDigits
                    )
                )
                .font(.caption2)
                .foregroundStyle(palette.secondaryInk)
                .atharMonospacedDigits()
            }

            Spacer(minLength: 8)

            // Reading Mode toggle (15-Line QPC1 vs Reflow Dynamic Type)
            Button {
                viewModel.toggleReadingMode()
            } label: {
                Image(systemName: viewModel.readingMode.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .frame(width: 34, height: 34)
                    .background(palette.canvas, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Toggle Reading Mode")

            // Hifz Hide/Reveal mode toggle
            Button {
                viewModel.toggleHifzMode()
            } label: {
                Image(systemName: viewModel.isHifzMode ? "eye.slash.fill" : "eye")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(viewModel.isHifzMode ? palette.activePrayerInk : palette.primaryInk)
                    .frame(width: 34, height: 34)
                    .background(
                        viewModel.isHifzMode ? palette.activePrayerHero : palette.canvas,
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Toggle Hifz Mode")

            // Page Bookmark toggle
            Button {
                viewModel.toggleBookmark()
            } label: {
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
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    // MARK: - Bottom HUD Chrome

    private var bottomHUDBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    viewModel.advancePage()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(viewModel.currentPage < V2MushafViewModel.maxPage ? palette.emeraldAccent : palette.secondaryInk)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.currentPage >= V2MushafViewModel.maxPage)
                .accessibilityLabel("Next Page")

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

                Button {
                    viewModel.retreatPage()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(viewModel.currentPage > V2MushafViewModel.minPage ? palette.emeraldAccent : palette.secondaryInk)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.currentPage <= V2MushafViewModel.minPage)
                .accessibilityLabel("Previous Page")
            }

            HStack(spacing: 10) {
                if let firstAyah = viewModel.activePageData.ayahs.first {
                    Button {
                        viewModel.selectedAyahForSheet = firstAyah
                    } label: {
                        Label("Tafsir & Share", systemImage: "text.book.closed.fill")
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
                    Button {
                        viewModel.revealAllHifzAyahsOnCurrentPage()
                    } label: {
                        Text("Reveal All")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.goldAccent)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    withAnimation(cleanModeAnimation) {
                        viewModel.toggleCleanMode()
                    }
                } label: {
                    Label("Clean", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(palette.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }
}
