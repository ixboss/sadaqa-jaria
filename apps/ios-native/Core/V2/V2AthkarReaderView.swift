// ============================================================================
// V2AthkarReaderView.swift — Wave 2.0c Focused Athkar Reader.
// Single-card / paged dhikr counter with gold (#D4B56A) segmented capsule
// session progress bar, 50ms anti-pocket tap debounce + active-app guard,
// progressional SwiftUI .sensoryFeedback intensity ramp, and V2L10n labels.
// ============================================================================

import SwiftUI

// MARK: - Athkar Reader View

public struct V2AthkarReaderView: View {
    private struct HapticTrigger: Equatable {
        var nonce: Int = 0
        var tier: V2ProgressionalHapticTier = .lightGentle
    }

    private static let goldProgressColor = Color(.sRGB, red: 212.0 / 255.0, green: 181.0 / 255.0, blue: 106.0 / 255.0, opacity: 1.0)

    @ObservedObject private var viewModel: V2AthkarViewModel
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var tapGuard = V2TapDebounceGuard()
    @State private var hapticTrigger = HapticTrigger()
    @State private var ringScale: CGFloat = 1.0

    public init(viewModel: V2AthkarViewModel, palette: AtharTheme.Palette, useArabicIndicDigits: Bool) {
        self.viewModel = viewModel
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
    }

    private var language: V2AppLanguagePreference { V2AppLanguagePreference(rawValue: appLanguageCode) ?? .arabic }
    private var isArabic: Bool { language == .arabic }
    private func label(_ ar: String, _ en: String) -> String { isArabic ? ar : en }

    public var body: some View {
        VStack(spacing: 14) {
            if let session = viewModel.activeSession {
                headerProgressBar(for: session)
                toggleControlsRow

                TabView(selection: $viewModel.currentIndex) {
                    ForEach(Array(session.items.enumerated()), id: \.element.id) { index, item in
                        dhikrCard(for: item)
                            .tag(index)
                            .padding(.horizontal, 16)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                footerNavigationRow(total: session.items.count)
            } else {
                Text(label("لا توجد جلسة أذكار نشطة", "No active Athkar session"))
                    .foregroundStyle(palette.secondaryInk)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
        .navigationTitle(
            isArabic
                ? (viewModel.activeSession?.titleAr ?? V2L10n.text(.tabAthkar, language: language))
                : (viewModel.activeSession?.titleEn ?? V2L10n.text(.tabAthkar, language: language))
        )
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(trigger: hapticTrigger) { _, newValue in
            newValue.tier.sensoryFeedback
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(V2L10n.text(.done, language: language)) { viewModel.activeSession = nil; dismiss() }
                    .foregroundStyle(palette.goldAccent)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { viewModel.resetActiveSession() } label: {
                    Image(systemName: "arrow.counterclockwise").foregroundStyle(palette.secondaryInk)
                }
                .accessibilityLabel(label("إعادة تعيين الأذكار", "Reset collection"))
            }
        }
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
                    .foregroundStyle(Self.goldProgressColor)
            }

            HStack(spacing: 4) {
                ForEach(0..<segmentCount, id: \.self) { idx in
                    let isFilled = (total <= 24 && session.items.indices.contains(idx))
                        ? viewModel.isItemCompleted(session.items[idx]) : (idx < filledCount)
                    let isCurrent = total <= 24
                        ? (idx == viewModel.currentIndex)
                        : (idx == min(Int((Double(viewModel.currentIndex) / Double(total)) * Double(segmentCount)), segmentCount - 1))
                    Capsule()
                        .fill(isFilled ? Self.goldProgressColor : (isCurrent ? Self.goldProgressColor.opacity(0.42) : palette.surface))
                        .overlay(Capsule().strokeBorder(isFilled ? Self.goldProgressColor : palette.border, lineWidth: 0.5))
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
                        .padding(8)
                        .background(palette.surface, in: Circle())
                        .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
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

    // MARK: - Focused Dhikr Card (Tap-Anywhere Increment + Progress Ring)

    private func dhikrCard(for item: V2AthkarItem) -> some View {
        let completed = viewModel.completedCount(for: item)
        let remaining = viewModel.remainingCount(for: item)
        let progress = Double(completed) / Double(max(1, item.countTarget))
        let isDone = viewModel.isItemCompleted(item)
        let isCollectionDone = isDone && viewModel.isActiveSessionCompleted
        let isQuranic = V2AthkarQuranFormatter.containsQuranicBlock(item.textAr)
        let isLongQuranic = V2AthkarQuranFormatter.isLongQuranicPassage(item)
        let hasNextItem = (viewModel.activeSession?.items.count ?? 0) > (viewModel.currentIndex + 1)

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
                            .foregroundStyle(Self.goldProgressColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Self.goldProgressColor.opacity(0.14), in: Capsule())
                    }
                }

                if isQuranic {
                    Text(V2AthkarQuranFormatter.attributedDhikrText(
                        item.textAr,
                        quranFontSize: 25,
                        hadithFontSize: 21,
                        inkColor: palette.primaryInk,
                        secondaryInkColor: palette.secondaryInk,
                        goldColor: Self.goldProgressColor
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
                        .foregroundStyle(palette.primaryInk.opacity(0.88))
                        .multilineTextAlignment(.center)
                }

                progressRing(remaining: remaining, target: item.countTarget, progress: progress, isDone: isDone)

                if isLongQuranic && isDone && !isCollectionDone && hasNextItem {
                    Button {
                        viewModel.currentIndex += 1
                    } label: {
                        Label(label("الذكر التالي", "Next Dhikr"), systemImage: isArabic ? "chevron.left" : "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(palette.canvas, in: Capsule())
                            .overlay(Capsule().strokeBorder(Self.goldProgressColor.opacity(0.5), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                if isCollectionDone {
                    Button {
                        viewModel.activeSession = nil
                        dismiss()
                    } label: {
                        Label(label("إنهاء الأذكار", "Finish Athkar"), systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(palette.emeraldAccent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("v2.athkar.finishCollectionButton")
                }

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
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    isDone ? palette.emeraldAccent : (isLongQuranic ? Self.goldProgressColor.opacity(0.45) : palette.border),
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
        guard let item = viewModel.currentItem, let event = viewModel.tapCurrentItem() else { return }

        let remainingAfterTap: Int
        switch event {
        case .itemCompleted, .collectionCompleted:
            remainingAfterTap = 0
            tapGuard.recordCompletion(at: now)
        case .tap:
            remainingAfterTap = viewModel.remainingCount(for: item)
        }
        let tier = V2ProgressionalHapticTier.tier(forRemaining: remainingAfterTap)
        hapticTrigger = HapticTrigger(nonce: hapticTrigger.nonce + 1, tier: tier)

        if !reduceMotion {
            withAnimation(.spring(response: 0.14, dampingFraction: 0.65)) { ringScale = 0.94 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
                withAnimation(.spring(response: 0.22, dampingFraction: 0.72)) { ringScale = 1.0 }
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
                    isDone ? palette.emeraldAccent : Self.goldProgressColor,
                    style: StrokeStyle(lineWidth: 7, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: progress)

            VStack(spacing: 2) {
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.emeraldAccent)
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
                if viewModel.currentIndex > 0 {
                    viewModel.currentIndex -= 1
                }
            } label: {
                Label(label("السابق", "Previous"), systemImage: isArabic ? "chevron.right" : "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.currentIndex > 0 ? palette.primaryInk : palette.secondaryInk.opacity(0.4))
            }
            .disabled(viewModel.currentIndex <= 0)

            Spacer()

            Button(label("إعادة البطاقة", "Reset Card")) {
                viewModel.resetCurrentItem()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.goldAccent)

            Spacer()

            Button {
                if viewModel.currentIndex + 1 < total {
                    viewModel.currentIndex += 1
                }
            } label: {
                Label(label("التالي", "Next"), systemImage: isArabic ? "chevron.left" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.currentIndex + 1 < total ? palette.primaryInk : palette.secondaryInk.opacity(0.4))
            }
            .disabled(viewModel.currentIndex + 1 >= total)
        }
        .padding(.horizontal, 20)
    }
}
