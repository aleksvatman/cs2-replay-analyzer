import SwiftUI
import UIKit

/// Отключает системные жесты от левого края («назад» и выезд списка матчей), пока открыт инструмент
/// рисования: иначе штрих от края закрывает раунд и стирает рисунок (решение владельца, план III).
/// Кнопки навигационной панели работают как обычно. При закрытии инструмента и уходе с экрана
/// возвращаются прежние значения.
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
        /// Что вернуть после рисования; пусто, если сейчас ничего не отключено.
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
            // Стеков может быть несколько (свой у колонки и вложенный `NavigationStack`).
            var ancestor = parent
            while let controller = ancestor {
                if let pop = (controller as? UINavigationController)?.interactivePopGestureRecognizer {
                    disable(pop)
                }
                // Не `presentsWithGesture = false`: оно прячет и кнопку списка матчей.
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
