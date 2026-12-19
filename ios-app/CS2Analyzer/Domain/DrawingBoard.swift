import CoreGraphics
import Foundation

/// Рисование поверх повтору (план III, `drawing-plan.md`): чистая логика без экрана.
/// Рисунок живёт только пока открыт экран раунда и на диск не пишется.

/// Цвета палитры; в `Color` переводит слой интерфейса.
enum DrawingColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, cyan, purple, white, black

    var id: String { rawValue }
}

enum DrawingTool: String, CaseIterable, Identifiable {
    case pen, line, square, circle, eraser

    var id: String { rawValue }
}

enum EraserMode: String, CaseIterable, Identifiable {
    /// Стирает только то, по чему провели.
    case partial
    /// Касание убирает штрих или фигуру целиком.
    case object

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

enum DrawingShape {
    /// Вольная линия через все точки.
    case path
    /// Фигуры заданы двумя точками: концы отрезка или противоположные углы квадрата
    /// (у круга — квадрата, в который он вписан).
    case line, square, circle
}

/// След ластика на одном элементе, в тех же долях ширины области.
struct DrawingErasure: Equatable {
    let width: CGFloat
    fileprivate(set) var points: [CGPoint]
}

/// Штрих или фигура: точки и толщина в долях ширины области привязки.
struct DrawingElement: Equatable {
    let anchor: DrawingAnchor
    let color: DrawingColor
    let opacity: Double
    let width: CGFloat
    var shape: DrawingShape = .path
    fileprivate(set) var points: [CGPoint]
    fileprivate(set) var erasures: [DrawingErasure] = []

    /// Точки и толщина на экране; `nil`, если элемент сейчас не виден.
    func resolved(in layout: DrawingLayout) -> (points: [CGPoint], width: CGFloat)? {
        guard let frame = layout.frame(for: anchor) else { return nil }
        return (points.map { Self.screen($0, in: frame) }, width * frame.width)
    }

    /// Следы ластика на экране.
    func resolvedErasures(in layout: DrawingLayout) -> [(points: [CGPoint], width: CGFloat)] {
        guard let frame = layout.frame(for: anchor) else { return [] }
        return erasures.map { ($0.points.map { Self.screen($0, in: frame) }, $0.width * frame.width) }
    }

    /// Задевает ли отрезок ластика `from`-`to` диаметром `diameter` то, что ещё видно.
    /// Уже стёртые участки не считаются.
    func isTouched(from: CGPoint, to: CGPoint, diameter: CGFloat, in layout: DrawingLayout) -> Bool {
        guard let ink = ink(in: layout) else { return false }
        let reach = diameter / 2 + ink.width / 2
        let swept = CGRect(
            x: min(from.x, to.x), y: min(from.y, to.y), width: abs(from.x - to.x), height: abs(from.y - to.y)
        ).insetBy(dx: -reach - 1, dy: -reach - 1)
        return ink.contains { DrawingGeometry.distance($0, from, to) <= diameter / 2 + 0.001 } near: { start, end in
            swept.intersects(CGRect(
                x: min(start.x, end.x), y: min(start.y, end.y),
                width: max(abs(start.x - end.x), 0.01), height: max(abs(start.y - end.y), 0.01)
            ))
        }
    }

    /// Осталось ли от элемента хоть что-нибудь видимое.
    func hasVisibleInk(in layout: DrawingLayout) -> Bool {
        ink(in: layout)?.contains { _ in true } near: { _, _ in true } ?? true
    }

    private func ink(in layout: DrawingLayout) -> DrawingInk? {
        guard let resolved = resolved(in: layout) else { return nil }
        return DrawingInk(
            outline: DrawingGeometry.outline(shape, resolved.points),
            width: resolved.width, erasures: resolvedErasures(in: layout)
        )
    }

    /// Добавить отрезок следа; продолжает последний след, если тот кончается в начале отрезка.
    fileprivate mutating func erase(from: CGPoint, to: CGPoint, diameter: CGFloat, continuing: Bool, in layout: DrawingLayout) {
        guard let frame = layout.frame(for: anchor) else { return }
        let start = Self.unit(from, in: frame), end = Self.unit(to, in: frame)
        if continuing, let last = erasures.last, last.points.last == start {
            erasures[erasures.count - 1].points.append(end)
        } else {
            erasures.append(DrawingErasure(width: diameter / frame.width, points: from == to ? [start] : [start, end]))
        }
    }

    fileprivate static func unit(_ point: CGPoint, in frame: CGRect) -> CGPoint {
        CGPoint(x: (point.x - frame.minX) / frame.width, y: (point.y - frame.minY) / frame.width)
    }

    private static func screen(_ point: CGPoint, in frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + point.x * frame.width, y: frame.minY + point.y * frame.width)
    }
}

enum DrawingGeometry {
    /// Второй угол квадрата с равными сторонами: сторона по большему смещению, в сторону пальца.
    static func squareCorner(from start: CGPoint, to point: CGPoint) -> CGPoint {
        let dx = point.x - start.x, dy = point.y - start.y
        let side = max(abs(dx), abs(dy))
        return CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
    }

    static func rect(_ points: [CGPoint]) -> CGRect {
        guard let a = points.first, let b = points.last else { return .zero }
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// Осевая линия элемента как ломаная (для ластика).
    static func outline(_ shape: DrawingShape, _ points: [CGPoint]) -> [CGPoint] {
        guard points.count > 1 else { return points }
        let r = rect(points)
        switch shape {
        case .path, .line:
            return points
        case .square:
            return [
                CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY),
                CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY),
            ]
        case .circle:
            return (0...64).map { step in
                let angle = Double(step) / 64 * 2 * .pi
                return CGPoint(x: r.midX + r.width / 2 * cos(angle), y: r.midY + r.height / 2 * sin(angle))
            }
        }
    }

    /// Расстояние от точки до отрезка.
    static func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        let t = lengthSquared == 0 ? 0 : max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared))
        return hypot(p.x - a.x - t * dx, p.y - a.y - t * dy)
    }
}

/// Закрашенная площадь элемента на экране за вычетом стёртого, перебирается точками с шагом до 2.
private struct DrawingInk {
    static let step: CGFloat = 2

    let outline: [CGPoint]
    let width: CGFloat
    let erasures: [(points: [CGPoint], width: CGFloat)]

    /// Есть ли видимая точка, для которой верно `test`; отрезки, где `near` ложно, пропускаются.
    func contains(_ test: (CGPoint) -> Bool, near: (CGPoint, CGPoint) -> Bool) -> Bool {
        guard let first = outline.first else { return false }
        let segments = outline.count == 1 ? [(first, first)] : Array(zip(outline, outline.dropFirst()))
        for (a, b) in segments where near(a, b) {
            let length = hypot(b.x - a.x, b.y - a.y)
            // Вдоль отрезка с запасом на полукруглые концы, поперёк — на всю толщину.
            let direction = length == 0 ? CGPoint(x: 1, y: 0) : CGPoint(x: (b.x - a.x) / length, y: (b.y - a.y) / length)
            for along in Self.samples(from: -width / 2, to: length + width / 2) {
                for across in Self.samples(from: -width / 2, to: width / 2) {
                    let point = CGPoint(
                        x: a.x + direction.x * along - direction.y * across,
                        y: a.y + direction.y * along + direction.x * across
                    )
                    guard test(point), DrawingGeometry.distance(point, a, b) <= width / 2 + 0.001,
                          !isErased(point) else { continue }
                    return true
                }
            }
        }
        return false
    }

    private func isErased(_ point: CGPoint) -> Bool {
        erasures.contains { erasure in
            let radius = erasure.width / 2 + 0.001
            guard let first = erasure.points.first else { return false }
            if erasure.points.count == 1 { return DrawingGeometry.distance(point, first, first) <= radius }
            return zip(erasure.points, erasure.points.dropFirst())
                .contains { DrawingGeometry.distance(point, $0, $1) <= radius }
        }
    }

    private static func samples(from: CGFloat, to: CGFloat) -> [CGFloat] {
        // Чётное число шагов: середина (осевая линия) всегда среди точек.
        let steps = max(2, 2 * Int(((to - from) / (2 * step)).rounded(.up)))
        return (0...steps).map { from + (to - from) * CGFloat($0) / CGFloat(steps) }
    }
}

@Observable
final class DrawingBoard {
    /// Точки ближе этого расстояния (в точках экрана) к предыдущей не сохраняются.
    static let minPointDistance: CGFloat = 1.5
    static let eraserWidthRange: ClosedRange<Double> = 8...80

    var tool = DrawingTool.pen
    var eraserMode = EraserMode.partial
    /// Диаметр ластика в точках экрана; от толщины линии не зависит.
    var eraserWidth: Double = 20
    var style = DrawingStyle()
    private(set) var elements: [DrawingElement] = []
    /// Незавершённый штрих (палец на экране).
    private(set) var current: DrawingElement?
    /// Ластик под пальцем, в точках экрана (для курсора).
    private(set) var eraserPosition: CGPoint?
    private var beforeErasing: [DrawingElement] = []
    /// Элементы, у которых след текущего движения ещё можно продолжить.
    private var erasing: Set<Int> = []
    /// Состояния до каждого шага, последнее — в конце.
    private var history: [[DrawingElement]] = []

    var isEmpty: Bool { elements.isEmpty }
    var isStroking: Bool { current != nil || eraserPosition != nil }
    var canUndo: Bool { !history.isEmpty && !isStroking }
    var canClear: Bool { !isEmpty && !isStroking }

    func begin(at point: CGPoint, in layout: DrawingLayout) {
        guard !isStroking, let anchor = layout.anchor(at: point),
              let frame = layout.frame(for: anchor) else { return }
        let shape: DrawingShape
        switch tool {
        case .pen: shape = .path
        case .line: shape = .line
        case .square: shape = .square
        case .circle: shape = .circle
        case .eraser:
            beforeErasing = elements
            erasing = []
            eraserPosition = point
            erase(from: point, to: point, in: layout)
            return
        }
        current = DrawingElement(
            anchor: anchor, color: style.color, opacity: style.opacity,
            width: CGFloat(style.width) / frame.width, shape: shape,
            points: [DrawingElement.unit(point, in: frame)]
        )
    }

    func move(to point: CGPoint, in layout: DrawingLayout) {
        if let last = eraserPosition {
            guard hypot(point.x - last.x, point.y - last.y) >= Self.minPointDistance else { return }
            eraserPosition = point
            erase(from: last, to: point, in: layout)
            return
        }
        guard let stroke = current, let first = stroke.points.first, let last = stroke.points.last,
              let frame = layout.frame(for: stroke.anchor) else { return }
        let next = DrawingElement.unit(point, in: frame)
        // Вольная линия копит точки, фигура тянется от первой точки к пальцу.
        let origin = stroke.shape == .path ? last : first
        let isFar = hypot(next.x - origin.x, next.y - origin.y) * frame.width >= Self.minPointDistance
        switch stroke.shape {
        case .path:
            if isFar { current?.points.append(next) }
        case .line:
            current?.points = isFar ? [first, next] : [first]
        case .square, .circle:
            current?.points = isFar ? [first, DrawingGeometry.squareCorner(from: first, to: next)] : [first]
        }
    }

    /// Палец поднят: штрих (в том числе точка пера от касания без движения) становится шагом.
    /// Фигура без размера и движение ластика мимо рисунка шагом не становятся.
    func end() {
        if eraserPosition != nil {
            eraserPosition = nil
            erasing = []
            if elements != beforeErasing { history.append(beforeErasing) }
            beforeErasing = []
            return
        }
        guard let current else { return }
        self.current = nil
        guard current.shape == .path || current.points.count > 1 else { return }
        commit(elements + [current])
    }

    /// Жест прерван системой: начатую линию сохраняем, одиночное касание отбрасываем.
    func interrupt() {
        if eraserPosition != nil || (current?.points.count ?? 0) > 1 {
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
        eraserPosition = nil
        beforeErasing = []
        erasing = []
        elements = []
        history = []
    }

    private func commit(_ newElements: [DrawingElement]) {
        history.append(elements)
        elements = newElements
    }

    private func erase(from: CGPoint, to: CGPoint, in layout: DrawingLayout) {
        let diameter = CGFloat(eraserWidth)
        let touched = elements.indices.filter {
            elements[$0].isTouched(from: from, to: to, diameter: diameter, in: layout)
        }
        switch eraserMode {
        case .partial:
            for index in touched {
                elements[index].erase(
                    from: from, to: to, diameter: diameter, continuing: erasing.contains(index), in: layout
                )
            }
            // Стёртое до конца убираем, чтобы пустой экран считался пустым.
            let gone = Set(touched.filter { !elements[$0].hasVisibleInk(in: layout) })
            erasing = Set(touched.filter { !gone.contains($0) }.map { index in
                index - gone.filter { $0 < index }.count
            })
            for index in gone.sorted(by: >) { elements.remove(at: index) }
        case .object:
            for index in touched.reversed() { elements.remove(at: index) }
        }
    }
}
