// ============================================================================
// V2AthkarReaderView.swift — Wave 2.0c Focused Athkar Reader.
// Single-card / paged dhikr counter with gold (#D4B56A) segmented capsule
// session progress bar, 50ms anti-pocket tap debounce + active-app guard,
// progressional SwiftUI .sensoryFeedback intensity ramp, and V2L10n labels.
// ============================================================================

import SwiftUI

// MARK: - 50ms Anti-Pocket Debounce & Progressional Haptic Ramp

public struct V2TapDebounceGuard: Sendable {
    public static let defaultMinimumInterval: TimeInterval = 0.05

    public let minimumInterval: TimeInterval
    public private(set) var lastAcceptedTimestamp: TimeInterval?

    public init(minimumInterval: TimeInterval = defaultMinimumInterval) {
        self.minimumInterval = max(0, minimumInterval)
    }

    public mutating func shouldAcceptTap(at timestamp: TimeInterval, isAppActive: Bool = true) -> Bool {
        guard isAppActive else { return false }
        if let last = lastAcceptedTimestamp, (timestamp - last) < minimumInterval {
            return false
        }
        lastAcceptedTimestamp = timestamp
        return true
    }

    public mutating func reset() {
        lastAcceptedTimestamp = nil
    }
}

public enum V2ProgressionalHapticTier: Equatable, Sendable {
    case lightGentle      // remaining >= 4 -> light 0.55
    case lightFirm        // remaining == 3 -> light 0.75
    case mediumRising     // remaining == 2 -> medium 0.85
    case heavyCrescendo   // remaining == 1 -> heavy 0.95
    case completedSuccess // remaining == 0 -> .success

    public static func tier(forRemaining remaining: Int) -> V2ProgressionalHapticTier {
        switch remaining {
        case ...0: return .completedSuccess
        case 1: return .heavyCrescendo
        case 2: return .mediumRising
        case 3: return .lightFirm
        default: return .lightGentle
        }
    }

    public var intensity: Double {
        switch self {
        case .lightGentle: return 0.55
        case .lightFirm: return 0.75
        case .mediumRising: return 0.85
        case .heavyCrescendo: return 0.95
        case .completedSuccess: return 1.0
        }
    }

    public var sensoryFeedback: SensoryFeedback {
        switch self {
        case .lightGentle: return .impact(weight: .light, intensity: 0.55)
        case .lightFirm: return .impact(weight: .light, intensity: 0.75)
        case .mediumRising: return .impact(weight: .medium, intensity: 0.85)
        case .heavyCrescendo: return .impact(weight: .heavy, intensity: 0.95)
        case .completedSuccess: return .success
        }
    }
}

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

    @State private var tapGuard = V2TapDebounceGuard()
    @State private var hapticTrigger = HapticTrigger()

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

        return ScrollView {
            VStack(spacing: 18) {
                Text(isArabic ? item.titleAr : (item.titleEn.isEmpty ? item.titleAr : item.titleEn))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                    .multilineTextAlignment(.center)

                Text(item.textAr)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(palette.primaryInk)
                    .multilineTextAlignment(.center)
                    .lineSpacing(10)
                    .environment(\.layoutDirection, .rightToLeft)
                    .frame(maxWidth: .infinity)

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
                .strokeBorder(isDone ? palette.emeraldAccent : palette.border, lineWidth: isDone ? 1.5 : 1)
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
        case .tap:
            remainingAfterTap = viewModel.remainingCount(for: item)
        }
        let tier = V2ProgressionalHapticTier.tier(forRemaining: remainingAfterTap)
        hapticTrigger = HapticTrigger(nonce: hapticTrigger.nonce + 1, tier: tier)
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
                    Text(label("من ", "of ") + viewModel.formattedNumber(target, useArabicIndic: useArabicIndicDigits))
                        .font(.caption2.weight(.medium))
                        .atharMonospacedDigits()
                        .foregroundStyle(palette.secondaryInk)
                }
            }
        }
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
