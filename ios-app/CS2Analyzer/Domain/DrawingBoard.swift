import CoreGraphics
import Foundation

/// Drawing over the replay (plan III, `docs/archive/drawing-plan.md`): pure logic without a screen.
/// The drawing lives only while the round screen is open and is not written to disk.

/// Palette colours; the interface layer turns them into `Color`.
enum DrawingColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, cyan, purple, white, black

    var id: String { rawValue }
}

enum DrawingTool: String, CaseIterable, Identifiable {
    case pen, line, square, circle, eraser

    var id: String { rawValue }
}

enum EraserMode: String, CaseIterable, Identifiable {
    /// Erases only what the finger went over.
    case partial
    /// A touch removes the whole stroke or shape.
    case object

    var id: String { rawValue }
}

struct DrawingStyle: Equatable {
    static let opacityRange: ClosedRange<Double> = 0.1...1
    static let widthRange: ClosedRange<Double> = 1...24

    var color: DrawingColor = .red
    var opacity: Double = 1
    /// Width in screen points at the moment of drawing.
    var width: Double = 4
}

/// Screen region the drawing is attached to.
enum DrawingRegion: Hashable {
    case radar, ctPanel, tPanel
}

/// Anchor of an element: the region where it was started. The cards stand differently in the wide and
/// narrow layouts, so a drawing on them is valid only in its own layout; the radar is the same in both.
struct DrawingAnchor: Equatable {
    let region: DrawingRegion
    let isWide: Bool
}

/// Frames of the regions on the screen now. Element coordinates are stored as fractions of the region
/// width, so a drawing on the map stays in place when the screen rotates or the legend opens.
struct DrawingLayout: Equatable {
    var isWide: Bool
    var frames: [DrawingRegion: CGRect]
    /// Controls strip: no drawing over it, it keeps working.
    var controls: CGRect?

    /// Where a stroke starts: the panel under the finger, otherwise the radar (including the gaps around it).
    /// `nil` if drawing is not allowed here.
    func anchor(at point: CGPoint) -> DrawingAnchor? {
        if let controls, controls.contains(point) { return nil }
        let panel = [DrawingRegion.ctPanel, .tPanel].first { frames[$0]?.contains(point) == true }
        let anchor = DrawingAnchor(region: panel ?? .radar, isWide: isWide)
        return frame(for: anchor) == nil ? nil : anchor
    }

    /// Frame of the region; `nil` if it is hidden or the drawing was made in the other layout.
    func frame(for anchor: DrawingAnchor) -> CGRect? {
        guard anchor.region == .radar || anchor.isWide == isWide,
              let frame = frames[anchor.region], frame.width > 0 else { return nil }
        return frame
    }
}

enum DrawingShape {
    /// A free line through all the points.
    case path
    /// Shapes are given by two points: the ends of a line or the opposite corners of a square
    /// (for a circle, of the square around it).
    case line, square, circle
}

/// Trace of the eraser on one element, in the same fractions of the region width.
struct DrawingErasure: Equatable {
    let width: CGFloat
    fileprivate(set) var points: [CGPoint]
}

/// A stroke or a shape: points and width as fractions of the anchor region width.
struct DrawingElement: Equatable {
    let anchor: DrawingAnchor
    let color: DrawingColor
    let opacity: Double
    let width: CGFloat
    var shape: DrawingShape = .path
    fileprivate(set) var points: [CGPoint]
    fileprivate(set) var erasures: [DrawingErasure] = []

    /// Points and width on the screen; `nil` if the element is not visible now.
    func resolved(in layout: DrawingLayout) -> (points: [CGPoint], width: CGFloat)? {
        guard let frame = layout.frame(for: anchor) else { return nil }
        return (points.map { Self.screen($0, in: frame) }, width * frame.width)
    }

    /// Eraser traces on the screen.
    func resolvedErasures(in layout: DrawingLayout) -> [(points: [CGPoint], width: CGFloat)] {
        guard let frame = layout.frame(for: anchor) else { return [] }
        return erasures.map { ($0.points.map { Self.screen($0, in: frame) }, $0.width * frame.width) }
    }

    /// Whether the eraser segment `from`-`to` of diameter `diameter` touches anything still visible.
    /// Parts already erased do not count.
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

    /// Whether anything visible is left of the element.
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

    /// Add a trace segment; continues the last trace if it ends where the segment starts.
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
    /// Second corner of a square with equal sides: the side is the larger offset, towards the finger.
    static func squareCorner(from start: CGPoint, to point: CGPoint) -> CGPoint {
        let dx = point.x - start.x, dy = point.y - start.y
        let side = max(abs(dx), abs(dy))
        return CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
    }

    static func rect(_ points: [CGPoint]) -> CGRect {
        guard let a = points.first, let b = points.last else { return .zero }
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// Axis line of the element as a polyline (for the eraser).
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

    /// Distance from a point to a segment.
    static func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        let t = lengthSquared == 0 ? 0 : max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared))
        return hypot(p.x - a.x - t * dx, p.y - a.y - t * dy)
    }
}

/// The painted area of the element on the screen minus what is erased, sampled with a step of up to 2 points.
private struct DrawingInk {
    static let step: CGFloat = 2

    let outline: [CGPoint]
    let width: CGFloat
    let erasures: [(points: [CGPoint], width: CGFloat)]

    /// Whether there is a visible point where `test` is true; segments where `near` is false are skipped.
    func contains(_ test: (CGPoint) -> Bool, near: (CGPoint, CGPoint) -> Bool) -> Bool {
        guard let first = outline.first else { return false }
        let segments = outline.count == 1 ? [(first, first)] : Array(zip(outline, outline.dropFirst()))
        for (a, b) in segments where near(a, b) {
            let length = hypot(b.x - a.x, b.y - a.y)
            // Along the segment with a margin for the round caps, across it for the whole width.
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
        // An even number of steps: the middle (the axis line) is always among the points.
        let steps = max(2, 2 * Int(((to - from) / (2 * step)).rounded(.up)))
        return (0...steps).map { from + (to - from) * CGFloat($0) / CGFloat(steps) }
    }
}

@Observable
final class DrawingBoard {
    /// Points closer than this (in screen points) to the previous one are not stored.
    static let minPointDistance: CGFloat = 1.5
    static let eraserWidthRange: ClosedRange<Double> = 8...80

    var tool = DrawingTool.pen
    var eraserMode = EraserMode.partial
    /// Eraser diameter in screen points; does not depend on the line width.
    var eraserWidth: Double = 20
    var style = DrawingStyle()
    private(set) var elements: [DrawingElement] = []
    /// Unfinished stroke (the finger is on the screen).
    private(set) var current: DrawingElement?
    /// Eraser under the finger, in screen points (for the cursor).
    private(set) var eraserPosition: CGPoint?
    private var beforeErasing: [DrawingElement] = []
    /// Elements whose trace of the current movement can still be continued.
    private var erasing: Set<Int> = []
    /// States before every step, the latest at the end.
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
        // A free line collects points, a shape stretches from the first point to the finger.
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

    /// The finger is lifted: the stroke (including a pen dot from a touch without movement) becomes a step.
    /// A shape without a size and an eraser movement past the drawing do not become steps.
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

    /// The system interrupted the gesture: a started line is kept, a single touch is dropped.
    func interrupt() {
        if eraserPosition != nil || (current?.points.count ?? 0) > 1 {
            end()
        } else {
            current = nil
        }
    }

    /// Remove everything; this is one step and it can be undone.
    func clear() {
        guard canClear else { return }
        commit([])
    }

    func undo() {
        guard canUndo, let previous = history.popLast() else { return }
        elements = previous
    }

    /// Leaving the round screen: neither the drawing nor the steps stay.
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
            // What is erased completely is removed, so that an empty screen counts as empty.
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
