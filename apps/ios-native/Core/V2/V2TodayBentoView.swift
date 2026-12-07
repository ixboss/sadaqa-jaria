// ============================================================================
// V2TodayBentoView.swift — Customizable Bento Today Screen:
// - Locked Top Anchor: Next Prayer Hero (#A7E8B5 active emerald, #0C1813 ink)
// - Explicit Edit Mode toggle (reorder + show/hide non-anchor modules)
// - Bento Modules: Continue Reading + Wird, Auto-Expiring Salah Check-In,
//   Daily Verse/Hadith/Dua, Quick Athkar/Qibla/Tasbih tiles.
// ============================================================================

import SwiftUI

public struct V2TodayBentoView: View {
    @ObservedObject private var viewModel: V2TodayViewModel
    private let palette: AtharTheme.Palette
    private let onSelectTab: (AtharShellTab) -> Void

    public init(
        viewModel: V2TodayViewModel,
        palette: AtharTheme.Palette,
        onSelectTab: @escaping (AtharShellTab) -> Void = { _ in }
    ) {
        self.viewModel = viewModel
        self.palette = palette
        self.onSelectTab = onSelectTab
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                headerStatusRow

                // Locked Top Anchor (non-removable, always pinned above customizable modules)
                nextPrayerHeroAnchor

                if viewModel.isEditMode {
                    editModeBanner
                    ForEach(viewModel.layout.orderedModules) { module in
                        editableModuleWrapper(for: module)
                    }
                } else {
                    ForEach(viewModel.layout.visibleModules) { module in
                        moduleView(for: module)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(palette.canvas)
    }

    // MARK: - Top Row (City, Hijri & Explicit Edit Mode Toggle)

    private var headerStatusRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(viewModel.city.nameEn) • \(viewModel.city.nameAr)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                if !viewModel.hijriLabelFormatted.isEmpty {
                    Text(viewModel.hijriLabelFormatted)
                        .font(.caption)
                        .foregroundStyle(palette.goldAccent)
                        .atharMonospacedDigits()
                }
            }
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    viewModel.toggleEditMode()
                }
            } label: {
                Label(
                    viewModel.isEditMode ? "Done" : "Edit Bento",
                    systemImage: viewModel.isEditMode ? "checkmark" : "slider.horizontal.3"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(viewModel.isEditMode ? palette.activePrayerInk : palette.goldAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    viewModel.isEditMode ? palette.activePrayerHero : palette.surface,
                    in: Capsule()
                )
                .overlay(
                    Capsule().strokeBorder(viewModel.isEditMode ? palette.activePrayerHero : palette.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.isEditMode ? "Finish Editing Bento" : "Edit Bento Layout")
        }
    }

    // MARK: - Locked Top Anchor: Next Prayer Hero (#A7E8B5)

    private var nextPrayerHeroAnchor: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Next Prayer • \(viewModel.nextPrayerName.labelEn)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if viewModel.isEditMode {
                    Label("Locked Anchor", systemImage: "lock.fill")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.activePrayerInk.opacity(0.12), in: Capsule())
                } else {
                    Text(viewModel.nextPrayerName.labelAr)
                        .font(.subheadline.weight(.bold))
                }
            }

            HStack(alignment: .lastTextBaseline) {
                Text(viewModel.nextPrayerFormatted)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .atharMonospacedDigits()
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("In")
                        .font(.caption2.weight(.semibold))
                        .opacity(0.75)
                    WidgetPrayerCountdownText(targetDate: viewModel.nextPrayerDate)
                        .font(.headline.weight(.bold))
                }
            }

            if let times = viewModel.prayerTimes {
                HStack(spacing: 6) {
                    ForEach(CorePrayerName.allCases) { prayer in
                        let isNext = prayer == viewModel.nextPrayerName
                        VStack(spacing: 2) {
                            Text(prayer.labelEn.prefix(3))
                                .font(.system(size: 10, weight: .semibold))
                                .opacity(isNext ? 1.0 : 0.7)
                            Text(
                                DigitFormatter.formatEpochMs12h(
                                    times.timestampMs(for: prayer),
                                    timeZoneIdentifier: viewModel.city.timezoneId,
                                    useArabicIndic: viewModel.useArabicIndicDigits
                                )
                                .replacingOccurrences(of: " AM", with: "")
                                .replacingOccurrences(of: " PM", with: "")
                            )
                            .font(.system(size: 11, weight: isNext ? .bold : .medium))
                            .atharMonospacedDigits()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            isNext ? palette.activePrayerInk.opacity(0.16) : palette.activePrayerInk.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                    }
                }
            }
        }
        .foregroundStyle(palette.activePrayerInk)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: - Edit Mode Banner & Controls

    private var editModeBanner: some View {
        HStack {
            Text("Reorder or hide modules below. Next Prayer stays pinned.")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            Spacer()
            Button("Reset") {
                viewModel.resetLayout()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.goldAccent)
        }
        .padding(.horizontal, 4)
    }

    private func editableModuleWrapper(for module: V2BentoModuleKind) -> some View {
        let isVisible = viewModel.layout.isVisible(module)
        let idx = viewModel.layout.orderedModules.firstIndex(of: module) ?? 0
        let lastIdx = max(0, viewModel.layout.orderedModules.count - 1)

        return HStack(spacing: 12) {
            Image(systemName: module.systemImage)
                .foregroundStyle(isVisible ? palette.goldAccent : palette.secondaryInk)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(module.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isVisible ? palette.primaryInk : palette.secondaryInk)
                Text(isVisible ? "Visible on Today" : "Hidden")
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
            }

            Spacer()

            HStack(spacing: 6) {
                Button {
                    viewModel.moveModuleUp(module)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                        .background(palette.canvas, in: Circle())
                }
                .disabled(idx == 0)

                Button {
                    viewModel.moveModuleDown(module)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                        .background(palette.canvas, in: Circle())
                }
                .disabled(idx == lastIdx)

                Button {
                    viewModel.setModuleVisible(module, visible: !isVisible)
                } label: {
                    Image(systemName: isVisible ? "eye.fill" : "eye.slash.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isVisible ? palette.emeraldAccent : palette.secondaryInk)
                        .frame(width: 32, height: 28)
                        .background(palette.canvas, in: Capsule())
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(palette.primaryInk)
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isVisible ? palette.border : palette.border.opacity(0.5), lineWidth: 1)
        )
        .opacity(isVisible ? 1.0 : 0.65)
    }

    // MARK: - Bento Modules

    @ViewBuilder
    private func moduleView(for module: V2BentoModuleKind) -> some View {
        switch module {
        case .continueReadingWird:
            continueReadingWirdCard
        case .salahCheckIn:
            if let prompt = viewModel.activeSalahCheckIn {
                salahCheckInCard(prompt: prompt)
            }
        case .dailyInspiration:
            dailyInspirationCard
        case .quickActions:
            quickActionsTiles
        }
    }

    private var continueReadingWirdCard: some View {
        let page = viewModel.readingProgress?.page ?? 1
        let line = viewModel.readingProgress?.lineNumber ?? 1
        return Button {
            onSelectTab(.mushaf)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "book.closed.fill")
                    .font(.title3)
                    .foregroundStyle(palette.goldAccent)
                    .frame(width: 44, height: 44)
                    .background(palette.canvas, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Continue Reading • Today's Wird")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Text(DigitFormatter.format("Page \(page) • Line \(line) • 20 pages/day", useArabicIndic: viewModel.useArabicIndicDigits))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                        .atharMonospacedDigits()
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border))
        }
        .buttonStyle(.plain)
    }

    private func salahCheckInCard(prompt: V2SalahCheckInPrompt) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Did you pray \(prompt.prayerLabelEn)? • \(prompt.prayerLabelAr)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Button {
                    viewModel.dismissActiveSalahCheckIn()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.secondaryInk)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss Salah Check-In")
            }

            HStack(spacing: 8) {
                salahStatusChip("Prayed", status: .prayed, highlight: true)
                salahStatusChip("Late", status: .late, highlight: false)
                salahStatusChip("Exempt", status: .exempt, highlight: false)
                salahStatusChip("Missed", status: .missed, highlight: false)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border))
    }

    private func salahStatusChip(_ label: String, status: CoreSalahStatus, highlight: Bool) -> some View {
        Button {
            viewModel.logSalahCheckIn(status)
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(highlight ? palette.activePrayerInk : palette.primaryInk)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    highlight ? palette.activePrayerHero : palette.canvas,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
        }
        .buttonStyle(.plain)
    }

    private var dailyInspirationCard: some View {
        let item = viewModel.dailyInspiration
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Daily \(item.kind)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.goldAccent)
                Spacer()
                Text(item.source)
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
            }
            Text(item.textAr)
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .multilineTextAlignment(.trailing)
            Text(item.textEn)
                .font(.footnote)
                .foregroundStyle(palette.secondaryInk)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border))
    }

    private var quickActionsTiles: some View {
        HStack(spacing: 10) {
            quickTile(title: "Athkar", subtitle: "أذكار", icon: "hands.sparkles.fill") {
                onSelectTab(.athkar)
            }
            quickTile(title: "Qibla", subtitle: "القبلة", icon: "safari.fill") {
                onSelectTab(.tools)
            }
            quickTile(title: "Tasbih", subtitle: "تسبيح", icon: "circle.dotted.circle") {
                onSelectTab(.athkar)
            }
        }
    }

    private func quickTile(title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(palette.goldAccent)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border))
        }
        .buttonStyle(.plain)
    }
}
