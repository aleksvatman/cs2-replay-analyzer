import SwiftUI

/// Переключатели слоёв радара и фильтр команды (этап N7): открывается из тулбара повтора.
struct RadarLayersView: View {
    @Binding var layers: RadarLayers

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Layers").font(.headline)
            Toggle("Team panels", isOn: $layers.panels).accessibilityIdentifier("layer-panels")
            Toggle("Player labels", isOn: $layers.labels).accessibilityIdentifier("layer-labels")
            Toggle("Grenades", isOn: $layers.grenades).accessibilityIdentifier("layer-grenades")
            Toggle("Bomb", isOn: $layers.bomb).accessibilityIdentifier("layer-bomb")
            Toggle("Kill lines", isOn: $layers.kills).accessibilityIdentifier("layer-kills")
            Divider()
            Text("Highlight team").font(.subheadline.bold())
            Picker("Team", selection: $layers.team) {
                Text("All").tag(TeamFilter.all)
                Text("CT").tag(TeamFilter.ct)
                Text("T").tag(TeamFilter.t)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("layer-team")
        }
        .padding()
        .frame(width: 280)
    }
}

#Preview {
    RadarLayersView(layers: .constant(.default))
}
