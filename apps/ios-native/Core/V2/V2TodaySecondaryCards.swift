// ============================================================================
// V2TodaySecondaryCards.swift — Modular Today Bento companion cards:
// - Matching-height Hijri Date & Compact Qibla Pair (zero truncation / seam)
// - Continue Reading / Wird Card with Jumu'ah Surah Al-Kahf pill
// - Daily Inspiration 3-tab card, Ramadan Countdown & Quick Actions
// ============================================================================

import SwiftUI

struct V2TodayHijriQiblaPairView: View {
    @ObservedObject var viewModel: V2TodayViewModel
    @ObservedObject var l10n: V2L10n
    let palette: AtharTheme.Palette
    let activeSurface: AtharTheme.ActiveSurfaceTokens
    let onTapQibla: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            hijriDateCard
            compactQiblaCard
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var hijriDateCard: some View {
        let dayName = l10n.weekdayName(for: viewModel.lastRefreshedAt, timeZone: viewModel.city.timeZone)
        let greg = l10n.gregorianShortDate(
            for: viewModel.lastRefreshedAt,
            timeZone: viewModel.city.timeZone,
            useArabicIndic: viewModel.useArabicIndicDigits
        )
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(dayName)
                    .font(.system(size: 22, weight: .heavy, design: .serif))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if viewModel.isHijriMaghribRolled {
                    Text(l10n.t(.maghribRolled))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(activeSurface.foreground)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(activeSurface.background, in: Capsule())
                        .overlay(Capsule().strokeBorder(activeSurface.border, lineWidth: activeSurface.isNightSoftened ? 0.75 : 0))
                }
            }
            Text(viewModel.hijriLocalizedLabel(l10n))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.goldAccent)
                .atharMonospacedDigits()
                .fixedSize(horizontal: false, vertical: true)
            Text(greg)
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
                .atharMonospacedDigits()
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private var compactQiblaCard: some View {
        let bearing = viewModel.qiblaBearingDegrees
        let bearingLabel = DigitFormatter.format(String(format: "%.0f°", bearing), useArabicIndic: viewModel.useArabicIndicDigits)
        return Button(action: onTapQibla) {
            VStack(spacing: 6) {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2 - 2
                    ctx.stroke(
                        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(palette.border), lineWidth: 1.5
                    )
                    let rad = (bearing - 90.0) * .pi / 180.0
                    let tip = CGPoint(x: center.x + cos(rad) * (radius - 4), y: center.y + sin(rad) * (radius - 4))
                    let tail = CGPoint(x: center.x - cos(rad) * (radius * 0.38), y: center.y - sin(rad) * (radius * 0.38))
                    var needle = Path()
                    needle.move(to: tail)
                    needle.addLine(to: tip)
                    ctx.stroke(needle, with: .color(palette.emeraldAccent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 2.5, y: tip.y - 2.5, width: 5, height: 5)), with: .color(palette.goldAccent))
                }
                .frame(width: 42, height: 42)

                HStack(spacing: 4) {
                    Text(l10n.t(.qiblaLabel))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                    Text(bearingLabel)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.emeraldAccent)
                        .atharMonospacedDigits()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(width: 116)
            .frame(maxHeight: .infinity)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
        .buttonStyle(V2TactileCardButtonStyle(palette: palette, cornerRadius: 18))
    }
}

struct V2TodayReadingCardView: View {
    @ObservedObject var viewModel: V2TodayViewModel
    @ObservedObject var l10n: V2L10n
    let palette: AtharTheme.Palette
    let onOpenMushaf: () -> Void
    let onOpenSurahAlKahf: () -> Void

    var body: some View {
        let page = viewModel.readingProgress?.page ?? 1
        let line = viewModel.readingProgress?.lineNumber ?? 1
        let khatmahState = V2KhatmahPlannerStorage.load(fallbackCompletedPages: Int(page))
        let khatmahSnap = V2KhatmahPlannerEngine.evaluate(khatmahState, now: viewModel.lastRefreshedAt, timeZone: viewModel.city.timeZone)
        let khatmahSummary = V2KhatmahPlannerEngine.compactModeSummary(
            state: khatmahState, snapshot: khatmahSnap,
            isArabic: l10n.isArabic, useArabicIndic: viewModel.useArabicIndicDigits
        )
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onOpenMushaf) {
                HStack(spacing: 14) {
                    Image(systemName: "book.closed.fill")
                        .font(.title3)
                        .foregroundStyle(palette.goldAccent)
                        .frame(width: 42, height: 42)
                        .background(palette.canvas, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l10n.t(.continueReadingWird))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.primaryInk)
                        Text(DigitFormatter.format("\(l10n.t(.pageLabel)) \(page) • \(l10n.t(.lineLabel)) \(line) • \(khatmahSummary)", useArabicIndic: viewModel.useArabicIndicDigits))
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
                Button(action: onOpenSurahAlKahf) {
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
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border))
    }
}

struct V2TodayInspirationCardView: View {
    @ObservedObject var viewModel: V2TodayViewModel
    @ObservedObject var l10n: V2L10n
    let palette: AtharTheme.Palette

    var body: some View {
        let item = viewModel.currentInspirationItem
        let categoryLabel: String = {
            switch item.tab {
            case .ayah: return l10n.t(.dailyAyah)
            case .hadith: return l10n.t(.dailyHadith)
            case .dua: return l10n.t(.dailyDua)
            }
        }()
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Picker("", selection: $viewModel.selectedInspirationTab) {
                    Text(l10n.t(.dailyAyah)).tag(V2InspirationTab.ayah)
                    Text(l10n.t(.dailyHadith)).tag(V2InspirationTab.hadith)
                    Text(l10n.t(.dailyDua)).tag(V2InspirationTab.dua)
                }
                .pickerStyle(.segmented)
                V2GhaythShareButton(content: {
                    V2GhaythShareCardContent.inspiration(item, categoryLabel: categoryLabel, includeEnglish: !l10n.isArabic)
                }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.goldAccent)
                        .frame(width: 30, height: 30)
                        .background(palette.canvas, in: Circle())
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
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border))
    }
}
