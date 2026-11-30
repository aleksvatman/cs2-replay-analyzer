import SwiftUI

/// Переключатели слоёв радара и фильтр команды (этап N7): открывается из тулбара повтора.
struct RadarLayersView: View {
    @Binding var layers: RadarLayers

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Слои").font(.headline)
            Toggle("Панели команд", isOn: $layers.panels).accessibilityIdentifier("layer-panels")
            Toggle("Подписи игроков", isOn: $layers.labels).accessibilityIdentifier("layer-labels")
            Toggle("Гранаты", isOn: $layers.grenades).accessibilityIdentifier("layer-grenades")
            Toggle("Бомба", isOn: $layers.bomb).accessibilityIdentifier("layer-bomb")
            Toggle("Линии убийств", isOn: $layers.kills).accessibilityIdentifier("layer-kills")
            Divider()
            Text("Выделить команду").font(.subheadline.bold())
            Picker("Команда", selection: $layers.team) {
                Text("Все").tag(TeamFilter.all)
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
