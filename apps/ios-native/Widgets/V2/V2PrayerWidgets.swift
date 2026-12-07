// ============================================================================
// V2PrayerWidgets.swift — 3-Density Home Screen (Small/Medium/Large) & Lock
// Screen WidgetKit Extension (V2). Pure Foundation + SwiftUI + WidgetKit ONLY.
// ZERO SQLite, ZERO GRDB, ZERO Rust/SadaqaCoreFFI, ZERO Adhan, ZERO ActivityKit.
// Reads atomic App Group `widget_snapshot.json` via `V2WidgetTimelineBuilder`,
// renders UthmanicHafs calligraphy strictly on the Arabic weekday, and drives
// live countdowns via `Text(timerInterval:countsDown:showsHours:)`.
// ============================================================================

import Foundation
import SwiftUI
import WidgetKit

// MARK: - Self-Contained AtharTheme Hex Tokens

private extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}

private enum V2WidgetStyle {
    static let uthmaniPostScriptName = "KFGQPCHAFSUthmanicScript-Regula"
    static let canvas = Color(hex: 0x0C1813)
    static let surface = Color(hex: 0x13241C)
    static let border = Color(hex: 0x1F372C)
    static let emeraldAccent = Color(hex: 0xA7E8B5)
    static let goldAccent = Color(hex: 0xD4B56A)
    static let primaryInk = Color(hex: 0xF2F4F1)
    static let secondaryInk = Color(hex: 0x9FB3A8)

    /// UthmanicHafs calligraphy reserved strictly for the Arabic weekday name (never timers).
    static func weekdayCalligraphy(size: CGFloat) -> Font {
        .custom(uthmaniPostScriptName, size: size)
    }
}

// MARK: - Timeline Provider

public struct V2PrayerTimelineProvider: TimelineProvider {
    private let builder: V2WidgetTimelineBuilder

    public init(builder: V2WidgetTimelineBuilder = V2WidgetTimelineBuilder()) {
        self.builder = builder
    }

    public func placeholder(in context: Context) -> V2WidgetTimelineEntry {
        V2WidgetTimelineEntry.placeholder()
    }

    public func getSnapshot(in context: Context, completion: @escaping (V2WidgetTimelineEntry) -> Void) {
        if context.isPreview {
            completion(V2WidgetTimelineEntry.placeholder())
        } else {
            completion(builder.buildCurrentEntry())
        }
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<V2WidgetTimelineEntry>) -> Void) {
        completion(builder.buildTimelinePlan().toWidgetKitTimeline())
    }
}

// MARK: - Live Countdown View (Safe Non-Inverted Range, Monospaced Digits)

private struct V2WidgetLiveCountdown: View {
    let entry: V2WidgetTimelineEntry

    var body: some View {
        if entry.isCountdownExpired {
            Text(V2WidgetDigitStyle.formatDigits("0:00", useArabicIndic: entry.useArabicIndicDigits))
                .monospacedDigit()
        } else {
            Text(timerInterval: entry.countdownRange, countsDown: true, showsHours: true)
                .monospacedDigit()
        }
    }
}

// MARK: - Root Widget View (3-Density Home Screen + Lock Screen Families)

public struct V2PrayerWidgetEntryView: View {
    public let entry: V2WidgetTimelineEntry

    @Environment(\.widgetFamily) private var family

    public init(entry: V2WidgetTimelineEntry) {
        self.entry = entry
    }

    public var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallHomeView
            case .systemMedium:
                mediumHomeView
            case .systemLarge:
                largeHomeView
            case .accessoryRectangular:
                accessoryRectangularView
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryInline:
                accessoryInlineView
            default:
                smallHomeView
            }
        }
        .environment(\.locale, entry.displayLocale)
        .environment(\.layoutDirection, .rightToLeft)
        .containerBackground(for: .widget) { Color(hex: 0x0C1813) }
    }

    // MARK: - 1. .systemSmall (19pt Weekday -> Header -> 27pt Live Timer -> 5 RTL Segments)

    private var smallHomeView: some View {
        let activeIdx = entry.activePrayerIndex
        return VStack(alignment: .leading, spacing: 6) {
            Text(entry.islamicDayName)
                .font(V2WidgetStyle.weekdayCalligraphy(size: 19))
                .foregroundStyle(V2WidgetStyle.goldAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Spacer(minLength: 2)

            Text(entry.countdownHeaderLabelAr)
                .font(.caption.weight(.semibold))
                .foregroundStyle(V2WidgetStyle.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            V2WidgetLiveCountdown(entry: entry)
                .font(.system(size: 27, weight: .bold, design: .rounded))
                .foregroundStyle(V2WidgetStyle.primaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.65)

            Spacer(minLength: 4)

            // 5 short RTL progress segments (Fajr at right -> Isha at left)
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { idx in
                    let isNext = (activeIdx == idx)
                    let isPassed = entry.isPostIsha || (activeIdx.map { idx < $0 } ?? false)
                    Group {
                        if isNext {
                            Capsule()
                                .fill(V2WidgetStyle.goldAccent)
                                .widgetAccentable()
                        } else {
                            Capsule()
                                .fill(isPassed ? V2WidgetStyle.emeraldAccent.opacity(0.35) : V2WidgetStyle.border)
                        }
                    }
                    .frame(height: 4)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: - 2. .systemMedium (26pt Weekday + City/Hijri | Active + 30pt Timer | 5 RTL Columns)

    private var mediumHomeView: some View {
        let activeIdx = entry.activePrayerIndex
        return VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                // Leading (Right in RTL): 26pt calligraphic weekday + city + Hijri
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.islamicDayName)
                        .font(V2WidgetStyle.weekdayCalligraphy(size: 26))
                        .foregroundStyle(V2WidgetStyle.goldAccent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(entry.cityName)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(V2WidgetStyle.primaryInk)
                        .lineLimit(1)
                    if !entry.hijriDateLabel.isEmpty {
                        Text(entry.hijriDateLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(V2WidgetStyle.secondaryInk)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                // Trailing (Left in RTL): active prayer label + 30pt live countdown
                VStack(alignment: .trailing, spacing: 2) {
                    Text(entry.countdownHeaderLabelAr)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(V2WidgetStyle.secondaryInk)
                        .lineLimit(1)
                    V2WidgetLiveCountdown(entry: entry)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(V2WidgetStyle.primaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }

            Spacer(minLength: 2)

            // Bottom row: 5 equal RTL prayer columns (الفجر right -> العشاء left)
            fivePrayerColumnsStrip(activeIdx: activeIdx, compact: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: - 3. .systemLarge (34pt Weekday + Hijri -> 42pt Countdown -> Named 5-Prayer Strip)

    private var largeHomeView: some View {
        let activeIdx = entry.activePrayerIndex
        return VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.islamicDayName)
                    .font(V2WidgetStyle.weekdayCalligraphy(size: 34))
                    .foregroundStyle(V2WidgetStyle.goldAccent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                HStack(spacing: 8) {
                    if !entry.hijriDateLabel.isEmpty {
                        Text(entry.hijriDateLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(V2WidgetStyle.secondaryInk)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(entry.cityName)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(V2WidgetStyle.primaryInk)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 8)

            // Dedicated 42pt live countdown hero (single clock, generous separation)
            VStack(spacing: 6) {
                Text(entry.countdownHeaderLabelAr)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(V2WidgetStyle.secondaryInk)
                    .lineLimit(1)

                V2WidgetLiveCountdown(entry: entry)
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .foregroundStyle(V2WidgetStyle.primaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(V2WidgetStyle.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(V2WidgetStyle.border, lineWidth: 1)
            )

            Spacer(minLength: 8)

            fivePrayerColumnsStrip(activeIdx: activeIdx, compact: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func fivePrayerColumnsStrip(activeIdx: Int?, compact: Bool) -> some View {
        HStack(spacing: compact ? 5 : 6) {
            ForEach(Array(entry.fiveDailyPrayers.enumerated()), id: \.element.id) { idx, prayer in
                let isNext = (activeIdx == idx)
                VStack(spacing: compact ? 3 : 5) {
                    Text(prayer.name.labelAr)
                        .font(.system(size: compact ? 10 : 12, weight: isNext ? .bold : .semibold))
                        .foregroundStyle(isNext ? V2WidgetStyle.primaryInk : V2WidgetStyle.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Text(compactClock(prayer.formatted))
                        .font(.system(size: compact ? 11 : 12, weight: isNext ? .bold : .medium))
                        .foregroundStyle(isNext ? V2WidgetStyle.emeraldAccent : V2WidgetStyle.primaryInk)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)

                    // Gold underline + .widgetAccentable() ONLY on the next prayer indicator
                    if isNext {
                        Capsule()
                            .fill(V2WidgetStyle.goldAccent)
                            .frame(height: 2.5)
                            .padding(.horizontal, 4)
                            .widgetAccentable()
                    } else {
                        Color.clear.frame(height: 2.5)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, compact ? 5 : 8)
                .background(
                    isNext ? V2WidgetStyle.surface : Color.clear,
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
            }
        }
    }

    // MARK: - Lock Screen Accessories

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "sun.horizon.fill").font(.caption2)
                Text("\(entry.nextPrayerDisplayLabelAr) • \(compactClock(entry.nextPrayerFormatted))")
                    .font(.caption.weight(.bold)).monospacedDigit().lineLimit(1)
            }
            V2WidgetLiveCountdown(entry: entry)
                .font(.headline.weight(.bold))
                .widgetAccentable()
            Text(entry.cityName).font(.caption2).opacity(0.75).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessoryCircularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Text(entry.nextPrayerDisplayLabelAr)
                    .font(.system(size: 9, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                V2WidgetLiveCountdown(entry: entry)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
                    .widgetAccentable()
            }
            .padding(4)
        }
    }

    private var accessoryInlineView: some View {
        HStack(spacing: 4) {
            Image(systemName: "sun.horizon.fill")
            Text("\(entry.nextPrayerDisplayLabelAr) •")
            V2WidgetLiveCountdown(entry: entry)
        }
    }

    private func compactClock(_ formatted: String) -> String {
        formatted
            .replacingOccurrences(of: " AM", with: "")
            .replacingOccurrences(of: " PM", with: "")
    }
}

// MARK: - Widget & Bundle Definition

public struct V2NextPrayerWidget: Widget {
    public let kind: String = "app.sadaqa.widget.nextPrayer"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: V2PrayerTimelineProvider()) { entry in
            V2PrayerWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("مواقيت الصلاة")
        .description("العد التنازلي للصلاة القادمة وجدول الصلوات اليومي دون اتصال.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryInline
        ])
    }
}

@main
public struct V2PrayerWidgetBundle: WidgetBundle {
    public init() {}

    public var body: some Widget {
        V2NextPrayerWidget()
    }
}
