// ============================================================================
// V2ZakatKhatmahAndBackupView.swift — Phase 1 Slice 1.8b AtharTheme views for:
// - Zakat Calculator (85g gold / 595g silver nisab + 2.5%)
// - Khatmah Planner (604 Mushaf pages, daily & per-prayer pace, Wird sync)
// - `.sadaqa` v1 Transactional Backup Manager (Export / Validate / Restore)
// - Sources & Licenses attribution screen
// ============================================================================

import SwiftUI

// MARK: - 1. Zakat Calculator View

public struct V2ZakatCalculatorView: View {
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @State private var standard: V2ZakatNisabStandard = .gold
    @State private var pricePerGramText: String = "85"
    @State private var cashText: String = "10000"
    @State private var goldValueText: String = "0"
    @State private var investmentsText: String = "0"
    @State private var liabilitiesText: String = "0"

    public init(palette: AtharTheme.Palette, useArabicIndicDigits: Bool) {
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
    }

    private var result: V2ZakatResult {
        V2ZakatCalculator.calculate(
            V2ZakatInput(
                standard: standard,
                pricePerGram: Double(DigitFormatter.toWestern(pricePerGramText)) ?? 0,
                cash: Double(DigitFormatter.toWestern(cashText)) ?? 0,
                goldValue: Double(DigitFormatter.toWestern(goldValueText)) ?? 0,
                investments: Double(DigitFormatter.toWestern(investmentsText)) ?? 0,
                shortTermLiabilities: Double(DigitFormatter.toWestern(liabilitiesText)) ?? 0
            )
        )
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                summaryCard
                nisabPicker
                inputsCard
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
        .navigationTitle("Zakat Calculator • حاسبة الزكاة")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(result.isZakatDue ? "Zakat Due (2.5%)" : "Below Nisab Threshold")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text(standard.labelAr)
                    .font(.caption.weight(.semibold))
            }
            Text(DigitFormatter.format(String(format: "%.2f", result.zakatDue), useArabicIndic: useArabicIndicDigits))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .atharMonospacedDigits()
            HStack {
                Text("Net: " + DigitFormatter.format(String(format: "%.2f", result.netZakatableAssets), useArabicIndic: useArabicIndicDigits))
                Spacer()
                Text("Nisab: " + DigitFormatter.format(String(format: "%.2f", result.nisabThreshold), useArabicIndic: useArabicIndicDigits))
            }
            .font(.caption.weight(.medium))
            .atharMonospacedDigits()
        }
        .foregroundStyle(result.isZakatDue ? palette.activePrayerInk : palette.primaryInk)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            result.isZakatDue ? palette.activePrayerHero : palette.surface,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(result.isZakatDue ? palette.activePrayerHero : palette.border, lineWidth: 1)
        )
    }

    private var nisabPicker: some View {
        Picker("Nisab Standard", selection: $standard) {
            ForEach(V2ZakatNisabStandard.allCases) { item in
                Text(item.labelEn).tag(item)
            }
        }
        .pickerStyle(.segmented)
    }

    private var inputsCard: some View {
        VStack(spacing: 12) {
            numericField("Price / gram (\(standard.labelEn))", text: $pricePerGramText)
            numericField("Cash & Bank Balances", text: $cashText)
            numericField("Gold & Silver Value", text: $goldValueText)
            numericField("Zakatable Investments", text: $investmentsText)
            numericField("Short-Term Liabilities", text: $liabilitiesText)
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private func numericField(_ label: String, text: Binding<String>) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(palette.primaryInk)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 110)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(palette.canvas, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .foregroundStyle(palette.primaryInk)
        }
    }
}

// MARK: - 2. Khatmah Planner View (604 Pages + Wird Sync)

public struct V2KhatmahPlannerView: View {
    private let core: any CoreAPI
    private let defaults: UserDefaults
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool
    private let onProgressSynced: (() -> Void)?

    @State private var plan: V2KhatmahPlan

    public init(
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool,
        onProgressSynced: (() -> Void)? = nil
    ) {
        self.core = core
        self.defaults = defaults
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
        self.onProgressSynced = onProgressSynced
        _plan = State(initialValue: V2KhatmahStorage.load(defaults: defaults, core: core))
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                progressCard
                targetDaysCard
                paceBreakdownCard
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
        .navigationTitle("Khatmah Planner • خطة الختمة")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Mushaf Progress")
                    .font(.headline.weight(.bold))
                Spacer()
                Text(DigitFormatter.format("\(plan.completedPages) / \(V2KhatmahPlan.totalMushafPages)", useArabicIndic: useArabicIndicDigits))
                    .font(.subheadline.weight(.bold))
                    .atharMonospacedDigits()
            }
            ProgressView(value: plan.progressFraction)
                .tint(palette.activePrayerInk)
            HStack {
                Button("+1 Page") {
                    updatePlan(completedPages: min(V2KhatmahPlan.totalMushafPages, plan.completedPages + 1))
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(palette.activePrayerInk.opacity(0.14), in: Capsule())

                Spacer()

                Text("Remaining: " + DigitFormatter.format("\(plan.remainingPages) pages", useArabicIndic: useArabicIndicDigits))
                    .font(.caption.weight(.semibold))
                    .atharMonospacedDigits()
            }
        }
        .foregroundStyle(palette.activePrayerInk)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.activePrayerHero, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var targetDaysCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Target Duration")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.primaryInk)
            HStack(spacing: 8) {
                ForEach([15, 30, 60, 90], id: \.self) { days in
                    Button(DigitFormatter.format("\(days)d", useArabicIndic: useArabicIndicDigits)) {
                        updatePlan(targetDays: days)
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(plan.targetDays == days ? palette.emeraldAccent.opacity(0.2) : palette.canvas, in: Capsule())
                    .foregroundStyle(plan.targetDays == days ? palette.emeraldAccent : palette.primaryInk)
                }
            }
            Stepper(
                "Custom: " + DigitFormatter.format("\(plan.targetDays) days", useArabicIndic: useArabicIndicDigits),
                value: Binding(
                    get: { plan.targetDays },
                    set: { updatePlan(targetDays: $0) }
                ),
                in: 1...365
            )
            .foregroundStyle(palette.primaryInk)
        }
        .padding(16)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private var paceBreakdownCard: some View {
        HStack(spacing: 12) {
            paceBox(
                title: "Daily Pages",
                value: DigitFormatter.format(String(format: "%.1f", plan.dailyPagesExact), useArabicIndic: useArabicIndicDigits)
            )
            paceBox(
                title: "Per Prayer (5x)",
                value: DigitFormatter.format(String(format: "%.1f", plan.pagesPerPrayerExact), useArabicIndic: useArabicIndicDigits)
            )
        }
    }

    private func paceBox(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title2.weight(.bold))
                .atharMonospacedDigits()
                .foregroundStyle(palette.goldAccent)
            Text(title)
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }

    private func updatePlan(targetDays: Int? = nil, completedPages: Int? = nil) {
        let updated = V2KhatmahPlan(
            targetDays: targetDays ?? plan.targetDays,
            completedPages: completedPages ?? plan.completedPages
        )
        plan = updated
        V2KhatmahStorage.save(updated, defaults: defaults, core: core)
        onProgressSynced?()
    }
}

// MARK: - 3. `.sadaqa` v1 Transactional Backup Manager View

public struct V2BackupManagerView: View {
    private let core: any CoreAPI
    private let defaults: UserDefaults
    private let palette: AtharTheme.Palette
    private let onRestored: (() -> Void)?

    @State private var exportedJSON: String = ""
    @State private var importJSON: String = ""
    @State private var statusMessage: String = "Data-only .sadaqa v1 backup with SHA-256 verification and transactional rollback."
    @State private var isError: Bool = false

    public init(
        core: any CoreAPI,
        defaults: UserDefaults = .standard,
        palette: AtharTheme.Palette,
        onRestored: (() -> Void)? = nil
    ) {
        self.core = core
        self.defaults = defaults
        self.palette = palette
        self.onRestored = onRestored
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(statusMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isError ? .red : palette.emeraldAccent)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button("Export .sadaqa v1 Snapshot") {
                    do {
                        let data = try V2SadaqaBackupService.exportBackup(core: core, defaults: defaults)
                        exportedJSON = String(data: data, encoding: .utf8) ?? ""
                        importJSON = exportedJSON
                        isError = false
                        statusMessage = "Exported valid .sadaqa v1 backup (\(data.count) bytes)."
                    } catch {
                        isError = true
                        statusMessage = "Export failed: \(error)"
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.emeraldAccent)

                if !exportedJSON.isEmpty {
                    Text(exportedJSON)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(palette.secondaryInk)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Text("Restore from .sadaqa v1 JSON")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)

                TextEditor(text: $importJSON)
                    .font(.system(.caption2, design: .monospaced))
                    .frame(height: 140)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(palette.primaryInk)

                Button("Validate & Transactional Restore") {
                    guard let data = importJSON.data(using: .utf8) else { return }
                    do {
                        let env = try V2SadaqaBackupService.restore(data: data, core: core, defaults: defaults)
                        isError = false
                        statusMessage = "Restored schema v\(env.schemaVersion) (\(env.payload.bookmarks.count) bookmarks)."
                        onRestored?()
                    } catch {
                        isError = true
                        statusMessage = "Rejected & rolled back: \(error)"
                    }
                }
                .buttonStyle(.bordered)
                .tint(palette.goldAccent)
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
        .navigationTitle("Backup • النسخ الاحتياطي")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 4. Sources & Licenses Attribution View

public struct V2SourcesAndLicensesView: View {
    private let palette: AtharTheme.Palette

    private let entries: [(title: String, detail: String)] = [
        ("KFGQPC / QUL QPC1 Mushaf", "604-page 15-line Madinah Mushaf glyph corpus and Unicode Uthmani script."),
        ("Tafsir Al-Muyassar (AR)", "Concise Arabic Quran exegesis bundled offline for zero-network study."),
        ("Tanzil English Translation", "Offline English Quran translation bundled in read-only content.db."),
        ("Hisnul Muslim", "Authentic Fortress of the Muslim supplications organized into 7 canonical groups."),
        ("Open-Source Libraries", "GRDB.swift (MIT), Adhan-Swift (MIT), UniFFI (MPL-2.0), Rusqlite (MIT).")
    ]

    public init(palette: AtharTheme.Palette) {
        self.palette = palette
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(entries, id: \.title) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(entry.detail)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                }
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
        .navigationTitle("Sources & Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}
