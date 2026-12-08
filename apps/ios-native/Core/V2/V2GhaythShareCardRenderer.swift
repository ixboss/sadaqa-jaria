// ============================================================================
// V2GhaythShareCardRenderer.swift — Wave 2.7A Unified 1-Tap Branded PNG Share
// Card Renderer (1080x1350 portrait 4:5):
// - Deep Forest Emerald (#0C1813 -> #13241C) subtle vignette
// - Fine double warm-gold (#D4B56A) ornamental frame + corner diamonds
// - Top category label, crisp auto-fitted centered Arabic text, gold divider,
//   source/Surah citation, and bottom "غَيْث · Ghayth" emblem lockup
// - Reusable 1-tap V2GhaythShareButton presenting native iOS Share Sheet
// ============================================================================

import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

public struct V2GhaythShareCardContent: Equatable, Sendable {
    public let categoryLabel: String
    public let arabicText: String
    public let secondaryText: String?
    public let sourceCitation: String
    public let isQuranic: Bool

    nonisolated public init(categoryLabel: String, arabicText: String, secondaryText: String? = nil, sourceCitation: String, isQuranic: Bool = false) {
        self.categoryLabel = categoryLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        self.arabicText = V2AyahShareCardPayload.stripPUACodepoints(arabicText).trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSecondary = secondaryText.map { V2AyahShareCardPayload.stripPUACodepoints($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        self.secondaryText = (cleanSecondary?.isEmpty == false) ? cleanSecondary : nil
        self.sourceCitation = sourceCitation.trimmingCharacters(in: .whitespacesAndNewlines)
        self.isQuranic = isQuranic
    }

    nonisolated public static func ayah(_ payload: V2AyahShareCardPayload, categoryLabel: String = "القرآن الكريم") -> V2GhaythShareCardContent {
        V2GhaythShareCardContent(
            categoryLabel: categoryLabel, arabicText: payload.arabicTextUnicode, secondaryText: payload.translationEn,
            sourceCitation: payload.attributionAr.isEmpty ? payload.attributionEn : payload.attributionAr, isQuranic: true
        )
    }

    nonisolated public static func thikr(_ item: V2AthkarItem, categoryLabel: String? = nil) -> V2GhaythShareCardContent {
        let isQuranic = V2AthkarQuranFormatter.containsQuranicBlock(item.textAr)
        let body = isQuranic ? V2AthkarQuranFormatter.formattedPlainText(item.textAr) : item.textAr
        let category = categoryLabel?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? (item.titleAr.isEmpty ? "أذكار" : item.titleAr)
        return V2GhaythShareCardContent(
            categoryLabel: category, arabicText: body, secondaryText: nil,
            sourceCitation: item.sourceAr.isEmpty ? item.sourceEn : item.sourceAr, isQuranic: isQuranic
        )
    }

    nonisolated public static func inspiration(_ item: V2DailyInspirationItem, categoryLabel: String, includeEnglish: Bool = false) -> V2GhaythShareCardContent {
        V2GhaythShareCardContent(
            categoryLabel: categoryLabel, arabicText: item.textAr,
            secondaryText: includeEnglish ? item.textEn : nil, sourceCitation: item.source, isQuranic: item.tab == .ayah
        )
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? { isEmpty ? nil : self }
}

public struct V2GhaythShareCardView: View {
    public let content: V2GhaythShareCardContent

    private let outerEmerald = AtharTheme.color(hex: "#0C1813")
    private let innerEmerald = AtharTheme.color(hex: "#13241C")
    private let warmGold = AtharTheme.color(hex: "#D4B56A")
    private let primaryInk = AtharTheme.color(hex: "#F2EFE9")
    private let secondaryInk = AtharTheme.color(hex: "#C5D1CA")

    public init(content: V2GhaythShareCardContent) { self.content = content }

    public var body: some View {
        let fontSize = V2GhaythShareCardRenderer.fittedArabicFontSize(for: content.arabicText, hasSecondaryText: content.secondaryText != nil)

        ZStack {
            LinearGradient(colors: [outerEmerald, innerEmerald, outerEmerald], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [innerEmerald.opacity(0.92), outerEmerald.opacity(0.95)], center: .center, startRadius: 80, endRadius: 760)
            ornamentalFrame

            VStack(spacing: 0) {
                topCategoryHeader.padding(.top, 112)
                Spacer(minLength: 32)
                VStack(spacing: 28) {
                    Text(content.arabicText)
                        .font(content.isQuranic ? .system(size: fontSize, weight: .medium, design: .serif) : .system(size: fontSize, weight: .semibold))
                        .foregroundStyle(primaryInk)
                        .multilineTextAlignment(.center)
                        .lineSpacing(fontSize * 0.42)
                        .minimumScaleFactor(0.62)
                        .environment(\.layoutDirection, .rightToLeft)
                        .frame(maxWidth: .infinity)
                    if let secondary = content.secondaryText, !secondary.isEmpty {
                        Text(secondary)
                            .font(.system(size: 25, weight: .regular))
                            .foregroundStyle(secondaryInk)
                            .multilineTextAlignment(.center)
                            .lineSpacing(8)
                            .lineLimit(4)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 116)
                Spacer(minLength: 32)
                VStack(spacing: 20) {
                    goldOrnamentalDivider
                    if !content.sourceCitation.isEmpty {
                        Text(content.sourceCitation)
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(warmGold)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .environment(\.layoutDirection, .rightToLeft)
                            .padding(.horizontal, 120)
                    }
                }
                Spacer(minLength: 36)
                bottomBrandLockup.padding(.bottom, 96)
            }
        }
        .frame(width: V2GhaythShareCardRenderer.cardSize.width, height: V2GhaythShareCardRenderer.cardSize.height)
        .clipped()
    }

    private var ornamentalFrame: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 36, style: .continuous).strokeBorder(warmGold.opacity(0.52), lineWidth: 2).padding(44)
            RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(warmGold.opacity(0.26), lineWidth: 1).padding(58)
            VStack {
                HStack { cornerDiamond; Spacer(); cornerDiamond }
                Spacer()
                HStack { cornerDiamond; Spacer(); cornerDiamond }
            }
            .padding(74)
        }
    }

    private var cornerDiamond: some View {
        Rectangle().fill(warmGold.opacity(0.65)).frame(width: 9, height: 9).rotationEffect(.degrees(45))
    }

    private var topCategoryHeader: some View {
        HStack(spacing: 18) {
            Rectangle().fill(warmGold.opacity(0.5)).frame(width: 44, height: 1.5)
            Text(content.categoryLabel.isEmpty ? "غَيْث" : content.categoryLabel)
                .font(.system(size: 28, weight: .semibold)).foregroundStyle(warmGold).lineLimit(1)
            Rectangle().fill(warmGold.opacity(0.5)).frame(width: 44, height: 1.5)
        }
    }

    private var goldOrnamentalDivider: some View {
        HStack(spacing: 16) {
            Rectangle().fill(warmGold.opacity(0.45)).frame(width: 84, height: 1.5)
            Rectangle().fill(warmGold.opacity(0.85)).frame(width: 8, height: 8).rotationEffect(.degrees(45))
            Rectangle().fill(warmGold.opacity(0.45)).frame(width: 84, height: 1.5)
        }
    }

    private var bottomBrandLockup: some View {
        HStack(spacing: 14) {
            V2GhaythEmblemView(isDark: true).frame(width: 42, height: 42)
            Text("غَيْث").font(.system(size: 30, weight: .bold)).foregroundStyle(primaryInk)
            Text("·").font(.system(size: 30, weight: .bold)).foregroundStyle(warmGold)
            Text("Ghayth").font(.system(size: 26, weight: .semibold)).foregroundStyle(warmGold)
        }
    }
}

@MainActor
public enum V2GhaythShareCardRenderer {
    nonisolated public static let cardSize = CGSize(width: 1080, height: 1350)

    nonisolated public static func fittedArabicFontSize(for text: String, hasSecondaryText: Bool) -> CGFloat {
        let base: CGFloat
        switch text.count {
        case ...55: base = 60
        case ...110: base = 52
        case ...185: base = 44
        case ...290: base = 38
        case ...440: base = 32
        default: base = 27
        }
        return hasSecondaryText ? max(25, base - 4) : base
    }

    #if canImport(UIKit)
    public static func renderUIImage(content: V2GhaythShareCardContent) -> UIImage? {
        let card = V2GhaythShareCardView(content: content).frame(width: cardSize.width, height: cardSize.height)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 1.0
        renderer.proposedSize = ProposedViewSize(cardSize)
        return renderer.uiImage
    }

    public static func renderPNGData(content: V2GhaythShareCardContent) -> Data? {
        renderUIImage(content: content)?.pngData()
    }
    #endif
}

#if canImport(UIKit)
private struct V2RenderedShareImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

private struct V2ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif

/// Unified 1-tap Share button: lazily renders the 1080x1350 Ghayth PNG card and
/// opens the native iOS Share Sheet directly (zero intermediate picker sheet).
public struct V2GhaythShareButton<Label: View>: View {
    private let makeContent: () -> V2GhaythShareCardContent
    private let onBeforeShare: (() -> Void)?
    private let label: () -> Label
    #if canImport(UIKit)
    @State private var renderedShareImage: V2RenderedShareImage?
    #endif

    public init(content: @escaping () -> V2GhaythShareCardContent, onBeforeShare: (() -> Void)? = nil, @ViewBuilder label: @escaping () -> Label) {
        self.makeContent = content
        self.onBeforeShare = onBeforeShare
        self.label = label
    }

    public var body: some View {
        Button {
            onBeforeShare?()
            #if canImport(UIKit)
            if let img = V2GhaythShareCardRenderer.renderUIImage(content: makeContent()) {
                renderedShareImage = V2RenderedShareImage(image: img)
            }
            #endif
        } label: { label() }
        .buttonStyle(.plain)
        #if canImport(UIKit)
        .sheet(item: $renderedShareImage) { item in
            V2ActivityShareSheet(items: [item.image]).presentationDetents([.medium, .large])
        }
        #endif
    }
}
