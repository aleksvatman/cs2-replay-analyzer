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

    var body: some View {
        HStack(spacing: 16) {
            Button {
                showStyle.toggle()
            } label: {
                Circle()
                    .fill(board.style.color.swiftUIColor.opacity(board.style.opacity))
                    .overlay(Circle().stroke(.secondary, lineWidth: 1))
                    .frame(width: 24, height: 24)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("drawing-style")
            .accessibilityLabel("Стиль линии")
            .accessibilityValue(board.style.color.title)
            .popover(isPresented: $showStyle) {
                DrawingStyleView(style: $board.style)
                    .presentationCompactAdaptation(.popover)
            }

            Button {
                board.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward").frame(width: 36, height: 36)
            }
            .disabled(!board.canUndo)
            .accessibilityIdentifier("drawing-undo")
            .accessibilityLabel("Отменить действие")

            Button {
                board.clear()
            } label: {
                Image(systemName: "trash").frame(width: 36, height: 36)
            }
            .disabled(!board.canClear)
            .accessibilityIdentifier("drawing-clear")
            .accessibilityLabel("Очистить всё")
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
            VStack(alignment: .leading, spacing: 4) {
                Text("Толщина: \(Int(style.width.rounded()))").font(.caption)
                Slider(value: $style.width, in: DrawingStyle.widthRange)
                    .accessibilityIdentifier("drawing-width")
                    .accessibilityLabel("Толщина")
            }

            // Образец линии текущим стилем.
            Capsule()
                .fill(style.color.swiftUIColor.opacity(style.opacity))
                .frame(height: style.width)
                .frame(height: DrawingStyle.widthRange.upperBound)
                .accessibilityHidden(true)
        }
        .padding()
        .frame(width: 240)
    }
}
