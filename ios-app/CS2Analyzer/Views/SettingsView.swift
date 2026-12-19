import SwiftUI
import UIKit

/// Settings (stage I6, `docs/ipad-doc.md` sec. 11): cache size limit, manual deletion of
/// cached matches, diagnostics. Without online parsing (sec. 8a) there is no source choice and
/// there are no server settings.
struct SettingsView: View {
    let library: MatchLibrary
    let settings: AppSettings

    @State private var copiedErrorLog = false

    var body: some View {
        NavigationStack {
            List {
                Section("Match cache") {
                    LabeledContent("Currently used", value: formattedSize(library.cacheSizeBytes))
                    Picker("Maximum size", selection: maxCacheBinding) {
                        ForEach(AppSettings.cacheSizeOptionsMB, id: \.self) { megabytes in
                            Text(formattedSize(megabytes * 1_048_576)).tag(megabytes * 1_048_576)
                        }
                    }
                    Button("Clear cache", role: .destructive) {
                        for item in cachedItems {
                            library.deleteCached(id: item.id)
                        }
                    }
                    .disabled(cachedItems.isEmpty)
                }

                if !cachedItems.isEmpty {
                    Section("Matches parsed on this device") {
                        ForEach(cachedItems) { item in
                            Text("\(item.map) · \(item.roundsCount) rounds")
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                library.deleteCached(id: cachedItems[index].id)
                            }
                        }
                    }
                }

                Section("Diagnostics") {
                    LabeledContent("App version", value: appVersion)
                    LabeledContent("Format version", value: "\(supportedSchemaVersion)")
                    LabeledContent("ios-bridge version", value: LocalParser.bridgeVersion)
                    Button(copiedErrorLog ? "Log copied" : "Copy error log") {
                        copyErrorLog()
                    }
                }
            }
            .navigationTitle("Settings")
        }
    }

    /// Cached matches without the bundled samples (they have no entry in `MatchStore`, so
    /// `deleteCached` does nothing to them anyway, but an explicit filter is more honest than relying
    /// on a side effect).
    private var cachedItems: [MatchSummary] {
        library.items.filter { $0.id != "sample-mirage" && $0.id != "sample-ancient" }
    }

    private var maxCacheBinding: Binding<Int> {
        Binding(
            get: { settings.maxCacheBytes },
            set: { newValue in
                settings.maxCacheBytes = newValue
                library.enforceCacheLimit()
            }
        )
    }

    private var appVersion: String {
        let bundle = Bundle.main
        let shortVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let buildNumber = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(shortVersion) (\(buildNumber))"
    }

    private func formattedSize(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private func copyErrorLog() {
        let text = ErrorLog.shared.formattedForCopying()
        UIPasteboard.general.string = text.isEmpty ? "The log is empty." : text
        copiedErrorLog = true
    }
}

#Preview {
    SettingsView(library: MatchLibrary(), settings: AppSettings())
}
