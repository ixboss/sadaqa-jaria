// ============================================================================
// V2TodayBentoView.swift — Gravity-Responsive Flagship Today Bento:
// - Smart Time-of-Day Context Pill at top
// - Adaptive Grid evaluated on scenePhase -> .active (90s grace window):
//   * .critical (<=30m): Full-width #A7E8B5 Next Prayer Hero + 3x2 dark grid
//   * .restful (>30m): Top 2x2 Bento (Calligraphic Day Card + Mini Live Qibla
//     56pt Canvas needle + 1-tap Salah Check-in) + 3x2 Ameen Prayer Times Grid
// - Daily Inspiration 3-tab card (آية اليوم | حديث اليوم | دعاء اليوم) + Share
// - Ramadan Countdown Bento + Continue Reading / Wird respecting Edit Mode
// ============================================================================

import SwiftUI

public struct V2TactileCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let palette: AtharTheme.Palette
    private let cornerRadius: CGFloat

    public init(palette: AtharTheme.Palette, cornerRadius: CGFloat = 16) {
        self.palette = palette
        self.cornerRadius = cornerRadius
    }

    public func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(AtharTheme.color(hex: AtharTheme.Hex.darkActivePrayerHero).opacity(pressed ? 0.35 : 0), lineWidth: 1))
            .scaleEffect(pressed && !reduceMotion ? 0.985 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: pressed)
    }
}

public struct V2TodayBentoView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var viewModel: V2TodayViewModel
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let onSelectTab: (AtharShellTab) -> Void
    private let onOpenQibla: (() -> Void)?
    private let onOpenTasbih: (() -> Void)?
    @State private var selectionFeedbackCount: Int = 0

    @MainActor
    public init(viewModel: V2TodayViewModel, l10n: V2L10n? = nil, palette: AtharTheme.Palette, onSelectTab: @escaping (AtharShellTab) -> Void = { _ in }, onOpenQibla: (() -> Void)? = nil, onOpenTasbih: (() -> Void)? = nil) {
        self.viewModel = viewModel; self.l10n = l10n ?? V2L10n(); self.palette = palette
        self.onSelectTab = onSelectTab; self.onOpenQibla = onOpenQibla; self.onOpenTasbih = onOpenTasbih
    }

    private var bodyContent: some View {
        VStack(spacing: 12) {
            headerStatusRow
            timeOfDayContextPill
            if viewModel.gravityMode == .critical {
                nextPrayerHeroCard; remainingPrayerGrid3x2
            } else {
                restfulTop2x2Bento; nextPrayerHeroCard; remainingPrayerGrid3x2
            }
            if viewModel.isEditMode {
                editModeBanner
                ForEach(viewModel.layout.orderedModules) { editableModuleWrapper(for: $0) }
            } else {
                ForEach(viewModel.layout.visibleModules) { moduleView(for: $0) }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    public var body: some View {
        ScrollView { bodyContent }
            .background(palette.canvas)
            .sensoryFeedback(.selection, trigger: selectionFeedbackCount)
            .onChange(of: scenePhase) { _, phase in if phase == .active { viewModel.handleSceneActive() } }
    }

    // MARK: - Header & Smart Time-of-Day Context Pill

    private var headerStatusRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.cityName(viewModel.city)).font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk)
                Text(viewModel.hijriLocalizedLabel(l10n)).font(.caption).foregroundStyle(palette.goldAccent).atharMonospacedDigits()
            }
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { viewModel.toggleEditMode() }
            } label: {
                Label(viewModel.isEditMode ? l10n.t(.done) : l10n.t(.editBento), systemImage: viewModel.isEditMode ? "checkmark" : "slider.horizontal.3")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(viewModel.isEditMode ? palette.activePrayerInk : palette.goldAccent)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(viewModel.isEditMode ? palette.activePrayerHero : palette.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(viewModel.isEditMode ? palette.activePrayerHero : palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.isEditMode ? l10n.t(.finishEditingBento) : l10n.t(.editBento))
        }
    }

    private var timeOfDayContextPill: some View {
        let ctx = viewModel.timeOfDayContext(l10n: l10n)
        return Button {
            if let tab = ctx.suggestedTab { selectionFeedbackCount += 1; onSelectTab(tab) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: ctx.systemImage).font(.caption.weight(.bold)).foregroundStyle(palette.goldAccent)
                Text(ctx.label).font(.caption.weight(.semibold)).foregroundStyle(palette.primaryInk).lineLimit(1)
                Spacer(minLength: 4)
                if ctx.suggestedTab != nil {
                    Image(systemName: l10n.isArabic ? "chevron.left" : "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(palette.secondaryInk)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(palette.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: 20))
    }

    // MARK: - Restful Top 2x2 Bento (Calligraphic Day + Mini Qibla & 1-Tap Check-In)

    private var restfulTop2x2Bento: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow { calligraphicDayCard; VStack(spacing: 10) { miniQiblaGlanceCard; compactSalahCheckInTile } }
        }
    }

    private var calligraphicDayCard: some View {
        let dayName = l10n.weekdayName(for: viewModel.lastRefreshedAt, timeZone: viewModel.city.timeZone)
        let greg = l10n.gregorianShortDate(for: viewModel.lastRefreshedAt, timeZone: viewModel.city.timeZone, useArabicIndic: viewModel.useArabicIndicDigits)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(l10n.t(.hijriLabel)).font(.caption2.weight(.semibold)).foregroundStyle(palette.goldAccent)
                Spacer()
                if viewModel.isHijriMaghribRolled {
                    Text(l10n.t(.maghribRolled)).font(.system(size: 9, weight: .bold)).foregroundStyle(palette.activePrayerInk)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(palette.activePrayerHero, in: Capsule())
                }
            }
            Text(dayName).font(.system(size: 28, weight: .heavy, design: .serif)).foregroundStyle(palette.primaryInk).minimumScaleFactor(0.75).lineLimit(1)
            Spacer(minLength: 4)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t(.hijriLabel)).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.secondaryInk)
                    Text(viewModel.hijriLocalizedLabel(l10n)).font(.caption2.weight(.bold)).foregroundStyle(palette.goldAccent).lineLimit(1).minimumScaleFactor(0.7)
                }
                Divider().frame(height: 24).background(palette.border)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t(.gregorianLabel)).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.secondaryInk)
                    Text(greg).font(.caption2.weight(.semibold)).foregroundStyle(palette.primaryInk).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private var miniQiblaGlanceCard: some View {
        let bearing = viewModel.qiblaBearingDegrees
        let label = DigitFormatter.format(String(format: "%.0f°", bearing), useArabicIndic: viewModel.useArabicIndicDigits)
        return Button {
            selectionFeedbackCount += 1
            if let onOpenQibla { onOpenQibla() } else { onSelectTab(.tools) }
        } label: {
            HStack(spacing: 10) {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2 - 2
                    ctx.stroke(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(palette.border), lineWidth: 1.5)
                    let rad = (bearing - 90.0) * .pi / 180.0
                    let tip = CGPoint(x: center.x + cos(rad) * (radius - 5), y: center.y + sin(rad) * (radius - 5))
                    let tail = CGPoint(x: center.x - cos(rad) * (radius * 0.4), y: center.y - sin(rad) * (radius * 0.4))
                    var needle = Path(); needle.move(to: tail); needle.addLine(to: tip)
                    ctx.stroke(needle, with: .color(palette.emeraldAccent), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 3, y: tip.y - 3, width: 6, height: 6)), with: .color(palette.goldAccent))
                }
                .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.t(.qiblaLabel)).font(.caption.weight(.bold)).foregroundStyle(palette.primaryInk)
                    Text(label).font(.subheadline.weight(.bold)).foregroundStyle(palette.emeraldAccent).atharMonospacedDigits()
                    Text(l10n.t(.qiblaTapHint)).font(.system(size: 9)).foregroundStyle(palette.secondaryInk)
                }
                Spacer(minLength: 0)
            }
            .padding(10).frame(maxWidth: .infinity)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: 16))
    }

    private var compactSalahCheckInTile: some View {
        let latestEntry = viewModel.todaySalahEntries.filter { !$0.deleted }.max(by: { $0.loggedAt < $1.loggedAt })
        return HStack(spacing: 6) {
            if let prompt = viewModel.activeSalahCheckIn {
                Text("\(l10n.t(.didYouPray)) \(l10n.salahName(prompt.prayer))\(l10n.isArabic ? "؟" : "?")")
                    .font(.caption2.weight(.bold)).foregroundStyle(palette.primaryInk).lineLimit(1).minimumScaleFactor(0.72)
                Spacer(minLength: 2)
                Button { selectionFeedbackCount += 1; viewModel.logSalahCheckIn(.prayed) } label: {
                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(palette.activePrayerInk)
                        .frame(width: 28, height: 26).background(palette.activePrayerHero, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel(l10n.t(.prayed))
                Button { selectionFeedbackCount += 1; viewModel.dismissActiveSalahCheckIn() } label: {
                    Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(palette.secondaryInk)
                        .frame(width: 28, height: 26).background(palette.canvas, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel(l10n.t(.dismissCheckIn))
            } else if let entry = latestEntry {
                let statusText: String = entry.status == .prayed
                    ? "\(l10n.t(.prayedPrefix)) \(l10n.salahName(entry.prayerName)) ✓"
                    : "\(l10n.salahName(entry.prayerName)) · \(salahStatusLabel(entry.status))"
                Image(systemName: "checkmark.seal.fill").font(.caption).foregroundStyle(palette.emeraldAccent)
                Text(statusText).font(.caption2.weight(.semibold)).foregroundStyle(palette.primaryInk).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            } else {
                Image(systemName: V2TodayViewModel.skyIcon(for: viewModel.nextPrayerName)).font(.caption2).foregroundStyle(palette.goldAccent)
                Text("\(l10n.t(.nextPrayer)): \(l10n.prayerName(viewModel.nextPrayerName))")
                    .font(.caption2.weight(.semibold)).foregroundStyle(palette.secondaryInk).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private func salahStatusLabel(_ status: CoreSalahStatus) -> String {
        switch status { case .prayed: return l10n.t(.prayed); case .late: return l10n.t(.late); case .exempt: return l10n.t(.exempt); case .missed: return l10n.t(.missed) }
    }

    // MARK: - Next Prayer Hero (#A7E8B5) & 3x2 Remaining Prayer Tiles (#13241C)

    private var nextPrayerHeroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("\(l10n.t(.nextPrayer)) · \(l10n.prayerName(viewModel.nextPrayerName))", systemImage: V2TodayViewModel.skyIcon(for: viewModel.nextPrayerName))
                    .font(.subheadline.weight(.bold))
                Spacer()
                if viewModel.isEditMode {
                    Label(l10n.t(.lockedAnchor), systemImage: "lock.fill")
                        .font(.caption2.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(palette.activePrayerInk.opacity(0.12), in: Capsule())
                }
            }
            HStack(alignment: .lastTextBaseline) {
                Text(viewModel.nextPrayerFormatted).font(.system(size: 34, weight: .bold, design: .rounded)).atharMonospacedDigits()
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(l10n.t(.remainingLabel)).font(.caption2.weight(.semibold)).opacity(0.75)
                    WidgetPrayerCountdownText(targetDate: viewModel.nextPrayerDate).font(.headline.weight(.bold))
                }
            }
        }
        .foregroundStyle(palette.activePrayerInk)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var remainingPrayerGrid3x2: some View {
        let tiles = viewModel.remainingPrayerTiles(l10n: l10n)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(tiles) { tile in
                VStack(spacing: 5) {
                    Image(systemName: tile.systemImage).font(.caption.weight(.semibold)).foregroundStyle(palette.goldAccent)
                    Text(tile.label).font(.caption2.weight(.semibold)).foregroundStyle(palette.secondaryInk).lineLimit(1)
                    Text(DigitFormatter.formatEpochMs12h(tile.timestampMs, timeZoneIdentifier: viewModel.city.timezoneId, useArabicIndic: viewModel.useArabicIndicDigits))
                        .font(.caption.weight(.bold)).foregroundStyle(palette.primaryInk).atharMonospacedDigits().lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 10).padding(.horizontal, 6)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
            }
        }
    }

    // MARK: - Edit Mode & Bento Modules

    private var editModeBanner: some View {
        HStack {
            Text(l10n.t(.editModeBanner)).font(.caption).foregroundStyle(palette.secondaryInk)
            Spacer()
            Button(l10n.t(.reset)) { viewModel.resetLayout() }.font(.caption.weight(.semibold)).foregroundStyle(palette.goldAccent)
        }.padding(.horizontal, 4)
    }

    private func editableModuleWrapper(for module: V2BentoModuleKind) -> some View {
        let isVisible = viewModel.layout.isVisible(module)
        let idx = viewModel.layout.orderedModules.firstIndex(of: module) ?? 0
        let lastIdx = max(0, viewModel.layout.orderedModules.count - 1)
        return HStack(spacing: 12) {
            Image(systemName: module.systemImage).foregroundStyle(isVisible ? palette.goldAccent : palette.secondaryInk).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.moduleTitle(module)).font(.subheadline.weight(.semibold)).foregroundStyle(isVisible ? palette.primaryInk : palette.secondaryInk)
                Text(isVisible ? l10n.t(.visibleOnToday) : l10n.t(.hiddenLabel)).font(.caption2).foregroundStyle(palette.secondaryInk)
            }
            Spacer()
            HStack(spacing: 6) {
                Button { viewModel.moveModuleUp(module) } label: { Image(systemName: "chevron.up").font(.caption.weight(.bold)).frame(width: 28, height: 28).background(palette.canvas, in: Circle()) }.disabled(idx == 0)
                Button { viewModel.moveModuleDown(module) } label: { Image(systemName: "chevron.down").font(.caption.weight(.bold)).frame(width: 28, height: 28).background(palette.canvas, in: Circle()) }.disabled(idx == lastIdx)
                Button { viewModel.setModuleVisible(module, visible: !isVisible) } label: {
                    Image(systemName: isVisible ? "eye.fill" : "eye.slash.fill").font(.caption.weight(.semibold))
                        .foregroundStyle(isVisible ? palette.emeraldAccent : palette.secondaryInk).frame(width: 32, height: 28).background(palette.canvas, in: Capsule())
                }
            }.buttonStyle(.plain).foregroundStyle(palette.primaryInk)
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(isVisible ? palette.border : palette.border.opacity(0.5), lineWidth: 1))
        .opacity(isVisible ? 1.0 : 0.65)
    }

    @ViewBuilder
    private func moduleView(for module: V2BentoModuleKind) -> some View {
        switch module {
        case .continueReadingWird: continueReadingWirdCard
        case .salahCheckIn: if let prompt = viewModel.activeSalahCheckIn { salahCheckInCard(prompt: prompt) }
        case .dailyInspiration: dailyInspirationCard
        case .quickActions: VStack(spacing: 12) { ramadanCountdownCard; quickActionsTiles }
        }
    }

    private var continueReadingWirdCard: some View {
        let page = viewModel.readingProgress?.page ?? 1
        let line = viewModel.readingProgress?.lineNumber ?? 1
        return Button { selectionFeedbackCount += 1; onSelectTab(.mushaf) } label: {
            HStack(spacing: 14) {
                Image(systemName: "book.closed.fill").font(.title3).foregroundStyle(palette.goldAccent)
                    .frame(width: 44, height: 44).background(palette.canvas, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(l10n.t(.continueReadingWird)).font(.subheadline.weight(.semibold)).foregroundStyle(palette.primaryInk)
                    Text(DigitFormatter.format("\(l10n.t(.pageLabel)) \(page) • \(l10n.t(.lineLabel)) \(line) • \(l10n.t(.pagesPerDay))", useArabicIndic: viewModel.useArabicIndicDigits))
                        .font(.caption).foregroundStyle(palette.secondaryInk).atharMonospacedDigits()
                }
                Spacer()
                Image(systemName: l10n.isArabic ? "chevron.left" : "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(palette.secondaryInk)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border))
        }.buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: 18))
    }

    private func salahCheckInCard(prompt: V2SalahCheckInPrompt) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(l10n.t(.didYouPray)) \(l10n.salahName(prompt.prayer))؟").font(.subheadline.weight(.semibold)).foregroundStyle(palette.primaryInk)
                Spacer()
                Button { viewModel.dismissActiveSalahCheckIn() } label: {
                    Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(palette.secondaryInk)
                }.buttonStyle(.plain).accessibilityLabel(l10n.t(.dismissCheckIn))
            }
            HStack(spacing: 8) {
                salahStatusChip(l10n.t(.prayed), status: .prayed, highlight: true)
                salahStatusChip(l10n.t(.late), status: .late, highlight: false)
                salahStatusChip(l10n.t(.exempt), status: .exempt, highlight: false)
                salahStatusChip(l10n.t(.missed), status: .missed, highlight: false)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border))
    }

    private func salahStatusChip(_ label: String, status: CoreSalahStatus, highlight: Bool) -> some View {
        Button { selectionFeedbackCount += 1; viewModel.logSalahCheckIn(status) } label: {
            Text(label).font(.caption.weight(.semibold))
                .foregroundStyle(highlight ? palette.activePrayerInk : palette.primaryInk)
                .frame(maxWidth: .infinity).padding(.vertical, 8)
                .background(highlight ? palette.activePrayerHero : palette.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }.buttonStyle(.plain)
    }

    private var dailyInspirationCard: some View {
        let item = viewModel.currentInspirationItem
        let sharePayload = "\(item.textAr)\n\n\(item.textEn)\n— \(item.source)"
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Picker("", selection: $viewModel.selectedInspirationTab) {
                    Text(l10n.t(.dailyAyah)).tag(V2InspirationTab.ayah)
                    Text(l10n.t(.dailyHadith)).tag(V2InspirationTab.hadith)
                    Text(l10n.t(.dailyDua)).tag(V2InspirationTab.dua)
                }.pickerStyle(.segmented)
                ShareLink(item: sharePayload) {
                    Image(systemName: "square.and.arrow.up").font(.caption.weight(.bold)).foregroundStyle(palette.goldAccent)
                        .frame(width: 30, height: 30).background(palette.canvas, in: Circle())
                }.accessibilityLabel(l10n.t(.share))
            }
            Text(item.textAr).font(.title3.weight(.semibold)).foregroundStyle(palette.primaryInk)
                .lineSpacing(8).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft).padding(.vertical, 4)
            if !l10n.isArabic { Text(item.textEn).font(.footnote).foregroundStyle(palette.secondaryInk).lineSpacing(4) }
            Text(item.source).font(.caption2.weight(.semibold)).foregroundStyle(palette.goldAccent)
                .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border))
    }

    private var ramadanCountdownCard: some View {
        let rc = viewModel.ramadanCountdown
        let badge = rc.isRamadanNow ? l10n.t(.ramadanMubarak)
            : DigitFormatter.format("\(rc.monthsRemaining) \(l10n.t(.monthsRemaining)) · \(rc.remainingDaysAfterMonths) \(l10n.t(.daysRemaining))", useArabicIndic: viewModel.useArabicIndicDigits)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(l10n.t(.ramadanCountdown), systemImage: "moon.stars.fill").font(.caption.weight(.bold)).foregroundStyle(palette.goldAccent)
                Spacer()
                Text(badge).font(.caption.weight(.bold)).foregroundStyle(palette.emeraldAccent).atharMonospacedDigits()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.canvas).frame(height: 7)
                    Capsule().fill(palette.emeraldAccent).frame(width: max(12, geo.size.width * rc.progressFraction), height: 7)
                }
            }.frame(height: 7)
        }
        .padding(14).background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private var quickActionsTiles: some View {
        HStack(spacing: 10) {
            quickTile(title: l10n.t(.quickAthkar), icon: "hands.sparkles.fill") { onSelectTab(.athkar) }
            quickTile(title: l10n.t(.quickQibla), icon: "safari.fill") { if let onOpenQibla { onOpenQibla() } else { onSelectTab(.tools) } }
            quickTile(title: l10n.t(.quickTasbih), icon: "circle.dotted.circle") { if let onOpenTasbih { onOpenTasbih() } else { onSelectTab(.athkar) } }
        }
    }

    private func quickTile(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button { selectionFeedbackCount += 1; action() } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3).foregroundStyle(palette.goldAccent)
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(palette.primaryInk)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 14)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border))
        }.buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: 16))
    }
}
