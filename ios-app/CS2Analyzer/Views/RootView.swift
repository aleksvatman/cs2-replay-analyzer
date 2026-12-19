import SwiftUI
import UniformTypeIdentifiers

/// Слева список матчей, справа сводка матча (этап I2) или повтор раунда (I3-I4).
struct RootView: View {
    @State private var library = MatchLibrary()
    @State private var settings = AppSettings()
    @State private var importCoordinator = ImportCoordinator()
    @State private var opener = MatchOpener()
    @State private var selection: String?
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var isImporterPresented = false
    @State private var isSettingsPresented = false

    private static let demoContentType = UTType(filenameExtension: "dem") ?? .data

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            MatchListView(
                items: library.items,
                loadErrors: library.loadErrors,
                isLoading: library.isLoading,
                selection: $selection,
                onImportTapped: { isImporterPresented = true },
                onSettingsTapped: { isSettingsPresented = true }
            )
        } detail: {
            if library.isLoading && selection == nil {
                // The list is always open at launch and shows the indicator; nothing can be selected yet.
                Color.clear
            } else if let selection, library.items.contains(where: { $0.id == selection }) {
                switch opener.state(for: selection) {
                case .loading:
                    LoadingView(title: "Loading match…")
                case .loaded(let match):
                    MatchDetailView(match: match)
                case .failed(let message):
                    ContentUnavailableView(
                        "Could not open the match",
                        systemImage: "exclamationmark.triangle",
                        description: Text(message)
                    )
                }
            } else {
                ContentUnavailableView(
                    "Select a match",
                    systemImage: "scope",
                    description: Text("The summary and round replays will appear here.")
                )
            }
        }
        .task { await library.load() }
        .task(id: selection) {
            if let selection { await open(selection) }
        }
        // После выбора матча список скрыт и сам не открывается (например, при повороте экрана, когда
        // `.all` показывал его поверх повтора); открыть его можно кнопкой в навигационной панели.
        .onChange(of: selection) { _, newValue in
            if newValue != nil { columnVisibility = .detailOnly }
        }
        // Система сама открывает боковую колонку при смене ориентации; после выбора матча держим её
        // закрытой при любом изменении размера окна (повороте, разделённом экране).
        .background {
            GeometryReader { proxy in
                Color.clear.onChange(of: proxy.size) { _, _ in
                    if selection != nil { columnVisibility = .detailOnly }
                }
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [Self.demoContentType],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task {
                    if let summary = await importCoordinator.importDemo(url, into: library) {
                        // The same match parsed again after it could not be opened: the selection does not change.
                        if selection == summary.id, case .failed = opener.state(for: summary.id) {
                            await open(summary.id)
                        }
                        selection = summary.id
                    }
                }
            case .failure(let error):
                importCoordinator.reportPickerFailure(error)
            }
        }
        .sheet(isPresented: importSheetBinding) {
            ImportProgressView(
                state: importCoordinator.state,
                onCancel: importCoordinator.cancel,
                onDismissError: importCoordinator.dismissError
            )
            // Пока идёт разбор, закрыть лист можно только кнопкой «Отменить».
            .interactiveDismissDisabled(importCoordinator.state.isBusy)
        }
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView(library: library, settings: settings)
        }
    }

    private func open(_ id: String) async {
        await opener.open(id) { try await library.match(for: $0) }
    }

    private var importSheetBinding: Binding<Bool> {
        Binding(
            get: { importCoordinator.state != .idle },
            set: { isPresented in
                if !isPresented { importCoordinator.dismissError() }
            }
        )
    }
}

/// Indicator with a caption in the middle of the free space.
struct LoadingView: View {
    let title: String

    var body: some View {
        ProgressView {
            Text(title).font(.headline)
        }
        .controlSize(.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityIdentifier("loading")
    }
}

#Preview {
    RootView()
}
