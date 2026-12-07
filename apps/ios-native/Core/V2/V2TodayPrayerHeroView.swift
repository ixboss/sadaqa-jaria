// ============================================================================
// V2TodayPrayerHeroView.swift — Next Prayer Hero + Docked RTL Prayer Horizon
// Strip + Expandable 6-Grid & Last Third of the Night ("الثلث الأخير") +
// Inline Active-Window Salah Check-In & Post-Prayer Athkar Morph.
// ============================================================================

import SwiftUI

public struct V2TodayPrayerHeroView: View {
    @ObservedObject private var viewModel: V2TodayViewModel
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let onSelectionHaptic: () -> Void
    private let onOpenPostPrayerAthkar: () -> Void

    @State private var isExpanded: Bool = false

    @MainActor
    public init(
        viewModel: V2TodayViewModel,
        l10n: V2L10n,
        palette: AtharTheme.Palette,
        onSelectionHaptic: @escaping () -> Void,
        onOpenPostPrayerAthkar: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.l10n = l10n
        self.palette = palette
        self.onSelectionHaptic = onSelectionHaptic
        self.onOpenPostPrayerAthkar = onOpenPostPrayerAthkar
    }

    private var activeSurface: AtharTheme.ActiveSurfaceTokens {
        AtharTheme.activeSurface(for: palette, isNightWindow: viewModel.isNightWindow)
    }

    private var nextPrayerTitle: String {
        if viewModel.isPostIsha {
            return "\(l10n.t(.nextPrayer)) · \(l10n.t(.tomorrowsFajr))"
        }
        return "\(l10n.t(.nextPrayer)) · \(l10n.prayerName(viewModel.nextPrayerName))"
    }

    public var body: some View {
        VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 12) {
                heroHeaderSection
                if viewModel.layout.isVisible(.salahCheckIn), viewModel.heroSalahCheckInState != .hidden {
                    inlineSalahCheckInStrip
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
                horizonStripButton
            }
            .foregroundStyle(activeSurface.foreground)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(activeSurface.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(activeSurface.border, lineWidth: activeSurface.isNightSoftened ? 1.25 : 0)
            )
            .shadow(
                color: activeSurface.isNightSoftened ? activeSurface.border.opacity(0.24) : .clear,
                radius: 10, x: 0, y: 3
            )
            .animation(.spring(response: 0.30, dampingFraction: 0.86), value: viewModel.heroSalahCheckInState)

            if isExpanded {
                expandedPrayerDrawer
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: isExpanded)
    }

    // MARK: - Hero Header & Countdown

    private var heroHeaderSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label(nextPrayerTitle, systemImage: V2TodayViewModel.skyIcon(for: viewModel.nextPrayerName))
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 6)
                if viewModel.isEditMode {
                    Label(l10n.t(.lockedAnchor), systemImage: "lock.fill")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(activeSurface.badgeBackground, in: Capsule())
                        .foregroundStyle(activeSurface.badgeForeground)
                } else if activeSurface.isNightSoftened {
                    Text(l10n.t(.nowBadge))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(activeSurface.badgeBackground, in: Capsule())
                        .foregroundStyle(activeSurface.badgeForeground)
                }
            }

            HStack(alignment: .lastTextBaseline) {
                Text(viewModel.nextPrayerFormatted)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .atharMonospacedDigits()
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(l10n.t(.remainingLabel))
                        .font(.caption2.weight(.semibold))
                        .opacity(0.8)
                    WidgetPrayerCountdownText(targetDate: viewModel.nextPrayerDate)
                        .font(.headline.weight(.bold))
                }
            }
        }
    }

    // MARK: - Inline Active-Window Salah Check-In & Post-Prayer Athkar Morph

    @ViewBuilder
    private var inlineSalahCheckInStrip: some View {
        switch viewModel.heroSalahCheckInState {
        case .hidden:
            EmptyView()
        case .prompt(let prompt):
            HStack(spacing: 8) {
                Text("\(l10n.t(.didYouPray)) \(l10n.salahName(prompt.prayer))\(l10n.isArabic ? "؟" : "?")")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Spacer(minLength: 4)
                Button {
                    onSelectionHaptic()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                        viewModel.logSalahCheckIn(.prayed)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.bold))
                        Text(l10n.t(.prayed))
                            .font(.caption.weight(.bold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(activeSurface.foreground, in: Capsule())
                    .foregroundStyle(activeSurface.background)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(l10n.t(.prayed)) \(l10n.salahName(prompt.prayer))")

                Button {
                    onSelectionHaptic()
                    withAnimation(.easeOut(duration: 0.2)) {
                        viewModel.dismissActiveSalahCheckIn()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .frame(width: 26, height: 26)
                        .background(activeSurface.badgeBackground, in: Circle())
                        .foregroundStyle(activeSurface.foreground.opacity(0.85))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.t(.dismissCheckIn))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(activeSurface.badgeBackground.opacity(activeSurface.isNightSoftened ? 0.72 : 1.0), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

        case .postPrayerAthkar(let prayer, _):
            Button {
                onSelectionHaptic()
                onOpenPostPrayerAthkar()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "hands.sparkles.fill")
                        .font(.caption.weight(.bold))
                    Text(postPrayerAthkarLabel(for: prayer))
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    Image(systemName: l10n.isArabic ? "arrow.left" : "arrow.right")
                        .font(.caption2.weight(.bold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(activeSurface.badgeBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(activeSurface.foreground.opacity(0.22), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(postPrayerAthkarLabel(for: prayer))
        }
    }

    private func postPrayerAthkarLabel(for prayer: CoreSalahName) -> String {
        if l10n.isArabic {
            return "\(l10n.t(.afterPrayerAthkarPrefix)) \(l10n.salahName(prayer))"
        }
        return "\(l10n.t(.afterPrayerAthkarPrefix)) \(l10n.salahName(prayer))"
    }

    // MARK: - Single-Row RTL Prayer Horizon Strip (Fajr -> Isha, Tap to Expand)

    private var horizonStripButton: some View {
        let stripItems = viewModel.horizonStripPrayers(l10n: l10n)
        return Button {
            onSelectionHaptic()
            isExpanded.toggle()
        } label: {
            VStack(spacing: 6) {
                Rectangle()
                    .fill(activeSurface.foreground.opacity(0.16))
                    .frame(height: 1)

                HStack(spacing: 4) {
                    ForEach(stripItems) { item in
                        let isHighlighted = !viewModel.isPostIsha && item.id == viewModel.nextPrayerName.rawValue
                        VStack(spacing: 2) {
                            Text(item.label)
                                .font(.system(size: 10, weight: isHighlighted ? .bold : .semibold))
                                .opacity(isHighlighted ? 1.0 : 0.78)
                                .lineLimit(1)
                            Text(shortClockLabel(item.timestampMs))
                                .font(.system(size: 11, weight: isHighlighted ? .bold : .semibold))
                                .atharMonospacedDigits()
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            isHighlighted ? activeSurface.badgeBackground : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                    }

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .opacity(0.75)
                        .padding(.leading, 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isExpanded ? l10n.t(.collapsePrayers) : l10n.t(.expandPrayers))
    }

    private func shortClockLabel(_ epochMs: Int64) -> String {
        let full = DigitFormatter.formatEpochMs12h(
            epochMs,
            timeZoneIdentifier: viewModel.city.timezoneId,
            useArabicIndic: viewModel.useArabicIndicDigits
        )
        return full.replacingOccurrences(of: " AM", with: "").replacingOccurrences(of: " PM", with: "")
    }

    // MARK: - Expanded Full 6-Grid + Last Third of the Night ("الثلث الأخير")

    private var expandedPrayerDrawer: some View {
        let tiles = viewModel.remainingPrayerTiles(l10n: l10n)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
        let lastThirdFormatted = DigitFormatter.formatEpochMs12h(
            viewModel.lastThirdOfNightMs,
            timeZoneIdentifier: viewModel.city.timezoneId,
            useArabicIndic: viewModel.useArabicIndicDigits
        )

        return VStack(spacing: 8) {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(tiles) { tile in
                    VStack(spacing: 5) {
                        Image(systemName: tile.systemImage)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.goldAccent)
                        Text(tile.label)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                        Text(DigitFormatter.formatEpochMs12h(tile.timestampMs, timeZoneIdentifier: viewModel.city.timezoneId, useArabicIndic: viewModel.useArabicIndicDigits))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                            .atharMonospacedDigits()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 6)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                }
            }

            HStack(spacing: 10) {
                Image(systemName: "moon.stars.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.isNightWindow ? AtharTheme.color(hex: AtharTheme.Hex.nightActiveBorder) : palette.goldAccent)
                Text(l10n.t(.lastThirdOfNight))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(lastThirdFormatted)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(viewModel.isNightWindow ? AtharTheme.color(hex: AtharTheme.Hex.nightActiveInk) : palette.emeraldAccent)
                    .atharMonospacedDigits()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                viewModel.isNightWindow ? AtharTheme.color(hex: AtharTheme.Hex.nightActiveSurface) : palette.surface,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        viewModel.isNightWindow ? AtharTheme.color(hex: AtharTheme.Hex.nightActiveBorder) : palette.border,
                        lineWidth: 1
                    )
            )
        }
    }
}
