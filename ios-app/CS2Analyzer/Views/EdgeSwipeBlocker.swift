import SwiftUI
import UIKit

/// Disables the system gestures from the left edge ("back" and opening the match list) while the drawing
/// tool is open: otherwise a stroke from the edge closes the round and loses the drawing (owner's decision, plan III).
/// The navigation bar buttons work as usual. When the tool is closed or the screen is left,
/// the previous values are restored.
struct EdgeSwipeBlocker: UIViewControllerRepresentable {
    let isBlocking: Bool

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.isBlocking = isBlocking
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.isBlocking = false
    }

    final class Controller: UIViewController {
        var isBlocking = false {
            didSet { if isBlocking != oldValue { apply() } }
        }
        /// What to restore after drawing; empty if nothing is disabled now.
        private var restore: [() -> Void] = []

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply()
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            restoreGestures()
        }

        private func apply() {
            guard isBlocking else { return restoreGestures() }
            guard restore.isEmpty else { return }
            // There may be several stacks (the column's own one and the nested `NavigationStack`).
            var ancestor = parent
            while let controller = ancestor {
                if let pop = (controller as? UINavigationController)?.interactivePopGestureRecognizer {
                    disable(pop)
                }
                // Not `presentsWithGesture = false`: it also hides the match list button.
                if let split = controller as? UISplitViewController {
                    split.view.gestureRecognizers?.filter { $0 is UIPanGestureRecognizer }.forEach(disable)
                }
                ancestor = controller.parent
            }
        }

        private func disable(_ gesture: UIGestureRecognizer) {
            let wasEnabled = gesture.isEnabled
            gesture.isEnabled = false
            restore.append { [weak gesture] in gesture?.isEnabled = wasEnabled }
        }

        private func restoreGestures() {
            restore.forEach { $0() }
            restore = []
        }
    }
}
