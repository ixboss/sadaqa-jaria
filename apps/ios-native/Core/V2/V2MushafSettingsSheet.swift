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

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(l10n.isArabic ? "إعدادات القراءة" : "Reading Settings")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Button(l10n.t(.done)) { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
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
                                        isSelected ? palette.goldAccent : palette.border,
                                        lineWidth: isSelected ? 2.2 : 1
                                    )
                                )
                            Text(l10n.isArabic ? theme.titleAr : theme.titleEn)
                                .font(.caption2.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? palette.goldAccent : palette.secondaryInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? palette.surface : palette.canvas.opacity(0.6),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isSelected ? palette.goldAccent.opacity(0.75) : palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // 2. Clean 15-Line vs Dynamic Reflow Mode
            HStack(spacing: 8) {
                Text(l10n.isArabic ? "نمط العرض" : "Layout")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                Spacer()
                Picker(
                    l10n.isArabic ? "نمط العرض" : "Layout",
                    selection: Binding(
                        get: { viewModel.readingMode },
                        set: { viewModel.setReadingMode($0) }
                    )
                ) {
                    Text(l10n.isArabic ? "مصحف ١٥ سطراً" : "15-Line").tag(V2MushafReadingMode.qpc15Line)
                    Text(l10n.isArabic ? "نص متجاوب" : "Reflow").tag(V2MushafReadingMode.reflowDynamicType)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 210)
            }

            // 3. Page Turn Mode
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(l10n.isArabic ? "تقليب الصفحات" : "Page Turn")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                    Spacer()
                    Picker(
                        l10n.isArabic ? "تقليب الصفحات" : "Page Turn",
                        selection: Binding(
                            get: { preferredMode },
                            set: { preferredTurnModeRaw = $0.rawValue }
                        )
                    ) {
                        Text(l10n.isArabic ? "أفقي" : "Slide").tag(V2MushafPageTurnMode.horizontalSlide)
                        Text(l10n.isArabic ? "ورقي" : "Curl").tag(V2MushafPageTurnMode.pageCurl)
                        Text(l10n.isArabic ? "تلاشي" : "Fade").tag(V2MushafPageTurnMode.fastFade)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 210)
                }
                if isReduceMotionEnabled {
                    Text(l10n.t(.mushafReduceMotionNotice))
                        .font(.caption2)
                        .foregroundStyle(palette.goldAccent)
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
                .foregroundStyle(palette.primaryInk)
            }
            .tint(palette.emeraldAccent)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(palette.canvas.ignoresSafeArea())
        .environment(\.layoutDirection, l10n.layoutDirection)
        .presentationDetents([.height(310)])
        .presentationDragIndicator(.visible)
        .presentationBackgroundInteraction(.enabled(upThrough: .height(310)))
    }
}
