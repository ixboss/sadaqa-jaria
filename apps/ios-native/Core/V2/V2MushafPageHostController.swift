// ============================================================================
// V2MushafPageHostController.swift — Opaque UIKit Page & Backface Controllers
// for 120fps `.pageCurl` / `.scroll` Mushaf Paging:
// - Enforces `isOpaque = true`, `layer.isOpaque = true`, solid theme-matched
//   canvas `backgroundColor`, and root `clipsToBounds = true` across root VC,
//   UIHostingController, snapshot UIImageView, and matte backface VC so UIKit's
//   `.pageCurl` mesh never bleeds or overlaps underlying text across the spine.
// - Inner `MushafCTLineUIView` retains `clipsToBounds = false` so Page 76
//   Line 14 and all 21 Line-14/15 pages' descenders never clip.
// ============================================================================

import SwiftUI

#if canImport(UIKit)
import QuartzCore
import UIKit

final class V2MushafPageHostController: UIViewController {
    let pageNumber: Int
    let hostingController: UIHostingController<AnyView>
    let snapshotImageView: UIImageView
    private var canvasColor: UIColor

    var rootView: AnyView {
        get { hostingController.rootView }
        set { hostingController.rootView = newValue }
    }

    var isSnapshotActive: Bool { !snapshotImageView.isHidden }

    init(pageNumber: Int, rootView: AnyView, backgroundColor: UIColor) {
        self.pageNumber = pageNumber
        self.hostingController = UIHostingController(rootView: rootView)
        self.snapshotImageView = UIImageView()
        self.canvasColor = backgroundColor
        super.init(nibName: nil, bundle: nil)
        applyOpaqueCanvasBacking(color: backgroundColor)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(hostingController)
        hostingController.view.frame = view.bounds
        hostingController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)

        snapshotImageView.frame = view.bounds
        snapshotImageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        snapshotImageView.contentMode = .scaleToFill
        snapshotImageView.isUserInteractionEnabled = false
        snapshotImageView.isHidden = true
        view.addSubview(snapshotImageView)
        applyOpaqueCanvasBacking(color: canvasColor)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyOpaqueCanvasBacking(color: canvasColor)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        hostingController.view.frame = view.bounds
        snapshotImageView.frame = view.bounds
        applyOpaqueCanvasBacking(color: canvasColor)
    }

    func updateBackgroundColor(_ color: UIColor) { applyOpaqueCanvasBacking(color: color) }

    /// Forces 100% opaque solid canvas backing at page VC root, hosting view, and snapshot view
    /// so UIKit `.pageCurl` never composites translucent/bleeding text across the curl spine.
    func applyOpaqueCanvasBacking(color: UIColor) {
        canvasColor = color
        let cg = color.cgColor
        let targets: [UIView?] = [view, hostingController.view, snapshotImageView]
        for case let target? in targets {
            target.backgroundColor = color
            target.isOpaque = true
            target.layer.isOpaque = true
            target.layer.backgroundColor = cg
            target.clipsToBounds = true
        }
    }

    /// Swaps between flat opaque snapshot UIImageView (zero live CoreText redraw during `.pageCurl`)
    /// and live interactive CoreText hosting view when settled.
    func setSnapshotMode(_ enabled: Bool, image: UIImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if enabled, let image {
            let b = view.bounds.size
            let compatible = b.width < 120 || b.height < 200
                || (abs(image.size.width - b.width) <= 2.5 && abs(image.size.height - b.height) <= 2.5)
            if compatible {
                snapshotImageView.image = image
                snapshotImageView.isHidden = false
                hostingController.view.isHidden = true
                return
            }
        }
        hostingController.view.isHidden = false
        snapshotImageView.isHidden = true
        snapshotImageView.image = nil
    }
}

/// Matte opaque backface controller used with `isDoubleSided = true` during `.pageCurl`
/// transitions so curling sheets never bleed underlying text or flash white at night.
final class V2MushafCurlBackfaceViewController: UIViewController {
    let beforePage: Int
    let afterPage: Int
    let targetPage: Int
    private let backfaceColor: UIColor

    init(beforePage: Int, afterPage: Int, targetPage: Int? = nil, tintColor: UIColor) {
        self.beforePage = V2QPC1FontCache.clampedPage(beforePage)
        self.afterPage = V2QPC1FontCache.clampedPage(afterPage)
        self.targetPage = V2QPC1FontCache.clampedPage(targetPage ?? beforePage)
        self.backfaceColor = tintColor
        super.init(nibName: nil, bundle: nil)
        applyOpaqueBackface()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() { super.viewDidLoad(); applyOpaqueBackface() }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); applyOpaqueBackface() }

    private func applyOpaqueBackface() {
        view.backgroundColor = backfaceColor
        view.isOpaque = true
        view.layer.isOpaque = true
        view.layer.backgroundColor = backfaceColor.cgColor
        view.clipsToBounds = true
    }
}
#endif
