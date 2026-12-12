// ============================================================================
// V2ReliabilityCenterView.swift — Alert Reliability Center View & ViewModel:
// Live diagnostic cards in AtharTheme with 100% Arabic + English localization:
// (a) Notification + Time Sensitive delivery status
// (b) Active scheduled slots (e.g. 58/58 slots, horizon days covered)
// (c) Opt-in iOS 26 Fajr AlarmKit toggle + availability / fallback status
// (d) 3 bundled offline <=29s Adhan CAF clip selector
// (e) 1-tap "Resync Schedule" atomic action
// ============================================================================

import Foundation
import SwiftUI

// MARK: - Reliability Center Localization Helper (Pure, Testable, Zero Leaks)

public enum V2ReliabilityCenterL10n {
    public static func navigationTitle(isArabic: Bool) -> String {
        isArabic ? "مركز موثوقية الأذان" : "Reliability Center"
    }

    public static func doneButton(isArabic: Bool) -> String {
        isArabic ? "تم" : "Done"
    }

    public static func notificationsCardTitle(isArabic: Bool) -> String {
        isArabic ? "الإشعارات الحساسة للوقت" : "Notifications & Time Sensitive"
    }

    public static func enableAlertsButton(isArabic: Bool) -> String {
        isArabic ? "تفعيل التنبيهات" : "Enable Alerts"
    }

    public static func scheduledQueueTitle(isArabic: Bool) -> String {
        isArabic ? "جدول تنبيهات الصلاة" : "Scheduled Prayer Queue"
    }

    public static func queueCapLabel(isArabic: Bool, useArabicIndic: Bool) -> String {
        let raw = isArabic ? "الحد الأقصى: 58 تنبيهاً (حد النظام 64)" : "Cap: <=58 (Apple 64 limit)"
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    public static func fajrAlarmTitle(isArabic: Bool) -> String {
        isArabic ? "منبه الفجر (iOS 26)" : "Fajr System Alarm (iOS 26)"
    }

    public static func fajrAlarmSubtitle(isArabic: Bool) -> String {
        isArabic
            ? "منبّه اختياري لصلاة الفجر فقط عبر AlarmKit مع بديل حساس للوقت تلقائياً على iOS 18–25."
            : "Opt-in AlarmKit for Fajr only; automatic Time Sensitive fallback on iOS 18-25."
    }

    public static func osAvailabilityPill(isAvailable: Bool, isArabic: Bool) -> String {
        if isAvailable {
            return isArabic ? "متاح على iOS 26" : "iOS 26 Available"
        }
        return isArabic ? "بديل iOS 18–25" : "iOS 18-25 Fallback"
    }

    public static func offlineAdhanSoundTitle(isArabic: Bool) -> String {
        isArabic ? "صوت الأذان دون إنترنت" : "Offline Adhan Sound"
    }

    public static func bundledClipsBadge(isArabic: Bool, useArabicIndic: Bool) -> String {
        let raw = isArabic ? "3 أصوات مدمجة (≤29 ث)" : "3 bundled <=29s CAF"
        return DigitFormatter.format(raw, useArabicIndic: useArabicIndic)
    }

    public static func clipTitle(_ clip: V2AdhanClip, isArabic: Bool) -> String {
        isArabic ? clip.titleAr : "\(clip.titleEn) • \(clip.titleAr)"
    }

    public static func clipSubtitle(_ clip: V2AdhanClip, isArabic: Bool) -> String {
        guard isArabic else { return clip.subtitleEn }
        switch clip {
        case .makkah: return "صوت مدمج دون إنترنت · المسجد الحرام"
        case .madinah: return "صوت مدمج دون إنترنت · المسجد النبوي"
        case .aqsa: return "صوت مدمج دون إنترنت · المسجد الأقصى"
        }
    }

    public static func resyncButtonTitle(isSyncing: Bool, isArabic: Bool) -> String {
        if isSyncing {
            return isArabic ? "جارٍ مزامنة الجدول..." : "Syncing Schedule..."
        }
        return isArabic ? "إعادة مزامنة الجدول" : "Resync Schedule"
    }

    public static func authorizationLabel(_ status: V2NotificationAuthStatus, isArabic: Bool) -> String {
        switch status {
        case .authorized: return isArabic ? "مفعّل" : "Authorized"
        case .provisional: return isArabic ? "مؤقت" : "Provisional"
        case .ephemeral: return isArabic ? "مؤقت" : "Ephemeral"
        case .denied: return isArabic ? "مرفوض" : "Denied"
        case .notDetermined: return isArabic ? "لم يُطلب بعد" : "Not Requested"
        }
    }

    public static func timeSensitiveLabel(enabled: Bool, isArabic: Bool) -> String {
        if enabled {
            return isArabic ? "التنبيهات الحساسة للوقت مفعّلة" : "Time Sensitive On"
        }
        return isArabic ? "التوصيل القياسي" : "Standard Delivery"
    }

    public static func fajrFallbackLabel(_ reason: V2FajrFallbackReason, isArabic: Bool) -> String {
        guard isArabic else { return reason.summaryText }
        switch reason {
        case .optInDisabled:
            return "متوقف — يستخدم الفجر تنبيهاً حساساً للوقت"
        case .osBelow26:
            return "بديل iOS 18–25 — تنبيه الفجر الحساس للوقت مفعّل"
        case .permissionDenied:
            return "تم رفض إذن المنبه — تنبيه الفجر الحساس للوقت مفعّل"
        case .permissionNotDetermined:
            return "إذن المنبه بانتظار الموافقة — تنبيه الفجر الحساس للوقت مفعّل"
        case .noUpcomingFajr:
            return "لا يوجد موعد فجر قادم في الجدول"
        case .schedulingFailed(let detail):
            return "البديل مفعّل (\(detail))"
        }
    }

    public static func slotRatio(active: Int, maxSlots: Int, isArabic: Bool, useArabicIndic: Bool) -> String {
        let unit = isArabic ? "تنبيه مجدول" : "slots"
        return DigitFormatter.format("\(active)/\(maxSlots) \(unit)", useArabicIndic: useArabicIndic)
    }

    public static func horizonLabel(days: Int, isArabic: Bool, useArabicIndic: Bool) -> String {
        if isArabic {
            let word = (days == 1 || days == 0) ? "يوم مغطّى" : (days <= 10 ? "أيام مغطّاة" : "يوماً مغطّى")
            return DigitFormatter.format("\(days) \(word)", useArabicIndic: useArabicIndic)
        }
        let dayWord = days == 1 ? "day" : "days"
        return DigitFormatter.format("\(days) \(dayWord) covered", useArabicIndic: useArabicIndic)
    }
}

// MARK: - Diagnostic Summary Snapshot (Testable Pure Value)

public struct V2ReliabilityCenterSummary: Equatable, Sendable {
    public let notificationStatusLabel: String
    public let timeSensitiveStatusLabel: String
    public let isNotificationReady: Bool
    public let isTimeSensitiveReady: Bool
    public let activeSlots: Int
    public let maxSlots: Int
    public let horizonDaysCovered: Int
    public let fajrAlarmStatusLabel: String
    public let isFajrAlarmKitActive: Bool
    public let isOS26AlarmKitAvailable: Bool
    public let selectedClip: V2AdhanClip
    public let formattedSlotRatio: String
    public let formattedHorizonLabel: String

    public static func build(
        report: V2AdhanSyncReport?,
        preferences: V2AlertPreferences,
        isOS26AlarmKitAvailable: Bool,
        useArabicIndicDigits: Bool,
        language: V2AppLanguagePreference = .english
    ) -> V2ReliabilityCenterSummary {
        let isArabic = (language == .arabic)
        let auth = report?.authSnapshot ?? V2NotificationAuthSnapshot(
            authorizationStatus: .notDetermined,
            timeSensitiveEnabled: false,
            soundEnabled: false
        )

        let notifLabel = V2ReliabilityCenterL10n.authorizationLabel(auth.authorizationStatus, isArabic: isArabic)
        let tsLabel = V2ReliabilityCenterL10n.timeSensitiveLabel(enabled: auth.timeSensitiveEnabled, isArabic: isArabic)
        let active = report?.totalActiveAlertSlots ?? 0
        let maxSlots = report?.maxSlots ?? V2AdhanAlertPlanner.maxNotificationSlots
        let horizonDays = report?.horizonDaysCovered ?? 0

        let fajrLabel: String
        let fajrActive: Bool
        if let outcome = report?.fajrAlarmOutcome {
            switch outcome {
            case .scheduledAlarmKit:
                fajrLabel = isArabic ? "منبه الفجر (iOS 26) مفعّل" : "iOS 26 AlarmKit Active (Fajr)"
                fajrActive = true
            case .fallbackToNotification(let reason):
                fajrLabel = V2ReliabilityCenterL10n.fajrFallbackLabel(reason, isArabic: isArabic)
                fajrActive = false
            }
        } else if !preferences.fajrAlarmKitOptIn {
            fajrLabel = V2ReliabilityCenterL10n.fajrFallbackLabel(.optInDisabled, isArabic: isArabic)
            fajrActive = false
        } else if !isOS26AlarmKitAvailable {
            fajrLabel = V2ReliabilityCenterL10n.fajrFallbackLabel(.osBelow26, isArabic: isArabic)
            fajrActive = false
        } else {
            fajrLabel = isArabic ? "جاهز — اضغط إعادة مزامنة الجدول" : "Ready — tap Resync Schedule"
            fajrActive = false
        }

        let slotRatio = V2ReliabilityCenterL10n.slotRatio(
            active: active,
            maxSlots: maxSlots,
            isArabic: isArabic,
            useArabicIndic: useArabicIndicDigits
        )
        let horizonLabel = V2ReliabilityCenterL10n.horizonLabel(
            days: horizonDays,
            isArabic: isArabic,
            useArabicIndic: useArabicIndicDigits
        )

        return V2ReliabilityCenterSummary(
            notificationStatusLabel: notifLabel,
            timeSensitiveStatusLabel: tsLabel,
            isNotificationReady: auth.isDeliveryReady,
            isTimeSensitiveReady: auth.timeSensitiveEnabled,
            activeSlots: active,
            maxSlots: maxSlots,
            horizonDaysCovered: horizonDays,
            fajrAlarmStatusLabel: fajrLabel,
            isFajrAlarmKitActive: fajrActive,
            isOS26AlarmKitAvailable: isOS26AlarmKitAvailable,
            selectedClip: preferences.selectedClip,
            formattedSlotRatio: slotRatio,
            formattedHorizonLabel: horizonLabel
        )
    }
}

// MARK: - Reliability Center ViewModel

@MainActor
public final class V2ReliabilityCenterViewModel: ObservableObject {
    private let core: any CoreAPI
    private let service: V2AdhanNotificationService
    private let cityProvider: () -> V2OfflineCity
    private let configProvider: () -> CorePrayerConfig
    private let arabicIndicProvider: () -> Bool
    private let languageProvider: () -> V2AppLanguagePreference

    @Published public private(set) var preferences: V2AlertPreferences
    @Published public private(set) var lastReport: V2AdhanSyncReport?
    @Published public private(set) var isSyncing: Bool = false

    public init(
        core: any CoreAPI,
        service: V2AdhanNotificationService = V2AdhanNotificationService(),
        cityProvider: @escaping () -> V2OfflineCity,
        configProvider: @escaping () -> CorePrayerConfig,
        arabicIndicProvider: @escaping () -> Bool,
        languageProvider: @escaping () -> V2AppLanguagePreference = { .english }
    ) {
        self.core = core
        self.service = service
        self.cityProvider = cityProvider
        self.configProvider = configProvider
        self.arabicIndicProvider = arabicIndicProvider
        self.languageProvider = languageProvider
        var loaded = service.loadPreferences()
        loaded.useArabicIndicDigits = arabicIndicProvider()
        self.preferences = loaded
    }

    public var summary: V2ReliabilityCenterSummary {
        V2ReliabilityCenterSummary.build(
            report: lastReport,
            preferences: preferences,
            isOS26AlarmKitAvailable: service.isFajrAlarmKitOSAvailable,
            useArabicIndicDigits: arabicIndicProvider(),
            language: languageProvider()
        )
    }

    public func selectClip(_ clip: V2AdhanClip, now: Date = Date()) async {
        preferences.selectedClip = clip
        preferences.useArabicIndicDigits = arabicIndicProvider()
        service.savePreferences(preferences)
        await resyncSchedule(now: now, requestFajrAuth: false)
    }

    public func setFajrAlarmKitOptIn(_ enabled: Bool, now: Date = Date()) async {
        preferences.fajrAlarmKitOptIn = enabled
        preferences.useArabicIndicDigits = arabicIndicProvider()
        service.savePreferences(preferences)
        await resyncSchedule(now: now, requestFajrAuth: enabled)
    }

    public func requestPermissionsAndSync(now: Date = Date()) async {
        _ = await service.requestNotificationPermission()
        await resyncSchedule(now: now, requestFajrAuth: preferences.fajrAlarmKitOptIn)
    }

    @discardableResult
    public func resyncSchedule(now: Date = Date(), requestFajrAuth: Bool = false) async -> V2AdhanSyncReport {
        isSyncing = true
        defer { isSyncing = false }

        var latest = service.loadPreferences()
        latest.selectedClip = preferences.selectedClip
        latest.fajrAlarmKitOptIn = preferences.fajrAlarmKitOptIn
        latest.useArabicIndicDigits = arabicIndicProvider()
        preferences = latest
        let report = await service.syncSchedule(
            core: core,
            city: cityProvider(),
            config: configProvider(),
            preferences: preferences,
            now: now,
            requestFajrAlarmAuthIfNeeded: requestFajrAuth
        )
        lastReport = report
        return report
    }
}

// MARK: - Reliability Center View (AtharTheme)

public struct V2ReliabilityCenterView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var l10n: V2L10n
    @StateObject private var viewModel: V2ReliabilityCenterViewModel
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @MainActor
    public init(
        core: any CoreAPI,
        todayViewModel: V2TodayViewModel,
        l10n: V2L10n? = nil,
        palette: AtharTheme.Palette,
        service: V2AdhanNotificationService = V2AdhanNotificationService()
    ) {
        let resolvedL10n = l10n ?? V2L10n()
        self.l10n = resolvedL10n
        self.palette = palette
        self.useArabicIndicDigits = todayViewModel.useArabicIndicDigits
        let vm = V2ReliabilityCenterViewModel(
            core: core,
            service: service,
            cityProvider: { todayViewModel.city },
            configProvider: { todayViewModel.activeConfig },
            arabicIndicProvider: { todayViewModel.useArabicIndicDigits },
            languageProvider: { resolvedL10n.language }
        )
        _viewModel = StateObject(wrappedValue: vm)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    notificationStatusCard
                    activeSlotsCard
                    fajrAlarmKitCard
                    adhanClipSelectorCard
                    resyncActionButton
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 20)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle(V2ReliabilityCenterL10n.navigationTitle(isArabic: l10n.isArabic))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(V2ReliabilityCenterL10n.doneButton(isArabic: l10n.isArabic)) { dismiss() }
                        .foregroundStyle(palette.goldAccent)
                }
            }
            .task {
                if viewModel.lastReport == nil {
                    await viewModel.resyncSchedule()
                }
            }
        }
        .environment(\.layoutDirection, l10n.layoutDirection)
    }

    // MARK: - (a) Notification + Time Sensitive Status

    private var notificationStatusCard: some View {
        let diag = viewModel.summary
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(
                    V2ReliabilityCenterL10n.notificationsCardTitle(isArabic: l10n.isArabic),
                    systemImage: "bell.badge.fill"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                Spacer()
                statusPill(
                    text: diag.notificationStatusLabel,
                    isPositive: diag.isNotificationReady
                )
            }

            HStack {
                Text(diag.timeSensitiveStatusLabel)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                Spacer()
                if !diag.isNotificationReady {
                    Button(V2ReliabilityCenterL10n.enableAlertsButton(isArabic: l10n.isArabic)) {
                        Task { await viewModel.requestPermissionsAndSync() }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
                }
            }
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    // MARK: - (b) Active Scheduled Slots

    private var activeSlotsCard: some View {
        let diag = viewModel.summary
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(
                    V2ReliabilityCenterL10n.scheduledQueueTitle(isArabic: l10n.isArabic),
                    systemImage: "calendar.badge.clock"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(diag.formattedSlotRatio)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.emeraldAccent)
                    .atharMonospacedDigits()
            }

            ProgressView(value: Double(diag.activeSlots), total: Double(max(diag.maxSlots, 1)))
                .tint(palette.emeraldAccent)

            HStack {
                Text(diag.formattedHorizonLabel)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .atharMonospacedDigits()
                Spacer()
                Text(V2ReliabilityCenterL10n.queueCapLabel(isArabic: l10n.isArabic, useArabicIndic: useArabicIndicDigits))
                    .font(.caption2)
                    .foregroundStyle(palette.secondaryInk)
            }
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    // MARK: - (c) Opt-In iOS 26 Fajr AlarmKit Card

    private var fajrAlarmKitCard: some View {
        let diag = viewModel.summary
        let toggleBinding = Binding<Bool>(
            get: { viewModel.preferences.fajrAlarmKitOptIn },
            set: { newValue in
                Task { await viewModel.setFajrAlarmKitOptIn(newValue) }
            }
        )

        return VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: toggleBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(V2ReliabilityCenterL10n.fajrAlarmTitle(isArabic: l10n.isArabic))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Text(V2ReliabilityCenterL10n.fajrAlarmSubtitle(isArabic: l10n.isArabic))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .tint(palette.emeraldAccent)

            HStack(spacing: 8) {
                statusPill(
                    text: V2ReliabilityCenterL10n.osAvailabilityPill(
                        isAvailable: diag.isOS26AlarmKitAvailable,
                        isArabic: l10n.isArabic
                    ),
                    isPositive: diag.isOS26AlarmKitAvailable
                )
                Text(diag.fajrAlarmStatusLabel)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(2)
            }
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    // MARK: - (d) Offline Adhan Clip Selector (3 Bundled CAF Clips)

    private var adhanClipSelectorCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(
                    V2ReliabilityCenterL10n.offlineAdhanSoundTitle(isArabic: l10n.isArabic),
                    systemImage: "speaker.wave.2.fill"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(V2ReliabilityCenterL10n.bundledClipsBadge(isArabic: l10n.isArabic, useArabicIndic: useArabicIndicDigits))
                    .font(.caption2)
                    .foregroundStyle(palette.goldAccent)
            }

            ForEach(V2AdhanClip.allCases) { clip in
                let isSelected = viewModel.preferences.selectedClip == clip
                Button {
                    Task { await viewModel.selectClip(clip) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(V2ReliabilityCenterL10n.clipTitle(clip, isArabic: l10n.isArabic))
                                .font(.subheadline.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(palette.primaryInk)
                            Text(V2ReliabilityCenterL10n.clipSubtitle(clip, isArabic: l10n.isArabic))
                                .font(.caption2)
                                .foregroundStyle(palette.secondaryInk)
                        }
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? palette.emeraldAccent : palette.secondaryInk)
                    }
                    .padding(12)
                    .background(
                        isSelected ? palette.emeraldAccent.opacity(0.14) : palette.canvas,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }

    // MARK: - (e) 1-Tap Resync Schedule Action

    private var resyncActionButton: some View {
        Button {
            Task { await viewModel.resyncSchedule(requestFajrAuth: viewModel.preferences.fajrAlarmKitOptIn) }
        } label: {
            HStack(spacing: 8) {
                if viewModel.isSyncing {
                    ProgressView()
                        .tint(palette.activePrayerInk)
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
                Text(V2ReliabilityCenterL10n.resyncButtonTitle(isSyncing: viewModel.isSyncing, isArabic: l10n.isArabic))
                    .font(.subheadline.weight(.bold))
            }
            .foregroundStyle(palette.activePrayerInk)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isSyncing)
    }

    private func statusPill(text: String, isPositive: Bool) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(isPositive ? palette.activePrayerInk : palette.goldAccent)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                isPositive ? palette.activePrayerHero : palette.canvas,
                in: Capsule()
            )
    }
}
