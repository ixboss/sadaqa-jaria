// ============================================================================
// V2TodayQiblaDock.swift — Calm, non-judgmental Salah check-in docked INSIDE the
// top Qibla Bento card (zero extra Today height). Shown only while
// `V2HeroSalahWindowEvaluator` reports an unlogged `.prompt`; any log (check / x)
// or window expiry returns the card to the full Qibla compass ring.
// ============================================================================

import SwiftUI

public enum V2QiblaCardMode: Equatable, Sendable {
    case compass
    case salahCheckIn(V2SalahCheckInPrompt)

    public static func resolve(_ state: V2HeroSalahCheckInState, salahModuleVisible: Bool = true) -> V2QiblaCardMode {
        if salahModuleVisible, case .prompt(let prompt) = state { return .salahCheckIn(prompt) }
        return .compass
    }
}

public enum V2QiblaDockMotion {
    /// Critically-damped spring (bounce 0); `nil` (no animation) under Reduce Motion.
    public static func animation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(duration: 0.35, bounce: 0)
    }
}

public struct V2QiblaSalahDockCard: View {
    let prompt: V2SalahCheckInPrompt
    @ObservedObject var l10n: V2L10n
    let palette: AtharTheme.Palette
    let cornerRadius: CGFloat
    let onPrayed: () -> Void
    let onLater: () -> Void

    public var body: some View {
        VStack(spacing: 8) {
            Text("\(l10n.t(.didYouPray)) \(l10n.salahName(prompt.prayer))\(l10n.isArabic ? "؟" : "?")")
                .font(.caption2.weight(.bold))
                .foregroundStyle(palette.primaryInk)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            HStack(spacing: 10) {
                dockButton(symbol: "checkmark", fill: palette.emeraldAccent, ink: palette.canvas,
                           label: l10n.t(.prayed), action: onPrayed)
                dockButton(symbol: "xmark", fill: palette.border.opacity(0.35), ink: palette.secondaryInk,
                           label: l10n.isArabic ? "فاتتني أو لاحقاً" : "Missed or later", action: onLater)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private func dockButton(symbol: String, fill: Color, ink: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(ink)
                .frame(width: 36, height: 36)
                .background(fill, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
