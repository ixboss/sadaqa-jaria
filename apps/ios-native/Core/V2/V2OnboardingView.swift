// ============================================================================
// V2OnboardingView.swift — World-Class 4-Screen <60s Offline Onboarding:
// Screen 1 (First Breath): Ghayth emblem + quiet promise + privacy trust + Continue & Skip
// Screen 2 (Location): Equal-weight 1-tap offline GPS (V2GPSCityLocator, ZERO CLGeocoder,
//                      ZERO LocationButton) + manual offline city picker + live prayer preview
// Screen 3 (First Tactile Moment): 3-tap "سبحان الله" with Emerald+Gold ring & haptic win
// Screen 4 (Gentle Reminders): Pre-permission trust explainer with equal Enable & Later buttons
// ============================================================================

import CoreLocation
import SwiftUI
import UserNotifications

public struct V2OnboardingView: View {
    @ObservedObject private var store: V2OnboardingStore
    @StateObject private var l10n: V2L10n
    private let onComplete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var locator = V2GPSCityLocator()
    @State private var showManualCityPicker = false
    @State private var dhikrPulse = false

    @MainActor
    public init(store: V2OnboardingStore, l10n: V2L10n? = nil, onComplete: @escaping () -> Void) {
        self.store = store
        _l10n = StateObject(wrappedValue: l10n ?? V2L10n())
        self.onComplete = onComplete
    }

    private var palette: AtharTheme.Palette { AtharTheme.palette(for: colorScheme) }
    private func txt(_ ar: String, _ en: String) -> String { l10n.isArabic ? ar : en }

    public var body: some View {
        VStack(spacing: 0) {
            stepHeader.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 10)
            ScrollView {
                VStack(spacing: 20) {
                    switch store.currentStep {
                    case .welcome: welcomeStepView
                    case .location: locationStepView
                    case .dhikr: dhikrStepView
                    case .reminders: remindersStepView
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
            }
            if store.currentStep != .reminders {
                footerControls.padding(.horizontal, 20).padding(.vertical, 16)
            }
        }
        .background(palette.canvas.ignoresSafeArea())
        .environment(\.layoutDirection, l10n.layoutDirection)
    }

    // MARK: - Progress Header

    private var stepHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(V2OnboardingStep.allCases, id: \.rawValue) { step in
                    Capsule().fill(step <= store.currentStep ? palette.emeraldAccent : palette.border).frame(height: 4)
                }
            }
            HStack {
                if store.currentStep != .welcome {
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { store.previousStep() }
                    } label: {
                        Image(systemName: l10n.isArabic ? "chevron.right" : "chevron.left")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(palette.secondaryInk)
                            .frame(width: 32, height: 32).background(palette.surface, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(txt("رجوع", "Back"))
                }
                Text(l10n.isArabic ? store.currentStep.titleAr : store.currentStep.title)
                    .font(.title3.weight(.bold)).foregroundStyle(palette.primaryInk)
                Spacer()
                Text(DigitFormatter.format("\(store.currentStep.rawValue + 1)/\(V2OnboardingStep.allCases.count)", useArabicIndic: store.useArabicIndicDigits))
                    .font(.caption.weight(.semibold)).foregroundStyle(palette.goldAccent).atharMonospacedDigits()
            }
        }
    }

    // MARK: - Screen 1: First Breath

    private var welcomeStepView: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 18)
            V2GhaythEmblemView(isDark: colorScheme == .dark).frame(width: 104, height: 104)
            VStack(spacing: 10) {
                Text(l10n.t(.brandName))
                    .font(.system(size: 38, weight: .bold)).foregroundStyle(palette.primaryInk)
                Text(txt("دقائق كل يوم، بلا ضجيج.", "A few quiet minutes a day."))
                    .font(.title3.weight(.semibold)).foregroundStyle(palette.goldAccent).multilineTextAlignment(.center)
            }
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill").font(.subheadline).foregroundStyle(palette.emeraldAccent)
                Text(txt("كل شيء يبقى على جهازك · بلا حساب ولا تتبع", "Everything stays on your device. No account, ever."))
                    .font(.footnote.weight(.medium)).foregroundStyle(palette.secondaryInk).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
            Spacer(minLength: 12)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Screen 2: Location (Equal-Weight Offline GPS + Manual City Picker)

    private var locationStepView: some View {
        VStack(alignment: .leading, spacing: 14) {
            livePrayerPreviewCard

            HStack(spacing: 10) {
                Button {
                    locator.requestCurrentCity { coord in store.selectNearestCity(coordinate: coord) }
                } label: {
                    HStack(spacing: 6) {
                        if locator.isLocating {
                            ProgressView().controlSize(.mini).tint(palette.activePrayerInk)
                        } else {
                            Image(systemName: "location.fill")
                        }
                        Text(txt(locator.isLocating ? "جارٍ التحديد..." : "تحديد موقعي", locator.isLocating ? "Locating..." : "Use GPS Offline"))
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(palette.activePrayerInk)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain).disabled(locator.isLocating)

                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { showManualCityPicker.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                        Text(txt("اختيار مدينة", "Pick City")).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(palette.primaryInk)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(showManualCityPicker ? palette.emeraldAccent : palette.border, lineWidth: showManualCityPicker ? 1.5 : 1))
                }
                .buttonStyle(.plain)
            }

            if let note = locator.statusNote {
                Text(note).font(.caption).foregroundStyle(palette.secondaryInk)
            }

            if showManualCityPicker || !store.citySearchQuery.isEmpty {
                TextField(txt("ابحث عن مدينة (القاهرة، مكة، لندن...)", "Search offline cities (Cairo, Makkah, London...)"), text: $store.citySearchQuery)
                    .textFieldStyle(.plain).padding(12).foregroundStyle(palette.primaryInk)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(palette.border))

                VStack(spacing: 6) {
                    ForEach(store.filteredCities.prefix(6)) { city in
                        let isSelected = city.id == store.selectedCity.id
                        Button { store.selectCity(city) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(city.localizedLocationTitle(isArabic: l10n.isArabic))
                                        .font(.subheadline.weight(.semibold)).foregroundStyle(palette.primaryInk)
                                    Text(city.localizedLocationSubtitle(isArabic: l10n.isArabic))
                                        .font(.caption).foregroundStyle(palette.secondaryInk)
                                }
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.emeraldAccent)
                                }
                            }
                            .padding(10)
                            .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isSelected ? palette.emeraldAccent : palette.border, lineWidth: isSelected ? 1.2 : 0.8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var livePrayerPreviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.selectedCity.localizedLocationTitle(isArabic: l10n.isArabic))
                        .font(.headline).foregroundStyle(palette.activePrayerInk)
                    Text(store.selectedCity.timezoneId)
                        .font(.caption).foregroundStyle(palette.activePrayerInk.opacity(0.75))
                }
                Spacer()
                Button { store.setUseArabicIndicDigits(!store.useArabicIndicDigits) } label: {
                    Text(store.useArabicIndicDigits ? "١٢٣" : "123")
                        .font(.caption.weight(.bold)).foregroundStyle(palette.activePrayerInk)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(palette.activePrayerInk.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(txt("تبديل شكل الأرقام", "Toggle Numeral Script"))
            }
            if let times = store.previewTimes {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(CorePrayerName.allCases) { prayer in
                        VStack(spacing: 2) {
                            Text(l10n.prayerName(prayer))
                                .font(.caption2.weight(.semibold)).foregroundStyle(palette.activePrayerInk.opacity(0.78))
                            Text(DigitFormatter.formatEpochMs12h(
                                times.timestampMs(for: prayer),
                                timeZoneIdentifier: store.selectedCity.timezoneId,
                                useArabicIndic: store.useArabicIndicDigits
                            ))
                            .font(.caption.weight(.bold)).foregroundStyle(palette.activePrayerInk).atharMonospacedDigits()
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                        .background(palette.activePrayerInk.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
        }
        .padding(14)
        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Screen 3: First Tactile Moment (3-Tap "سبحان الله")

    private var dhikrStepView: some View {
        VStack(spacing: 22) {
            Text(txt("ابدأ بثلاث تسبيحات هادئة.", "Begin with three calm breaths of remembrance."))
                .font(.subheadline).foregroundStyle(palette.secondaryInk).multilineTextAlignment(.center)

            Button {
                store.recordDhikrTap()
                if !reduceMotion {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.65)) { dhikrPulse = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { dhikrPulse = false }
                    }
                }
            } label: {
                ZStack {
                    Circle().fill(store.isDhikrComplete ? palette.activePrayerHero : palette.surface).frame(width: 220, height: 220)
                    Circle().stroke(palette.border, lineWidth: 5).frame(width: 220, height: 220)
                    Circle()
                        .trim(from: 0, to: store.dhikrProgress)
                        .stroke(
                            AngularGradient(colors: [palette.emeraldAccent, palette.goldAccent, palette.emeraldAccent], center: .center),
                            style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90)).frame(width: 220, height: 220)
                        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82), value: store.dhikrTapCount)

                    VStack(spacing: 8) {
                        Text(store.currentDhikrPhrase.arabic)
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(store.isDhikrComplete ? palette.activePrayerInk : palette.primaryInk)
                        Text(DigitFormatter.format("\(store.dhikrTapCount) / \(V2OnboardingStore.dhikrTargetCount)", useArabicIndic: store.useArabicIndicDigits))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(store.isDhikrComplete ? palette.activePrayerInk : palette.goldAccent)
                            .atharMonospacedDigits()
                    }
                }
                .scaleEffect(dhikrPulse ? 0.96 : 1.0)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(txt("اضغط للتسبيح", "Tap for Dhikr"))

            HStack(spacing: 10) {
                ForEach(0..<V2OnboardingStore.dhikrTargetCount, id: \.self) { idx in
                    Circle().fill(idx < store.dhikrTapCount ? palette.emeraldAccent : palette.border).frame(width: 10, height: 10)
                }
            }
            Text(
                store.isDhikrComplete
                    ? txt("ما شاء الله — جاهز للمتابعة.", "MashaAllah — ready to continue.")
                    : DigitFormatter.format(
                        txt("اضغط \(V2OnboardingStore.dhikrTargetCount - store.dhikrTapCount) مرات للمتابعة", "Tap \(V2OnboardingStore.dhikrTargetCount - store.dhikrTapCount) more time(s)"),
                        useArabicIndic: store.useArabicIndicDigits
                    )
            )
            .font(.footnote.weight(.medium)).foregroundStyle(palette.secondaryInk).atharMonospacedDigits()
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
    }

    // MARK: - Screen 4: Gentle Reminders (Pre-Permission Trust Explainer)

    private var remindersStepView: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 18)
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 46)).foregroundStyle(palette.goldAccent)
                .frame(width: 88, height: 88).background(palette.surface, in: Circle())
                .overlay(Circle().strokeBorder(palette.border, lineWidth: 1))

            VStack(spacing: 10) {
                Text(txt("نذكّرك بلطف عند دخول الوقت؟", "Gentle reminders when prayer enters?"))
                    .font(.title2.weight(.bold)).foregroundStyle(palette.primaryInk).multilineTextAlignment(.center)
                Text(txt(
                    "تنبيهات محلية هادئة قبل الأذان على جهازك فقط، يمكنك تعديلها أو إيقافها في أي وقت.",
                    "Quiet local alerts on your device only. You can adjust or pause them anytime."
                ))
                .font(.subheadline).foregroundStyle(palette.secondaryInk).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 8)

            VStack(spacing: 12) {
                Button {
                    store.setNotificationsPrimerAccepted(true)
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
                    store.completeOnboarding()
                    onComplete()
                } label: {
                    Text(txt("تفعيل التنبيهات", "Enable Reminders"))
                        .font(.headline).foregroundStyle(palette.activePrayerInk)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.setNotificationsPrimerAccepted(false)
                    store.completeOnboarding()
                    onComplete()
                } label: {
                    Text(txt("لاحقاً", "Later"))
                        .font(.headline).foregroundStyle(palette.primaryInk)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Footer Controls (Screens 1-3)

    private var footerControls: some View {
        VStack(spacing: 10) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { _ = store.advanceStep() }
            } label: {
                Text(txt("متابعة", "Continue"))
                    .font(.headline).foregroundStyle(palette.activePrayerInk)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(store.canAdvance ? palette.activePrayerHero : palette.border, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain).disabled(!store.canAdvance)

            if store.currentStep == .welcome {
                Button {
                    store.skipOnboarding()
                    onComplete()
                } label: {
                    Text(txt("تخطي", "Skip"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(palette.secondaryInk)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
