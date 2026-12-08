// ============================================================================
// V2AthkarReaderView.swift — Wave 2.3A Focused Athkar Reader:
// - Unified auto-advance across ALL cards (including Quranic & scrollable)
// - 400ms .symbolEffect(.bounce) checkmark beat + .sensoryFeedback(.success/.increase)
// - Critically-damped RTL .transition(.push(from: .trailing)) for Next and
//   .push(from: .leading) for Previous (crossfade on Reduce Motion)
// - Calm Peak-End completion view without premature nil-session dismiss flash
// - Concentric corner radii & WCAG AA contrast in Light (#85651E) and Dark (#D4B56A)
// ============================================================================

import SwiftUI

// MARK: - RTL Transition Direction Policy

public enum V2AthkarNavigationDirection: Equatable, Sendable {
    case next
    case previous
}

public enum V2AthkarRTLTransitionPolicy {
    /// Semantic push edge for Athkar card transitions:
    /// - In Arabic RTL (`layoutDirection == .rightToLeft`):
    ///   - `.next` -> `.trailing` (physical LEFT: new card slides in from physical left, pushing completed card out to physical right)
    ///   - `.previous` -> `.leading` (physical RIGHT: previous card slides in from physical right, pushing current card out to physical left)
    /// - In LTR (`layoutDirection == .leftToRight`):
    ///   - `.next` -> `.trailing` (physical RIGHT -> LEFT)
    ///   - `.previous` -> `.leading` (physical LEFT -> RIGHT)
    public static func pushEdge(
        for direction: V2AthkarNavigationDirection,
        layoutDirection: LayoutDirection
    ) -> Edge {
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

// MARK: - Athkar Reader View

public struct V2AthkarReaderView: View {
    @ObservedObject private var viewModel: V2AthkarViewModel
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var tapGuard = V2TapDebounceGuard()
    @State private var increaseFeedbackCount: Int = 0
    @State private var successFeedbackCount: Int = 0
    @State private var checkmarkBounceCount: Int = 0
    @State private var summarySealBounceCount: Int = 0
    @State private var ringScale: CGFloat = 1.0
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

    private var effectiveSession: V2AthkarActiveSession? {
        viewModel.activeSession ?? cachedSession
    }

    private var cardTransition: AnyTransition {
        V2AthkarRTLTransitionPolicy.cardTransition(
            direction: navigationDirection,
            layoutDirection: language.layoutDirection,
            reduceMotion: reduceMotion
        )
    }

    private var cardAdvanceAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.20) : .spring(response: 0.38, dampingFraction: 1.0)
    }

    public var body: some View {
        VStack(spacing: 14) {
            if viewModel.isPresentingCompletionSummary, let summary = viewModel.completionSummary {
                peakEndCompletionView(summary: summary)
                    .padding(.horizontal, 16)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            } else if let session = effectiveSession {
                headerProgressBar(for: session)
                toggleControlsRow

                ZStack {
                    if session.items.indices.contains(viewModel.currentIndex) {
                        let activeItem = session.items[viewModel.currentIndex]
                        dhikrCard(for: activeItem)
                            .id(activeItem.id)
                            .padding(.horizontal, 16)
                            .transition(cardTransition)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .animation(cardAdvanceAnimation, value: viewModel.currentIndex)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 36, coordinateSpace: .local)
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            guard abs(dx) > abs(dy) * 1.4, abs(dx) >= 44 else { return }
                            let advanceOnPositive = isArabic
                            let goNext = advanceOnPositive ? (dx > 0) : (dx < 0)
                            if goNext {
                                navigateToIndex(viewModel.currentIndex + 1, total: session.items.count)
                            } else {
                                navigateToIndex(viewModel.currentIndex - 1, total: session.items.count)
                            }
                        }
                )

                footerNavigationRow(total: session.items.count)
            } else {
                Color.clear
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
        .navigationTitle(
            isArabic
                ? (effectiveSession?.titleAr ?? V2L10n.text(.tabAthkar, language: language))
                : (effectiveSession?.titleEn ?? V2L10n.text(.tabAthkar, language: language))
        )
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.increase, trigger: increaseFeedbackCount)
        .sensoryFeedback(.success, trigger: successFeedbackCount)
        .animation(cardAdvanceAnimation, value: viewModel.isPresentingCompletionSummary)
        .onChange(of: viewModel.activeSession) { _, newSession in
            if let newSession { cachedSession = newSession }
        }
        .onDisappear {
            pendingAdvanceTask?.cancel()
            pendingAdvanceTask = nil
            viewModel.cancelPendingAutoAdvance()
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismissCleanly()
                } label: {
                    Text(V2L10n.text(.done, language: language))
                        .foregroundStyle(palette.goldAccent)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    pendingAdvanceTask?.cancel()
                    navigationDirection = .previous
                    withAnimation(cardAdvanceAnimation) {
                        viewModel.resetActiveSession()
                    }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(label("إعادة تعيين الأذكار", "Reset collection"))
            }
        }
    }

    private func dismissCleanly() {
        pendingAdvanceTask?.cancel()
        pendingAdvanceTask = nil
        viewModel.cancelPendingAutoAdvance()
        // Dismiss without clearing activeSession synchronously to prevent any empty-frame flash.
        dismiss()
    }

    private func navigateToIndex(_ target: Int, total: Int) {
        guard target >= 0, target < total, target != viewModel.currentIndex else { return }
        pendingAdvanceTask?.cancel()
        pendingAdvanceTask = nil
        viewModel.cancelPendingAutoAdvance()
        navigationDirection = target > viewModel.currentIndex ? .next : .previous
        withAnimation(cardAdvanceAnimation) {
            viewModel.currentIndex = target
        }
    }

    // MARK: - Calm Peak-End Completion Summary

    private func peakEndCompletionView(summary: V2AthkarCompletionSummary) -> some View {
        let outerRadius: CGFloat = 24
        let cardPadding: CGFloat = 24
        let statRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: 14)
        let buttonRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: 12)

        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 20) {
                ZStack {
                    Circle()
                        .fill(palette.emeraldAccent.opacity(0.16))
                        .frame(width: 84, height: 84)
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(palette.emeraldAccent)
                        .symbolEffect(.bounce, value: summarySealBounceCount)
                }

                VStack(spacing: 8) {
                    Text(label("أتممت \(summary.titleAr)", "\(summary.titleEn) Complete"))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                        .multilineTextAlignment(.center)
                    Text(label("تقبّل الله ذكرك وبارك في يومك", "May Allah accept your remembrance and bless your day"))
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                }

                HStack(spacing: 10) {
                    milestoneStatBox(
                        value: viewModel.formattedNumber(summary.completedItemsCount, useArabicIndic: useArabicIndicDigits),
                        caption: label("أذكار مكتملة", "Athkar Completed"),
                        cornerRadius: statRadius
                    )
                    milestoneStatBox(
                        value: viewModel.formattedNumber(summary.totalRecitationsCount, useArabicIndic: useArabicIndicDigits),
                        caption: label("مجموع التسبيحات", "Total Recitations"),
                        cornerRadius: statRadius
                    )
                }

                Button {
                    dismissCleanly()
                } label: {
                    Text(V2L10n.text(.done, language: language))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.activePrayerInk)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: buttonRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("v2.athkar.finishCollectionButton")
            }
            .padding(cardPadding)
            .frame(maxWidth: 460)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                    .strokeBorder(palette.goldAccent.opacity(0.45), lineWidth: 1.2)
            )
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if !reduceMotion { summarySealBounceCount += 1 }
        }
    }

    private func milestoneStatBox(value: String, caption: String, cornerRadius: CGFloat) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2.weight(.bold))
                .foregroundStyle(palette.goldAccent)
                .atharMonospacedDigits()
            Text(caption)
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 10)
        .background(palette.canvas, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    // MARK: - Segmented Gold Capsule Progress Bar & Toggles

    private func headerProgressBar(for session: V2AthkarActiveSession) -> some View {
        let total = max(1, session.items.count)
        let segmentCount = min(total, 24)
        let completedFraction = viewModel.activeSessionProgress()
        let filledCount = Int((completedFraction * Double(segmentCount)).rounded(.down))

        return VStack(spacing: 8) {
            HStack {
                Text(isArabic ? session.titleAr : session.titleEn)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                Spacer()
                Text(viewModel.formattedStep(useArabicIndic: useArabicIndicDigits))
                    .font(.caption.weight(.bold))
                    .atharMonospacedDigits()
                    .foregroundStyle(palette.goldAccent)
            }

            HStack(spacing: 4) {
                ForEach(0..<segmentCount, id: \.self) { idx in
                    let isFilled = (total <= 24 && session.items.indices.contains(idx))
                        ? viewModel.isItemCompleted(session.items[idx]) : (idx < filledCount)
                    let isCurrent = total <= 24
                        ? (idx == viewModel.currentIndex)
                        : (idx == min(Int((Double(viewModel.currentIndex) / Double(total)) * Double(segmentCount)), segmentCount - 1))
                    Capsule()
                        .fill(isFilled ? palette.goldAccent : (isCurrent ? palette.goldAccent.opacity(0.45) : palette.surface))
                        .overlay(Capsule().strokeBorder(isFilled ? palette.goldAccent : palette.border, lineWidth: 0.5))
                        .frame(height: 6)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var toggleControlsRow: some View {
        HStack(spacing: 10) {
            togglePill(title: label("النطق", "Transliteration"), isOn: viewModel.showTransliteration) {
                viewModel.showTransliteration.toggle()
            }
            togglePill(title: label("الفضل / الترجمة", "Translation"), isOn: viewModel.showTranslation) {
                viewModel.showTranslation.toggle()
            }
            Spacer()
            if let item = viewModel.currentItem {
                Button { viewModel.toggleFavorite(itemId: item.id) } label: {
                    Image(systemName: viewModel.isFavorite(itemId: item.id) ? "heart.fill" : "heart")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(viewModel.isFavorite(itemId: item.id) ? palette.goldAccent : palette.secondaryInk)
                        .frame(width: 34, height: 34)
                        .background(palette.surface, in: Circle())
                        .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(V2L10n.text(.favorites, language: language))
            }
        }
        .padding(.horizontal, 16)
    }

    private func togglePill(title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isOn ? palette.emeraldAccent.opacity(0.18) : palette.surface,
                    in: Capsule()
                )
                .foregroundStyle(isOn ? palette.emeraldAccent : palette.secondaryInk)
                .overlay(
                    Capsule()
                        .strokeBorder(isOn ? palette.emeraldAccent : palette.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Focused Dhikr Card (Tap-Anywhere Increment + Unified Auto-Advance)

    private func dhikrCard(for item: V2AthkarItem) -> some View {
        let completed = viewModel.completedCount(for: item)
        let remaining = viewModel.remainingCount(for: item)
        let progress = Double(completed) / Double(max(1, item.countTarget))
        let isDone = viewModel.isItemCompleted(item)
        let isQuranic = V2AthkarQuranFormatter.containsQuranicBlock(item.textAr)
        let isLongQuranic = V2AthkarQuranFormatter.isLongQuranicPassage(item)
        let outerRadius: CGFloat = 24
        let cardPadding: CGFloat = 20

        return ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 8) {
                    Text(isArabic ? item.titleAr : (item.titleEn.isEmpty ? item.titleAr : item.titleEn))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                        .multilineTextAlignment(.center)
                    if isLongQuranic {
                        Text(label("تلاوة قرآنية", "Quranic"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(palette.goldAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.goldAccent.opacity(0.14), in: Capsule())
                    }
                }

                if isQuranic {
                    Text(V2AthkarQuranFormatter.attributedDhikrText(
                        item.textAr,
                        quranFontSize: 25,
                        hadithFontSize: 21,
                        inkColor: palette.mushafInk,
                        secondaryInkColor: palette.secondaryInk,
                        goldColor: palette.mushafRosette
                    ))
                    .multilineTextAlignment(.center)
                    .lineSpacing(16)
                    .environment(\.layoutDirection, .rightToLeft)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                } else {
                    Text(item.textAr)
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(palette.primaryInk)
                        .multilineTextAlignment(.center)
                        .lineSpacing(10)
                        .environment(\.layoutDirection, .rightToLeft)
                        .frame(maxWidth: .infinity)
                }

                if viewModel.showTransliteration && !item.transliteration.isEmpty {
                    Text(item.transliteration)
                        .font(.footnote.italic())
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.center)
                }

                if viewModel.showTranslation && !item.translationEn.isEmpty {
                    Text(item.translationEn)
                        .font(.subheadline)
                        .foregroundStyle(palette.primaryInk)
                        .multilineTextAlignment(.center)
                }

                progressRing(remaining: remaining, target: item.countTarget, progress: progress, isDone: isDone)

                VStack(spacing: 3) {
                    Text(item.sourceAr)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(palette.goldAccent)
                    if !item.sourceEn.isEmpty && !isArabic {
                        Text(item.sourceEn)
                            .font(.caption2)
                            .foregroundStyle(palette.secondaryInk)
                    }
                }
                .padding(.top, 4)
            }
            .padding(cardPadding)
            .frame(maxWidth: .infinity)
        }
        .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                .strokeBorder(
                    isDone ? palette.emeraldAccent : (isLongQuranic ? palette.goldAccent.opacity(0.45) : palette.border),
                    lineWidth: isDone ? 1.5 : 1
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            handleDhikrTap()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            label(
                "\(item.titleAr). المتبقي \(remaining) من \(item.countTarget). اضغط للعد.",
                "\(item.titleEn). \(remaining) remaining of \(item.countTarget). Tap to count."
            )
        )
    }

    private func handleDhikrTap() {
        let now = ProcessInfo.processInfo.systemUptime
        guard tapGuard.shouldAcceptTap(at: now, isAppActive: scenePhase == .active) else { return }
        guard let event = viewModel.tapCurrentItem(deferAutoAdvance: true) else { return }

        switch event {
        case .tap:
            increaseFeedbackCount += 1
        case .itemCompleted, .collectionCompleted:
            tapGuard.recordCompletion(at: now)
            successFeedbackCount += 1
            if !reduceMotion {
                checkmarkBounceCount += 1
            }
            scheduleAutoAdvanceAfterBeat()
        }

        if !reduceMotion {
            withAnimation(.spring(response: 0.14, dampingFraction: 0.65)) { ringScale = 0.94 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
                withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) { ringScale = 1.0 }
            }
        }
    }

    private func scheduleAutoAdvanceAfterBeat() {
        pendingAdvanceTask?.cancel()
        let beatNanos = UInt64(V2AthkarViewModel.completionBeatDuration * 1_000_000_000)
        pendingAdvanceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: beatNanos)
            guard !Task.isCancelled else { return }
            navigationDirection = .next
            withAnimation(cardAdvanceAnimation) {
                _ = viewModel.commitPendingAutoAdvance()
            }
        }
    }

    private func progressRing(remaining: Int, target: Int, progress: Double, isDone: Bool) -> some View {
        ZStack {
            Circle()
                .stroke(palette.border, lineWidth: 7)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(
                    isDone ? palette.emeraldAccent : palette.goldAccent,
                    style: StrokeStyle(lineWidth: 7, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: progress)

            VStack(spacing: 2) {
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.emeraldAccent)
                        .symbolEffect(.bounce, value: checkmarkBounceCount)
                    Text(V2L10n.text(.done, language: language))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.emeraldAccent)
                } else {
                    Text(viewModel.formattedNumber(remaining, useArabicIndic: useArabicIndicDigits))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .atharMonospacedDigits()
                        .foregroundStyle(palette.primaryInk)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: remaining)
                    Text(label("من ", "of ") + viewModel.formattedNumber(target, useArabicIndic: useArabicIndicDigits))
                        .font(.caption2.weight(.medium))
                        .atharMonospacedDigits()
                        .foregroundStyle(palette.secondaryInk)
                }
            }
        }
        .scaleEffect(ringScale)
        .frame(width: 108, height: 108)
        .padding(.vertical, 6)
    }

    // MARK: - Footer Navigation

    private func footerNavigationRow(total: Int) -> some View {
        HStack {
            Button {
                navigateToIndex(viewModel.currentIndex - 1, total: total)
            } label: {
                Label(label("السابق", "Previous"), systemImage: isArabic ? "chevron.right" : "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.currentIndex > 0 ? palette.primaryInk : palette.secondaryInk)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(viewModel.currentIndex <= 0)

            Spacer()

            Button {
                pendingAdvanceTask?.cancel()
                viewModel.resetCurrentItem()
            } label: {
                Text(label("إعادة البطاقة", "Reset Card"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }

            Spacer()

            Button {
                navigateToIndex(viewModel.currentIndex + 1, total: total)
            } label: {
                Label(label("التالي", "Next"), systemImage: isArabic ? "chevron.left" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.currentIndex + 1 < total ? palette.primaryInk : palette.secondaryInk)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(viewModel.currentIndex + 1 >= total)
        }
        .padding(.horizontal, 20)
    }
}
