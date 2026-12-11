// ============================================================================
// V2MushafPageHostController.swift — Opaque UIKit Page Host Controller
// for 120fps `.scroll` (Horizontal Slide) Mushaf Paging:
// - Enforces `isOpaque = true`, `layer.isOpaque = true`, solid theme-matched
//   canvas `backgroundColor`, and root `clipsToBounds = true` across root VC
//   and UIHostingController.
// - Inner `MushafCTLineUIView` retains `clipsToBounds = false` so Page 76
//   Line 14 and all 21 Line-14/15 pages' descenders never clip.
// ============================================================================

import SwiftUI

#if canImport(UIKit)
import UIKit

final class V2MushafPageHostController: UIViewController {
    let pageNumber: Int
    let hostingController: UIHostingController<AnyView>
    private var canvasColor: UIColor

    var rootView: AnyView {
        get { hostingController.rootView }
        set { hostingController.rootView = newValue }
    }

    init(pageNumber: Int, rootView: AnyView, backgroundColor: UIColor) {
        self.pageNumber = pageNumber
        self.hostingController = UIHostingController(rootView: rootView)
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
        applyOpaqueCanvasBacking(color: canvasColor)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyOpaqueCanvasBacking(color: canvasColor)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        hostingController.view.frame = view.bounds
        applyOpaqueCanvasBacking(color: canvasColor)
    }

    func updateBackgroundColor(_ color: UIColor) { applyOpaqueCanvasBacking(color: color) }

    /// Forces 100% opaque solid canvas backing at page VC root and hosting view.
    func applyOpaqueCanvasBacking(color: UIColor) {
        canvasColor = color
        let cg = color.cgColor
        let targets: [UIView?] = [view, hostingController.view]
        for case let target? in targets {
            target.backgroundColor = color
            target.isOpaque = true
            target.layer.isOpaque = true
            target.layer.backgroundColor = cg
            target.clipsToBounds = true
        }
    }
}
#endif
