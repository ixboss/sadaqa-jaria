// ============================================================================
// V2AthkarReaderChrome.swift — Wave 2.6B Signature Emerald & Gold Bottom Bar
// (#13241C slab, 1px specular hairline, Replay/Favorite/Share, raised +6pt
// gold-rimmed Counter Ring) and Calm Peak-End Completion Summary.
// ============================================================================

import SwiftUI

struct V2AthkarBottomBar: View {
    let remaining: Int
    let remainingLabel: String
    let progress: Double
    let isDone: Bool
    let isFavorite: Bool
    let shareCardContent: V2GhaythShareCardContent
    let numeralScale: CGFloat
    let checkmarkBounceCount: Int
    let palette: AtharTheme.Palette
    let language: V2AppLanguagePreference
    let reduceMotion: Bool
    let displayScale: CGFloat
    let onReplay: () -> Void
    let onTapRing: () -> Void
    let onToggleFavorite: () -> Void

    private var isArabic: Bool { language == .arabic }
    private func label(_ ar: String, _ en: String) -> String { isArabic ? ar : en }

    var body: some View {
        let hairlineHeight = 1.0 / max(1.0, displayScale)

        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onReplay) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label("إعادة هذا الذكر", "Replay this Thikr"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onTapRing) {
                centerCounterRing
            }
            .buttonStyle(.plain)
            .offset(y: -6)
            .accessibilityLabel(label("العداد: متبقي \(remaining)", "Counter: \(remaining) remaining"))

            HStack(spacing: 4) {
                Button(action: onToggleFavorite) {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isFavorite ? palette.goldAccent : palette.secondaryInk)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(V2L10n.text(.favorites, language: language))

                V2GhaythShareButton(content: { shareCardContent }) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(label("مشاركة الذكر", "Share Thikr"))
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(palette.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.goldAccent.opacity(0.28))
                .frame(height: hairlineHeight)
        }
    }

    private var centerCounterRing: some View {
        ZStack {
            Circle()
                .fill(isDone ? palette.activePrayerHero : palette.canvas)
                .shadow(color: Color.black.opacity(0.22), radius: 8, x: 0, y: 3)

            Circle()
                .stroke(palette.goldAccent.opacity(0.32), lineWidth: 1.5)

            Circle()
                .stroke(palette.border.opacity(0.7), lineWidth: 4.5)
                .padding(4)

            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(
                    isDone ? palette.activePrayerHero : palette.goldAccent,
                    style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(4)
                .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.78), value: progress)

            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(palette.activePrayerInk)
                    .symbolEffect(.bounce, value: checkmarkBounceCount)
            } else {
                Text(remainingLabel)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .atharMonospacedDigits()
                    .foregroundStyle(palette.primaryInk)
                    .scaleEffect(numeralScale)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78), value: remaining)
            }
        }
        .frame(width: 72, height: 72)
    }
}

struct V2AthkarPeakEndView: View {
    let summary: V2AthkarCompletionSummary
    let completedItemsText: String
    let totalRecitationsText: String
    let palette: AtharTheme.Palette
    let language: V2AppLanguagePreference
    let reduceMotion: Bool
    let onDone: () -> Void

    @State private var sealBounceCount: Int = 0
    private var isArabic: Bool { language == .arabic }
    private func label(_ ar: String, _ en: String) -> String { isArabic ? ar : en }

    var body: some View {
        let outerRadius: CGFloat = 24
        let statRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: 14)
        let buttonRadius = AtharTheme.concentricInnerRadius(outer: outerRadius, padding: 12)

        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 20) {
                ZStack {
                    Circle().fill(palette.emeraldAccent.opacity(0.16)).frame(width: 84, height: 84)
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(palette.emeraldAccent)
                        .symbolEffect(.bounce, value: sealBounceCount)
                }

                VStack(spacing: 8) {
                    Text(label("أتممت \(summary.titleAr)", "\(summary.titleEn) Complete"))
                        .font(.title3.weight(.bold)).foregroundStyle(palette.primaryInk).multilineTextAlignment(.center)
                    Text(label("تقبّل الله ذكرك وبارك في يومك", "May Allah accept your remembrance and bless your day"))
                        .font(.subheadline).foregroundStyle(palette.secondaryInk).multilineTextAlignment(.center).lineSpacing(4)
                }

                HStack(spacing: 10) {
                    statBox(value: completedItemsText, caption: label("أذكار مكتملة", "Athkar Completed"), cornerRadius: statRadius)
                    statBox(value: totalRecitationsText, caption: label("مجموع التسبيحات", "Total Recitations"), cornerRadius: statRadius)
                }

                Button(action: onDone) {
                    Text(V2L10n.text(.done, language: language))
                        .font(.headline.weight(.bold)).foregroundStyle(palette.activePrayerInk)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: buttonRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("v2.athkar.finishCollectionButton")
            }
            .padding(24)
            .frame(maxWidth: 460)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: outerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: outerRadius, style: .continuous).strokeBorder(palette.goldAccent.opacity(0.45), lineWidth: 1.2))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { if !reduceMotion { sealBounceCount += 1 } }
    }

    private func statBox(value: String, caption: String, cornerRadius: CGFloat) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title2.weight(.bold)).foregroundStyle(palette.goldAccent).atharMonospacedDigits()
            Text(caption).font(.caption.weight(.medium)).foregroundStyle(palette.secondaryInk).lineLimit(1).minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 10)
        .background(palette.canvas, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }
}
