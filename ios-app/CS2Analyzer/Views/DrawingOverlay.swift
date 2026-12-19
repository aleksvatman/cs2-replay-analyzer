import SwiftUI

/// Frames of the regions a drawing is attached to; reported by the radar, the team panels and the controls strip.
struct DrawingFramesKey: PreferenceKey {
    enum Part: Hashable {
        case region(DrawingRegion)
        case controls
    }

    static let defaultValue: [Part: Anchor<CGRect>] = [:]

    static func reduce(value: inout [Part: Anchor<CGRect>], nextValue: () -> [Part: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    func drawingFrame(_ part: DrawingFramesKey.Part) -> some View {
        anchorPreference(key: DrawingFramesKey.self, value: .bounds) { [part: $0] }
    }
}

extension DrawingLayout {
    init(isWide: Bool, anchors: [DrawingFramesKey.Part: Anchor<CGRect>], proxy: GeometryProxy) {
        self.init(isWide: isWide, frames: [:], controls: nil)
        for (part, anchor) in anchors {
            switch part {
            case .region(let region): frames[region] = proxy[anchor]
            case .controls: controls = proxy[anchor]
            }
        }
    }
}

/// Drawing layer over the radar and the cards. `Equatable` and without the replay tick: the playback
/// timer (30 Hz) does not redraw the drawing.
struct DrawingOverlay: View, Equatable {
    let board: DrawingBoard
    let layout: DrawingLayout
    /// The tool is open: touches draw. Otherwise the drawing is only visible and touches go to the screen below.
    let isActive: Bool

    @GestureState private var isTouching = false

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.board === rhs.board && lhs.layout == rhs.layout && lhs.isActive == rhs.isActive
    }

    var body: some View {
        Canvas { context, _ in
            if let controls = layout.controls {
                context.clip(to: Path(controls), options: .inverse)
            }
            for element in board.elements { draw(element, in: context) }
            if let current = board.current { draw(current, in: context) }
            if let position = board.eraserPosition { drawEraser(at: position, in: context) }
        }
        .contentShape(DrawingArea(excluded: layout.controls), eoFill: true)
        .gesture(stroke)
        .allowsHitTesting(isActive)
        .onChange(of: isTouching) { _, touching in
            // A normal end is handled by `onEnded`; if it did not come, the system interrupted the gesture.
            guard !touching else { return }
            Task { @MainActor in board.interrupt() }
        }
        // The layer covers the whole screen and would hide the cards from VoiceOver; the number of drawing
        // elements is reported by the "Drawing" button.
        .accessibilityHidden(true)
    }

    private var stroke: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTouching) { _, state, _ in state = true }
            .onChanged { value in
                if !board.isStroking { board.begin(at: value.startLocation, in: layout) }
                board.move(to: value.location, in: layout)
            }
            .onEnded { _ in board.end() }
    }

    /// The opacity applies to the whole stroke, so self-intersections are not darker.
    private func draw(_ element: DrawingElement, in context: GraphicsContext) {
        guard let (points, width) = element.resolved(in: layout), let first = points.first else { return }
        let color = GraphicsContext.Shading.color(element.color.swiftUIColor)
        var context = context
        context.opacity = element.opacity
        context.drawLayer { layer in
            let ink: Path? = points.count == 1 ? nil : Self.path(element.shape, points)
            if let ink {
                layer.stroke(ink, with: color, style: Self.roundStroke(width))
            } else {
                layer.fill(Self.dot(at: first, width: width), with: color)
            }
            // What is erased is cut only from this element, anything drawn later is not affected.
            layer.blendMode = .destinationOut
            for erasure in element.resolvedErasures(in: layout) {
                if erasure.points.count == 1 {
                    layer.fill(Self.dot(at: erasure.points[0], width: erasure.width), with: .color(.black))
                } else {
                    var trail = Path()
                    trail.addLines(erasure.points)
                    layer.stroke(trail, with: .color(.black), style: Self.roundStroke(erasure.width))
                }
            }
        }
    }

    /// Eraser circle under the finger: shows what exactly is being erased.
    private func drawEraser(at point: CGPoint, in context: GraphicsContext) {
        let ring = Self.dot(at: point, width: CGFloat(board.eraserWidth))
        context.fill(ring, with: .color(.white.opacity(0.3)))
        context.stroke(ring, with: .color(.gray), lineWidth: 1.5)
    }

    private static func roundStroke(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }

    private static func dot(at point: CGPoint, width: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: point.x - width / 2, y: point.y - width / 2, width: width, height: width))
    }

    private static func path(_ shape: DrawingShape, _ points: [CGPoint]) -> Path {
        switch shape {
        case .path: return smoothPath(points)
        case .line:
            var path = Path()
            path.addLines(points)
            return path
        case .square: return Path(DrawingGeometry.rect(points))
        case .circle: return Path(ellipseIn: DrawingGeometry.rect(points))
        }
    }

    /// Smooth line: curves between the middles of the segments, the points themselves are control points.
    private static func smoothPath(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.move(to: points[0])
        for (point, next) in zip(points.dropFirst(), points.dropFirst(2)) {
            path.addQuadCurve(to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
        }
        path.addLine(to: points[points.count - 1])
        return path
    }
}

/// The whole layer area except the controls strip (even-odd fill).
private struct DrawingArea: Shape {
    let excluded: CGRect?

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        if let excluded { path.addRect(excluded.intersection(rect)) }
        return path
    }
}

extension DrawingColor {
    var swiftUIColor: Color {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .cyan: return .cyan
        case .purple: return .purple
        case .white: return .white
        case .black: return .black
        }
    }

    var title: String {
        switch self {
        case .red: return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .cyan: return "Cyan"
        case .purple: return "Purple"
        case .white: return "White"
        case .black: return "Black"
        }
    }
}
