import CoreGraphics
import Foundation

/// Рисование поверх повтору (план III, `drawing-plan.md`): чистая логика без экрана.
/// Рисунок живёт только пока открыт экран раунда и на диск не пишется.

/// Цвета палитры; в `Color` переводит слой интерфейса.
enum DrawingColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, cyan, purple, white, black

    var id: String { rawValue }
}

struct DrawingStyle: Equatable {
    static let opacityRange: ClosedRange<Double> = 0.1...1
    static let widthRange: ClosedRange<Double> = 1...24

    var color: DrawingColor = .red
    var opacity: Double = 1
    /// Толщина в точках экрана на момент рисования.
    var width: Double = 4
}

/// Область экрана, к которой привязан рисунок.
enum DrawingRegion: Hashable {
    case radar, ctPanel, tPanel
}

/// Привязка элемента: область, где он начат. Карточки в широкой и узкой раскладке стоят
/// по-разному, поэтому рисунок на них действителен только в своей раскладке; радар один и тот же.
struct DrawingAnchor: Equatable {
    let region: DrawingRegion
    let isWide: Bool
}

/// Рамки областей на экране сейчас. Координаты элементов хранятся в долях ширины области,
/// поэтому рисунок на карте остаётся на месте при повороте и открытии легенды.
struct DrawingLayout: Equatable {
    var isWide: Bool
    var frames: [DrawingRegion: CGRect]
    /// Полоса управления: на ней не рисуем, она остаётся рабочей.
    var controls: CGRect?

    /// Где начат штрих: панель под пальцем, иначе радар (в том числе промежутки вокруг него).
    /// `nil`, если рисовать здесь нельзя.
    func anchor(at point: CGPoint) -> DrawingAnchor? {
        if let controls, controls.contains(point) { return nil }
        let panel = [DrawingRegion.ctPanel, .tPanel].first { frames[$0]?.contains(point) == true }
        let anchor = DrawingAnchor(region: panel ?? .radar, isWide: isWide)
        return frame(for: anchor) == nil ? nil : anchor
    }

    /// Рамка области; `nil`, если она скрыта или рисунок сделан в другой раскладке.
    func frame(for anchor: DrawingAnchor) -> CGRect? {
        guard anchor.region == .radar || anchor.isWide == isWide,
              let frame = frames[anchor.region], frame.width > 0 else { return nil }
        return frame
    }
}

/// Один штрих: точки и толщина в долях ширины области привязки.
struct DrawingElement: Equatable {
    let anchor: DrawingAnchor
    let color: DrawingColor
    let opacity: Double
    let width: CGFloat
    fileprivate(set) var points: [CGPoint]

    /// Точки и толщина на экране; `nil`, если элемент сейчас не виден.
    func resolved(in layout: DrawingLayout) -> (points: [CGPoint], width: CGFloat)? {
        guard let frame = layout.frame(for: anchor) else { return nil }
        let screenPoints = points.map {
            CGPoint(x: frame.minX + $0.x * frame.width, y: frame.minY + $0.y * frame.width)
        }
        return (screenPoints, width * frame.width)
    }
}

@Observable
final class DrawingBoard {
    /// Точки ближе этого расстояния (в точках экрана) к предыдущей не сохраняются.
    static let minPointDistance: CGFloat = 1.5

    var style = DrawingStyle()
    private(set) var elements: [DrawingElement] = []
    /// Незавершённый штрих (палец на экране).
    private(set) var current: DrawingElement?
    /// Состояния до каждого шага, последнее — в конце.
    private var history: [[DrawingElement]] = []

    var isEmpty: Bool { elements.isEmpty }
    var isStroking: Bool { current != nil }
    var canUndo: Bool { !history.isEmpty && !isStroking }
    var canClear: Bool { !isEmpty && !isStroking }

    func begin(at point: CGPoint, in layout: DrawingLayout) {
        guard current == nil, let anchor = layout.anchor(at: point),
              let frame = layout.frame(for: anchor) else { return }
        current = DrawingElement(
            anchor: anchor, color: style.color, opacity: style.opacity,
            width: CGFloat(style.width) / frame.width, points: [Self.unit(point, in: frame)]
        )
    }

    func move(to point: CGPoint, in layout: DrawingLayout) {
        guard let anchor = current?.anchor, let last = current?.points.last,
              let frame = layout.frame(for: anchor) else { return }
        let next = Self.unit(point, in: frame)
        guard hypot(next.x - last.x, next.y - last.y) * frame.width >= Self.minPointDistance else { return }
        current?.points.append(next)
    }

    /// Палец поднят: штрих (в том числе точка от касания без движения) становится шагом.
    func end() {
        guard let current else { return }
        self.current = nil
        commit(elements + [current])
    }

    /// Жест прерван системой: начатую линию сохраняем, одиночное касание отбрасываем.
    func interrupt() {
        if let current, current.points.count > 1 {
            end()
        } else {
            current = nil
        }
    }

    /// Убрать всё; это один шаг, его можно отменить.
    func clear() {
        guard canClear else { return }
        commit([])
    }

    func undo() {
        guard canUndo, let previous = history.popLast() else { return }
        elements = previous
    }

    /// Уход с экрана раунда: ни рисунка, ни шагов.
    func reset() {
        current = nil
        elements = []
        history = []
    }

    private func commit(_ newElements: [DrawingElement]) {
        history.append(elements)
        elements = newElements
    }

    private static func unit(_ point: CGPoint, in frame: CGRect) -> CGPoint {
        CGPoint(x: (point.x - frame.minX) / frame.width, y: (point.y - frame.minY) / frame.width)
    }
}
