// ============================================================================
// V2PrayerWidgets.swift — Home & Lock Screen WidgetKit Extension (V2).
// Pure Foundation + SwiftUI + WidgetKit ONLY.
// ZERO SQLite, ZERO GRDB, ZERO Rust/SadaqaCoreFFI, ZERO Adhan, ZERO ActivityKit.
// Reads atomic App Group `widget_snapshot.json` via `V2WidgetTimelineBuilder`
// and renders live countdowns via `Text(timerInterval:countsDown:)`.
// ============================================================================

import Foundation
import SwiftUI
import WidgetKit

// MARK: - AtharTheme Widget Palette (Self-Contained Hex Tokens)

private struct V2WidgetPalette {
    let canvas: Color
    let surface: Color
    let heroBackground: Color
    let heroInk: Color
    let goldAccent: Color
    let primaryInk: Color
    let secondaryInk: Color

    static func resolve(for colorScheme: ColorScheme) -> V2WidgetPalette {
        if colorScheme == .light {
            return V2WidgetPalette(
                canvas: color(hex: 0xF7F4EC),
                surface: color(hex: 0xEFECE2),
                heroBackground: color(hex: 0xA7E8B5),
                heroInk: color(hex: 0x0C1813),
                goldAccent: color(hex: 0x85651E),
                primaryInk: color(hex: 0x122019),
                secondaryInk: color(hex: 0x4C5E54)
            )
        }
        return V2WidgetPalette(
            canvas: color(hex: 0x0C1813),
            surface: color(hex: 0x13241C),
            heroBackground: color(hex: 0xA7E8B5),
            heroInk: color(hex: 0x0C1813),
            goldAccent: color(hex: 0xD4B56A),
            primaryInk: color(hex: 0xF2F4F1),
            secondaryInk: color(hex: 0x9FB3A8)
        )
    }

    private static func color(hex: UInt32) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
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
        let plan = builder.buildTimelinePlan()
        completion(plan.toWidgetKitTimeline())
    }
}

// MARK: - Live Countdown View (Safe Non-Inverted Range)

private struct V2WidgetLiveCountdown: View {
    let entry: V2WidgetTimelineEntry

    var body: some View {
        if entry.isCountdownExpired {
            Text(V2WidgetDigitStyle.formatDigits("0:00", useArabicIndic: entry.useArabicIndicDigits))
                .monospacedDigit()
        } else {
            Text(timerInterval: entry.countdownRange, countsDown: true)
                .monospacedDigit()
        }
    }
}

// MARK: - Root Widget View (Home + Lock Screen Families)

public struct V2PrayerWidgetEntryView: View {
    public let entry: V2WidgetTimelineEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    public init(entry: V2WidgetTimelineEntry) {
        self.entry = entry
    }

    private var palette: V2WidgetPalette {
        V2WidgetPalette.resolve(for: colorScheme)
    }

    public var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallHomeView
            case .systemMedium:
                mediumHomeView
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
        .containerBackground(for: .widget) {
            switch family {
            case .systemSmall, .systemMedium:
                palette.canvas
            default:
                Color.clear
            }
        }
    }

    // MARK: - .systemSmall

    private var smallHomeView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.nextPrayer.labelEn)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.goldAccent)
                Spacer()
                Text(entry.nextPrayer.labelAr)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
            }

            Text(entry.nextPrayerFormatted)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(palette.primaryInk)
                .monospacedDigit()
                .minimumScaleFactor(0.75)
                .lineLimit(1)

            HStack(spacing: 4) {
                Image(systemName: "timer")
                    .font(.caption2.weight(.bold))
                V2WidgetLiveCountdown(entry: entry)
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(palette.heroInk)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(palette.heroBackground, in: Capsule())

            Spacer(minLength: 2)

            VStack(alignment: .leading, spacing: 1) {
                Text(entry.cityName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                Text(entry.hijriDateLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.secondaryInk)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: - .systemMedium (Calligraphic Maghrib-Shifted Flagship Layout)

    private var mediumHomeView: some View {
        VStack(spacing: 8) {
            // Top Calligraphic Header: Bold Arabic Weekday + City & Hijri Date
            HStack(alignment: .center, spacing: 8) {
                Text(entry.islamicDayName)
                    .font(.system(size: 24, weight: .bold, design: .serif))
                    .foregroundStyle(palette.goldAccent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(entry.cityName)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                    if !entry.hijriDateLabel.isEmpty {
                        Text(entry.hijriDateLabel)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.secondaryInk)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
            }

            // Horizontal 5-Prayer Strip (الفجر | الظهر | العصر | المغرب | العشاء)
            HStack(spacing: 5) {
                ForEach(entry.fiveDailyPrayers) { prayer in
                    let isNext = prayer.name == entry.nextPrayer
                    VStack(spacing: 3) {
                        Text(prayer.name.labelAr)
                            .font(.system(size: 10, weight: isNext ? .bold : .semibold))
                            .foregroundStyle(isNext ? palette.heroInk : palette.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(compactClock(prayer.formatted))
                            .font(.system(size: 11, weight: isNext ? .bold : .medium))
                            .foregroundStyle(isNext ? palette.heroInk : palette.primaryInk)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        isNext ? palette.heroBackground : palette.surface,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(isNext ? palette.goldAccent : Color.clear, lineWidth: isNext ? 1.2 : 0)
                    )
                }
            }

            // Live Countdown Footer
            HStack(spacing: 6) {
                Image(systemName: "timer")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.goldAccent)
                Text("المتبقي لـ \(entry.nextPrayer.labelAr)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
                Spacer()
                V2WidgetLiveCountdown(entry: entry)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.heroBackground)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(palette.surface, in: Capsule())
        }
        .environment(\.layoutDirection, .rightToLeft)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: - Lock Screen Accessories

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "sun.horizon.fill")
                    .font(.caption2)
                Text("\(entry.nextPrayer.labelEn) • \(entry.nextPrayerFormatted)")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            HStack(spacing: 4) {
                Text("In")
                    .font(.caption2)
                    .opacity(0.75)
                V2WidgetLiveCountdown(entry: entry)
                    .font(.headline.weight(.bold))
            }
            Text(entry.cityName)
                .font(.caption2)
                .opacity(0.75)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessoryCircularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Text(entry.nextPrayer.labelEn.prefix(3).uppercased())
                    .font(.system(size: 9, weight: .bold))
                V2WidgetLiveCountdown(entry: entry)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)
            }
            .padding(4)
        }
    }

    private var accessoryInlineView: some View {
        HStack(spacing: 4) {
            Image(systemName: "sun.horizon.fill")
            Text("\(entry.nextPrayer.labelEn) \(entry.nextPrayerFormatted) •")
                .monospacedDigit()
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
        .configurationDisplayName("Prayer Times")
        .description("Next prayer countdown and daily schedule from offline snapshot.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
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
