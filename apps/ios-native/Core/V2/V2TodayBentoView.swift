// ============================================================================
// V2TodayBentoView.swift — Gravity-Responsive Flagship Today Bento (Wave 2.2B):
// - Smart Time-of-Day Context Pill + Matching-Height Hijri Date & Qibla pair
// - V2TodayPrayerHeroView (Circadian Night-Glare Softening, inline active-window
//   Salah Check-In -> Post-Prayer Athkar morph, docked RTL Prayer Horizon Strip)
// - Drag-and-Drop Edit Mode (trailing 16pt reorder handle + haptic detent;
//   optional stationary 0.5s long-press without hijacking vertical scroll pans)
// - Generous bottom ScrollView breathing inset above iOS 26 Liquid Glass TabView
// ============================================================================

import SwiftUI
import UniformTypeIdentifiers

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
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(AtharTheme.color(hex: AtharTheme.Hex.darkActivePrayerHero).opacity(pressed ? 0.35 : 0), lineWidth: 1)
            )
            .scaleEffect(pressed && !reduceMotion ? 0.985 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: pressed)
    }
}

public struct V2TodayBentoView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ObservedObject private var viewModel: V2TodayViewModel
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let onSelectTab: (AtharShellTab) -> Void
    private let onOpenQibla: (() -> Void)?
    private let onOpenTasbih: (() -> Void)?
    private let onOpenPostPrayerAthkar: (() -> Void)?
    private let onOpenSurahAlKahf: (() -> Void)?

    @State private var selectionFeedbackCount: Int = 0
    @State private var reorderHapticCount: Int = 0
    @State private var draggingModule: V2BentoModuleKind?

    @MainActor
    public init(
        viewModel: V2TodayViewModel,
        l10n: V2L10n? = nil,
        palette: AtharTheme.Palette,
        onSelectTab: @escaping (AtharShellTab) -> Void = { _ in },
        onOpenQibla: (() -> Void)? = nil,
        onOpenTasbih: (() -> Void)? = nil,
        onOpenPostPrayerAthkar: (() -> Void)? = nil,
        onOpenSurahAlKahf: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.l10n = l10n ?? V2L10n()
        self.palette = palette
        self.onSelectTab = onSelectTab
        self.onOpenQibla = onOpenQibla
        self.onOpenTasbih = onOpenTasbih
        self.onOpenPostPrayerAthkar = onOpenPostPrayerAthkar
        self.onOpenSurahAlKahf = onOpenSurahAlKahf
    }

    private var activeSurface: AtharTheme.ActiveSurfaceTokens {
        AtharTheme.activeSurface(for: palette, isNightWindow: viewModel.isNightWindow)
    }

    /// Formats Ramadan countdown badge with clean Arabic comma spacing (`، `) and English comma spacing (`, `).
    nonisolated public static func formattedRamadanBadge(
        _ countdown: V2RamadanCountdown,
        isArabic: Bool,
        ramadanMubarakText: String,
        monthsUnit: String,
        daysUnit: String,
        useArabicIndic: Bool
    ) -> String {
        if countdown.isRamadanNow { return ramadanMubarakText }
        let separator = isArabic ? "، " : ", "
        let raw = "\(countdown.monthsRemaining) \(monthsUnit)\(separator)\(countdown.remainingDaysAfterMonths) \(daysUnit)"
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    private var bodyContent: some View {
        let isRegularWidth = V2AdaptiveLayout.usesAdaptiveGrid(horizontalSizeClass: horizontalSizeClass)
        let adaptiveModules = viewModel.layout.visibleModules.filter { $0 != .salahCheckIn }

        return VStack(spacing: 12) {
            headerStatusRow
            timeOfDayContextPill
            if viewModel.isEditMode {
                if viewModel.gravityMode == .critical {
                    prayerHeroSection
                    hijriAndQiblaPairRow
                } else {
                    hijriAndQiblaPairRow
                    prayerHeroSection
                }
                editModeBanner
                ForEach(viewModel.layout.orderedModules) { editableModuleRow(for: $0) }
            } else if isRegularWidth {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: V2AdaptiveLayout.todayAdaptiveMinColumnWidth), spacing: 12)],
                    alignment: .leading,
                    spacing: 12
                ) {
                    if viewModel.gravityMode == .critical {
                        prayerHeroSection
                        hijriAndQiblaPairRow
                    } else {
                        hijriAndQiblaPairRow
                        prayerHeroSection
                    }
                    ForEach(adaptiveModules) { moduleView(for: $0) }
                }
            } else {
                if viewModel.gravityMode == .critical {
                    prayerHeroSection
                    hijriAndQiblaPairRow
                } else {
                    hijriAndQiblaPairRow
                    prayerHeroSection
                }
                ForEach(adaptiveModules) { moduleView(for: $0) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, V2TodaySpacing.tabBarBreathingInset)
    }

    public var body: some View {
        ScrollView { bodyContent }
            .background(palette.canvas)
            .sensoryFeedback(.selection, trigger: selectionFeedbackCount)
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.75), trigger: reorderHapticCount)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { viewModel.handleSceneActive() }
            }
    }

    // MARK: - Header & Smart Time-of-Day Context Pill

    private var headerStatusRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.cityName(viewModel.city))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Text(viewModel.hijriLocalizedLabel(l10n))
                    .font(.caption)
                    .foregroundStyle(palette.goldAccent)
                    .atharMonospacedDigits()
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    viewModel.toggleEditMode()
                    draggingModule = nil
                }
            } label: {
                Label(
                    viewModel.isEditMode ? l10n.t(.done) : l10n.t(.editBento),
                    systemImage: viewModel.isEditMode ? "checkmark" : "slider.horizontal.3"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(viewModel.isEditMode ? activeSurface.foreground : palette.goldAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(viewModel.isEditMode ? activeSurface.background : palette.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(viewModel.isEditMode ? activeSurface.border : palette.border, lineWidth: 1))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.isEditMode ? l10n.t(.finishEditingBento) : l10n.t(.editBento))
        }
    }

    private var timeOfDayContextPill: some View {
        let ctx = viewModel.timeOfDayContext(l10n: l10n)
        return Button {
            if let tab = ctx.suggestedTab {
                selectionFeedbackCount += 1
                onSelectTab(tab)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: ctx.systemImage)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.goldAccent)
                Text(ctx.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if ctx.suggestedTab != nil {
                    Image(systemName: l10n.isArabic ? "chevron.left" : "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(palette.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: 20))
    }

    private var hijriAndQiblaPairRow: some View {
        V2TodayHijriQiblaPairView(
            viewModel: viewModel, l10n: l10n, palette: palette, activeSurface: activeSurface
        ) {
            selectionFeedbackCount += 1
            if let onOpenQibla { onOpenQibla() } else { onSelectTab(.tools) }
        }
    }

    private var prayerHeroSection: some View {
        V2TodayPrayerHeroView(
            viewModel: viewModel, l10n: l10n, palette: palette,
            onSelectionHaptic: { selectionFeedbackCount += 1 },
            onOpenPostPrayerAthkar: {
                if let onOpenPostPrayerAthkar { onOpenPostPrayerAthkar() } else { onSelectTab(.athkar) }
            }
        )
        .contentTransition(.numericText(countsDown: true))
    }

    // MARK: - Drag-and-Drop Edit Mode (Trailing 16pt Reorder Handles, Zero Legacy Arrows)

    private var editModeBanner: some View {
        HStack {
            Text(l10n.t(.editModeBanner))
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            Spacer()
            Button(l10n.t(.reset)) {
                reorderHapticCount += 1
                viewModel.resetLayout()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.goldAccent)
        }
        .padding(.horizontal, 4)
    }

    private func editableModuleRow(for module: V2BentoModuleKind) -> some View {
        let isVisible = viewModel.layout.isVisible(module)
        let isDragging = draggingModule == module
        return HStack(spacing: 12) {
            Image(systemName: module.systemImage)
                .foregroundStyle(isVisible ? palette.goldAccent : palette.secondaryInk)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.moduleTitle(module))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isVisible ? palette.primaryInk : palette.secondaryInk)
                Text(isVisible ? l10n.t(.visibleOnToday) : l10n.t(.hiddenLabel))
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
            }
            Spacer(minLength: 8)
            Button {
                selectionFeedbackCount += 1
                viewModel.setModuleVisible(module, visible: !isVisible)
            } label: {
                Image(systemName: isVisible ? "eye.fill" : "eye.slash.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isVisible ? palette.emeraldAccent : palette.secondaryInk)
                    .frame(width: 34, height: 30)
                    .background(palette.canvas, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isVisible ? l10n.t(.hiddenLabel) : l10n.t(.visibleOnToday))

            Image(systemName: "line.3.horizontal")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
                .frame(width: 28, height: 32)
                .contentShape(Rectangle())
                .accessibilityLabel(l10n.t(.dragToReorderHint))
        }
        .padding(.leading, 14)
        .padding(.trailing, V2TodaySpacing.dragHandleTrailingInset)
        .padding(.vertical, 13)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isDragging ? palette.goldAccent : (isVisible ? palette.border : palette.border.opacity(0.5)), lineWidth: isDragging ? 1.5 : 1)
        )
        .opacity(isDragging ? 0.85 : (isVisible ? 1.0 : 0.65))
        .onDrag {
            draggingModule = module
            reorderHapticCount += 1
            return NSItemProvider(object: module.rawValue as NSString)
        }
        .onDrop(
            of: [UTType.plainText],
            delegate: V2BentoModuleDropDelegate(
                targetModule: module,
                draggingModule: $draggingModule,
                orderedModulesProvider: { viewModel.layout.orderedModules },
                onMove: { from, to in viewModel.moveModule(from: from, to: to) },
                onHapticDetent: { reorderHapticCount += 1 }
            )
        )
    }

    // MARK: - Bento Modules (Stationary 0.5s Long-Press Enters Edit Mode Without Scroll Hijack)

    private var stationaryEditModeLongPress: some Gesture {
        LongPressGesture(
            minimumDuration: V2TodaySpacing.cardLongPressDuration,
            maximumDistance: V2TodaySpacing.cardLongPressMaxDistance
        )
        .onEnded { _ in
            guard !viewModel.isEditMode else { return }
            reorderHapticCount += 1
            withAnimation(.easeInOut(duration: 0.2)) { viewModel.isEditMode = true }
        }
    }

    @ViewBuilder
    private func moduleView(for module: V2BentoModuleKind) -> some View {
        switch module {
        case .continueReadingWird:
            continueReadingWirdCard
                .simultaneousGesture(stationaryEditModeLongPress)
        case .salahCheckIn:
            EmptyView()
        case .dailyInspiration:
            dailyInspirationCard
                .simultaneousGesture(stationaryEditModeLongPress)
        case .quickActions:
            VStack(spacing: 12) {
                ramadanCountdownCard
                quickActionsTiles
            }
            .simultaneousGesture(stationaryEditModeLongPress)
        }
    }

    private var continueReadingWirdCard: some View {
        let page = viewModel.readingProgress?.page ?? 1
        let line = viewModel.readingProgress?.lineNumber ?? 1
        let outerRadius: CGFloat = 18
        let cardPadding: CGFloat = 14
        let iconRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: cardPadding)

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                selectionFeedbackCount += 1
                onSelectTab(.mushaf)
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "book.closed.fill")
                        .font(.title3)
                        .foregroundStyle(palette.goldAccent)
                        .frame(width: 42, height: 42)
                        .background(palette.canvas, in: RoundedRectangle(cornerRadius: iconRadius, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l10n.t(.continueReadingWird))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        Text(DigitFormatter.format("\(l10n.t(.pageLabel)) \(page) • \(l10n.t(.lineLabel)) \(line) • \(l10n.t(.pagesPerDay))", useArabicIndic: viewModel.useArabicIndicDigits))
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                            .atharMonospacedDigits()
                    }
                    Spacer()
                    Image(systemName: l10n.isArabic ? "chevron.left" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if viewModel.isJumuahKahfWindow {
                Button {
                    selectionFeedbackCount += 1
                    if let onOpenSurahAlKahf { onOpenSurahAlKahf() } else { onSelectTab(.mushaf) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.goldAccent)
                        Text(l10n.t(.surahAlKahfJumuah))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Spacer(minLength: 4)
                        Image(systemName: l10n.isArabic ? "arrow.left" : "arrow.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(palette.goldAccent)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(palette.canvas, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.goldAccent.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.t(.surahAlKahfJumuah))
            }
        }
        .padding(cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: outerRadius, style: .continuous).strokeBorder(palette.border))
    }

    private var dailyInspirationCard: some View {
        let item = viewModel.currentInspirationItem
        let sharePayload = "\(item.textAr)\n\n\(item.textEn)\n— \(item.source)"
        let outerRadius: CGFloat = 20
        let cardPadding: CGFloat = 16
        let innerRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: cardPadding)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Picker("", selection: $viewModel.selectedInspirationTab) {
                    Text(l10n.t(.dailyAyah)).tag(V2InspirationTab.ayah)
                    Text(l10n.t(.dailyHadith)).tag(V2InspirationTab.hadith)
                    Text(l10n.t(.dailyDua)).tag(V2InspirationTab.dua)
                }
                .pickerStyle(.segmented)

                ShareLink(item: sharePayload) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.goldAccent)
                        .frame(width: 34, height: 34)
                        .background(palette.canvas, in: RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(l10n.t(.share))
            }
            Text(item.textAr)
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                .lineSpacing(8)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .rightToLeft)
                .padding(.vertical, 4)
            if !l10n.isArabic {
                Text(item.textEn)
                    .font(.footnote)
                    .foregroundStyle(palette.secondaryInk)
                    .lineSpacing(4)
            }
            Text(item.source)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.goldAccent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .rightToLeft)
        }
        .padding(cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: outerRadius, style: .continuous).strokeBorder(palette.border))
    }

    private var ramadanCountdownCard: some View {
        let rc = viewModel.ramadanCountdown
        let badge = Self.formattedRamadanBadge(
            rc,
            isArabic: l10n.isArabic,
            ramadanMubarakText: l10n.t(.ramadanMubarak),
            monthsUnit: l10n.t(.monthsRemaining),
            daysUnit: l10n.t(.daysRemaining),
            useArabicIndic: viewModel.useArabicIndicDigits
        )
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(l10n.t(.ramadanCountdown), systemImage: "moon.stars.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.goldAccent)
                Spacer()
                Text(badge)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.emeraldAccent)
                    .atharMonospacedDigits()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.canvas).frame(height: 7)
                    Capsule().fill(palette.emeraldAccent).frame(width: max(12, geo.size.width * rc.progressFraction), height: 7)
                }
            }
            .frame(height: 7)
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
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
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border))
        }
        .buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: 16))
    }
}
