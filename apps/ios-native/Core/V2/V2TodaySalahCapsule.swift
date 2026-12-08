// ============================================================================
// V2TodaySalahCapsule.swift — Wave 2.6A Thumb-Zone Soft Salah Check-In Capsule:
// - Floating/docked sleek capsule inside Today's bottom thumb arc (above the
//   native iOS 26 TabView safe area, zero extra vertical scroll bloat).
// - Natural Arabic BiDi wording ("صلّيت <Prayer>؟") via `Text(verbatim:)`.
// - Soft mint check button: RTL mint fill sweep + .success haptic + 600ms fade.
// - Calm muted "ليس بعد" / "Not yet" dismiss action (never red/guilt styling).
// ============================================================================

import SwiftUI

public struct V2TodaySalahCapsule: View {
    public static let fadeOutDuration: TimeInterval = 0.60

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let prompt: V2SalahCheckInPrompt
    @ObservedObject var l10n: V2L10n
    let palette: AtharTheme.Palette
    let onPrayed: () -> Void
    let onDismiss: () -> Void

    @State private var isCompleting: Bool = false
    @State private var fillProgress: CGFloat = 0
    @State private var capsuleOpacity: Double = 1
    @State private var successHapticCount: Int = 0

    public init(
        prompt: V2SalahCheckInPrompt,
        l10n: V2L10n,
        palette: AtharTheme.Palette,
        onPrayed: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.prompt = prompt
        self.l10n = l10n
        self.palette = palette
        self.onPrayed = onPrayed
        self.onDismiss = onDismiss
    }

    private var dismissLabel: String {
        l10n.isArabic ? "ليس بعد" : "Not yet"
    }

    public var body: some View {
        let mintFill = palette.activePrayerHero // #A7E8B5 soft mint
        let mintInk = palette.activePrayerInk   // #0C1813

        HStack(spacing: 10) {
            Text(verbatim: l10n.salahCheckInQuestion(for: prompt.prayer))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isCompleting ? mintInk : palette.primaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Spacer(minLength: 6)

            Button {
                guard !isCompleting else { return }
                onDismiss()
            } label: {
                Text(verbatim: dismissLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isCompleting ? mintInk.opacity(0.7) : palette.secondaryInk)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.canvas.opacity(isCompleting ? 0.25 : 0.9), in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.border.opacity(0.8), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(isCompleting)
            .accessibilityLabel(dismissLabel)

            Button {
                triggerPrayedCompletion()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                    Text(verbatim: l10n.t(.prayed))
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(mintInk)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(mintFill, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isCompleting)
            .accessibilityLabel("\(l10n.t(.prayed)) \(l10n.salahName(prompt.prayer))")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            ZStack(alignment: l10n.isArabic ? .trailing : .leading) {
                Capsule().fill(palette.surface.opacity(0.96))
                GeometryReader { geo in
                    Capsule()
                        .fill(mintFill.opacity(0.92))
                        .frame(width: geo.size.width * fillProgress)
                        .frame(maxWidth: .infinity, alignment: l10n.isArabic ? .trailing : .leading)
                }
            }
            .clipShape(Capsule())
        )
        .overlay(
            Capsule()
                .strokeBorder(isCompleting ? mintFill : palette.border, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 4)
        .opacity(capsuleOpacity)
        .sensoryFeedback(.success, trigger: successHapticCount)
        .onChange(of: prompt) { _, _ in
            isCompleting = false
            fillProgress = 0
            capsuleOpacity = 1
        }
    }

    private func triggerPrayedCompletion() {
        guard !isCompleting else { return }
        isCompleting = true
        successHapticCount += 1

        if reduceMotion {
            fillProgress = 1
            onPrayed()
            return
        }

        withAnimation(.easeOut(duration: 0.24)) {
            fillProgress = 1
        }
        withAnimation(.easeOut(duration: Self.fadeOutDuration).delay(0.18)) {
            capsuleOpacity = 0
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(Self.fadeOutDuration * 1_000_000_000))
            onPrayed()
        }
    }
}
