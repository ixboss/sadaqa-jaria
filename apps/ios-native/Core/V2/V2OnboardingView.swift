// ============================================================================
// V2OnboardingView.swift — Wave 2.8 4-Screen <60s Offline Onboarding:
// Screen 1 (First Breath): V2MathabEmblem + Mathab tagline + privacy trust
// Screen 2 (Location): 1-tap offline GPS (V2GPSCityLocator, ZERO CLGeocoder)
//                      + manual offline city picker + live prayer preview
// Screen 3 (First Tactile Moment): 3-tap "سبحان الله" with Emerald+Gold ring
// Screen 4 (Gentle Reminders): Pre-permission trust explainer
// - Optically centered hero + copy (~5% above geometric center, hero <=33% H)
// - Bottom-anchored .safeAreaInset(edge: .bottom) dock with expanding Capsule
//   page indicator (24x7 / 7x7), 56pt mint Capsule CTA, and secondary button.
// ============================================================================

import CoreLocation
import SwiftUI
import UserNotifications

public struct V2OnboardingView: View {
    nonisolated public static let dhikrAutoAdvanceDelayNs: UInt64 = 350_000_000

    @ObservedObject private var store: V2OnboardingStore
    @StateObject private var l10n: V2L10n
    private let onComplete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var locator = V2GPSCityLocator()
    @State private var showManualCityPicker = false
    @State private var dhikrPulse = false
    @State private var dhikrAdvanceTask: Task<Void, Never>?
    @State private var dhikrAdvanceToken: UUID?

    @MainActor
    public init(store: V2OnboardingStore, l10n: V2L10n? = nil, onComplete: @escaping () -> Void) {
        self.store = store
        _l10n = StateObject(wrappedValue: l10n ?? V2L10n())
        self.onComplete = onComplete
    }

    private var palette: AtharTheme.Palette { AtharTheme.palette(for: colorScheme) }
    private func txt(_ ar: String, _ en: String) -> String { l10n.isArabic ? ar : en }

    private var isCityListExpanded: Bool {
        store.currentStep == .location && (showManualCityPicker || !store.citySearchQuery.isEmpty)
    }

    public var body: some View {
        GeometryReader { proxy in
            let screenHeight = max(proxy.size.height, 560)
            let heroCapHeight = min(max(screenHeight * 0.33, 176), 270)
            let opticalOffsetY = isCityListExpanded ? 0 : -(screenHeight * 0.05)

            VStack(spacing: 0) {
                stepHeader
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 6)

                if store.currentStep == .dhikr {
                    VStack(spacing: 0) {
                        Spacer(minLength: 8)
                        dhikrStepView(heroCap: heroCapHeight)
                            .padding(.horizontal, 20)
                            .offset(y: opticalOffsetY)
                        Spacer(minLength: 8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { handleDhikrTap() }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(txt("اضغط في أي مكان للتسبيح", "Tap anywhere for Dhikr"))
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 20) {
                            switch store.currentStep {
                            case .welcome: welcomeStepView(heroCap: heroCapHeight)
                            case .location: locationStepView(heroCap: heroCapHeight)
                            case .dhikr: EmptyView()
                            case .reminders: remindersStepView(heroCap: heroCapHeight)
                            }
                        }
                        .padding(.horizontal, 20).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: max(320, screenHeight - 230), alignment: isCityListExpanded ? .top : .center)
                        .offset(y: opticalOffsetY)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomActionDock }
        }
        .background(palette.canvas.ignoresSafeArea())
        .environment(\.layoutDirection, l10n.layoutDirection)
        .onChange(of: store.currentStep) { _, _ in cancelDhikrAutoAdvance() }
        .onDisappear { cancelDhikrAutoAdvance() }
    }

    // MARK: - Compact Top Navigation Header

    private var stepHeader: some View {
        HStack(spacing: 10) {
            if store.currentStep != .welcome {
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { store.previousStep() }
                } label: {
                    Image(systemName: l10n.isArabic ? "chevron.right" : "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 34, height: 34)
                        .background(palette.surface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(txt("رجوع", "Back"))
            }
            Text(l10n.isArabic ? store.currentStep.titleAr : store.currentStep.title)
                .font(.title3.weight(.bold))
                .foregroundStyle(palette.primaryInk)
            Spacer()
            Text(DigitFormatter.format("\(store.currentStep.rawValue + 1)/\(V2OnboardingStep.allCases.count)", useArabicIndic: store.useArabicIndicDigits))
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.goldAccent)
                .atharMonospacedDigits()
        }
    }

    // MARK: - Screen 1: First Breath (Unified Rub-el-Hizb Emblem)

    private func welcomeStepView(heroCap: CGFloat) -> some View {
        let emblemSize = min(132, heroCap * 0.62)
        return VStack(spacing: 22) {
            V2MathabEmblem(isDark: colorScheme == .dark)
                .frame(width: emblemSize, height: emblemSize)
                .frame(maxHeight: heroCap)

            VStack(spacing: 10) {
                Text(l10n.t(.brandName))
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(palette.primaryInk)
                Text(l10n.t(.onboardingSubtitle))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill").font(.subheadline).foregroundStyle(palette.emeraldAccent)
                Text(txt("كل شيء يبقى على جهازك · بلا حساب ولا تتبع", "Everything stays on your device. No account, ever."))
                    .font(.footnote.weight(.medium)).foregroundStyle(palette.secondaryInk).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Screen 2: Location (1-Tap Offline GPS + Manual City Picker)

    private func locationStepView(heroCap: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            livePrayerPreviewCard
                .frame(maxHeight: heroCap)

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
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.activePrayerInk)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(palette.activePrayerHero, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(locator.isLocating)

                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { showManualCityPicker.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                        Text(txt("اختيار مدينة", "Pick City")).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(palette.surface, in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(
                            showManualCityPicker ? palette.emeraldAccent : palette.border,
                            lineWidth: showManualCityPicker ? 1.5 : 1
                        )
                    )
                }
                .buttonStyle(.plain)
            }

            if let note = locator.statusNote {
                Text(note).font(.caption).foregroundStyle(palette.secondaryInk)
            }

            if showManualCityPicker || !store.citySearchQuery.isEmpty {
                TextField(txt("ابحث عن مدينة (القاهرة، مكة، لندن...)", "Search offline cities (Cairo, Makkah, London...)"), text: $store.citySearchQuery)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .foregroundStyle(palette.primaryInk)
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
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(isSelected ? palette.emeraldAccent : palette.border, lineWidth: isSelected ? 1.2 : 0.8)
                            )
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

    // MARK: - Screen 3: First Tactile Moment (Full-Surface 3-Tap "سبحان الله" + 350ms Auto-Advance)

    private func handleDhikrTap() {
        guard store.currentStep == .dhikr, !store.isDhikrComplete else { return }
        store.recordDhikrTap()
        if !reduceMotion {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.65)) { dhikrPulse = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { dhikrPulse = false }
            }
        }
        if store.isDhikrComplete { scheduleDhikrAutoAdvance() }
    }

    private func scheduleDhikrAutoAdvance() {
        guard dhikrAdvanceToken == nil else { return }
        let token = UUID()
        dhikrAdvanceToken = token
        dhikrAdvanceTask?.cancel()
        dhikrAdvanceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: Self.dhikrAutoAdvanceDelayNs)
            guard !Task.isCancelled, dhikrAdvanceToken == token, store.currentStep == .dhikr else { return }
            dhikrAdvanceToken = nil
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { _ = store.advanceStep() }
        }
    }

    private func cancelDhikrAutoAdvance() {
        dhikrAdvanceTask?.cancel()
        dhikrAdvanceTask = nil
        dhikrAdvanceToken = nil
    }

    private func dhikrStepView(heroCap: CGFloat) -> some View {
        let ringSize = min(214, heroCap)
        return VStack(spacing: 20) {
            Text(txt("ابدأ بثلاث تسبيحات هادئة.", "Begin with three calm breaths of remembrance."))
                .font(.subheadline).foregroundStyle(palette.secondaryInk).multilineTextAlignment(.center)

            ZStack {
                Circle().fill(store.isDhikrComplete ? palette.activePrayerHero : palette.surface).frame(width: ringSize, height: ringSize)
                    .shadow(color: store.isDhikrComplete ? palette.activePrayerHero.opacity(0.45) : .clear, radius: store.isDhikrComplete ? 18 : 0)
                Circle().stroke(palette.border, lineWidth: 5).frame(width: ringSize, height: ringSize)
                Circle()
                    .trim(from: 0, to: store.dhikrProgress)
                    .stroke(
                        AngularGradient(colors: [palette.emeraldAccent, palette.goldAccent, palette.emeraldAccent], center: .center),
                        style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90)).frame(width: ringSize, height: ringSize)
                    .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82), value: store.dhikrTapCount)

                VStack(spacing: 8) {
                    Text(store.currentDhikrPhrase.arabic)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(store.isDhikrComplete ? palette.activePrayerInk : palette.primaryInk)
                    Text(DigitFormatter.format("\(store.dhikrTapCount) / \(V2OnboardingStore.dhikrTargetCount)", useArabicIndic: store.useArabicIndicDigits))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(store.isDhikrComplete ? palette.activePrayerInk : palette.goldAccent)
                        .atharMonospacedDigits()
                }
            }
            .scaleEffect(dhikrPulse ? 0.96 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.20), value: store.isDhikrComplete)

            HStack(spacing: 10) {
                ForEach(0..<V2OnboardingStore.dhikrTargetCount, id: \.self) { idx in
                    Circle().fill(idx < store.dhikrTapCount ? palette.emeraldAccent : palette.border).frame(width: 10, height: 10)
                }
            }
            Text(
                store.isDhikrComplete
                    ? txt("ما شاء الله — جارٍ الانتقال...", "MashaAllah — moving ahead...")
                    : DigitFormatter.format(
                        txt("اضغط في أي مكان (\(V2OnboardingStore.dhikrTargetCount - store.dhikrTapCount))", "Tap anywhere (\(V2OnboardingStore.dhikrTargetCount - store.dhikrTapCount) left)"),
                        useArabicIndic: store.useArabicIndicDigits
                    )
            )
            .font(.footnote.weight(.medium)).foregroundStyle(palette.secondaryInk).atharMonospacedDigits()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Screen 4: Gentle Reminders (Optically Centered Hero + Copy)

    private func remindersStepView(heroCap: CGFloat) -> some View {
        let iconSize = min(104, heroCap * 0.5)
        return VStack(spacing: 22) {
            ZStack {
                Circle().fill(palette.surface).frame(width: iconSize, height: iconSize)
                    .overlay(Circle().strokeBorder(palette.goldAccent.opacity(0.45), lineWidth: 1.2))
                Image(systemName: "bell.badge.fill").font(.system(size: iconSize * 0.44)).foregroundStyle(palette.goldAccent)
            }
            .frame(maxHeight: heroCap)

            VStack(spacing: 10) {
                Text(txt("نذكّرك بلطف عند دخول الوقت؟", "Gentle reminders when prayer enters?"))
                    .font(.title2.weight(.bold)).foregroundStyle(palette.primaryInk).multilineTextAlignment(.center)
                Text(txt("تنبيهات محلية هادئة قبل الأذان على جهازك فقط، يمكنك تعديلها أو إيقافها في أي وقت.", "Quiet local alerts on your device only. You can adjust or pause them anytime."))
                    .font(.subheadline).foregroundStyle(palette.secondaryInk).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 8)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Bottom Thumb-Zone Action Dock (.safeAreaInset(edge: .bottom))

    private var bottomActionDock: some View {
        let isReminders = store.currentStep == .reminders
        let primaryEnabled = isReminders ? true : store.canAdvance
        let primaryTitle = isReminders ? txt("تفعيل التنبيهات", "Enable Reminders") : txt("متابعة", "Continue")

        return VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(V2OnboardingStep.allCases, id: \.rawValue) { step in
                    let isActive = step == store.currentStep
                    Capsule().fill(isActive ? palette.activePrayerHero : palette.border)
                        .frame(width: isActive ? 24 : 7, height: 7)
                        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.85), value: store.currentStep)
                }
            }
            .accessibilityHidden(true)

            Button {
                if isReminders {
                    store.setNotificationsPrimerAccepted(true)
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
                    store.completeOnboarding()
                    onComplete()
                } else {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { _ = store.advanceStep() }
                }
            } label: {
                Text(primaryTitle).font(.headline.weight(.bold))
                    .foregroundStyle(primaryEnabled ? palette.activePrayerInk : palette.secondaryInk)
                    .frame(maxWidth: .infinity, minHeight: 56, maxHeight: 56)
                    .background(primaryEnabled ? palette.activePrayerHero : palette.border, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!primaryEnabled)

            if store.currentStep == .welcome || isReminders {
                Button {
                    if isReminders { store.setNotificationsPrimerAccepted(false); store.completeOnboarding() } else { store.skipOnboarding() }
                    onComplete()
                } label: {
                    Text(isReminders ? txt("لاحقاً", "Later") : txt("تخطي", "Skip"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(palette.secondaryInk)
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(palette.canvas.opacity(0.96))
        .overlay(alignment: .top) { Rectangle().fill(palette.border.opacity(0.5)).frame(height: 0.5) }
    }
}
