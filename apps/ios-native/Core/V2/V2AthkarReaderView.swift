// ============================================================================
// V2AthkarReaderView.swift — Phase 1 Slice 1.8a Focused Athkar Reader.
// Single-card / paged dhikr counter with progress ring, tap-anywhere increment,
// haptic feedback (light tap + medium completion pulse), Arabic text +
// transliteration/translation toggles, and source attribution.
// ============================================================================

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct V2AthkarReaderView: View {
    @ObservedObject private var viewModel: V2AthkarViewModel
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @Environment(\.dismiss) private var dismiss

    public init(
        viewModel: V2AthkarViewModel,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool
    ) {
        self.viewModel = viewModel
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
    }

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
                Text("No active Athkar session")
                    .foregroundStyle(palette.secondaryInk)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .navigationTitle(viewModel.activeSession?.titleAr ?? "Athkar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Done") {
                    viewModel.activeSession = nil
                    dismiss()
                }
                .foregroundStyle(palette.goldAccent)
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    viewModel.resetActiveSession()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .foregroundStyle(palette.secondaryInk)
                }
                .accessibilityLabel("Reset collection")
            }
        }
    }

    // MARK: - Header & Toggles

    private func headerProgressBar(for session: V2AthkarActiveSession) -> some View {
        let fraction = viewModel.activeSessionProgress()
        return VStack(spacing: 6) {
            HStack {
                Text(session.titleEn)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                Spacer()
                Text(viewModel.formattedStep(useArabicIndic: useArabicIndicDigits))
                    .font(.caption.weight(.bold))
                    .atharMonospacedDigits()
                    .foregroundStyle(palette.goldAccent)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.surface)
                        .frame(height: 6)
                    Capsule()
                        .fill(palette.emeraldAccent)
                        .frame(width: max(6, geo.size.width * fraction), height: 6)
                }
            }
            .frame(height: 6)
        }
        .padding(.horizontal, 16)
    }

    private var toggleControlsRow: some View {
        HStack(spacing: 10) {
            togglePill(
                title: "Transliteration",
                isOn: viewModel.showTransliteration
            ) {
                viewModel.showTransliteration.toggle()
            }

            togglePill(
                title: "Translation",
                isOn: viewModel.showTranslation
            ) {
                viewModel.showTranslation.toggle()
            }

            Spacer()

            if let item = viewModel.currentItem {
                Button {
                    viewModel.toggleFavorite(itemId: item.id)
                } label: {
                    Image(systemName: viewModel.isFavorite(itemId: item.id) ? "heart.fill" : "heart")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(viewModel.isFavorite(itemId: item.id) ? palette.goldAccent : palette.secondaryInk)
                        .padding(8)
                        .background(palette.surface, in: Circle())
                        .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Toggle favorite")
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
                Text(item.titleAr)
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
                        Label("إنهاء الأذكار · Finish", systemImage: "checkmark.circle.fill")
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
                    if !item.sourceEn.isEmpty {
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
            if let event = viewModel.tapCurrentItem() {
                triggerHaptic(for: event)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.titleEn). \(remaining) remaining of \(item.countTarget). Tap to count.")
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

            VStack(spacing: 2) {
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.emeraldAccent)
                    Text("Done")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.emeraldAccent)
                } else {
                    Text(viewModel.formattedNumber(remaining, useArabicIndic: useArabicIndicDigits))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .atharMonospacedDigits()
                        .foregroundStyle(palette.primaryInk)
                    Text("of " + viewModel.formattedNumber(target, useArabicIndic: useArabicIndicDigits))
                        .font(.caption2.weight(.medium))
                        .atharMonospacedDigits()
                        .foregroundStyle(palette.secondaryInk)
                }
            }
        }
        .frame(width: 108, height: 108)
        .padding(.vertical, 6)
    }

    // MARK: - Footer Navigation & Haptics

    private func footerNavigationRow(total: Int) -> some View {
        HStack {
            Button {
                if viewModel.currentIndex > 0 {
                    viewModel.currentIndex -= 1
                }
            } label: {
                Label("Previous", systemImage: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.currentIndex > 0 ? palette.primaryInk : palette.secondaryInk.opacity(0.4))
            }
            .disabled(viewModel.currentIndex <= 0)

            Spacer()

            Button("Reset Card") {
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
                Label("Next", systemImage: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.currentIndex + 1 < total ? palette.primaryInk : palette.secondaryInk.opacity(0.4))
            }
            .disabled(viewModel.currentIndex + 1 >= total)
        }
        .padding(.horizontal, 20)
    }

    private func triggerHaptic(for event: V2AthkarHapticEvent) {
        #if canImport(UIKit)
        switch event {
        case .tap:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .itemCompleted:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .collectionCompleted:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        #endif
    }
}
