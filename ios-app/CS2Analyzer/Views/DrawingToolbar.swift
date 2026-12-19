import SwiftUI

/// Turns drawing on and off; the drawing itself stays on the screen.
struct DrawingToggle: View {
    let board: DrawingBoard
    @Binding var isDrawing: Bool

    var body: some View {
        Button {
            isDrawing.toggle()
        } label: {
            Image(systemName: isDrawing ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
        }
        .accessibilityIdentifier("replay-draw-toggle")
        .accessibilityLabel("Drawing")
        .accessibilityValue("Elements: \(board.elements.count)")
        .accessibilityAddTraits(isDrawing ? .isSelected : [])
    }
}

/// Drawing palette in the middle of the navigation bar: does not cover the radar or shift the layout.
struct DrawingToolbar: View {
    @Bindable var board: DrawingBoard
    @State private var showStyle = false
    @State private var showEraser = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(DrawingTool.allCases) { tool in
                Button {
                    board.tool = tool
                    // Touching the eraser shows its settings at once.
                    if tool == .eraser { showEraser = true }
                } label: {
                    Image(systemName: tool.icon)
                        .drawingToolbarButton()
                        .background(
                            board.tool == tool ? Color.accentColor.opacity(0.2) : .clear,
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                }
                .accessibilityIdentifier("drawing-tool-\(tool.rawValue)")
                .accessibilityLabel(tool.title)
                .accessibilityAddTraits(board.tool == tool ? .isSelected : [])
                .popover(isPresented: tool == .eraser ? $showEraser : .constant(false)) {
                    EraserSettingsView(mode: $board.eraserMode, width: $board.eraserWidth)
                        .drawingPopover()
                }
            }

            Button {
                showStyle.toggle()
            } label: {
                Circle()
                    .fill(board.style.color.swiftUIColor.opacity(board.style.opacity))
                    .overlay(Circle().stroke(.secondary, lineWidth: 1))
                    .frame(width: 24, height: 24)
                    .drawingToolbarButton()
            }
            .accessibilityIdentifier("drawing-style")
            .accessibilityLabel("Line style")
            .accessibilityValue(board.style.color.title)
            .popover(isPresented: $showStyle) {
                DrawingStyleView(style: $board.style)
                    .drawingPopover()
            }

            Button {
                board.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward").drawingToolbarButton()
            }
            .disabled(!board.canUndo)
            .accessibilityIdentifier("drawing-undo")
            .accessibilityLabel("Undo")

            Button {
                board.clear()
            } label: {
                Image(systemName: "trash").drawingToolbarButton()
            }
            .disabled(!board.canClear)
            .accessibilityIdentifier("drawing-clear")
            .accessibilityLabel("Clear all")
        }
        // Without the system padding around every button the palette is more compact and fits in portrait.
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
    }
}

private extension View {
    /// Size and touch area of a palette button.
    func drawingToolbarButton() -> some View {
        frame(width: 38, height: 38).contentShape(Rectangle())
    }

    /// Content of a palette popover: does not inherit the colour and style of the bar buttons.
    func drawingPopover() -> some View {
        padding()
            .frame(width: 300)
            .buttonStyle(.automatic)
            .foregroundStyle(Color.primary)
            .presentationCompactAdaptation(.popover)
    }
}

/// Eraser settings: mode and size.
private struct EraserSettingsView: View {
    @Binding var mode: EraserMode
    @Binding var width: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Eraser mode", selection: $mode) {
                ForEach(EraserMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("drawing-eraser-mode")
            WidthSlider(
                title: "Size", value: $width, range: DrawingBoard.eraserWidthRange, identifier: "drawing-eraser-width"
            )
            Circle()
                .stroke(.secondary, lineWidth: 1.5)
                .frame(width: width, height: width)
                .frame(maxWidth: .infinity, minHeight: DrawingBoard.eraserWidthRange.upperBound)
                .accessibilityHidden(true)
        }
    }
}

private struct WidthSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(title): \(Int(value.rounded()))").font(.caption)
            Slider(value: $value, in: range)
                .accessibilityIdentifier(identifier)
                .accessibilityLabel(title)
        }
    }
}

private struct DrawingStyleView: View {
    @Binding var style: DrawingStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(44)), count: 4), spacing: 8) {
                ForEach(DrawingColor.allCases) { color in
                    Button {
                        style.color = color
                    } label: {
                        Circle()
                            .fill(color.swiftUIColor)
                            .overlay(Circle().stroke(.secondary, lineWidth: 1))
                            .frame(width: 30, height: 30)
                            .padding(4)
                            .overlay(Circle().stroke(style.color == color ? Color.accentColor : .clear, lineWidth: 3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("drawing-color-\(color.rawValue)")
                    .accessibilityLabel(color.title)
                    .accessibilityAddTraits(style.color == color ? .isSelected : [])
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Opacity: \(Int((style.opacity * 100).rounded()))%").font(.caption)
                Slider(value: $style.opacity, in: DrawingStyle.opacityRange)
                    .accessibilityIdentifier("drawing-opacity")
                    .accessibilityLabel("Opacity")
            }
            WidthSlider(title: "Width", value: $style.width, range: DrawingStyle.widthRange, identifier: "drawing-width")

            // Line sample in the current style.
            Capsule()
                .fill(style.color.swiftUIColor.opacity(style.opacity))
                .frame(height: style.width)
                .frame(height: DrawingStyle.widthRange.upperBound)
                .accessibilityHidden(true)
        }
    }
}

private extension DrawingTool {
    var icon: String {
        switch self {
        case .pen: return "scribble"
        case .line: return "line.diagonal"
        case .square: return "square"
        case .circle: return "circle"
        case .eraser: return "eraser"
        }
    }

    var title: String {
        switch self {
        case .pen: return "Pen"
        case .line: return "Line"
        case .square: return "Square"
        case .circle: return "Circle"
        case .eraser: return "Eraser"
        }
    }
}

private extension EraserMode {
    var title: String {
        switch self {
        case .partial: return "Under finger"
        case .object: return "Whole object"
        }
    }
}
