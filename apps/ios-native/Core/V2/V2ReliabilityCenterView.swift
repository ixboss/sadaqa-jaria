// ============================================================================
// V2ReliabilityCenterView.swift — Alert Reliability Center View & ViewModel:
// Live diagnostic cards in AtharTheme:
// (a) Notification + Time Sensitive delivery status
// (b) Active scheduled slots (e.g. 58/58 slots, horizon days covered)
// (c) Opt-in iOS 26 Fajr AlarmKit toggle + availability / fallback status
// (d) 3 bundled offline <=29s Adhan CAF clip selector
// (e) 1-tap "Resync Schedule" atomic action
// ============================================================================

import Foundation
import SwiftUI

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
        useArabicIndicDigits: Bool
    ) -> V2ReliabilityCenterSummary {
        let auth = report?.authSnapshot ?? V2NotificationAuthSnapshot(
            authorizationStatus: .notDetermined,
            timeSensitiveEnabled: false,
            soundEnabled: false
        )

        let notifLabel: String
        switch auth.authorizationStatus {
        case .authorized: notifLabel = "Authorized"
        case .provisional: notifLabel = "Provisional"
        case .ephemeral: notifLabel = "Ephemeral"
        case .denied: notifLabel = "Denied"
        case .notDetermined: notifLabel = "Not Requested"
        }

        let tsLabel = auth.timeSensitiveEnabled ? "Time Sensitive On" : "Standard Delivery"
        let active = report?.totalActiveAlertSlots ?? 0
        let maxSlots = report?.maxSlots ?? V2AdhanAlertPlanner.maxNotificationSlots
        let horizonDays = report?.horizonDaysCovered ?? 0

        let fajrLabel: String
        let fajrActive: Bool
        if let outcome = report?.fajrAlarmOutcome {
            switch outcome {
            case .scheduledAlarmKit:
                fajrLabel = "iOS 26 AlarmKit Active (Fajr)"
                fajrActive = true
            case .fallbackToNotification(let reason):
                fajrLabel = reason.summaryText
                fajrActive = false
            }
        } else if !preferences.fajrAlarmKitOptIn {
            fajrLabel = V2FajrFallbackReason.optInDisabled.summaryText
            fajrActive = false
        } else if !isOS26AlarmKitAvailable {
            fajrLabel = V2FajrFallbackReason.osBelow26.summaryText
            fajrActive = false
        } else {
            fajrLabel = "Ready — tap Resync Schedule"
            fajrActive = false
        }

        let slotRatio = DigitFormatter.format("\(active)/\(maxSlots) slots", useArabicIndic: useArabicIndicDigits)
        let dayWord = horizonDays == 1 ? "day" : "days"
        let horizonLabel = DigitFormatter.format("\(horizonDays) \(dayWord) covered", useArabicIndic: useArabicIndicDigits)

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

    @Published public private(set) var preferences: V2AlertPreferences
    @Published public private(set) var lastReport: V2AdhanSyncReport?
    @Published public private(set) var isSyncing: Bool = false

    public init(
        core: any CoreAPI,
        service: V2AdhanNotificationService = V2AdhanNotificationService(),
        cityProvider: @escaping () -> V2OfflineCity,
        configProvider: @escaping () -> CorePrayerConfig,
        arabicIndicProvider: @escaping () -> Bool
    ) {
        self.core = core
        self.service = service
        self.cityProvider = cityProvider
        self.configProvider = configProvider
        self.arabicIndicProvider = arabicIndicProvider
        var loaded = service.loadPreferences()
        loaded.useArabicIndicDigits = arabicIndicProvider()
        self.preferences = loaded
    }

    public var summary: V2ReliabilityCenterSummary {
        V2ReliabilityCenterSummary.build(
            report: lastReport,
            preferences: preferences,
            isOS26AlarmKitAvailable: service.isFajrAlarmKitOSAvailable,
            useArabicIndicDigits: arabicIndicProvider()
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

        preferences.useArabicIndicDigits = arabicIndicProvider()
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
    @StateObject private var viewModel: V2ReliabilityCenterViewModel
    private let palette: AtharTheme.Palette

    @MainActor
    public init(
        core: any CoreAPI,
        todayViewModel: V2TodayViewModel,
        palette: AtharTheme.Palette,
        service: V2AdhanNotificationService = V2AdhanNotificationService()
    ) {
        self.palette = palette
        let vm = V2ReliabilityCenterViewModel(
            core: core,
            service: service,
            cityProvider: { todayViewModel.city },
            configProvider: { todayViewModel.activeConfig },
            arabicIndicProvider: { todayViewModel.useArabicIndicDigits }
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
            .navigationTitle("Reliability Center")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(palette.goldAccent)
                }
            }
            .task {
                if viewModel.lastReport == nil {
                    await viewModel.resyncSchedule()
                }
            }
        }
    }

    // MARK: - (a) Notification + Time Sensitive Status

    private var notificationStatusCard: some View {
        let diag = viewModel.summary
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Notifications & Time Sensitive", systemImage: "bell.badge.fill")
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
                    Button("Enable Alerts") {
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
                Label("Scheduled Prayer Queue", systemImage: "calendar.badge.clock")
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
                Text("Cap: <=58 (Apple 64 limit)")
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
                    Text("Fajr System Alarm (iOS 26)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Text("Opt-in AlarmKit for Fajr only; automatic Time Sensitive fallback on iOS 18-25.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
            .tint(palette.emeraldAccent)

            HStack(spacing: 8) {
                statusPill(
                    text: diag.isOS26AlarmKitAvailable ? "iOS 26 Available" : "iOS 18-25 Fallback",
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
                Label("Offline Adhan Sound", systemImage: "speaker.wave.2.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text("3 bundled <=29s CAF")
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
                            Text("\(clip.titleEn) • \(clip.titleAr)")
                                .font(.subheadline.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(palette.primaryInk)
                            Text(clip.subtitleEn)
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
                Text(viewModel.isSyncing ? "Syncing Schedule..." : "Resync Schedule")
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
