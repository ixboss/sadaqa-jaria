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
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let headingProvider: any V2HeadingProviding

    @State private var headingDegrees: Double = 0
    @State private var wasAligned: Bool = false

    @MainActor
    public init(
        core: any CoreAPI,
        city: V2OfflineCity,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        headingProvider: (any V2HeadingProviding)? = nil
    ) {
        self.core = core
        self.city = city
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
                    Text("Unable to compute Qibla bearing for current location.")
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
        .navigationTitle("Qibla • القبلة")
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
                Text(city.nameEn)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Text(alignment.isAligned ? "Aligned with the Kaaba" : "Rotate device toward the gold arrow")
                    .font(.caption)
                    .foregroundStyle(alignment.isAligned ? palette.emeraldAccent : palette.secondaryInk)
            }
            Spacer()
            Text(alignment.isAligned ? "LOCKED" : "OFFLINE")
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
        ZStack {
            Circle()
                .fill(palette.surface)
                .frame(width: 240, height: 240)
                .overlay(
                    Circle()
                        .strokeBorder(alignment.isAligned ? palette.emeraldAccent : palette.border, lineWidth: alignment.isAligned ? 3 : 1.5)
                )

            ForEach(["N", "E", "S", "W"], id: \.self) { label in
                let angle: Double = label == "N" ? 0 : (label == "E" ? 90 : (label == "S" ? 180 : 270))
                Text(label)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(label == "N" ? palette.goldAccent : palette.secondaryInk)
                    .offset(y: -96)
                    .rotationEffect(.degrees(angle - alignment.headingDegrees))
            }

            VStack(spacing: 4) {
                Image(systemName: "location.north.fill")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(alignment.isAligned ? palette.emeraldAccent : palette.goldAccent)
                Text("الكعبة")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
            }
            .rotationEffect(.degrees(alignment.deltaDegrees))
        }
        .padding(.vertical, 8)
    }

    private func metricsStrip(alignment: V2QiblaAlignment) -> some View {
        HStack(spacing: 12) {
            metricBox(
                title: "Bearing",
                value: DigitFormatter.format(String(format: "%.1f°", alignment.bearingDegrees), useArabicIndic: useArabicIndicDigits)
            )
            metricBox(
                title: "Distance",
                value: DigitFormatter.format(String(format: "%.0f km", alignment.distanceKm), useArabicIndic: useArabicIndicDigits)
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
    private let maghribTimestampMs: Int64?
    private let timeZone: TimeZone
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @State private var offsetDays: Int
    @State private var rolloverAtMaghrib: Bool

    public init(
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        maghribTimestampMs: Int64?,
        timeZone: TimeZone = .current,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool
    ) {
        self.core = core
        self.defaults = defaults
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
                        Text(DigitFormatter.format("\(res.hijri.day) \(res.hijri.monthNameAr) \(res.hijri.year) هـ", useArabicIndic: useArabicIndicDigits))
                            .font(.title2.weight(.bold))
                            .atharMonospacedDigits()
                            .foregroundStyle(palette.activePrayerInk)
                        Text(res.isAfterMaghribRollover ? "After Maghrib • Next Hijri Night Active" : "Daytime Hijri Date")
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
                            Text("Moon-Sighting Offset")
                                .foregroundStyle(palette.primaryInk)
                            Spacer()
                            Text(DigitFormatter.format("\(offsetDays >= 0 ? "+" : "")\(offsetDays)d", useArabicIndic: useArabicIndicDigits))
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
                            Text("Maghrib Rollover")
                                .foregroundStyle(palette.primaryInk)
                            Text("Advance the Hijri date at local Maghrib sunset")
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
        .navigationTitle("Hijri Calendar • التقويم الهجري")
        .navigationBarTitleDisplayMode(.inline)
    }
}
