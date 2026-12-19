import SwiftUI

/// Screen of parsing a demo on the device (stage I9): progress by stages or an error.
/// Parsing can be stopped with the "Cancel" button (stage N4); the sheet cannot be swiped away while
/// parsing or cancelling is in progress.
struct ImportProgressView: View {
    let state: ImportState
    let onCancel: () -> Void
    let onDismissError: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            switch state {
            case .idle:
                EmptyView()
            case .parsing(let progress):
                ProgressView(value: Double(progress.percent), total: 100) {
                    Text(stageLabel(progress.stage))
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(stageLabel(progress.stage)), \(progress.percent)%")
                Button("Cancel", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
            case .cancelling:
                ProgressView {
                    Text("Cancelling…")
                }
                .accessibilityLabel("Cancelling parsing")
                Button("Cancel", role: .cancel, action: onCancel)
                    .buttonStyle(.bordered)
                    .disabled(true)
            case .failed(let message):
                ContentUnavailableView {
                    Label("Could not parse the demo", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                }
                Button("Close", action: onDismissError)
            }
        }
        .padding()
        .frame(minWidth: 320, minHeight: 200)
    }

    private func stageLabel(_ stage: ParseStage) -> String {
        switch stage {
        case .events: return "Header and events…"
        case .players: return "Player positions…"
        case .grenades: return "Grenades…"
        case .assemble: return "Assembling the result…"
        case .done: return "Done"
        }
    }
}

#Preview {
    ImportProgressView(state: .parsing(ParseProgress(stage: .players, percent: 42)), onCancel: {}, onDismissError: {})
}

#Preview {
    ImportProgressView(state: .cancelling, onCancel: {}, onDismissError: {})
}

#Preview {
    ImportProgressView(state: .failed("the demo is corrupted"), onCancel: {}, onDismissError: {})
}
