// ============================================================================
// V2KaabaGlyph.swift — Minimal vector Kaaba glyph for the Qibla needle tip
// (Today ring + Tools compass). Obsidian cube with a warm gold Kiswah band
// (gold token: Dark #D4B56A / Light #85651E via the palette). Crisp at 12-16pt.
// ============================================================================

import SwiftUI

public enum V2KaabaGlyph {
    public struct Faces {
        public let front: Path, side: Path, top: Path, band: Path, door: Path
    }

    /// Faces in a square `rect` (front wall + right wall + lid, Kiswah band across both walls).
    public static func faces(in rect: CGRect) -> Faces {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        func poly(_ pts: [CGPoint]) -> Path {
            var path = Path(); path.addLines(pts); path.closeSubpath(); return path
        }
        var band = poly([p(0.08, 0.38), p(0.68, 0.38), p(0.68, 0.49), p(0.08, 0.49)])
        band.addPath(poly([p(0.68, 0.38), p(0.94, 0.20), p(0.94, 0.31), p(0.68, 0.49)]))
        return Faces(
            front: poly([p(0.08, 0.30), p(0.68, 0.30), p(0.68, 0.94), p(0.08, 0.94)]),
            side: poly([p(0.68, 0.30), p(0.94, 0.12), p(0.94, 0.76), p(0.68, 0.94)]),
            top: poly([p(0.08, 0.30), p(0.34, 0.12), p(0.94, 0.12), p(0.68, 0.30)]),
            band: band,
            door: poly([p(0.44, 0.62), p(0.56, 0.62), p(0.56, 0.94), p(0.44, 0.94)])
        )
    }

    /// Draws the glyph centered on `center` (e.g. the Qibla needle tip) inside a `Canvas`.
    public static func draw(in ctx: inout GraphicsContext, center: CGPoint, size: CGFloat, gold: Color) {
        let rect = CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)
        let f = faces(in: rect)
        ctx.fill(f.front, with: .color(Color(red: 0.082, green: 0.067, blue: 0.051)))
        ctx.fill(f.side, with: .color(Color(red: 0.043, green: 0.035, blue: 0.027)))
        ctx.fill(f.top, with: .color(Color(red: 0.169, green: 0.145, blue: 0.114)))
        ctx.fill(f.band, with: .color(gold))
        ctx.fill(f.door, with: .color(gold.opacity(0.85)))
        let hairline = max(0.5, size / 28)
        for outline in [f.front, f.side, f.top] {
            ctx.stroke(outline, with: .color(gold.opacity(0.45)), lineWidth: hairline)
        }
    }
}

public struct V2KaabaGlyphView: View {
    private let size: CGFloat
    private let gold: Color

    public init(size: CGFloat = 16, gold: Color) {
        self.size = size
        self.gold = gold
    }

    public var body: some View {
        Canvas { ctx, canvasSize in
            V2KaabaGlyph.draw(in: &ctx, center: CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2), size: size, gold: gold)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
