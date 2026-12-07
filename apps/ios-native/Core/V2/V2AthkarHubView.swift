// ============================================================================
// V2AthkarHubView.swift — Phase 1 Slice 1.8a Athkar Hub.
// Displays time-of-day hero cards (Morning/Evening/Sleep/After-Prayer),
// Ruqyah entry, Haptic Tasbih launcher, and the 7 canonical Hisnul Muslim
// category cards strictly in AtharTheme tokens.
// ============================================================================

import SwiftUI

public struct V2AthkarHubView: View {
    @ObservedObject private var viewModel: V2AthkarViewModel
    @ObservedObject private var tasbihStore: V2TasbihStore
    private let palette: AtharTheme.Palette
    private let useArabicIndicDigits: Bool

    @State private var showTasbihSheet: Bool = false

    public init(
        viewModel: V2AthkarViewModel,
        tasbihStore: V2TasbihStore,
        palette: AtharTheme.Palette,
        useArabicIndicDigits: Bool
    ) {
        self.viewModel = viewModel
        self.tasbihStore = tasbihStore
        self.palette = palette
        self.useArabicIndicDigits = useArabicIndicDigits
    }

    private var recommendedKind: V2AthkarCollectionKind {
        viewModel.recommendedCollection()
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                dailyHeroSection
                tasbihAndRuqyahSection
                hisnulMuslimSection
            }
            .padding(16)
        }
        .background(palette.canvas.ignoresSafeArea())
        .sheet(item: $viewModel.activeSession) { _ in
            NavigationStack {
                V2AthkarReaderView(
                    viewModel: viewModel,
                    palette: palette,
                    useArabicIndicDigits: useArabicIndicDigits
                )
            }
        }
        .sheet(isPresented: $showTasbihSheet) {
            NavigationStack {
                V2HapticTasbihView(
                    store: tasbihStore,
                    palette: palette,
                    useArabicIndicDigits: useArabicIndicDigits
                )
            }
        }
    }

    // MARK: - Daily Hero Cards (Morning / Evening / Sleep / After-Prayer)

    private var dailyHeroSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Daily Athkar")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(recommendedKind.titleAr)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.goldAccent)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(V2AthkarCollectionKind.dailyHeroCollections) { kind in
                    dailyHeroCard(for: kind)
                }
            }
        }
    }

    private func dailyHeroCard(for kind: V2AthkarCollectionKind) -> some View {
        let isHighlighted = kind == recommendedKind
        let progress = viewModel.collectionProgress(for: kind)
        let isDone = viewModel.isCollectionCompletedToday(kind.rawValue)
        let itemCount = viewModel.items(for: kind).count

        return Button {
            viewModel.startCollection(kind)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: kind.systemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isHighlighted ? palette.activePrayerInk : palette.goldAccent)
                    Spacer()
                    if isDone {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(isHighlighted ? palette.activePrayerInk : palette.emeraldAccent)
                    } else if isHighlighted {
                        Text("Now")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(palette.activePrayerInk.opacity(0.14), in: Capsule())
                            .foregroundStyle(palette.activePrayerInk)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(kind.titleAr)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(isHighlighted ? palette.activePrayerInk : palette.primaryInk)
                        .lineLimit(1)
                    Text(kind.titleEn)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isHighlighted ? palette.activePrayerInk.opacity(0.82) : palette.secondaryInk)
                }

                HStack {
                    Text(viewModel.formattedNumber(itemCount, useArabicIndic: useArabicIndicDigits) + " dhikr")
                        .font(.caption2.weight(.medium))
                        .atharMonospacedDigits()
                        .foregroundStyle(isHighlighted ? palette.activePrayerInk.opacity(0.75) : palette.secondaryInk)
                    Spacer()
                    Text(viewModel.formattedNumber(Int((progress * 100).rounded()), useArabicIndic: useArabicIndicDigits) + "%")
                        .font(.caption2.weight(.bold))
                        .atharMonospacedDigits()
                        .foregroundStyle(isHighlighted ? palette.activePrayerInk : palette.emeraldAccent)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isHighlighted ? palette.activePrayerHero : palette.surface,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isHighlighted ? palette.activePrayerHero : palette.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Haptic Tasbih Launcher & Ruqyah Entry

    private var tasbihAndRuqyahSection: some View {
        VStack(spacing: 12) {
            Button {
                showTasbihSheet = true
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(palette.emeraldAccent.opacity(0.16))
                            .frame(width: 44, height: 44)
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(palette.emeraldAccent)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Haptic Tasbih • التسبيح")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text("\(tasbihStore.activePhraseEn) • Today: \(tasbihStore.formatted(tasbihStore.todayTotal, useArabicIndic: useArabicIndicDigits))")
                            .font(.caption)
                            .atharMonospacedDigits()
                            .foregroundStyle(palette.secondaryInk)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            Button {
                viewModel.startCollection(.ruqyah)
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(palette.goldAccent.opacity(0.16))
                            .frame(width: 44, height: 44)
                        Image(systemName: V2AthkarCollectionKind.ruqyah.systemImage)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(palette.goldAccent)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("الرقية الشرعية • Ruqyah")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.primaryInk)
                        Text(V2AthkarCollectionKind.ruqyah.subtitleEn)
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.goldAccent)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Hisnul Muslim (Strictly 7 Canonical Grouped Categories)

    private var hisnulMuslimSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Hisnul Muslim • حصن المسلم")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                Text(viewModel.formattedNumber(viewModel.hisnulGroups.count, useArabicIndic: useArabicIndicDigits) + " groups")
                    .font(.caption.weight(.semibold))
                    .atharMonospacedDigits()
                    .foregroundStyle(palette.goldAccent)
            }

            VStack(spacing: 10) {
                ForEach(viewModel.hisnulGroups) { group in
                    hisnulGroupRow(group)
                }
            }
        }
    }

    private func hisnulGroupRow(_ group: V2HisnulGroup) -> some View {
        let isDone = viewModel.isCollectionCompletedToday("hisn.\(group.groupId.rawValue)")

        return Button {
            viewModel.startHisnulGroup(group)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: group.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.goldAccent)
                    .frame(width: 34, height: 34)
                    .background(palette.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(group.nameAr)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Text(group.nameEn)
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                Spacer()

                Text(viewModel.formattedNumber(group.items.count, useArabicIndic: useArabicIndicDigits))
                    .font(.caption.weight(.bold))
                    .atharMonospacedDigits()
                    .foregroundStyle(isDone ? palette.emeraldAccent : palette.secondaryInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(palette.canvas, in: Capsule())

                Image(systemName: isDone ? "checkmark.circle.fill" : "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isDone ? palette.emeraldAccent : palette.secondaryInk)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
