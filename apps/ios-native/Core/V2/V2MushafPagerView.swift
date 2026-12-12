// ============================================================================
// V2MushafPagerView.swift — 120fps Full-Screen RTL 604-Page Mushaf Reader:
// - Supports Horizontal Slide (`V2MushafUIKitPagerRepresentable` .scroll),
//   Custom 120fps RTL Right-Spine Book Page Curl (`V2MushafBookPageTurnView`
//   over live `V2MushafPageCanvas`), and ~120ms Fast Fade (Reduce Motion).
// - Zero-reflow HUD overlay: single tap on center toggles top bar (Surah name
//   | Juz, Hizb, Quarter + settings) and bottom floating RTL scrubber without
//   mutating Mushaf canvas layout constraints.
// ============================================================================

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct V2MushafPagerView: View {
    public static let keepScreenAwakeStorageKey = "sadaqa.v2.mushaf.keepScreenAwake"

    @ObservedObject private var viewModel: V2MushafViewModel
    @ObservedObject private var l10n: V2L10n
    @ObservedObject private var audioPlayer: V2QuranAudioPlayer
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onClose: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(V2MushafPageTurnMode.storageKey) private var preferredTurnModeRaw: String = V2MushafPageTurnMode.horizontalSlide.rawValue
    @AppStorage(V2MushafReadingTheme.storageKey) private var readingThemeRaw: String = ""
    @AppStorage(V2MushafPagerView.keepScreenAwakeStorageKey) private var keepScreenAwake: Bool = false
    @State private var showSpineNavigator: Bool = false
    @State private var showMushafSettings: Bool = false
    @State private var showOfflineSearch: Bool = false
    @State private var scrubPreviewPage: Int? = nil
    @State private var isMushafVisible: Bool = false

    private var activeTheme: V2MushafReadingTheme {
        V2MushafReadingTheme.resolved(rawValue: readingThemeRaw, fallbackPalette: palette)
    }

    private var activePalette: AtharTheme.Palette {
        readingThemeRaw.isEmpty ? palette : activeTheme.palette
    }

    /// Strict lifecycle scoping for Keep Screen Awake: only active while Mushaf is visible and foregrounded.
    nonisolated public static func shouldDisableIdleTimer(keepScreenAwake: Bool, scenePhase: ScenePhase, isVisible: Bool) -> Bool {
        isVisible && keepScreenAwake && scenePhase == .active
    }

    private func syncIdleTimer() {
        #if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = Self.shouldDisableIdleTimer(
            keepScreenAwake: keepScreenAwake,
            scenePhase: scenePhase,
            isVisible: isMushafVisible
        )
        #endif
    }

    @MainActor
    public init(
        viewModel: V2MushafViewModel,
        l10n: V2L10n? = nil,
        audioPlayer: V2QuranAudioPlayer? = nil,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onClose: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.l10n = l10n ?? V2L10n()
        self.audioPlayer = audioPlayer ?? .shared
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
        let meta = V2MushafCatalog.rubQuarter(
            forPage: viewModel.currentPage,
            overrideHizb: viewModel.activePageData.hizb
        )
        let hizbQuarter = V2MushafCatalog.formattedHizbQuarterLabel(
            forPage: viewModel.currentPage,
            overrideHizb: viewModel.activePageData.hizb,
            isArabic: l10n.isArabic,
            useArabicIndicDigits: useArabicIndicDigits
        )
        let juzText = DigitFormatter.format("\(l10n.t(.mushafJuzLabel)) \(meta.juz)", useArabicIndic: useArabicIndicDigits)
        return "\(juzText) · \(hizbQuarter)"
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
                .overlay(alignment: .bottom) {
                    if shouldShowMiniAudioPlayer {
                        miniAudioPlayerBar
                            .padding(.horizontal, 12)
                            .padding(.bottom, viewModel.isCleanMode ? 12 : 148)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .animation(cleanModeAnimation, value: viewModel.isCleanMode)
                    }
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
                            palette: activePalette,
                            useArabicIndicDigits: useArabicIndicDigits
                        ) { targetPage in
                            viewModel.goToPage(targetPage)
                        }
                    }
                }
        }
        .background(activePalette.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            viewModel.setCleanMode(true)
            isMushafVisible = true
            syncIdleTimer()
        }
        .onChange(of: keepScreenAwake) { _, _ in
            syncIdleTimer()
        }
        .onChange(of: scenePhase) { _, _ in
            syncIdleTimer()
        }
        .onDisappear {
            isMushafVisible = false
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = false
            #endif
        }
        .onChange(of: audioPlayer.activeAyah?.page) { _, newPage in
            if let newPage, newPage != viewModel.currentPage {
                viewModel.goToPage(newPage)
            }
        }
        .sheet(isPresented: $showMushafSettings) {
            V2MushafSettingsSheet(
                viewModel: viewModel,
                l10n: l10n,
                preferredTurnModeRaw: $preferredTurnModeRaw,
                readingThemeRaw: $readingThemeRaw,
                keepScreenAwake: $keepScreenAwake,
                isReduceMotionEnabled: reduceMotion,
                palette: activePalette
            )
        }
        .sheet(isPresented: $showOfflineSearch) {
            V2MushafOfflineSearchSheet(
                viewModel: viewModel,
                l10n: l10n,
                palette: activePalette,
                useArabicIndicDigits: useArabicIndicDigits
            ) { page in
                showOfflineSearch = false
                viewModel.goToPage(page)
            }
        }
        .sheet(item: $viewModel.selectedAyahForSheet) { ayah in
            V2MushafTafsirAndShareView(
                ayah: ayah,
                tafsir: viewModel.tafsirAndTranslation(for: ayah),
                isBookmarked: viewModel.isBookmarked(page: ayah.page, ayahNumber: ayah.ayahNumber),
                highlightHex: viewModel.highlightHex(for: ayah.ayahNumber),
                existingNote: viewModel.ayahNote(for: ayah),
                l10n: l10n,
                palette: activePalette,
                useArabicIndicDigits: useArabicIndicDigits,
                onToggleBookmark: { viewModel.toggleBookmark(ayah: ayah) },
                onSelectHighlight: { hex in viewModel.setHighlight(hex: hex, for: ayah.ayahNumber) },
                onSaveNote: { text in _ = viewModel.upsertAyahNote(for: ayah, text: text) },
                onDeleteNote: { viewModel.deleteAyahNote(for: ayah) },
                onPlayAyah: {
                    viewModel.selectedAyahForSheet = nil
                    audioPlayer.playAyah(ayah)
                },
                onPlayContinuous: {
                    viewModel.selectedAyahForSheet = nil
                    startContinuousPlayback(startingAt: ayah)
                }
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
                activePalette.canvas.ignoresSafeArea()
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
                palette: activePalette,
                useArabicIndicDigits: useArabicIndicDigits,
                isActiveOrPrefetchWindow: true,
                onToggleCleanMode: toggleHUD,
                onSelectAyah: { ayah in viewModel.selectedAyahForSheet = ayah },
                onLongPressSpine: { showSpineNavigator = true }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle()
                .fill(activePalette.border.opacity(0.85))
                .frame(width: 1)
                .padding(.vertical, 12)

            if pair.leftPage != pair.rightPage {
                V2MushafPageCanvas(
                    viewModel: viewModel,
                    pageData: leftData,
                    palette: activePalette,
                    useArabicIndicDigits: useArabicIndicDigits,
                    isActiveOrPrefetchWindow: true,
                    onToggleCleanMode: toggleHUD,
                    onSelectAyah: { ayah in viewModel.selectedAyahForSheet = ayah },
                    onLongPressSpine: { showSpineNavigator = true }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                activePalette.canvas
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
        switch effectiveTurnMode {
        case .fastFade:
            fastFadePagerBody
        case .pageCurl:
            V2MushafBookPageTurnView(
                viewModel: viewModel,
                palette: activePalette,
                useArabicIndicDigits: useArabicIndicDigits,
                onToggleCleanMode: toggleHUD,
                onSelectAyah: { ayah in viewModel.selectedAyahForSheet = ayah },
                onLongPressSpine: { showSpineNavigator = true }
            )
            .id(V2MushafPageTurnMode.pageCurl)
        case .horizontalSlide:
            #if canImport(UIKit)
            V2MushafUIKitPagerRepresentable(
                viewModel: viewModel,
                mode: .horizontalSlide,
                palette: activePalette,
                useArabicIndicDigits: useArabicIndicDigits,
                onToggleCleanMode: toggleHUD,
                onSelectAyah: { ayah in viewModel.selectedAyahForSheet = ayah },
                onLongPressSpine: { showSpineNavigator = true }
            )
            .id(V2MushafPageTurnMode.horizontalSlide)
            #else
            fastFadePagerBody
            #endif
        }
    }

    /// ~120ms opacity cross-dissolve with zero lateral translation (also auto-used for Reduce Motion).
    private var fastFadePagerBody: some View {
        ZStack {
            V2MushafPageCanvas(
                viewModel: viewModel,
                pageData: viewModel.activePageData,
                palette: activePalette,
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

    // MARK: - Decluttered Top HUD Chrome (ONLY Back, Surah Title, Bookmark / Share)

    private var topHUDBar: some View {
        let surahTitle = viewModel.activePageData.surahNameAr.isEmpty
            ? V2MushafCatalog.surah(forPage: viewModel.currentPage).nameAr
            : viewModel.activePageData.surahNameAr
        let marked = viewModel.isBookmarked(page: viewModel.currentPage)
        let hasSajdah = V2MushafCatalog.pageContainsSajdah(viewModel.activePageData)
        let pageNotesCount = viewModel.ayahNotes(onPage: viewModel.currentPage).count

        return HStack(spacing: 8) {
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: l10n.isArabic ? "chevron.right" : "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(activePalette.goldAccent)
                        .frame(width: 34, height: 34)
                        .background(activePalette.canvas, in: Circle())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.isArabic ? "العودة للمصحف" : "Back to Hub")
            }

            Button { showSpineNavigator = true } label: {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(surahTitle)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(activePalette.primaryInk)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(activePalette.goldAccent)
                        if hasSajdah {
                            HStack(spacing: 3) {
                                Text("۩")
                                    .font(.caption2.weight(.bold))
                                Text(l10n.t(.mushafSajdahBadge))
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundStyle(activePalette.goldAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(activePalette.canvas, in: Capsule())
                            .overlay(Capsule().strokeBorder(activePalette.goldAccent.opacity(0.5), lineWidth: 0.8))
                            .accessibilityLabel(l10n.t(.mushafSajdahTilawah))
                        }
                        if pageNotesCount > 0 {
                            HStack(spacing: 3) {
                                Image(systemName: "note.text")
                                    .font(.system(size: 9, weight: .bold))
                                Text(DigitFormatter.format("\(pageNotesCount)", useArabicIndic: useArabicIndicDigits))
                                    .font(.system(size: 10, weight: .bold))
                                    .atharMonospacedDigits()
                            }
                            .foregroundStyle(activePalette.goldAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(activePalette.canvas, in: Capsule())
                            .overlay(Capsule().strokeBorder(activePalette.goldAccent.opacity(0.5), lineWidth: 0.8))
                            .accessibilityLabel("\(l10n.t(.notesOnPageBadge)): \(pageNotesCount)")
                        }
                    }
                    Text(hudLocationSubtitle)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(activePalette.secondaryInk)
                        .lineLimit(1)
                        .atharMonospacedDigits()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(l10n.isArabic ? "فهرس السور والأجزاء" : "Surah & Juz Navigator")

            if let firstAyah = viewModel.activePageData.ayahs.first {
                Button { viewModel.selectedAyahForSheet = firstAyah } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(activePalette.primaryInk)
                        .frame(width: 34, height: 34)
                        .background(activePalette.canvas, in: Circle())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.isArabic ? "مشاركة وتفسير" : "Share & Tafsir")
            }

            Button { viewModel.toggleBookmark() } label: {
                Image(systemName: marked ? "bookmark.fill" : "bookmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(marked ? activePalette.goldAccent : activePalette.primaryInk)
                    .frame(width: 34, height: 34)
                    .background(activePalette.canvas, in: Circle())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(l10n.isArabic ? "علامة مرجعية" : "Bookmark Page")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(activePalette.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(activePalette.border, lineWidth: 1))
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    // MARK: - Bottom Thumb-Zone Stack (12pt above bottom safe area, zero reflow)

    private func bottomHUDBar(isTwoPageSpread: Bool) -> some View {
        let _ = isTwoPageSpread
        let previewPage = scrubPreviewPage ?? viewModel.currentPage
        let previewSurah = V2MushafScrubberMath.shortSurahName(forPage: previewPage, isArabic: l10n.isArabic)
        let previewSnippet = viewModel.ayahPreviewSnippet(forPage: previewPage, maxWords: 6)
        let marked = viewModel.isBookmarked(page: viewModel.currentPage)

        return VStack(spacing: 8) {
            // 1. Floating Ayah Preview Bubble + 1-tap Green Undo-Jump Back button
            if scrubPreviewPage != nil || viewModel.undoJumpAnchorPage != nil {
                HStack(spacing: 8) {
                    if let anchor = viewModel.undoJumpAnchorPage {
                        Button {
                            viewModel.undoJump()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.caption.weight(.bold))
                                Text(DigitFormatter.format(
                                    l10n.isArabic ? "ص \(anchor)" : "p. \(anchor)",
                                    useArabicIndic: useArabicIndicDigits
                                ))
                                .font(.caption.weight(.bold))
                                .atharMonospacedDigits()
                            }
                            .foregroundStyle(activePalette.activePrayerInk)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(activePalette.activePrayerHero, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(l10n.isArabic ? "العودة للصفحة السابقة" : "Undo Jump Back")
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(previewSnippet)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(activePalette.primaryInk)
                            .lineLimit(1)
                            .environment(\.layoutDirection, .rightToLeft)
                        Text(DigitFormatter.format(
                            l10n.isArabic ? "\(previewSurah) · ص \(previewPage)" : "\(previewSurah) · p. \(previewPage)",
                            useArabicIndic: useArabicIndicDigits
                        ))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(activePalette.goldAccent)
                        .atharMonospacedDigits()
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(activePalette.surface.opacity(0.96), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(activePalette.border, lineWidth: 1))
                }
                .environment(\.layoutDirection, l10n.layoutDirection)
            }

            // 2. 120fps RTL Canvas Ruler Tick Scrubber + Bottom Control Bar
            VStack(spacing: 10) {
                V2MushafScrubberView(
                    currentPage: viewModel.currentPage,
                    l10n: l10n,
                    palette: activePalette,
                    useArabicIndicDigits: useArabicIndicDigits,
                    bookmarkedPages: viewModel.bookmarkedPages,
                    onPreviewPageChanged: { page in
                        scrubPreviewPage = page
                    },
                    onCommitPage: { targetPage in
                        scrubPreviewPage = nil
                        viewModel.goToPage(targetPage)
                    }
                )

                // 3. Bottom Control Bar: Reading Settings capsule + Offline FTS5 Search + Bookmark
                HStack(spacing: 10) {
                    Button { showMushafSettings = true } label: {
                        Label(
                            l10n.isArabic ? "إعدادات القراءة" : "Reading Settings",
                            systemImage: "slider.horizontal.3"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(activePalette.primaryInk)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(activePalette.canvas, in: Capsule())
                        .overlay(Capsule().strokeBorder(activePalette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(l10n.t(.mushafSettingsTitle))

                    Spacer(minLength: 4)

                    if V2ReleaseTrain.isV11AudioReciterEnabled {
                        Button {
                            if audioPlayer.isPlaying {
                                audioPlayer.togglePlayPause()
                            } else if let firstAyah = viewModel.activePageData.ayahs.first {
                                startContinuousPlayback(startingAt: firstAyah)
                            }
                        } label: {
                            Image(systemName: audioPlayer.isPlaying ? "pause.fill" : "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(audioPlayer.isPlaying ? activePalette.emeraldAccent : activePalette.primaryInk)
                                .frame(width: 36, height: 36)
                                .background(activePalette.canvas, in: Circle())
                                .overlay(Circle().strokeBorder(activePalette.border, lineWidth: 1))
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(l10n.isArabic ? "تشغيل التلاوة" : "Play Recitation")
                    }

                    Button { showOfflineSearch = true } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(activePalette.primaryInk)
                            .frame(width: 36, height: 36)
                            .background(activePalette.canvas, in: Circle())
                            .overlay(Circle().strokeBorder(activePalette.border, lineWidth: 1))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(l10n.isArabic ? "بحث في القرآن" : "Offline Quran Search")

                    Button { viewModel.toggleBookmark() } label: {
                        Image(systemName: marked ? "bookmark.fill" : "bookmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(marked ? activePalette.goldAccent : activePalette.primaryInk)
                            .frame(width: 36, height: 36)
                            .background(activePalette.canvas, in: Circle())
                            .overlay(Circle().strokeBorder(activePalette.border, lineWidth: 1))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(l10n.isArabic ? "حفظ علامة" : "Toggle Bookmark")
                }
                .environment(\.layoutDirection, l10n.layoutDirection)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(activePalette.surface.opacity(0.96), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(activePalette.border, lineWidth: 1))
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    // MARK: - V1.0 Floating Mini Audio Player

    private var shouldShowMiniAudioPlayer: Bool {
        V2ReleaseTrain.isV11AudioReciterEnabled &&
        (audioPlayer.activeAyah != nil || audioPlayer.isLoading || audioPlayer.errorMessage != nil)
    }

    private func startContinuousPlayback(startingAt ayah: V2MushafAyah) {
        let pageAyahs = viewModel.pageData(for: ayah.page).ayahs
        audioPlayer.playContinuous(startingAt: ayah, pageAyahs: pageAyahs) { [viewModel] in
            let nextPage = viewModel.currentPage + 1
            guard nextPage <= V2MushafViewModel.maxPage else { return nil }
            viewModel.goToPage(nextPage)
            let nextAyahs = viewModel.pageData(for: nextPage).ayahs
            return nextAyahs.isEmpty ? nil : nextAyahs
        }
    }

    private var miniAudioPlayerBar: some View {
        let ayahLabel: String = {
            guard let ayah = audioPlayer.activeAyah else { return l10n.isArabic ? "التلاوة" : "Recitation" }
            let raw = l10n.isArabic ? "\(ayah.surahNameAr) \(ayah.surah):\(ayah.numberInSurah)" : "\(ayah.surahNameEn) \(ayah.surah):\(ayah.numberInSurah)"
            return DigitFormatter.format(raw, useArabicIndic: useArabicIndicDigits)
        }()
        let reciterName = l10n.isArabic ? audioPlayer.selectedReciter.nameAr : audioPlayer.selectedReciter.nameEn

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(V2QuranAudioPlayer.reciters) { reciter in
                        Button { audioPlayer.selectReciter(reciter.id) } label: {
                            let name = l10n.isArabic ? reciter.nameAr : reciter.nameEn
                            if reciter.id == audioPlayer.selectedReciterId { Label(name, systemImage: "checkmark") } else { Text(name) }
                        }
                    }
                } label: {
                    Image(systemName: "person.wave.2.fill").font(.caption.weight(.semibold)).foregroundStyle(activePalette.emeraldAccent)
                        .frame(width: 30, height: 30).background(activePalette.canvas, in: Circle())
                        .overlay(Circle().strokeBorder(activePalette.border, lineWidth: 1))
                }
                .accessibilityLabel(l10n.isArabic ? "اختيار القارئ" : "Select Reciter")

                VStack(alignment: .leading, spacing: 1) {
                    Text(ayahLabel).font(.caption.weight(.bold)).foregroundStyle(activePalette.primaryInk).lineLimit(1)
                    Text(reciterName).font(.caption2).foregroundStyle(activePalette.secondaryInk).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button { audioPlayer.playPrevious() } label: {
                    Image(systemName: "backward.end.fill").font(.caption.weight(.bold)).foregroundStyle(activePalette.primaryInk).frame(width: 28, height: 28)
                }.buttonStyle(.plain).accessibilityLabel(l10n.isArabic ? "الآية السابقة" : "Previous Ayah")

                Button { audioPlayer.togglePlayPause() } label: {
                    Group {
                        if audioPlayer.isLoading { ProgressView().controlSize(.mini).tint(activePalette.activePrayerInk) }
                        else { Image(systemName: audioPlayer.isPlaying ? "pause.fill" : "play.fill").font(.caption.weight(.bold)).foregroundStyle(activePalette.activePrayerInk) }
                    }
                    .frame(width: 32, height: 32).background(activePalette.emeraldAccent, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel(audioPlayer.isPlaying ? (l10n.isArabic ? "إيقاف مؤقت" : "Pause") : (l10n.isArabic ? "تشغيل" : "Play"))

                Button { audioPlayer.playNext() } label: {
                    Image(systemName: "forward.end.fill").font(.caption.weight(.bold)).foregroundStyle(activePalette.primaryInk).frame(width: 28, height: 28)
                }.buttonStyle(.plain).accessibilityLabel(l10n.isArabic ? "الآية التالية" : "Next Ayah")

                Button { audioPlayer.stop() } label: {
                    Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(activePalette.secondaryInk).frame(width: 26, height: 26)
                }.buttonStyle(.plain).accessibilityLabel(l10n.isArabic ? "إغلاق المشغل" : "Close Player")
            }

            HStack(spacing: 8) {
                Menu {
                    ForEach(V2QuranPlaybackSpeed.allCases) { speed in
                        Button { audioPlayer.setPlaybackSpeed(speed) } label: {
                            let label = speed.formattedLabel(useArabicIndic: useArabicIndicDigits)
                            if speed == audioPlayer.playbackSpeed {
                                Label(label, systemImage: "checkmark")
                            } else {
                                Text(label)
                            }
                        }
                    }
                } label: {
                    let isCustomSpeed = audioPlayer.playbackSpeed != .x100
                    HStack(spacing: 4) {
                        Image(systemName: "gauge.with.needle")
                            .font(.system(size: 10, weight: .semibold))
                        Text(audioPlayer.playbackSpeed.formattedLabel(useArabicIndic: useArabicIndicDigits))
                            .font(.caption2.weight(.bold))
                            .atharMonospacedDigits()
                    }
                    .foregroundStyle(isCustomSpeed ? activePalette.emeraldAccent : activePalette.primaryInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(activePalette.canvas, in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(
                            isCustomSpeed ? activePalette.emeraldAccent.opacity(0.6) : activePalette.border,
                            lineWidth: 1
                        )
                    )
                }
                .accessibilityLabel(l10n.t(.mushafAudioSpeed))

                Menu {
                    ForEach(V2QuranAyahRepeatMode.allCases) { mode in
                        Button { audioPlayer.setRepeatMode(mode) } label: {
                            let label = mode.displayLabel(isArabic: l10n.isArabic, useArabicIndic: useArabicIndicDigits)
                            if mode == audioPlayer.repeatMode {
                                Label(label, systemImage: "checkmark")
                            } else {
                                Text(label)
                            }
                        }
                    }
                } label: {
                    let isRepeating = audioPlayer.repeatMode != .off
                    let badge = audioPlayer.repeatBadgeText(useArabicIndic: useArabicIndicDigits)
                    HStack(spacing: 4) {
                        Image(systemName: audioPlayer.repeatMode == .infinite ? "repeat.1" : "repeat")
                            .font(.system(size: 10, weight: .semibold))
                        Text(badge ?? audioPlayer.repeatMode.shortLabel(useArabicIndic: useArabicIndicDigits))
                            .font(.caption2.weight(.bold))
                            .atharMonospacedDigits()
                    }
                    .foregroundStyle(isRepeating ? activePalette.goldAccent : activePalette.primaryInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(activePalette.canvas, in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(
                            isRepeating ? activePalette.goldAccent.opacity(0.65) : activePalette.border,
                            lineWidth: 1
                        )
                    )
                }
                .accessibilityLabel(l10n.t(.mushafAudioRepeat))

                Spacer(minLength: 0)
            }

            if let err = audioPlayer.errorMessage {
                Text(err).font(.caption2.weight(.medium)).foregroundStyle(activePalette.goldAccent).lineLimit(2)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(activePalette.surface.opacity(0.97), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(activePalette.border, lineWidth: 1))
        .environment(\.colorScheme, activeTheme.colorScheme)
        .environment(\.layoutDirection, l10n.layoutDirection)
    }
}

// MARK: - Compact Offline FTS5 Quran Search Sheet

private struct V2MushafOfflineSearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: V2MushafViewModel
    @ObservedObject var l10n: V2L10n
    let palette: AtharTheme.Palette
    let useArabicIndicDigits: Bool
    let onSelectPage: (Int) -> Void

    @State private var query: String = ""
    @State private var results: [CoreAyahSearchHit] = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(palette.secondaryInk)
                    TextField(
                        l10n.isArabic ? "ابحث في آيات القرآن..." : "Search Quran offline...",
                        text: $query
                    )
                    .foregroundStyle(palette.primaryInk)
                    .submitLabel(.search)
                    .onChange(of: query) { _, newValue in
                        results = viewModel.searchAyahs(query: newValue, limit: 30)
                    }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            results = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(palette.secondaryInk)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                .padding(.horizontal, 16)
                .padding(.top, 8)

                if results.isEmpty {
                    Spacer()
                    Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                         ? (l10n.isArabic ? "بحث فوري غير متصل في جميع آيات المصحف" : "Instant offline search across all ayahs")
                         : (l10n.isArabic ? "لا توجد نتائج مطابقة" : "No matching ayahs"))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Spacer()
                } else {
                    List(results) { hit in
                        let surah = V2MushafCatalog.surah(forPage: Int(hit.page))
                        Button {
                            onSelectPage(Int(hit.page))
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(hit.textUthmani)
                                    .font(V2MushafTypography.uthmaniFont(size: 18))
                                    .foregroundStyle(palette.primaryInk)
                                    .lineLimit(2)
                                    .environment(\.layoutDirection, .rightToLeft)
                                HStack {
                                    Text(l10n.isArabic ? surah.nameAr : surah.nameEn)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(palette.goldAccent)
                                    Spacer()
                                    Text(DigitFormatter.format(
                                        l10n.isArabic ? "آية \(hit.numberInSurah) · ص \(hit.page)" : "Ayah \(hit.numberInSurah) · p. \(hit.page)",
                                        useArabicIndic: useArabicIndicDigits
                                    ))
                                    .font(.caption2)
                                    .foregroundStyle(palette.secondaryInk)
                                    .atharMonospacedDigits()
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowBackground(palette.surface)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle(l10n.isArabic ? "بحث في المصحف" : "Quran Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(l10n.t(.done)) { dismiss() }
                        .foregroundStyle(palette.goldAccent)
                }
            }
        }
        .environment(\.layoutDirection, l10n.layoutDirection)
        .presentationDetents([.medium, .large])
    }
}
