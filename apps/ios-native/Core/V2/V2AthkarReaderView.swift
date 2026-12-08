// ============================================================================
// V2AthkarReaderView.swift — Wave 2.6B Full-Bleed Zero-Scroll Athkar Reader:
// - Full-bleed single-Thikr-per-page RTL canvas (Emerald #0C1813 + Gold #D4B56A
//   in Dark / Warm Paper #F7F4EC + #85651E in Light)
// - Dynamic CoreText fitting (>=22pt floor, long-tail/AX scroll + bottom fade)
// - Tap-anywhere counting with 20pt leading/trailing edge exclusion for system swipe
// - Minimal #13241C bottom slab with 1px specular hairline, Replay/Favorite/Share,
//   and raised (+6pt) center gold-rimmed Counter Ring
// - Snappy 200ms Mint (#A7E8B5) hold (fast-tap skips hold & advances immediately)
//   -> 420ms critically-damped RTL spring auto-advance -> calm Peak-End summary
// ============================================================================

import SwiftUI

// MARK: - RTL Transition Direction Policy

public enum V2AthkarNavigationDirection: Equatable, Sendable {
    case next
    case previous
}

public enum V2AthkarRTLTransitionPolicy {
    public static func pushEdge(for direction: V2AthkarNavigationDirection, layoutDirection: LayoutDirection) -> Edge {
        switch (layoutDirection, direction) {
        case (.rightToLeft, .next): return .trailing
        case (.rightToLeft, .previous): return .leading
        case (.leftToRight, .next): return .trailing
        case (.leftToRight, .previous): return .leading
        @unknown default: return direction == .next ? .trailing : .leading
        }
    }

    public static func cardTransition(
        direction: V2AthkarNavigationDirection,
        layoutDirection: LayoutDirection,
        reduceMotion: Bool
    ) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .push(from: pushEdge(for: direction, layoutDirection: layoutDirection))
    }
}

// MARK: - Full-Bleed Athkar Reader View

public struct V2AthkarReaderView: View {
    @ObservedObject private var viewModel: V2AthkarViewModel
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.displayScale) private var displayScale

    @State private var tapGuard = V2TapDebounceGuard()
    @State private var lightTapFeedbackCount: Int = 0
    @State private var successFeedbackCount: Int = 0
    @State private var autoAdvanceSelectionCount: Int = 0
    @State private var checkmarkBounceCount: Int = 0
    @State private var numeralScale: CGFloat = 1.0
    @State private var pendingAdvanceTask: Task<Void, Never>?
    @State private var cachedSession: V2AthkarActiveSession?
    @State private var navigationDirection: V2AthkarNavigationDirection = .next

    public init(viewModel: V2AthkarViewModel, palette: AtharTheme.Palette, useArabicIndicDigits: Bool) {
        self.viewModel = viewModel
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        _cachedSession = State(initialValue: viewModel.activeSession)
    }

    private var language: V2AppLanguagePreference { V2AppLanguagePreference(rawValue: appLanguageCode) ?? .arabic }
    private var isArabic: Bool { language == .arabic }
    private func label(_ ar: String, _ en: String) -> String { isArabic ? ar : en }
    private var effectiveSession: V2AthkarActiveSession? { viewModel.activeSession ?? cachedSession }

    private var cardTransition: AnyTransition {
        V2AthkarRTLTransitionPolicy.cardTransition(
            direction: navigationDirection,
            layoutDirection: language.layoutDirection,
            reduceMotion: reduceMotion
        )
    }

    /// 420ms critically-damped spring (crossfade on Reduce Motion).
    private var cardAdvanceAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.20) : .spring(duration: 0.42, bounce: 0.0)
    }

    public var body: some View {
        VStack(spacing: 0) {
            if viewModel.isPresentingCompletionSummary, let summary = viewModel.completionSummary {
                V2AthkarPeakEndView(
                    summary: summary,
                    completedItemsText: viewModel.formattedNumber(summary.completedItemsCount, useArabicIndic: useArabicIndicDigits),
                    totalRecitationsText: viewModel.formattedNumber(summary.totalRecitationsCount, useArabicIndic: useArabicIndicDigits),
                    palette: palette,
                    language: language,
                    reduceMotion: reduceMotion,
                    onDone: dismissCleanly
                )
                .padding(.horizontal, 20)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            } else if let session = effectiveSession {
                minimalTopBar(for: session)

                if session.items.indices.contains(viewModel.currentIndex) {
                    let activeItem = session.items[viewModel.currentIndex]
                    ZStack {
                        fullBleedDhikrPage(for: activeItem)
                            .id(activeItem.id)
                            .transition(cardTransition)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .animation(cardAdvanceAnimation, value: viewModel.currentIndex)
                    .simultaneousGesture(horizontalPagingGesture(total: session.items.count))

                    let completed = viewModel.completedCount(for: activeItem)
                    let remaining = viewModel.remainingCount(for: activeItem)
                    V2AthkarBottomBar(
                        remaining: remaining,
                        remainingLabel: viewModel.formattedNumber(remaining, useArabicIndic: useArabicIndicDigits),
                        progress: Double(completed) / Double(max(1, activeItem.countTarget)),
                        isDone: viewModel.isItemCompleted(activeItem),
                        isFavorite: viewModel.isFavorite(itemId: activeItem.id),
                        shareCardContent: V2GhaythShareCardContent.thikr(
                            activeItem,
                            categoryLabel: isArabic ? session.titleAr : session.titleEn
                        ),
                        numeralScale: numeralScale,
                        checkmarkBounceCount: checkmarkBounceCount,
                        palette: palette,
                        language: language,
                        reduceMotion: reduceMotion,
                        displayScale: displayScale,
                        onReplay: {
                            cancelAutoAdvanceHold()
                            viewModel.resetCurrentItem()
                        },
                        onTapRing: handleCanvasOrRingTap,
                        onToggleFavorite: {
                            viewModel.toggleFavorite(itemId: activeItem.id)
                        }
                    )
                }
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .environment(\.layoutDirection, language.layoutDirection)
        .sensoryFeedback(.impact(weight: .light), trigger: lightTapFeedbackCount)
        .sensoryFeedback(.success, trigger: successFeedbackCount)
        .sensoryFeedback(.selection, trigger: autoAdvanceSelectionCount)
        .animation(cardAdvanceAnimation, value: viewModel.isPresentingCompletionSummary)
        .onChange(of: viewModel.activeSession) { _, newSession in
            if let newSession { cachedSession = newSession }
        }
        .onDisappear { cancelAutoAdvanceHold() }
    }

    // MARK: - Top Minimal Bar + 1pt RTL Hairline Progress

    private func minimalTopBar(for session: V2AthkarActiveSession) -> some View {
        let progress = min(max(viewModel.activeSessionProgress(), 0), 1)
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { dismissCleanly() } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(V2L10n.text(.done, language: language))

                Text(isArabic ? session.titleAr : session.titleEn)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)

                Text(viewModel.formattedStep(useArabicIndic: useArabicIndicDigits))
                    .font(.caption.weight(.bold))
                    .atharMonospacedDigits()
                    .foregroundStyle(palette.goldAccent)
                    .contentTransition(.numericText())
                    .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: viewModel.currentIndex)
                    .frame(minWidth: 44, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(palette.border.opacity(0.55))
                    Rectangle()
                        .fill(palette.goldAccent)
                        .frame(width: geo.size.width * CGFloat(progress))
                        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.0), value: progress)
                }
            }
            .frame(height: 1)
        }
    }

    // MARK: - Full-Bleed Zero-Scroll Canvas (with Long-Tail / AX Scroll Fallback)

    private func fullBleedDhikrPage(for item: V2AthkarItem) -> some View {
        let isQuranic = V2AthkarQuranFormatter.containsQuranicBlock(item.textAr)
        let remaining = viewModel.remainingCount(for: item)

        return GeometryReader { geo in
            let horizontalPadding: CGFloat = 24
            let expandedFooter = (viewModel.showTranslation && !item.translationEn.isEmpty)
                || (viewModel.showTransliteration && !item.transliteration.isEmpty)
            let fitArea = V2AthkarTextFitter.fitArea(for: geo.size, hasExpandedFooter: expandedFooter, horizontalPadding: horizontalPadding)
            let fit = V2AthkarTextFitter.fitCached(thikrID: item.id, text: item.textAr, isQuranic: isQuranic, availableSize: fitArea, dynamicTypeSize: dynamicTypeSize)

            Group {
                if fit.requiresVerticalScroll {
                    ScrollView(.vertical, showsIndicators: false) {
                        dhikrTextStack(item: item, isQuranic: isQuranic, fit: fit)
                            .padding(.horizontal, horizontalPadding)
                            .padding(.top, 20)
                            .padding(.bottom, 44)
                            .frame(maxWidth: .infinity)
                    }
                    .overlay(alignment: .bottom) {
                        LinearGradient(
                            colors: [palette.canvas.opacity(0), palette.canvas],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 36)
                        .allowsHitTesting(false)
                    }
                } else {
                    VStack(spacing: 0) {
                        Spacer(minLength: 12)
                        dhikrTextStack(item: item, isQuranic: isQuranic, fit: fit)
                            .padding(.horizontal, horizontalPadding)
                        Spacer(minLength: 16)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture(coordinateSpace: .local).onEnded { value in
                    guard V2AthkarTapZonePolicy.isCountTapAllowed(locationX: value.location.x, containerWidth: geo.size.width) else { return }
                    handleCanvasOrRingTap()
                }
            )
            .onAppear { prefetchNeighbors(containerSize: geo.size) }
            .onChange(of: viewModel.currentIndex) { _, _ in prefetchNeighbors(containerSize: geo.size) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            label(
                "\(item.titleAr). المتبقي \(remaining) من \(item.countTarget). اضغط للعد.",
                "\(item.titleEn). \(remaining) remaining of \(item.countTarget). Tap to count."
            )
        )
    }

    private func dhikrTextStack(item: V2AthkarItem, isQuranic: Bool, fit: V2AthkarTextFitResult) -> some View {
        let hasFadl = !item.translationEn.isEmpty
        let hasTranslit = !item.transliteration.isEmpty

        return VStack(spacing: 16) {
            if isQuranic {
                Text(V2AthkarQuranFormatter.attributedDhikrText(
                    item.textAr,
                    quranFontSize: fit.fontSize,
                    hadithFontSize: max(V2AthkarTextFitter.minFontSize, fit.fontSize - 2),
                    inkColor: palette.mushafInk,
                    secondaryInkColor: palette.secondaryInk,
                    goldColor: palette.mushafRosette
                ))
                .multilineTextAlignment(.center)
                .lineSpacing(fit.lineSpacing)
                .environment(\.layoutDirection, .rightToLeft)
                .frame(maxWidth: .infinity)
            } else {
                Text(item.textAr)
                    .font(.system(size: fit.fontSize, weight: .semibold))
                    .foregroundStyle(palette.primaryInk)
                    .multilineTextAlignment(.center)
                    .lineSpacing(fit.lineSpacing)
                    .environment(\.layoutDirection, .rightToLeft)
                    .frame(maxWidth: .infinity)
            }

            if viewModel.showTransliteration && hasTranslit {
                Text(item.transliteration)
                    .font(.footnote.italic())
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.center)
            }

            if viewModel.showTranslation && hasFadl {
                Text(item.translationEn)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            VStack(spacing: 6) {
                if !item.sourceAr.isEmpty {
                    Text(isArabic || item.sourceEn.isEmpty ? item.sourceAr : "\(item.sourceAr) · \(item.sourceEn)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.goldAccent.opacity(0.85))
                        .multilineTextAlignment(.center)
                }

                if hasFadl || hasTranslit {
                    HStack(spacing: 8) {
                        if hasFadl {
                            mutedTogglePill(title: label("الفضل", "Virtue / Source"), isOn: viewModel.showTranslation) {
                                viewModel.showTranslation.toggle()
                            }
                        }
                        if hasTranslit {
                            mutedTogglePill(title: label("النطق", "Transliteration"), isOn: viewModel.showTransliteration) {
                                viewModel.showTransliteration.toggle()
                            }
                        }
                    }
                }
            }
            .padding(.top, 4)
        }
    }

    private func mutedTogglePill(title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isOn ? palette.goldAccent : palette.secondaryInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(palette.surface.opacity(0.75), in: Capsule())
                .overlay(Capsule().strokeBorder(isOn ? palette.goldAccent.opacity(0.45) : palette.border, lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Gestures, Tap Counting & Snappy 200ms Mint Auto-Advance

    private func horizontalPagingGesture(total: Int) -> some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .local)
            .onChanged { _ in
                if viewModel.hasPendingAutoAdvance { cancelAutoAdvanceHold() }
            }
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > abs(dy) * 1.35, abs(dx) >= 44 else { return }
                let goNext = isArabic ? (dx > 0) : (dx < 0)
                navigateToIndex(viewModel.currentIndex + (goNext ? 1 : -1), total: total)
            }
    }

    private func handleCanvasOrRingTap() {
        // Fast-tap during the 200ms Mint hold skips remaining hold and advances immediately.
        if viewModel.hasPendingAutoAdvance {
            commitAutoAdvanceImmediately()
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        guard tapGuard.shouldAcceptTap(at: now, isAppActive: scenePhase == .active) else { return }
        guard let event = viewModel.tapCurrentItem(deferAutoAdvance: true) else { return }

        switch event {
        case .tap:
            lightTapFeedbackCount += 1
            pulseCounterNumeral()
        case .itemCompleted, .collectionCompleted:
            tapGuard.recordCompletion(at: now)
            successFeedbackCount += 1
            if !reduceMotion { checkmarkBounceCount += 1 }
            scheduleAutoAdvanceAfterHold()
        }
    }

    private func pulseCounterNumeral() {
        guard !reduceMotion else { return }
        withAnimation(.spring(response: 0.16, dampingFraction: 0.78)) { numeralScale = 1.14 }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 90_000_000)
            withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) { numeralScale = 1.0 }
        }
    }

    private func scheduleAutoAdvanceAfterHold() {
        pendingAdvanceTask?.cancel()
        let holdNanos = UInt64(V2AthkarViewModel.completionBeatDuration * 1_000_000_000)
        pendingAdvanceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: holdNanos)
            guard !Task.isCancelled else { return }
            commitAutoAdvanceImmediately()
        }
    }

    private func commitAutoAdvanceImmediately() {
        pendingAdvanceTask?.cancel()
        pendingAdvanceTask = nil
        guard viewModel.hasPendingAutoAdvance else { return }
        navigationDirection = .next
        autoAdvanceSelectionCount += 1
        withAnimation(cardAdvanceAnimation) { _ = viewModel.commitPendingAutoAdvance() }
    }

    private func cancelAutoAdvanceHold() {
        pendingAdvanceTask?.cancel()
        pendingAdvanceTask = nil
        viewModel.cancelPendingAutoAdvance()
    }

    private func dismissCleanly() {
        cancelAutoAdvanceHold()
        dismiss()
    }

    private func prefetchNeighbors(containerSize: CGSize) {
        guard let session = effectiveSession else { return }
        V2AthkarTextFitter.prefetchAdjacent(
            items: session.items, around: viewModel.currentIndex, containerSize: containerSize,
            dynamicTypeSize: dynamicTypeSize, showTranslation: viewModel.showTranslation, showTransliteration: viewModel.showTransliteration
        )
    }

    private func navigateToIndex(_ target: Int, total: Int) {
        guard target >= 0, target < total, target != viewModel.currentIndex else { return }
        cancelAutoAdvanceHold()
        navigationDirection = target > viewModel.currentIndex ? .next : .previous
        withAnimation(cardAdvanceAnimation) {
            viewModel.currentIndex = target
        }
    }
}
