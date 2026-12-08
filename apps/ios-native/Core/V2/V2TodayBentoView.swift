// ============================================================================
// V2TodayBentoView.swift — Wave 2.4B Asymmetric 6-Prayer Flagship Today Bento:
// - Editorial Brand Header ("غَيْث" / "Ghayth" 28pt Bold) + compact offline
//   location chip + clean 2-button trailing cluster (Bookmarks + Settings)
// - Row 1 (62% / 38%, 10pt gutter): Weekday + Hijri + Gregorian + unified
//   contextual micro-pill | Live Qibla compass ring (#A7E8B5 + haptic +-3 deg)
// - Row 2 (6-Prayer Asymmetric 2-Row Grid incl. Sunrise / الشروق):
//   Row A: Active/Upcoming Prayer 2x Mint Hero (~66%) with live countdown +
//          2pt bottom progress bar | Immediate Next Boundary 1x (~34%)
//   Row B: Remaining 4 prayers in equal 1x cells with 4pt gold reminder dot
// - Row 3 & 4: Daily Wird Resume card (circular progress ring) + Segmented
//   Daily Ayah/Hadith/Dua card
// - Clean .safeAreaPadding(.bottom, 28) above native iOS 26 Liquid Glass TabView
//   + deterministic drag/reorder & show/hide eye toggles in Edit Mode.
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

/// Proportional 2-tile row layout (e.g. 62%/38% or 66%/34%) with matching heights
/// and automatic RTL mirroring via SwiftUI `Layout`.
private struct V2SplitRowLayout: Layout {
    let leadingFraction: CGFloat
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let totalWidth = proposal.width ?? 360
        let usableWidth = max(0, totalWidth - spacing)
        let leadingWidth = usableWidth * leadingFraction
        let trailingWidth = usableWidth - leadingWidth

        let leadingSize = subviews[0].sizeThatFits(ProposedViewSize(width: leadingWidth, height: nil))
        let trailingSize = subviews[1].sizeThatFits(ProposedViewSize(width: trailingWidth, height: nil))
        return CGSize(width: totalWidth, height: max(leadingSize.height, trailingSize.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let usableWidth = max(0, bounds.width - spacing)
        let leadingWidth = usableWidth * leadingFraction
        let trailingWidth = usableWidth - leadingWidth
        let height = bounds.height

        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: leadingWidth, height: height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX + leadingWidth + spacing, y: bounds.minY),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: trailingWidth, height: height)
        )
    }
}

public struct V2TodayBentoView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.v2LaunchHeroNamespace) private var launchHeroNamespace
    @Environment(\.v2LaunchHeroInOverlay) private var launchHeroInOverlay
    @ObservedObject private var viewModel: V2TodayViewModel
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let onSelectTab: (AtharShellTab) -> Void
    private let onOpenQibla: (() -> Void)?
    private let onOpenTasbih: (() -> Void)?
    private let onOpenFavorites: (() -> Void)?
    private let onOpenSettings: (() -> Void)?
    private let onOpenPostPrayerAthkar: (() -> Void)?
    private let onOpenSurahAlKahf: (() -> Void)?
    private let headingProvider: any V2HeadingProviding

    @State private var selectionFeedbackCount: Int = 0
    @State private var reorderHapticCount: Int = 0
    @State private var qiblaAlignHapticCount: Int = 0
    @State private var liveHeadingDegrees: Double?
    @State private var wasQiblaAligned: Bool = false
    @State private var draggingModule: V2BentoModuleKind?
    @StateObject private var gpsLocator = V2GPSCityLocator()

    @MainActor
    public init(
        viewModel: V2TodayViewModel,
        l10n: V2L10n? = nil,
        palette: AtharTheme.Palette,
        onSelectTab: @escaping (AtharShellTab) -> Void = { _ in },
        onOpenQibla: (() -> Void)? = nil,
        onOpenTasbih: (() -> Void)? = nil,
        onOpenFavorites: (() -> Void)? = nil,
        onOpenSettings: (() -> Void)? = nil,
        onOpenPostPrayerAthkar: (() -> Void)? = nil,
        onOpenSurahAlKahf: (() -> Void)? = nil,
        headingProvider: (any V2HeadingProviding)? = nil
    ) {
        self.viewModel = viewModel
        self.l10n = l10n ?? V2L10n()
        self.palette = palette
        self.onSelectTab = onSelectTab
        self.onOpenQibla = onOpenQibla
        self.onOpenTasbih = onOpenTasbih
        self.onOpenFavorites = onOpenFavorites
        self.onOpenSettings = onOpenSettings
        self.onOpenPostPrayerAthkar = onOpenPostPrayerAthkar
        self.onOpenSurahAlKahf = onOpenSurahAlKahf
        self.headingProvider = headingProvider ?? V2CoreLocationHeadingProvider()
    }

    private var prayerCellBackground: Color {
        colorScheme == .light ? Color.white : palette.surface
    }

    private var qiblaAlignmentDelta: Double? {
        guard let heading = liveHeadingDegrees else { return nil }
        let raw = (viewModel.qiblaBearingDegrees - heading + 540.0).truncatingRemainder(dividingBy: 360.0) - 180.0
        return raw
    }

    private var isQiblaAligned: Bool {
        guard let delta = qiblaAlignmentDelta else { return false }
        return abs(delta) <= 3.0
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
            editorialBrandHeader
            if viewModel.isEditMode {
                row1DateAndQiblaBento
                row2AsymmetricSixPrayerGrid
                editModeBanner
                ForEach(viewModel.layout.orderedModules) { editableModuleRow(for: $0) }
            } else if isRegularWidth {
                row1DateAndQiblaBento
                row2AsymmetricSixPrayerGrid
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: V2AdaptiveLayout.todayAdaptiveMinColumnWidth), spacing: 12)],
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(adaptiveModules) { moduleView(for: $0) }
                }
            } else {
                row1DateAndQiblaBento
                row2AsymmetricSixPrayerGrid
                ForEach(adaptiveModules) { moduleView(for: $0) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    public var body: some View {
        ScrollView { bodyContent }
            .safeAreaPadding(.bottom, 28)
            .background(palette.canvas)
            .overlay(alignment: .top) { topSafeAreaFadeMask }
            .overlay(alignment: .bottom) { thumbZoneSalahCapsuleOverlay }
            .sensoryFeedback(.selection, trigger: selectionFeedbackCount)
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.75), trigger: reorderHapticCount)
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.85), trigger: qiblaAlignHapticCount)
            .onAppear {
                headingProvider.onHeadingUpdate = { newHeading in
                    liveHeadingDegrees = newHeading
                    let alignedNow = isQiblaAligned
                    if alignedNow && !wasQiblaAligned {
                        qiblaAlignHapticCount += 1
                    }
                    wasQiblaAligned = alignedNow
                }
                headingProvider.startUpdating()
            }
            .onDisappear {
                headingProvider.stopUpdating()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { viewModel.handleSceneActive() }
            }
    }

    // MARK: - Editorial Brand Header ("غَيْث" / "Ghayth" 28pt Bold + Inline Location Chip + 2-Button Cluster)

    private var editorialBrandHeader: some View {
        let brandTitle = l10n.t(.brandName)
        let locationText = l10n.isArabic
            ? "\(l10n.cityName(viewModel.city)) · محدث محلياً"
            : "\(l10n.cityName(viewModel.city)) · Updated locally"

        let useHeroMorph = launchHeroNamespace != nil && !reduceMotion

        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(brandTitle)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                    .opacity(useHeroMorph ? 0 : 1)
                    .accessibilityHidden(useHeroMorph)
                    .overlay(alignment: .leading) {
                        if let heroNS = launchHeroNamespace, !reduceMotion, !launchHeroInOverlay {
                            Text(brandTitle)
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(palette.primaryInk)
                                .lineLimit(1)
                                .matchedGeometryEffect(id: V2GhaythLaunchOverlay.heroWordmarkID, in: heroNS)
                        }
                    }

                Button {
                    selectionFeedbackCount += 1
                    gpsLocator.requestCurrentCity { coord in
                        viewModel.updateCityFromGPS(coordinate: coord)
                        Task { await viewModel.resyncAdhanAlerts() }
                    }
                } label: {
                    HStack(spacing: 5) {
                        if gpsLocator.isLocating {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(palette.emeraldAccent)
                        } else {
                            Image(systemName: "location.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.emeraldAccent)
                        }
                        Text(verbatim: locationText)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(palette.secondaryInk)
                            .lineLimit(1)
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.secondaryInk.opacity(0.75))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(palette.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(gpsLocator.isLocating)
                .accessibilityLabel(l10n.isArabic ? "تحديث الموقع عبر GPS" : "Refresh location via GPS")
            }

            Spacer(minLength: 8)

            if viewModel.isEditMode {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.toggleEditMode()
                        draggingModule = nil
                    }
                } label: {
                    Label(l10n.t(.done), systemImage: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.activePrayerInk)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(palette.activePrayerHero, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(l10n.t(.finishEditingBento))
            } else {
                HStack(spacing: 8) {
                    Button {
                        selectionFeedbackCount += 1
                        onOpenFavorites?()
                    } label: {
                        Image(systemName: "bookmark.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.goldAccent)
                            .frame(width: 40, height: 40)
                            .background(palette.surface, in: Circle())
                            .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(l10n.t(.favorites))

                    Button {
                        selectionFeedbackCount += 1
                        onOpenSettings?()
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                            .frame(width: 40, height: 40)
                            .background(palette.surface, in: Circle())
                            .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(l10n.t(.settings))
                }
            }
        }
    }

    // MARK: - Row 1: Asymmetric 62% / 38% (10pt Gutter) — Date + Unified Micro-Pill | Live Qibla Compass

    private var row1DateAndQiblaBento: some View {
        V2SplitRowLayout(leadingFraction: 0.62, spacing: 10) {
            dateAndContextTile
            liveQiblaTile
        }
    }

    private var dateAndContextTile: some View {
        let dayName = l10n.weekdayName(for: viewModel.lastRefreshedAt, timeZone: viewModel.city.timeZone)
        let greg = l10n.gregorianShortDate(
            for: viewModel.lastRefreshedAt,
            timeZone: viewModel.city.timeZone,
            useArabicIndic: viewModel.useArabicIndicDigits
        )
        let pill = viewModel.unifiedContextPill(l10n: l10n)
        let outerRadius: CGFloat = 20
        let cardPadding: CGFloat = 14
        let innerRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: cardPadding)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(dayName)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if viewModel.isHijriMaghribRolled {
                    Text(l10n.t(.maghribRolled))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(palette.activePrayerInk)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(palette.activePrayerHero, in: Capsule())
                }
            }

            Text(viewModel.hijriLocalizedLabel(l10n))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.goldAccent)
                .atharMonospacedDigits()
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Text(greg)
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
                .atharMonospacedDigits()
                .lineLimit(1)

            Spacer(minLength: 4)

            Button {
                selectionFeedbackCount += 1
                if pill.isAlKahfAction {
                    if let onOpenSurahAlKahf { onOpenSurahAlKahf() } else { onSelectTab(.mushaf) }
                } else if let tab = pill.suggestedTab {
                    onSelectTab(tab)
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: pill.systemImage)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(palette.goldAccent)
                    Text(pill.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                        .atharMonospacedDigits()
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(palette.canvas, in: RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(!pill.isAlKahfAction && pill.suggestedTab == nil)
        }
        .padding(cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    /// Subtle top safe-area blur + canvas gradient scrim so scrolling cards never clash with Dynamic Island / status bar.
    private var topSafeAreaFadeMask: some View {
        GeometryReader { proxy in
            let topInset = max(proxy.safeAreaInsets.top, 44)
            LinearGradient(
                stops: [
                    .init(color: palette.canvas.opacity(0.96), location: 0.0),
                    .init(color: palette.canvas.opacity(0.80), location: 0.68),
                    .init(color: palette.canvas.opacity(0.0), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .background(
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black.opacity(0.60), location: 0.65),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .frame(height: topInset + 16)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
        .allowsHitTesting(false)
    }

    /// Floating thumb-zone Salah check-in capsule above native iOS 26 TabView safe area (zero extra scroll bloat).
    @ViewBuilder
    private var thumbZoneSalahCapsuleOverlay: some View {
        if !viewModel.isEditMode, let prompt = viewModel.thumbZoneSalahCapsulePrompt {
            V2TodaySalahCapsule(
                prompt: prompt,
                l10n: l10n,
                palette: palette,
                onPrayed: {
                    withAnimation(V2QiblaDockMotion.animation(reduceMotion: reduceMotion)) {
                        viewModel.logSalahCheckIn(.prayed)
                    }
                },
                onDismiss: {
                    selectionFeedbackCount += 1
                    withAnimation(V2QiblaDockMotion.animation(reduceMotion: reduceMotion)) {
                        viewModel.dismissActiveSalahCheckIn()
                    }
                }
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// Top Qibla card: permanently renders the full live Qibla compass ring.
    private var liveQiblaTile: some View {
        qiblaCompassTile
    }

    private var qiblaCompassTile: some View {
        let bearing = viewModel.qiblaBearingDegrees
        let aligned = isQiblaAligned
        let ringColor = aligned ? AtharTheme.color(hex: AtharTheme.Hex.darkActivePrayerHero) : palette.border
        let needleAngle = qiblaAlignmentDelta ?? bearing
        let bearingLabel = DigitFormatter.format(String(format: "%.0f°", bearing), useArabicIndic: viewModel.useArabicIndicDigits)
        let outerRadius: CGFloat = 20

        return Button {
            selectionFeedbackCount += 1
            if let onOpenQibla { onOpenQibla() } else { onSelectTab(.tools) }
        } label: {
            VStack(spacing: 8) {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2 - 3
                    ctx.stroke(
                        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(ringColor),
                        lineWidth: aligned ? 2.5 : 1.5
                    )
                    let rad = (needleAngle - 90.0) * .pi / 180.0
                    let tip = CGPoint(x: center.x + cos(rad) * (radius - 5), y: center.y + sin(rad) * (radius - 5))
                    let tail = CGPoint(x: center.x - cos(rad) * (radius * 0.35), y: center.y - sin(rad) * (radius * 0.35))
                    var needle = Path()
                    needle.move(to: tail)
                    needle.addLine(to: tip)
                    ctx.stroke(
                        needle,
                        with: .color(aligned ? AtharTheme.color(hex: AtharTheme.Hex.darkActivePrayerHero) : palette.emeraldAccent),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                    )
                    V2KaabaGlyph.draw(in: &ctx, center: tip, size: 14, gold: palette.goldAccent)
                }
                .frame(width: 52, height: 52)

                VStack(spacing: 2) {
                    Text(l10n.t(.qiblaLabel))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text(bearingLabel)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(aligned ? AtharTheme.color(hex: AtharTheme.Hex.darkActivePrayerHero) : palette.emeraldAccent)
                        .atharMonospacedDigits()
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                    .strokeBorder(aligned ? AtharTheme.color(hex: AtharTheme.Hex.darkActivePrayerHero) : palette.border, lineWidth: aligned ? 1.5 : 1)
            )
        }
        .buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: outerRadius))
        .accessibilityLabel("\(l10n.t(.qiblaLabel)) \(bearingLabel)")
    }

    // MARK: - Row 2: 6-Prayer Asymmetric 2-Row Bento Grid (Includes Sunrise / الشروق)

    @ViewBuilder
    private var row2AsymmetricSixPrayerGrid: some View {
        if let grid = viewModel.asymmetricSixPrayerGrid(l10n: l10n) {
            VStack(spacing: 10) {
                V2SplitRowLayout(leadingFraction: 0.66, spacing: 10) {
                    activePrayerHeroCell(grid: grid)
                    nextBoundaryCell(cell: grid.nextBoundary)
                }

                HStack(spacing: 8) {
                    ForEach(grid.remainingFour) { cell in
                        compactPrayerCell(cell: cell)
                    }
                }
            }
        }
    }

    private func activePrayerHeroCell(grid: V2AsymmetricPrayerGrid) -> some View {
        let heroBg = palette.activePrayerHero // #A7E8B5
        let heroInk = palette.activePrayerInk // #0C1813
        let outerRadius: CGFloat = 20
        let cardPadding: CGFloat = 14
        let innerRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: cardPadding)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: grid.hero.systemImage)
                    .font(.subheadline.weight(.bold))
                Text(grid.hero.label)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                if viewModel.isEditMode {
                    Image(systemName: "lock.fill")
                        .font(.caption2.weight(.bold))
                } else {
                    Text(l10n.t(.nextPrayer))
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(heroInk.opacity(0.12), in: Capsule())
                }
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(viewModel.nextPrayerFormatted)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .atharMonospacedDigits()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(l10n.t(.remainingLabel))
                        .font(.system(size: 10, weight: .semibold))
                        .opacity(0.75)
                    Text(viewModel.nextPrayerDate, style: .timer)
                        .font(.subheadline.weight(.bold))
                        .atharMonospacedDigits()
                        .contentTransition(.numericText(countsDown: true))
                        .lineLimit(1)
                }
            }

            if viewModel.layout.isVisible(.salahCheckIn), case .postPrayerAthkar = viewModel.heroSalahCheckInState {
                inlineSalahCheckInPill(heroInk: heroInk, heroBg: heroBg, innerRadius: innerRadius)
            }

            Spacer(minLength: 2)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(heroInk.opacity(0.18))
                        .frame(height: 2)
                    Capsule()
                        .fill(heroInk.opacity(0.78))
                        .frame(width: max(8, geo.size.width * grid.heroProgress), height: 2)
                }
            }
            .frame(height: 2)
        }
        .foregroundStyle(heroInk)
        .padding(cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(heroBg, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
    }

    @ViewBuilder
    private func inlineSalahCheckInPill(heroInk: Color, heroBg: Color, innerRadius: CGFloat) -> some View {
        switch viewModel.heroSalahCheckInState {
        case .hidden:
            EmptyView()
        case .prompt:
            EmptyView() // shown in floating thumb-zone V2TodaySalahCapsule

        case .postPrayerAthkar(let prayer, _):
            Button {
                selectionFeedbackCount += 1
                if let onOpenPostPrayerAthkar { onOpenPostPrayerAthkar() } else { onSelectTab(.athkar) }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "hands.sparkles.fill")
                        .font(.caption2.weight(.bold))
                    Text(verbatim: l10n.postPrayerAthkarLabel(for: prayer))
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: l10n.isArabic ? "arrow.left" : "arrow.right")
                        .font(.caption2.weight(.bold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(heroInk.opacity(0.12), in: RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func nextBoundaryCell(cell: V2AsymmetricPrayerCell) -> some View {
        let outerRadius: CGFloat = 20
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: cell.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                Spacer(minLength: 4)
                if cell.hasActiveReminder {
                    Circle()
                        .fill(palette.goldAccent)
                        .frame(width: 4, height: 4)
                }
            }

            Spacer(minLength: 4)

            Text(cell.label)
                .font(.caption.weight(.bold))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)

            Text(shortClockLabel(cell.timestampMs))
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.primaryInk)
                .atharMonospacedDigits()
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(prayerCellBackground, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    private func compactPrayerCell(cell: V2AsymmetricPrayerCell) -> some View {
        let outerRadius: CGFloat = 16
        return VStack(spacing: 5) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: cell.systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                    .frame(maxWidth: .infinity)
                if cell.hasActiveReminder {
                    Circle()
                        .fill(palette.goldAccent)
                        .frame(width: 4, height: 4)
                }
            }

            Text(cell.label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(shortClockLabel(cell.timestampMs))
                .font(.caption.weight(.bold))
                .foregroundStyle(palette.primaryInk)
                .atharMonospacedDigits()
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(prayerCellBackground, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    private func shortClockLabel(_ epochMs: Int64) -> String {
        let full = DigitFormatter.formatEpochMs12h(
            epochMs,
            timeZoneIdentifier: viewModel.city.timezoneId,
            useArabicIndic: viewModel.useArabicIndicDigits
        )
        return full.replacingOccurrences(of: " AM", with: "").replacingOccurrences(of: " PM", with: "")
    }

    // MARK: - Deterministic Edit Mode (Reorder + Show/Hide Eye Toggles; Zero Freeform Resizing)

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
            quickActionsTiles
                .simultaneousGesture(stationaryEditModeLongPress)
        }
    }

    // MARK: - Row 3: Daily Wird Resume Card (with Circular Progress Ring)

    private var continueReadingWirdCard: some View {
        let page = max(1, min(604, Int(viewModel.readingProgress?.page ?? 1)))
        let line = viewModel.readingProgress?.lineNumber ?? 1
        let progress = min(max(Double(page) / 604.0, 0.02), 1.0)
        let pctLabel = DigitFormatter.format("\(Int((progress * 100).rounded()))%", useArabicIndic: viewModel.useArabicIndicDigits)
        let outerRadius: CGFloat = 20
        let cardPadding: CGFloat = 14

        return Button {
            selectionFeedbackCount += 1
            onSelectTab(.mushaf)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(palette.border, lineWidth: 3.5)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(palette.goldAccent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(pctLabel)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(palette.primaryInk)
                        .atharMonospacedDigits()
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 4) {
                    Text(l10n.t(.continueReadingWird))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Text(DigitFormatter.format("\(l10n.t(.pageLabel)) \(page) • \(l10n.t(.lineLabel)) \(line) • \(l10n.t(.pagesPerDay))", useArabicIndic: viewModel.useArabicIndicDigits))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                        .atharMonospacedDigits()
                }

                Spacer(minLength: 4)

                Image(systemName: l10n.isArabic ? "chevron.left" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
            }
            .padding(cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: outerRadius, style: .continuous).strokeBorder(palette.border))
            .contentShape(Rectangle())
        }
        .buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: outerRadius))
    }

    // MARK: - Row 4: Segmented Daily Ayah / Hadith / Dua Card

    private var dailyInspirationCard: some View {
        let item = viewModel.currentInspirationItem
        let categoryLabel: String = {
            switch item.tab {
            case .ayah: return l10n.t(.dailyAyah)
            case .hadith: return l10n.t(.dailyHadith)
            case .dua: return l10n.t(.dailyDua)
            }
        }()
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

                V2GhaythShareButton(
                    content: {
                        V2GhaythShareCardContent.inspiration(item, categoryLabel: categoryLabel, includeEnglish: !l10n.isArabic)
                    },
                    onBeforeShare: { selectionFeedbackCount += 1 }
                ) {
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
