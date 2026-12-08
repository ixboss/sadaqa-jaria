// ============================================================================
// V2KhatmahPlannerView.swift — Wave 2.8 Ergonomic 3-Mode Khatmah Planner UI:
// - Upper-half read-only progress, calm auto-rebalance & Hijri/Gregorian ETA
// - Lower-half thumb-zone segmented mode selector, presets, stepper & checklist
// - Pinned bottom action/summary rail (.safeAreaInset(edge: .bottom)) with
//   live pace readout and 1-tap "+1 Page" mint Capsule CTA (zero dead void).
// ============================================================================

import SwiftUI

public struct V2KhatmahPlannerView: View {
    private let core: any CoreAPI
    private let defaults: UserDefaults
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onProgressSynced: (() -> Void)?

    @State private var state: V2KhatmahPlannerState

    @MainActor
    public init(
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        l10n: V2L10n? = nil,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onProgressSynced: (() -> Void)? = nil
    ) {
        self.core = core
        self.defaults = defaults
        self.l10n = l10n ?? V2L10n()
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onProgressSynced = onProgressSynced
        _state = State(initialValue: V2KhatmahPlannerStorage.load(defaults: defaults, core: core))
    }

    private func txt(_ ar: String, _ en: String) -> String { l10n.isArabic ? ar : en }
    private func fmt(_ raw: String) -> String { DigitFormatter.format(raw, useArabicIndic: useArabicIndicDigits) }

    private var todayKey: String { V2KhatmahPlannerEngine.dayKey(for: Date()) }
    private var snapshot: V2KhatmahScheduleSnapshot { V2KhatmahPlannerEngine.evaluate(state) }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // Upper-half: visual progress & calm schedule readout
                    progressCard
                    rebalanceAndEtaCard
                    if state.mode != .perPrayer {
                        paceBreakdownCard
                    }

                    // Push interactive controls into lower-half thumb reach when sheet has extra vertical space
                    Spacer(minLength: 12)

                    // Lower-half thumb zone: mode selector + presets/stepper + interactive checklist
                    modeSelector
                    modeControlsCard
                    if state.mode == .perPrayer {
                        perPrayerChecklistCard
                    }
                }
                .padding(16)
                .frame(minHeight: max(420, proxy.size.height - 92), alignment: .top)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomSummaryActionRail
        }
        .background(palette.canvas.ignoresSafeArea())
        .navigationTitle(l10n.t(.toolKhatmahTitle))
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 1. Progress Hero

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(txt("تقدم الختمة", "Mushaf Progress")).font(.headline.weight(.bold))
                Spacer()
                Text(fmt("\(state.completedPages) / \(V2KhatmahPlan.totalMushafPages)"))
                    .font(.subheadline.weight(.bold)).atharMonospacedDigits()
            }
            ProgressView(value: state.progressFraction).tint(palette.activePrayerInk)
            HStack {
                Text(fmt(txt("المنجز: \(Int((state.progressFraction * 100).rounded()))٪", "Completed: \(Int((state.progressFraction * 100).rounded()))%")))
                    .font(.caption.weight(.semibold)).atharMonospacedDigits()
                Spacer()
                Text(fmt(txt("المتبقي: \(snapshot.remainingPages) صفحة", "Remaining: \(snapshot.remainingPages) pages")))
                    .font(.caption.weight(.semibold)).atharMonospacedDigits()
            }
        }
        .foregroundStyle(palette.activePrayerInk).padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - 2. Segmented Mode Selector

    private var modeSelector: some View {
        Picker(txt("نمط الختمة", "Khatmah Mode"), selection: Binding(
            get: { state.mode },
            set: { newMode in mutateState { $0.mode = newMode } }
        )) {
            ForEach(V2KhatmahMode.allCases) { mode in
                Text(mode.label(isArabic: l10n.isArabic)).tag(mode)
            }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - 3. Calm Auto-Rebalance & Projected Finish Card

    private var rebalanceAndEtaCard: some View {
        let accent: Color = {
            switch snapshot.paceStatus {
            case .completed, .ahead, .onTrack: return palette.emeraldAccent
            case .behind: return palette.goldAccent
            }
        }()
        let icon: String = {
            switch snapshot.paceStatus {
            case .completed: return "checkmark.seal.fill"
            case .ahead: return "sparkles"
            case .onTrack: return "leaf.fill"
            case .behind: return "arrow.triangle.2.circlepath"
            }
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.subheadline.weight(.semibold)).foregroundStyle(accent)
                Text(snapshot.statusMessage(isArabic: l10n.isArabic, useArabicIndic: useArabicIndicDigits))
                    .font(.caption.weight(.bold)).foregroundStyle(palette.primaryInk)
                Spacer(minLength: 4)
                if snapshot.isRebalanced {
                    Text(txt("توزيع ذكي", "Smart Pace"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.goldAccent)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(palette.goldAccent.opacity(0.14), in: Capsule())
                }
            }
            Divider().overlay(palette.border)
            HStack {
                Text(txt("الإتمام المتوقع", "Projected Finish"))
                    .font(.caption).foregroundStyle(palette.secondaryInk)
                Spacer()
                Text(snapshot.projectedFinishLabel(isArabic: l10n.isArabic, useArabicIndic: useArabicIndicDigits))
                    .font(.caption.weight(.semibold)).foregroundStyle(palette.goldAccent)
                    .atharMonospacedDigits()
            }
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    // MARK: - 4. Mode-Specific Controls

    @ViewBuilder
    private var modeControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch state.mode {
            case .byDuration:
                Text(txt("المدة المستهدفة", "Target Duration"))
                    .font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk)
                HStack(spacing: 8) {
                    ForEach(V2KhatmahPlannerState.durationPresets, id: \.self) { days in
                        presetPill(fmt(txt("\(days) يوم", "\(days)d")), selected: state.targetDays == days) {
                            mutateState { $0.targetDays = days }
                        }
                    }
                }
                Stepper(
                    fmt(txt("مخصص: \(state.targetDays) يوم", "Custom: \(state.targetDays) days")),
                    value: Binding(get: { state.targetDays }, set: { val in mutateState { $0.targetDays = val } }),
                    in: 1...365
                ).foregroundStyle(palette.primaryInk)

            case .byDailyTarget:
                Text(txt("الورد اليومي", "Daily Reading Target"))
                    .font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk)
                Picker("", selection: Binding(
                    get: { state.targetUnit },
                    set: { unit in
                        mutateState {
                            $0.targetUnit = unit
                            $0.targetAmount = unit == .pages ? 20 : 1
                        }
                    }
                )) {
                    ForEach(V2KhatmahTargetUnit.allCases) { unit in
                        Text(unit.label(isArabic: l10n.isArabic)).tag(unit)
                    }
                }.pickerStyle(.segmented)
                HStack(spacing: 8) {
                    ForEach(state.targetUnit.presets, id: \.self) { amount in
                        let unitLabel = state.targetUnit.label(isArabic: l10n.isArabic)
                        presetPill(fmt("\(amount) \(unitLabel)"), selected: state.targetAmount == amount) {
                            mutateState { $0.targetAmount = amount }
                        }
                    }
                }
                Stepper(
                    fmt("\(txt("مخصص", "Custom")): \(state.targetAmount) \(state.targetUnit.label(isArabic: l10n.isArabic))"),
                    value: Binding(get: { state.targetAmount }, set: { val in mutateState { $0.targetAmount = val } }),
                    in: 1...state.targetUnit.maxAmount
                ).foregroundStyle(palette.primaryInk)

            case .perPrayer:
                Text(txt("الصفحات اليومية الموزعة على ٥ صلوات", "Daily Pages Split Across 5 Prayers"))
                    .font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk)
                HStack(spacing: 8) {
                    ForEach([10, 20, 40], id: \.self) { pages in
                        presetPill(fmt(txt("\(pages) صفحة", "\(pages)p")), selected: state.perPrayerDailyPages == pages) {
                            mutateState { $0.perPrayerDailyPages = pages }
                        }
                    }
                }
                Stepper(
                    fmt(txt("اليومي: \(state.perPrayerDailyPages) صفحة", "Daily: \(state.perPrayerDailyPages) pages")),
                    value: Binding(get: { state.perPrayerDailyPages }, set: { val in mutateState { $0.perPrayerDailyPages = val } }),
                    in: 5...V2KhatmahPlan.totalMushafPages
                ).foregroundStyle(palette.primaryInk)
            }
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    // MARK: - 5. Per-Prayer Interactive Daily Checklist

    private var perPrayerChecklistCard: some View {
        let completed = state.completedSlots(forDayKey: todayKey)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(txt("ورد الصلوات اليوم", "Today's Prayer Checklist"))
                    .font(.subheadline.weight(.bold)).foregroundStyle(palette.primaryInk)
                Spacer()
                Text(fmt("\(completed.count) / 5"))
                    .font(.caption.weight(.bold)).foregroundStyle(palette.emeraldAccent).atharMonospacedDigits()
            }
            ForEach(snapshot.prayerSplit) { item in
                let isDone = completed.contains(item.prayer)
                Button {
                    mutateState { $0.togglePrayer(item.prayer, dayKey: todayKey, slotPages: item.pages) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isDone ? palette.emeraldAccent : palette.secondaryInk)
                        Text(item.prayer.label(isArabic: l10n.isArabic))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        Spacer()
                        Text(fmt(txt("\(item.pages) صفحات", "\(item.pages) pages")))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isDone ? palette.emeraldAccent : palette.goldAccent)
                            .atharMonospacedDigits()
                    }
                    .padding(.vertical, 8).padding(.horizontal, 12)
                    .background(palette.canvas, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    // MARK: - 6. Pace Breakdown (Modes 1 & 2)

    private var paceBreakdownCard: some View {
        let perPrayer = snapshot.prayerSplit.first?.pages ?? 0
        return HStack(spacing: 12) {
            paceBox(title: txt("صفحات يومية", "Daily Pages"), value: fmt("\(snapshot.adjustedDailyPages)"))
            paceBox(title: txt("لكل صلاة (٥×)", "Per Prayer (5x)"), value: fmt("\(perPrayer)"))
            paceBox(title: txt("أيام متبقية", "Days Left"), value: fmt("\(snapshot.remainingDays)"))
        }
    }

    private func paceBox(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title3.weight(.bold)).atharMonospacedDigits().foregroundStyle(palette.goldAccent)
            Text(title).font(.caption2).foregroundStyle(palette.secondaryInk).lineLimit(1)
        }
        .frame(maxWidth: .infinity).padding(12)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    // MARK: - 7. Pinned Bottom Action & Summary Rail

    private var bottomSummaryActionRail: some View {
        let isCompleted = state.completedPages >= V2KhatmahPlan.totalMushafPages
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(fmt(txt("الورد: \(snapshot.adjustedDailyPages) ص/يوم", "Pace: \(snapshot.adjustedDailyPages) p/day")))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .atharMonospacedDigits()
                Text(fmt(txt("المتبقي \(snapshot.remainingPages) صفحة", "\(snapshot.remainingPages) pages left")))
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .atharMonospacedDigits()
            }

            Spacer(minLength: 8)

            Button {
                mutateState { $0.completedPages = min(V2KhatmahPlan.totalMushafPages, $0.completedPages + 1) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isCompleted ? "checkmark.seal.fill" : "plus.circle.fill")
                    Text(isCompleted ? txt("مكتملة", "Completed") : fmt(txt("+1 صفحة", "+1 Page")))
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isCompleted ? palette.secondaryInk : palette.activePrayerInk)
                .padding(.horizontal, 20)
                .frame(minHeight: 48)
                .background(isCompleted ? palette.border : palette.activePrayerHero, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isCompleted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .background(palette.surface.opacity(0.88))
        .overlay(alignment: .top) {
            Rectangle().fill(palette.border).frame(height: 0.5)
        }
    }

    private func presetPill(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .font(.caption.weight(.bold)).padding(.horizontal, 12).padding(.vertical, 8)
            .background(selected ? palette.emeraldAccent.opacity(0.2) : palette.canvas, in: Capsule())
            .foregroundStyle(selected ? palette.emeraldAccent : palette.primaryInk)
    }

    private func mutateState(_ block: (inout V2KhatmahPlannerState) -> Void) {
        var next = state
        block(&next)
        state = next
        V2KhatmahPlannerStorage.save(next, defaults: defaults, core: core)
        onProgressSynced?()
    }
}
