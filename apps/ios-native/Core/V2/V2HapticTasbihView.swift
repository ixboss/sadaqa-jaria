// ============================================================================
// V2HapticTasbihView.swift — Wave 2.0c Haptic Tasbih Counter.
// Preset dhikr pills (SubhanAllah 33, Alhamdulillah 33, AllahuAkbar 33,
// Istighfar 100, Custom), large ergonomic tap zone, 50ms anti-pocket debounce
// + active-app guard, progressional SwiftUI .sensoryFeedback ramp, and V2L10n.
// ============================================================================

import SwiftUI

public struct V2HapticTasbihView: View {
    private struct HapticTrigger: Equatable {
        var nonce: Int = 0
        var tier: V2ProgressionalHapticTier = .lightGentle
    }

    @ObservedObject private var store: V2TasbihStore
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @AppStorage(V2AppLanguagePreference.storageKey) private var appLanguageCode: String = V2L10n.defaultLanguageCode
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showResetDialog: Bool = false
    @State private var showCustomEditor: Bool = false
    @State private var draftPhraseAr: String = ""
    @State private var draftPhraseEn: String = ""
    @State private var draftTarget: Int = 33
    @State private var tapGuard = V2TapDebounceGuard()
    @State private var hapticTrigger = HapticTrigger()

    public init(
        store: V2TasbihStore,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool
    ) {
        self.store = store
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
    }

    private var language: V2AppLanguagePreference {
        V2AppLanguagePreference(rawValue: appLanguageCode) ?? .arabic
    }

    private var isArabic: Bool { language == .arabic }

    private func label(_ ar: String, _ en: String) -> String {
        isArabic ? ar : en
    }

    public var body: some View {
        VStack(spacing: 18) {
            presetPickerStrip
            statsRow
            tapZoneButton
            bottomActionsRow
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
        .navigationTitle(label("التسبيح", "Haptic Tasbih"))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(trigger: hapticTrigger) { _, newValue in
            newValue.tier.sensoryFeedback
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(V2L10n.text(.done, language: language)) { dismiss() }
                    .foregroundStyle(palette.goldAccent)
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showResetDialog = true
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .foregroundStyle(palette.secondaryInk)
                }
                .accessibilityLabel(label("إعادة تعيين التسبيح", "Reset Tasbih"))
            }
        }
        .confirmationDialog(
            label("إعادة تعيين عدّاد التسبيح", "Reset Tasbih Counter"),
            isPresented: $showResetDialog,
            titleVisibility: .visible
        ) {
            Button(label("إعادة الجلسة الحالية", "Reset Current Session"), role: .destructive) {
                store.resetSession()
            }
            Button(label("إعادة عداد اليوم", "Reset Today's Count"), role: .destructive) {
                store.resetToday()
            }
            Button(V2L10n.text(.cancel, language: language), role: .cancel) {}
        }
        .sheet(isPresented: $showCustomEditor) {
            customEditorSheet
        }
    }

    // MARK: - Preset Picker

    private var presetPickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(V2TasbihPreset.allPresets) { preset in
                    let isSelected = store.selectedPresetId == preset.id
                    Button {
                        if preset.isCustom {
                            draftPhraseAr = store.customPhraseAr
                            draftPhraseEn = store.customPhraseEn
                            draftTarget = store.customTarget
                            store.selectPreset(preset)
                            showCustomEditor = true
                        } else {
                            store.selectPreset(preset)
                        }
                    } label: {
                        VStack(spacing: 2) {
                            Text(isArabic ? preset.phraseAr : preset.phraseEn)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                            Text(store.formatted(preset.isCustom ? store.customTarget : preset.defaultTarget, useArabicIndic: useArabicIndicDigits))
                                .font(.caption2.weight(.semibold))
                                .atharMonospacedDigits()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            isSelected ? palette.activePrayerHero : palette.surface,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .foregroundStyle(isSelected ? palette.activePrayerInk : palette.primaryInk)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isSelected ? palette.activePrayerHero : palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Stats Row

    private var statsRow: some View {
        HStack(spacing: 10) {
            statBadge(
                label: label("الدورات", "Cycles"),
                value: store.formatted(store.completedCycles, useArabicIndic: useArabicIndicDigits),
                numericValue: store.completedCycles
            )
            statBadge(
                label: label("اليوم", "Today"),
                value: store.formatted(store.todayTotal, useArabicIndic: useArabicIndicDigits),
                numericValue: store.todayTotal
            )
            statBadge(
                label: label("الإجمالي", "Lifetime"),
                value: store.formatted(store.lifetimeTotal, useArabicIndic: useArabicIndicDigits),
                numericValue: store.lifetimeTotal
            )
        }
    }

    private func statBadge(label: String, value: String, numericValue: Int) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.headline.weight(.bold))
                .atharMonospacedDigits()
                .foregroundStyle(palette.primaryInk)
                .contentTransition(.numericText())
                .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: numericValue)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    // MARK: - Ergonomic Tap Zone

    private var tapZoneButton: some View {
        Button {
            handleTasbihTap()
        } label: {
            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Text(store.activePhraseAr)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(palette.primaryInk)
                        .multilineTextAlignment(.center)
                    if !isArabic {
                        Text(store.activePhraseEn)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.goldAccent)
                    }
                }

                ZStack {
                    Circle()
                        .stroke(palette.border, lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: store.cycleProgress)
                        .stroke(
                            palette.emeraldAccent,
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: store.cycleProgress)

                    VStack(spacing: 4) {
                        Text(store.formatted(store.sessionCount, useArabicIndic: useArabicIndicDigits))
                            .font(.system(size: 52, weight: .bold, design: .rounded))
                            .atharMonospacedDigits()
                            .foregroundStyle(palette.primaryInk)
                            .contentTransition(.numericText())
                            .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: store.sessionCount)
                        Text(label("الهدف ", "Target ") + store.formatted(store.activeTarget, useArabicIndic: useArabicIndicDigits))
                            .font(.caption.weight(.semibold))
                            .atharMonospacedDigits()
                            .foregroundStyle(palette.secondaryInk)
                            .contentTransition(.numericText())
                            .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: store.activeTarget)
                    }
                }
                .frame(width: 210, height: 210)

                Text(label("اضغط في أي مكان للعدّ", "Tap anywhere to count"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.secondaryInk)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            label(
                "عدّ \(store.activePhraseAr). العدد الحالي \(store.sessionCount) من \(store.activeTarget).",
                "Count \(store.activePhraseEn). Current count \(store.sessionCount) of \(store.activeTarget)."
            )
        )
    }

    private func handleTasbihTap() {
        let now = ProcessInfo.processInfo.systemUptime
        guard tapGuard.shouldAcceptTap(at: now, isAppActive: scenePhase == .active) else { return }

        let pulse = store.increment()
        let target = max(1, store.activeTarget)
        let mod = store.sessionCount % target
        let remaining: Int
        if case .milestone = pulse {
            remaining = 0
        } else if store.sessionCount > 0 && mod == 0 {
            remaining = 0
        } else {
            remaining = max(1, target - mod)
        }

        let tier = V2ProgressionalHapticTier.tier(forRemaining: remaining)
        hapticTrigger = HapticTrigger(nonce: hapticTrigger.nonce + 1, tier: tier)
    }

    // MARK: - Bottom Actions & Custom Editor

    private var bottomActionsRow: some View {
        HStack {
            if store.activePreset.isCustom {
                Button {
                    draftPhraseAr = store.customPhraseAr
                    draftPhraseEn = store.customPhraseEn
                    draftTarget = store.customTarget
                    showCustomEditor = true
                } label: {
                    Label(label("تعديل الذكر", "Edit Custom"), systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                }
            }
            Spacer()
            Button {
                showResetDialog = true
            } label: {
                Label(V2L10n.text(.reset, language: language), systemImage: "arrow.counterclockwise")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
            }
        }
    }

    private var customEditorSheet: some View {
        NavigationStack {
            Form {
                Section(label("ذكر مخصص", "Custom Dhikr")) {
                    TextField(label("النص العربي", "Arabic phrase"), text: $draftPhraseAr)
                    TextField(label("الاسم بالإنجليزية", "English label"), text: $draftPhraseEn)
                    Stepper(
                        label("الهدف: ", "Target: ") + store.formatted(draftTarget, useArabicIndic: useArabicIndicDigits),
                        value: $draftTarget,
                        in: 1...1000
                    )
                }
            }
            .environment(\.layoutDirection, language.layoutDirection)
            .navigationTitle(label("تسبيح مخصص", "Custom Tasbih"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(V2L10n.text(.cancel, language: language)) { showCustomEditor = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(label("حفظ", "Save")) {
                        store.configureCustom(
                            phraseAr: draftPhraseAr,
                            phraseEn: draftPhraseEn,
                            target: draftTarget
                        )
                        showCustomEditor = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
