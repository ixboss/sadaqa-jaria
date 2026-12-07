// ============================================================================
// V2HapticTasbihView.swift — Phase 1 Slice 1.8a Haptic Tasbih Counter.
// Preset dhikr pills (SubhanAllah 33, Alhamdulillah 33, AllahuAkbar 33,
// Istighfar 100, Custom), large ergonomic tap zone, UIImpactFeedbackGenerator
// (soft tap + rigid/success pulse at 33/66/99/100), and reset confirmation.
// ============================================================================

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct V2HapticTasbihView: View {
    @ObservedObject private var store: V2TasbihStore
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var showResetDialog: Bool = false
    @State private var showCustomEditor: Bool = false
    @State private var draftPhraseAr: String = ""
    @State private var draftPhraseEn: String = ""
    @State private var draftTarget: Int = 33

    public init(
        store: V2TasbihStore,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool
    ) {
        self.store = store
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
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
        .navigationTitle("Haptic Tasbih")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Done") { dismiss() }
                    .foregroundStyle(palette.goldAccent)
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showResetDialog = true
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .foregroundStyle(palette.secondaryInk)
                }
                .accessibilityLabel("Reset Tasbih")
            }
        }
        .confirmationDialog("Reset Tasbih Counter", isPresented: $showResetDialog, titleVisibility: .visible) {
            Button("Reset Current Session", role: .destructive) {
                store.resetSession()
            }
            Button("Reset Today's Count", role: .destructive) {
                store.resetToday()
            }
            Button("Cancel", role: .cancel) {}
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
                            Text(preset.phraseEn)
                                .font(.caption.weight(.bold))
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
                label: "Cycles",
                value: store.formatted(store.completedCycles, useArabicIndic: useArabicIndicDigits)
            )
            statBadge(
                label: "Today",
                value: store.formatted(store.todayTotal, useArabicIndic: useArabicIndicDigits)
            )
            statBadge(
                label: "Lifetime",
                value: store.formatted(store.lifetimeTotal, useArabicIndic: useArabicIndicDigits)
            )
        }
    }

    private func statBadge(label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.headline.weight(.bold))
                .atharMonospacedDigits()
                .foregroundStyle(palette.primaryInk)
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
            let pulse = store.increment()
            triggerHaptic(for: pulse)
        } label: {
            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Text(store.activePhraseAr)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(palette.primaryInk)
                        .multilineTextAlignment(.center)
                    Text(store.activePhraseEn)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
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

                    VStack(spacing: 4) {
                        Text(store.formatted(store.sessionCount, useArabicIndic: useArabicIndicDigits))
                            .font(.system(size: 52, weight: .bold, design: .rounded))
                            .atharMonospacedDigits()
                            .foregroundStyle(palette.primaryInk)
                        Text("Target " + store.formatted(store.activeTarget, useArabicIndic: useArabicIndicDigits))
                            .font(.caption.weight(.semibold))
                            .atharMonospacedDigits()
                            .foregroundStyle(palette.secondaryInk)
                    }
                }
                .frame(width: 210, height: 210)

                Text("Tap anywhere to count")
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
        .accessibilityLabel("Count \(store.activePhraseEn). Current count \(store.sessionCount) of \(store.activeTarget).")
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
                    Label("Edit Custom", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                }
            }
            Spacer()
            Button {
                showResetDialog = true
            } label: {
                Label("Reset", systemImage: "arrow.counterclockwise")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
            }
        }
    }

    private var customEditorSheet: some View {
        NavigationStack {
            Form {
                Section("Custom Dhikr") {
                    TextField("Arabic phrase", text: $draftPhraseAr)
                    TextField("English label", text: $draftPhraseEn)
                    Stepper(
                        "Target: \(store.formatted(draftTarget, useArabicIndic: useArabicIndicDigits))",
                        value: $draftTarget,
                        in: 1...1000
                    )
                }
            }
            .navigationTitle("Custom Tasbih")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { showCustomEditor = false }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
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

    // MARK: - Haptics

    private func triggerHaptic(for pulse: V2TasbihHapticPulse) {
        #if canImport(UIKit)
        switch pulse {
        case .softTap:
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        case .milestone:
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        #endif
    }
}
