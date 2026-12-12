// ============================================================================
// V2MushafSettingsSheet.swift — Live Compact Mushaf Reading Settings Sheet:
// Theme switcher (Emerald Dark / OLED Pitch / Warm Paper / Sepia), 15-Line vs
// Dynamic Reflow toggle, 3-Mode Page Turn picker, and Keep Screen Awake.
// ============================================================================

import SwiftUI

public struct V2MushafSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: V2MushafViewModel
    @ObservedObject var l10n: V2L10n
    @Binding var preferredTurnModeRaw: String
    @Binding var readingThemeRaw: String
    @Binding var keepScreenAwake: Bool
    let isReduceMotionEnabled: Bool
    let palette: AtharTheme.Palette

    private var preferredMode: V2MushafPageTurnMode {
        V2MushafPageTurnMode(rawValue: preferredTurnModeRaw) ?? .horizontalSlide
    }

    private var activeTheme: V2MushafReadingTheme {
        V2MushafReadingTheme.resolved(rawValue: readingThemeRaw, fallbackPalette: palette)
    }

    private var style: V2MushafSettingsStyle {
        activeTheme.settingsStyle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(l10n.isArabic ? "إعدادات القراءة" : "Reading Settings")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(style.primaryInk)
                Spacer()
                Button(l10n.t(.done)) { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(style.goldAccent)
            }

            // 1. Live Reader Themes: Emerald Dark / OLED Pitch / Warm Paper / Sepia
            HStack(spacing: 8) {
                ForEach(V2MushafReadingTheme.allCases) { theme in
                    let isSelected = (activeTheme == theme)
                    Button {
                        readingThemeRaw = theme.rawValue
                    } label: {
                        VStack(spacing: 5) {
                            Circle()
                                .fill(AtharTheme.color(hex: theme.swatchHex))
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Circle().strokeBorder(
                                        isSelected ? style.goldAccent : style.border,
                                        lineWidth: isSelected ? 2.2 : 1
                                    )
                                )
                            Text(l10n.isArabic ? theme.titleAr : theme.titleEn)
                                .font(.caption2.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? style.goldAccent : style.sectionLabel)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? style.cardSurface : style.sheetBackground.opacity(0.6),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isSelected ? style.goldAccent.opacity(0.85) : style.border, lineWidth: isSelected ? 1.4 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // 2. Clean 15-Line vs Dynamic Reflow Mode
            HStack(spacing: 8) {
                Text(l10n.isArabic ? "نمط العرض" : "Layout")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(style.sectionLabel)
                Spacer()
                mushafSegmentedControl(
                    options: [
                        (V2MushafReadingMode.qpc15Line, l10n.isArabic ? "مصحف ١٥ سطراً" : "15-Line"),
                        (V2MushafReadingMode.reflowDynamicType, l10n.isArabic ? "نص متجاوب" : "Reflow")
                    ],
                    selection: viewModel.readingMode,
                    onSelect: { viewModel.setReadingMode($0) }
                )
                .frame(maxWidth: 224)
            }

            // 3. Page Turn Mode
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(l10n.isArabic ? "تقليب الصفحات" : "Page Turn")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(style.sectionLabel)
                    Spacer()
                    mushafSegmentedControl(
                        options: [
                            (V2MushafPageTurnMode.horizontalSlide, l10n.isArabic ? "أفقي" : "Slide"),
                            (V2MushafPageTurnMode.pageCurl, l10n.isArabic ? "ورقي" : "Curl"),
                            (V2MushafPageTurnMode.fastFade, l10n.isArabic ? "تلاشي" : "Fade")
                        ],
                        selection: preferredMode,
                        onSelect: { preferredTurnModeRaw = $0.rawValue }
                    )
                    .frame(maxWidth: 224)
                }
                if isReduceMotionEnabled {
                    Text(l10n.t(.mushafReduceMotionNotice))
                        .font(.caption2)
                        .foregroundStyle(style.goldAccent)
                        .lineLimit(1)
                }
            }

            // 4. Keep Screen Awake
            Toggle(isOn: $keepScreenAwake) {
                Label(
                    l10n.isArabic ? "إبقاء الشاشة مضاءة" : "Keep Screen Awake",
                    systemImage: "sun.max.fill"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(style.primaryInk)
            }
            .toggleStyle(V2MushafHighContrastToggleStyle(style: style))
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(style.sheetBackground.ignoresSafeArea())
        .preferredColorScheme(style.colorScheme)
        .environment(\.colorScheme, style.colorScheme)
        .environment(\.layoutDirection, l10n.layoutDirection)
        .presentationDetents([.height(310)])
        .presentationDragIndicator(.visible)
    }

    private func mushafSegmentedControl<Value: Hashable>(
        options: [(Value, String)],
        selection: Value,
        onSelect: @escaping (Value) -> Void
    ) -> some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.0) { item in
                let isSelected = (item.0 == selection)
                Button {
                    onSelect(item.0)
                } label: {
                    Text(item.1)
                        .font(.caption.weight(isSelected ? .bold : .semibold))
                        .foregroundStyle(isSelected ? style.segmentedSelectedForeground : style.segmentedUnselectedForeground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 6)
                        .background(
                            isSelected ? style.segmentedSelectedBackground : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(style.segmentedTrack, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(style.border, lineWidth: 1)
        )
    }
}

private struct V2MushafHighContrastToggleStyle: ToggleStyle {
    let style: V2MushafSettingsStyle

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    configuration.isOn.toggle()
                }
            } label: {
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule(style: .continuous)
                        .fill(configuration.isOn ? style.toggleOnTrack : style.toggleOffTrack)
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(configuration.isOn ? style.toggleOnTrack : style.toggleOffBorder, lineWidth: 1)
                        )
                        .frame(width: 48, height: 28)

                    Circle()
                        .fill(configuration.isOn ? style.toggleThumbOn : style.toggleThumbOff)
                        .frame(width: 22, height: 22)
                        .padding(3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isOn ? "On" : "Off")
            .accessibilityAddTraits(.isButton)
        }
    }
}
