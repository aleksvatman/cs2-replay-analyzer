import SwiftUI

/// Включает и выключает рисование; сам рисунок при этом остаётся на экране.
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
        .accessibilityLabel("Рисование")
        .accessibilityValue("Элементов: \(board.elements.count)")
        .accessibilityAddTraits(isDrawing ? .isSelected : [])
    }
}

/// Палитра рисования в центре навигационной панели: не закрывает радар и не сдвигает раскладку.
struct DrawingToolbar: View {
    @Bindable var board: DrawingBoard
    @State private var showStyle = false
    @State private var showEraser = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(DrawingTool.allCases) { tool in
                Button {
                    board.tool = tool
                    // Касание ластика сразу показывает его настройки.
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
            .accessibilityLabel("Стиль линии")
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
            .accessibilityLabel("Отменить действие")

            Button {
                board.clear()
            } label: {
                Image(systemName: "trash").drawingToolbarButton()
            }
            .disabled(!board.canClear)
            .accessibilityIdentifier("drawing-clear")
            .accessibilityLabel("Очистить всё")
        }
        // Без системных полей вокруг каждой кнопки: так палитра компактнее и помещается в портрете.
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
    }
}

private extension View {
    /// Размер и область касания кнопки палитры.
    func drawingToolbarButton() -> some View {
        frame(width: 38, height: 38).contentShape(Rectangle())
    }

    /// Содержимое всплывающего окна палитры: не наследует цвет и стиль кнопок панели.
    func drawingPopover() -> some View {
        padding()
            .frame(width: 300)
            .buttonStyle(.automatic)
            .foregroundStyle(Color.primary)
            .presentationCompactAdaptation(.popover)
    }
}

/// Настройки ластика: режим и размер.
private struct EraserSettingsView: View {
    @Binding var mode: EraserMode
    @Binding var width: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Режим ластика", selection: $mode) {
                ForEach(EraserMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("drawing-eraser-mode")
            WidthSlider(
                title: "Размер", value: $width, range: DrawingBoard.eraserWidthRange, identifier: "drawing-eraser-width"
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
                Text("Непрозрачность: \(Int((style.opacity * 100).rounded()))%").font(.caption)
                Slider(value: $style.opacity, in: DrawingStyle.opacityRange)
                    .accessibilityIdentifier("drawing-opacity")
                    .accessibilityLabel("Непрозрачность")
            }
            WidthSlider(title: "Толщина", value: $style.width, range: DrawingStyle.widthRange, identifier: "drawing-width")

            // Образец линии текущим стилем.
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
        case .pen: return "Перо"
        case .line: return "Прямая"
        case .square: return "Квадрат"
        case .circle: return "Круг"
        case .eraser: return "Ластик"
        }
    }
}

private extension EraserMode {
    var title: String {
        switch self {
        case .partial: return "Под пальцем"
        case .object: return "Объект целиком"
        }
    }
}
