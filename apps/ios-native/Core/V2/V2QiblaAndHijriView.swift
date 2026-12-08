// ============================================================================
// V2QiblaAndHijriView.swift — Phase 1 Slice 1.8b Offline Qibla Compass &
// Hijri Calendar views. Uses CoreAPI Qibla/Hijri + injectable CLLocationManager
// heading stream with zero network calls and AtharTheme visual tokens.
// ============================================================================

import Combine
import CoreLocation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Injectable Heading Stream (Zero Network)

@MainActor
public protocol V2HeadingProviding: AnyObject {
    var onHeadingUpdate: ((Double) -> Void)? { get set }
    func startUpdating()
    func stopUpdating()
}

@MainActor
public final class V2CoreLocationHeadingProvider: NSObject, V2HeadingProviding, CLLocationManagerDelegate {
    public var onHeadingUpdate: ((Double) -> Void)?
    private let manager = CLLocationManager()

    public override init() {
        super.init()
        manager.delegate = self
        manager.headingFilter = 1.0
    }

    public func startUpdating() {
        guard CLLocationManager.headingAvailable() else { return }
        manager.startUpdatingHeading()
    }

    public func stopUpdating() {
        manager.stopUpdatingHeading()
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let degrees = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor [weak self] in
            self?.onHeadingUpdate?(degrees)
        }
    }
}

// MARK: - Offline Qibla Compass View

public struct V2QiblaCompassView: View {
    private let core: any CoreAPI
    private let city: V2OfflineCity
    @ObservedObject private var l10n: V2L10n
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let headingProvider: any V2HeadingProviding

    @State private var headingDegrees: Double = 0
    @State private var wasAligned: Bool = false

    @MainActor
    public init(
        core: any CoreAPI,
        city: V2OfflineCity,
        l10n: V2L10n? = nil,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        headingProvider: (any V2HeadingProviding)? = nil
    ) {
        self.core = core
        self.city = city
        self.l10n = l10n ?? V2L10n()
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.headingProvider = headingProvider ?? V2CoreLocationHeadingProvider()
    }

    private var alignment: V2QiblaAlignment? {
        try? V2QiblaHelper.evaluate(
            core: core,
            lat: city.lat,
            lng: city.lng,
            headingDegrees: headingDegrees
        )
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let alignment {
                    statusHeader(alignment: alignment)
                    compassDial(alignment: alignment)
                    metricsStrip(alignment: alignment)
                } else {
                    Text(l10n.t(.qiblaUnavailable))
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
        .navigationTitle(l10n.t(.toolQiblaTitle))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            headingProvider.onHeadingUpdate = { newHeading in
                headingDegrees = newHeading
                if let current = alignment {
                    if current.isAligned && !wasAligned {
                        triggerAlignmentHaptic()
                    }
                    wasAligned = current.isAligned
                }
            }
            headingProvider.startUpdating()
        }
        .onDisappear {
            headingProvider.stopUpdating()
        }
    }

    private func statusHeader(alignment: V2QiblaAlignment) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(l10n.cityName(city))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Text(alignment.isAligned ? l10n.t(.qiblaAligned) : l10n.t(.qiblaRotateHint))
                    .font(.caption)
                    .foregroundStyle(alignment.isAligned ? palette.emeraldAccent : palette.secondaryInk)
            }
            Spacer()
            Text(alignment.isAligned ? l10n.t(.qiblaLocked) : l10n.t(.qiblaOffline))
                .font(.caption2.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    alignment.isAligned ? palette.activePrayerHero : palette.surface,
                    in: Capsule()
                )
                .foregroundStyle(alignment.isAligned ? palette.activePrayerInk : palette.goldAccent)
        }
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private func compassDial(alignment: V2QiblaAlignment) -> some View {
        let cardinals: [(String, Double, Bool)] = l10n.isArabic
            ? [("ش", 0, true), ("ق", 90, false), ("ج", 180, false), ("غ", 270, false)]
            : [("N", 0, true), ("E", 90, false), ("S", 180, false), ("W", 270, false)]
        return ZStack {
            Circle()
                .fill(palette.surface)
                .frame(width: 240, height: 240)
                .overlay(
                    Circle()
                        .strokeBorder(alignment.isAligned ? palette.emeraldAccent : palette.border, lineWidth: alignment.isAligned ? 3 : 1.5)
                )

            ForEach(cardinals, id: \.0) { label, angle, isNorth in
                Text(label)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isNorth ? palette.goldAccent : palette.secondaryInk)
                    .offset(y: -96)
                    .rotationEffect(.degrees(angle - alignment.headingDegrees))
            }

            // Needle: Kaaba vector glyph on the tip; half-height frame keeps the pivot at the dial center.
            VStack(spacing: 0) {
                V2KaabaGlyphView(size: 20, gold: palette.goldAccent)
                Capsule()
                    .fill(alignment.isAligned ? palette.emeraldAccent : palette.goldAccent)
                    .frame(width: 3, height: 44)
                Spacer(minLength: 0)
            }
            .frame(width: 24, height: 128)
            .rotationEffect(.degrees(alignment.deltaDegrees))

            Text(l10n.isArabic ? "الكعبة" : "Kaaba")
                .font(.caption2.weight(.bold))
                .foregroundStyle(palette.primaryInk)
                .offset(y: 30)
        }
        .padding(.vertical, 8)
    }

    private func metricsStrip(alignment: V2QiblaAlignment) -> some View {
        HStack(spacing: 12) {
            metricBox(
                title: l10n.t(.qiblaBearing),
                value: DigitFormatter.format(String(format: "%.1f°", alignment.bearingDegrees), useArabicIndic: useArabicIndicDigits)
            )
            metricBox(
                title: l10n.t(.qiblaDistance),
                value: DigitFormatter.format(String(format: "%.0f %@", alignment.distanceKm, l10n.t(.qiblaKmUnit)), useArabicIndic: useArabicIndicDigits)
            )
        }
    }

    private func metricBox(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.weight(.bold))
                .atharMonospacedDigits()
                .foregroundStyle(palette.primaryInk)
            Text(title)
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private func triggerAlignmentHaptic() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}

// MARK: - Hijri Calendar View (+/-2 Offset & Maghrib Rollover)

public struct V2HijriCalendarView: View {
    private let core: any CoreAPI
    private let defaults: UserDefaults
    @ObservedObject private var l10n: V2L10n
    private let maghribTimestampMs: Int64?
    private let timeZone: TimeZone
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @State private var offsetDays: Int
    @State private var rolloverAtMaghrib: Bool

    @MainActor
    public init(
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        l10n: V2L10n? = nil,
        maghribTimestampMs: Int64?,
        timeZone: TimeZone = .current,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool
    ) {
        self.core = core
        self.defaults = defaults
        self.l10n = l10n ?? V2L10n()
        self.maghribTimestampMs = maghribTimestampMs
        self.timeZone = timeZone
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        let storedOffset = Int(V2HijriCalendarHelper.clampOffset(defaults.integer(forKey: V2HijriCalendarHelper.offsetStorageKey)))
        let storedRollover = defaults.object(forKey: V2HijriCalendarHelper.maghribRolloverKey) == nil
            ? true : defaults.bool(forKey: V2HijriCalendarHelper.maghribRolloverKey)
        _offsetDays = State(initialValue: storedOffset)
        _rolloverAtMaghrib = State(initialValue: storedRollover)
    }

    private var resolution: V2HijriResolution? {
        try? V2HijriCalendarHelper.resolve(
            core: core,
            now: Date(),
            maghribTimestampMs: maghribTimestampMs,
            offsetDays: offsetDays,
            rolloverAtMaghrib: rolloverAtMaghrib,
            timeZone: timeZone
        )
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let res = resolution {
                    VStack(spacing: 8) {
                        Text(DigitFormatter.format("\(res.hijri.day) \(l10n.hijriMonthName(month: res.hijri.month, fallbackAr: res.hijri.monthNameAr)) \(res.hijri.year)\(l10n.isArabic ? " هـ" : " AH")", useArabicIndic: useArabicIndicDigits))
                            .font(.title2.weight(.bold))
                            .atharMonospacedDigits()
                            .foregroundStyle(palette.activePrayerInk)
                        Text(res.isAfterMaghribRollover
                             ? (l10n.isArabic ? "بعد المغرب · بدأت الليلة الهجرية الجديدة" : "After Maghrib • Next Hijri Night Active")
                             : (l10n.isArabic ? "التاريخ الهجري النهاري" : "Daytime Hijri Date"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.activePrayerInk.opacity(0.8))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }

                VStack(spacing: 14) {
                    Stepper(value: $offsetDays, in: -2...2) {
                        HStack {
                            Text(l10n.isArabic ? "تعديل رؤية الهلال" : "Moon-Sighting Offset")
                                .foregroundStyle(palette.primaryInk)
                            Spacer()
                            Text(DigitFormatter.format("\(offsetDays >= 0 ? "+" : "")\(offsetDays)\(l10n.isArabic ? " يوم" : "d")", useArabicIndic: useArabicIndicDigits))
                                .font(.subheadline.weight(.bold))
                                .atharMonospacedDigits()
                                .foregroundStyle(palette.goldAccent)
                        }
                    }
                    .onChange(of: offsetDays) { _, newVal in
                        defaults.set(Int(V2HijriCalendarHelper.clampOffset(newVal)), forKey: V2HijriCalendarHelper.offsetStorageKey)
                    }

                    Divider().overlay(palette.border)

                    Toggle(isOn: $rolloverAtMaghrib) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l10n.isArabic ? "تبديل اليوم عند المغرب" : "Maghrib Rollover")
                                .foregroundStyle(palette.primaryInk)
                            Text(l10n.isArabic ? "تقديم التاريخ الهجري عند غروب الشمس" : "Advance the Hijri date at local Maghrib sunset")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }
                    .tint(palette.emeraldAccent)
                    .onChange(of: rolloverAtMaghrib) { _, newVal in
                        defaults.set(newVal, forKey: V2HijriCalendarHelper.maghribRolloverKey)
                    }
                }
                .padding(16)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
        .navigationTitle(l10n.t(.toolHijriTitle))
        .navigationBarTitleDisplayMode(.inline)
    }
}
