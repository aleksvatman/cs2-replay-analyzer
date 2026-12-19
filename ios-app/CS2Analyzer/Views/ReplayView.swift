import SwiftUI

/// Round replay (stage I4, `docs/ipad-doc.md` sec. 7): real-time playback
/// (`ReplayClock`) with speed control, players, grenades (trajectory + smoke/fire
/// area), the bomb, kills (line + feed) and blinds. The timeline is a slider over
/// the round ticks with event marks.
struct ReplayView: View {
    let match: MatchModel
    let round: Round

    @State private var clock: ReplayClock
    @State private var lastTickDate: Date?
    @State private var showLegend = false
    @State private var layers: RadarLayers
    @State private var showLayers = false
    @State private var selection = PlayerSelection()
    /// Drawing over the radar and the cards (plan III); lives until the round screen is left.
    @State private var board = DrawingBoard()
    @State private var isDrawing = false
    /// Player numbers 1-5 in their team in this round (for the radar labels and the panels).
    private let slots: [Int: Int]

    private static let layersStore = RadarLayersStore.shared

    init(match: MatchModel, round: Round) {
        self.match = match
        self.round = round
        self.slots = TeamPanelBuilder.slots(match: match, round: round)
        _layers = State(initialValue: Self.layersStore.load())
        _clock = State(
            initialValue: ReplayClock(
                startTick: round.startTick, endTick: round.endTick, tickRate: match.tickRate
            )
        )
    }

    private var calibration: RadarCalibration? {
        RadarCalibrationStore.calibration(for: match.map)
    }

    var body: some View {
        Group {
            if let calibration {
                if let image = Self.loadImage(calibration) {
                    // The radar and the controls take the whole available screen; the kill feed is
                    // over the radar (top right corner), the legend is not here but in the side
                    // panel (`inspector`), hidden by default.
                    GeometryReader { geometry in
                        // Wide screen: team panels on both sides of the radar, as in a broadcast;
                        // narrow (portrait): panels as strips above and below the radar.
                        let wide = Self.isWide(geometry.size)
                        let panels = TeamPanelBuilder.panels(match: match, round: round, tick: clock.tick)
                            .compactMap { panel -> (TeamPanel, Double)? in
                                layers.panelOpacity(for: panel.team).map { (panel, $0) }
                            }
                        if wide {
                            HStack(alignment: .top, spacing: 12) {
                                if let ct = panels.first(where: { $0.0.team == .ct }) {
                                    TeamPanelView(panel: ct.0, layout: .column, opacity: ct.1, selection: selection, onSelect: { selection.toggle($0) }).frame(width: 190).drawingFrame(.region(.ctPanel))
                                }
                                radarWithControls(calibration: calibration, image: image)
                                if let t = panels.first(where: { $0.0.team == .t }) {
                                    TeamPanelView(panel: t.0, layout: .column, opacity: t.1, selection: selection, onSelect: { selection.toggle($0) }).frame(width: 190).drawingFrame(.region(.tPanel))
                                }
                            }
                        } else {
                            VStack(spacing: 8) {
                                if let ct = panels.first(where: { $0.0.team == .ct }) {
                                    TeamPanelView(panel: ct.0, layout: .strip, opacity: ct.1, selection: selection, onSelect: { selection.toggle($0) }).drawingFrame(.region(.ctPanel))
                                }
                                radarWithControls(calibration: calibration, image: image)
                                if let t = panels.first(where: { $0.0.team == .t }) {
                                    TeamPanelView(panel: t.0, layout: .strip, opacity: t.1, selection: selection, onSelect: { selection.toggle($0) }).drawingFrame(.region(.tPanel))
                                }
                            }
                        }
                    }
                    .overlayPreferenceValue(DrawingFramesKey.self) { anchors in
                        GeometryReader { proxy in
                            DrawingOverlay(
                                board: board,
                                layout: DrawingLayout(isWide: Self.isWide(proxy.size), anchors: anchors, proxy: proxy),
                                isActive: isDrawing
                            )
                            .equatable()
                        }
                    }
                } else {
                    ContentUnavailableView(
                        "No radar image",
                        systemImage: "photo",
                        description: Text(
                            "\(match.map) has a calibration, but the image \(calibration.image) is missing. "
                            + "See Resources/Maps/README.md."
                        )
                    )
                }
            } else {
                ContentUnavailableView(
                    "No radar calibration",
                    systemImage: "map",
                    description: Text("There is no calibration file for \(match.map) yet.")
                )
            }
        }
        .padding()
        // The screen needs no title: the space goes to the radar. The round name is visible in the back button.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isDrawing {
                ToolbarItem(placement: .principal) {
                    DrawingToolbar(board: board)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                DrawingToggle(board: board, isDrawing: $isDrawing)
            }
            if selection.isActive {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        selection.clear()
                    } label: {
                        Label("Clear selection", systemImage: "person.crop.circle.badge.xmark")
                    }
                    .accessibilityIdentifier("replay-clear-selection")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showLayers.toggle()
                } label: {
                    Image(systemName: "square.3.layers.3d")
                }
                .accessibilityIdentifier("replay-layers-toggle")
                .accessibilityLabel("Layers")
                .popover(isPresented: $showLayers) {
                    RadarLayersView(layers: $layers)
                        .presentationCompactAdaptation(.popover)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showLegend.toggle()
                } label: {
                    Image(systemName: "list.bullet.circle")
                }
                .accessibilityIdentifier("replay-legend-toggle")
                .accessibilityLabel("Legend")
            }
        }
        .background { EdgeSwipeBlocker(isBlocking: isDrawing).accessibilityHidden(true) }
        .inspector(isPresented: $showLegend) {
            legend
                .padding()
        }
        .onDisappear {
            // The radar screen was left (back to the statistics and further): stop and reset the replay;
            // next time it starts from the beginning of the round.
            clock.reset()
            lastTickDate = nil
            board.reset()
            isDrawing = false
        }
        .onChange(of: layers) { _, newValue in
            Self.layersStore.save(newValue)
        }
        .onReceive(Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()) { date in
            if let lastTickDate {
                clock.advance(by: date.timeIntervalSince(lastTickDate))
            }
            lastTickDate = date
        }
    }

    private static func isWide(_ size: CGSize) -> Bool {
        size.width > size.height * 1.25
    }

    /// The radar with the kill feed over it and the controls below.
    private func radarWithControls(calibration: RadarCalibration, image: UIImage) -> some View {
        VStack(spacing: 12) {
            // The kill feed sticks to the right edge of the whole radar area (the screen edge in portrait,
            // like the cards; the edge of the right cards in landscape) and not to the edge of the radar square:
            // the radar is centred, so there is free space on both sides of the square.
            ZStack(alignment: .topTrailing) {
                radar(calibration: calibration, image: image)
                    .frame(maxWidth: .infinity)
                if round.events.kills.contains(where: { $0.tick <= clock.tick }) {
                    killFeed
                        .padding(10)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            // The game timer is in the left corner, mirroring the kill feed.
            .overlay(alignment: .topLeading) { timerBadge }
            .frame(maxHeight: .infinity)
            controls
                .drawingFrame(.controls)
        }
    }

    // MARK: - Radar and Canvas

    @ViewBuilder
    private func radar(calibration: RadarCalibration, image: UIImage) -> some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .frame(width: side, height: side)
                    .drawingFrame(.region(.radar))
                Canvas { context, _ in
                    draw(context: context, calibration: calibration, side: side)
                }
                .frame(width: side, height: side)
                .accessibilityLabel(radarAccessibilityLabel)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// A Canvas is opaque to VoiceOver, so the current state is described in words instead of dots.
    private var radarAccessibilityLabel: String {
        var aliveT = 0, aliveCT = 0
        for player in match.players {
            guard round.teams.indices.contains(player.index), let team = round.teams[player.index],
                  RoundSnapshot.isAlive(playerIndex: player.index, atTick: clock.tick, in: round) else { continue }
            if team == .t { aliveT += 1 } else { aliveCT += 1 }
        }
        return "Radar, tick \(clock.tick) of \(round.endTick). T alive: \(aliveT), CT alive: \(aliveCT)."
    }

    private func draw(context: GraphicsContext, calibration: RadarCalibration, side: CGFloat) {
        let projection = RadarProjection(calibration: calibration)
        let pixelsPerUnit = side / CGFloat(calibration.imageSize)
        let tick = clock.tick
        let interpolation = SnapshotInterpolation(tick: tick, startTick: round.startTick, step: 4)

        func pixel(x: Int, y: Int) -> CGPoint {
            let raw = projection.point(x: x, y: y)
            return CGPoint(x: raw.x * pixelsPerUnit, y: raw.y * pixelsPerUnit)
        }

        drawGrenades(context: context, tick: tick, pixel: pixel)
        if layers.showsBomb() {
            drawBomb(context: context, tick: tick, interpolation: interpolation, pixel: pixel)
        }
        drawPlayers(context: context, tick: tick, interpolation: interpolation, pixel: pixel)
        drawRecentKills(context: context, tick: tick, pixel: pixel)
    }

    /// Snapshots come every 4 ticks (`docs/ipad-doc.md` sec. 7, 16 frames a second); to the eye this
    /// is noticeably jerky even at 1x, so positions and angles (`PlayerTrack`, `Bomb.trackX/Y/Z`)
    /// are interpolated between neighbouring snapshots by the fraction of the tick between them.
    private struct SnapshotInterpolation {
        let index0: Int
        let index1: Int
        let fraction: Double

        init(tick: Int, startTick: Int, step: Int) {
            let offset = max(0, tick - startTick)
            index0 = offset / step
            index1 = index0 + 1
            fraction = Double(offset % step) / Double(step)
        }

        func point(x: [Int], y: [Int]) -> CGPoint? {
            guard x.indices.contains(index0) else { return nil }
            let i1 = min(index1, x.count - 1)
            let x0 = Double(x[index0]), y0 = Double(y[index0])
            let x1 = Double(x[i1]), y1 = Double(y[i1])
            return CGPoint(
                x: x0 + (x1 - x0) * fraction,
                y: y0 + (y1 - y0) * fraction
            )
        }

        /// Angle across 360° by the shortest way (the input is in tenths of a degree).
        func angleRadians(_ values: [Int]) -> Double? {
            guard values.indices.contains(index0) else { return nil }
            let i1 = min(index1, values.count - 1)
            let a0 = Double(values[index0]) / 10
            let a1 = Double(values[i1]) / 10
            var delta = a1 - a0
            delta -= (360 * (delta / 360).rounded(.toNearestOrAwayFromZero))
            return (a0 + delta * fraction) * .pi / 180
        }
    }

    private func drawPlayers(
        context: GraphicsContext, tick: Int, interpolation: SnapshotInterpolation, pixel: (Int, Int) -> CGPoint
    ) {
        var context = context
        guard round.teams.count == match.players.count, round.tracks.count == match.players.count else {
            return
        }
        let hpIndex = min(interpolation.index0, max(round.ticks.count - 1, 0))

        for player in match.players {
            guard let team = round.teams[player.index],
                  let layerOpacity = layers.playerOpacity(team: team) else { continue }
            // A team outside the layer filter and an unselected player are dimmed the same way (the smaller value wins).
            let teamOpacity = min(layerOpacity, selection.opacity(forPlayer: player.index))
            let track = round.tracks[player.index]
            guard let gamePoint = interpolation.point(x: track.x, y: track.y),
                  track.hp.indices.contains(hpIndex) else { continue }

            let point = pixel(Int(gamePoint.x.rounded()), Int(gamePoint.y.rounded()))
            // The last kill of a round comes at the `round_end` tick and is not visible in `hp`,
            // so death is determined by `events.kills` as well, not only by `hp == 0`.
            let alive = RoundSnapshot.isAlive(playerIndex: player.index, atTick: tick, in: round)
            let blinded = isBlinded(playerIndex: player.index, tick: tick)
            let color: Color = team == .t ? .orange : .blue

            let dotRadius: CGFloat = 8
            let dotRect = CGRect(
                x: point.x - dotRadius, y: point.y - dotRadius,
                width: dotRadius * 2, height: dotRadius * 2
            )
            // A dead player is dimmed; a team outside the layer filter is almost transparent but visible.
            context.opacity = teamOpacity * (alive ? 1 : 0.35)
            context.fill(Path(ellipseIn: dotRect), with: .color(color))
            context.stroke(Path(ellipseIn: dotRect), with: .color(blinded ? .yellow : .white), lineWidth: blinded ? 3 : 1)

            if alive, let yawRadians = interpolation.angleRadians(track.yaw) {
                let lineLength: CGFloat = 14
                let end = CGPoint(
                    x: point.x + lineLength * CGFloat(cos(yawRadians)),
                    y: point.y - lineLength * CGFloat(sin(yawRadians))
                )
                var line = Path()
                line.move(to: point)
                line.addLine(to: end)
                context.stroke(line, with: .color(color), lineWidth: 2)
            }

            // The player number (1-5 in the team) is right in the circle, whatever the labels layer is.
            if let slot = slots[player.index] {
                context.draw(
                    Text("\(slot)").font(.system(size: 11, weight: .bold)).foregroundColor(.white),
                    at: point, anchor: .center
                )
            }
            context.opacity = 1

            if layers.showsLabels() {
                drawLabel(
                    context: context, text: player.name, at: point, color: color,
                    opacity: teamOpacity * (alive ? 0.92 : 0.4), dotRadius: dotRadius
                )
            }
        }
    }

    /// Plate with the name above the player's dot (the number is drawn in the dot itself).
    private func drawLabel(
        context: GraphicsContext, text: String, at point: CGPoint, color: Color, opacity: Double, dotRadius: CGFloat
    ) {
        var context = context
        let resolved = context.resolve(Text(text).font(.system(size: 10, weight: .semibold)).foregroundColor(.white))
        let size = resolved.measure(in: CGSize(width: 200, height: 40))
        let plate = CGRect(
            x: point.x - size.width / 2 - 4, y: point.y - dotRadius - 4 - size.height - 4,
            width: size.width + 8, height: size.height + 4
        )
        context.opacity = opacity
        context.fill(Path(roundedRect: plate, cornerRadius: 4), with: .color(color))
        context.draw(resolved, at: CGPoint(x: plate.midX, y: plate.midY), anchor: .center)
    }

    /// Grenades: the grenade at its current point of flight and, for smoke/fire, the effect area (no trajectory line).
    private func drawGrenades(context: GraphicsContext, tick: Int, pixel: (Int, Int) -> CGPoint) {
        var context = context
        for grenade in round.grenades {
            guard let teamOpacity = layers.grenadeOpacity(throwerTeam: team(of: grenade.thrower)) else { continue }
            context.opacity = teamOpacity
            // Effect area (smoke/fire): drawn while it is active, whether or not
            // the projectile has landed (its flight is over by this moment).
            if let area = grenade.area, tick >= area.startTick, tick <= (area.endTick ?? round.endTick) {
                let center = pixel(area.x, area.y)
                let radius: CGFloat = grenade.type == .smoke ? 36 : 22
                let color: Color = grenade.type == .smoke ? .gray : .red
                let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                context.opacity = 0.35 * teamOpacity
                context.fill(Path(ellipseIn: rect), with: .color(color))
                context.opacity = teamOpacity
            }

            guard tick >= grenade.throwTick, tick <= grenade.endTick, !grenade.ticks.isEmpty else { continue }

            // Only the grenade itself (no trajectory line): the last point not later than the current tick.
            guard let last = grenade.ticks.lastIndex(where: { $0 <= tick }) else { continue }
            let lastPoint: CGPoint? = pixel(grenade.x[last], grenade.y[last])
            if let lastPoint {
                let radius: CGFloat = 4
                let rect = CGRect(x: lastPoint.x - radius, y: lastPoint.y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(ReplayPalette.color(for: grenade.type)))
            }
        }
    }

    /// The bomb: before the plant it follows the carrier's position in `trackX/Y/Z` (the step of the round
    /// snapshots), after the plant it stays at `bomb.x/y`.
    private func drawBomb(
        context: GraphicsContext, tick: Int, interpolation: SnapshotInterpolation, pixel: (Int, Int) -> CGPoint
    ) {
        var context = context
        let bomb = round.bomb
        var point: CGPoint?

        if let plantTick = bomb.plantTick, tick >= plantTick, let x = bomb.x, let y = bomb.y {
            point = pixel(x, y)
        } else if let gamePoint = interpolation.point(x: bomb.trackX, y: bomb.trackY) {
            point = pixel(Int(gamePoint.x.rounded()), Int(gamePoint.y.rounded()))
        }

        guard let point else { return }
        let size: CGFloat = 8
        let rect = CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)
        context.fill(Path(rect), with: .color(.red))
        context.stroke(Path(rect), with: .color(.white), lineWidth: 1)
    }

    /// Recent kills (the last ~2 seconds of game time): a killer-victim line between their
    /// positions at the kill tick.
    private func drawRecentKills(context: GraphicsContext, tick: Int, pixel: (Int, Int) -> CGPoint) {
        var context = context
        let fadeWindow = max(match.tickRate * 2, 1)
        for kill in round.events.kills where kill.tick <= tick && tick - kill.tick <= fadeWindow {
            guard let teamOpacity = layers.killOpacity(
                killerTeam: team(of: kill.killer), victimTeam: team(of: kill.victim)
            ) else { continue }
            guard let killerPoint = position(playerIndex: kill.killer, atTick: kill.tick, pixel: pixel),
                  let victimPoint = position(playerIndex: kill.victim, atTick: kill.tick, pixel: pixel) else {
                continue
            }
            let progress = Double(tick - kill.tick) / Double(fadeWindow)
            var line = Path()
            line.move(to: killerPoint)
            line.addLine(to: victimPoint)
            context.opacity = (1 - progress) * teamOpacity
            context.stroke(line, with: .color(.red), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
            context.opacity = 1
        }
    }

    private func position(playerIndex: Int, atTick tick: Int, pixel: (Int, Int) -> CGPoint) -> CGPoint? {
        guard round.tracks.indices.contains(playerIndex) else { return nil }
        let track = round.tracks[playerIndex]
        let index = min(max(0, (tick - round.startTick) / 4), max(track.x.count - 1, 0))
        guard track.x.indices.contains(index) else { return nil }
        return pixel(track.x[index], track.y[index])
    }

    /// Side of the player in this round; `nil` for the world (`-1`) and players without data.
    private func team(of playerIndex: Int) -> Team? {
        round.teams.indices.contains(playerIndex) ? round.teams[playerIndex] : nil
    }

    private func isBlinded(playerIndex: Int, tick: Int) -> Bool {
        round.events.blinds.contains { blind in
            guard blind.victim == playerIndex else { return false }
            let endTick = blind.tick + (blind.durationMs * match.tickRate) / 1000
            return tick >= blind.tick && tick <= endTick
        }
    }

    // MARK: - Controls and timeline

    private var controls: some View {
        VStack(spacing: 8) {
            timeline
            HStack {
                Button {
                    clock.togglePlay()
                } label: {
                    Image(systemName: clock.isPlaying ? "pause.fill" : "play.fill")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("replay-play-pause")
                .accessibilityLabel(clock.isPlaying ? "Pause" : "Play")

                Picker("Speed", selection: Binding(get: { clock.speed }, set: { clock.speed = $0 })) {
                    ForEach(ReplayClock.Speed.allCases) { speed in
                        Text(speed.label).tag(speed)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var timeline: some View {
        let range = Double(round.startTick)...Double(max(round.endTick, round.startTick + 1))
        return ZStack(alignment: .leading) {
            GeometryReader { geometry in
                ForEach(Array(eventMarks.enumerated()), id: \.offset) { _, mark in
                    let fraction = (Double(mark.tick) - range.lowerBound) / (range.upperBound - range.lowerBound)
                    Circle()
                        .fill(mark.color)
                        .frame(width: 6, height: 6)
                        .position(x: geometry.size.width * CGFloat(fraction), y: 4)
                }
            }
            .frame(height: 10)
            .offset(y: -14)
            // Decorative marks over the slider; the slider itself gives VoiceOver the position.
            .accessibilityHidden(true)

            Slider(
                value: Binding(
                    get: { Double(clock.tick) },
                    set: { clock.seek(toTick: Int($0.rounded())) }
                ),
                in: range
            )
        }
    }

    private struct EventMark {
        let tick: Int
        let color: Color
    }

    private var eventMarks: [EventMark] {
        var marks = round.events.kills.map { EventMark(tick: $0.tick, color: .red) }
        if let freezeEndTick = round.freezeEndTick {
            marks.append(EventMark(tick: freezeEndTick, color: .green))
        }
        if let plantTick = round.bomb.plantTick {
            marks.append(EventMark(tick: plantTick, color: .yellow))
        }
        if let defuseEndTick = round.bomb.endTick, round.bomb.endType == .defused {
            marks.append(EventMark(tick: defuseEndTick, color: .blue))
        }
        return marks
    }

    // MARK: - Game timer

    /// In-game timer (freeze time, round, bomb); not shown without the data (an old match).
    @ViewBuilder
    private var timerBadge: some View {
        if let reading = GameClock.reading(round: round, tick: clock.tick) {
            HStack(spacing: 4) {
                if reading.phase == .bomb {
                    Image(systemName: "bolt.square.fill").accessibilityHidden(true)
                }
                Text(reading.text)
                    .font(.title3.monospacedDigit().weight(.bold))
            }
            .foregroundStyle(reading.phase == .bomb ? Color.red : (reading.phase == .freeze ? .secondary : .primary))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(timerAccessibilityLabel(reading))
            .accessibilityIdentifier("replay-timer")
        }
    }

    private func timerAccessibilityLabel(_ reading: ClockReading) -> String {
        switch reading.phase {
        case .freeze: return "Freeze time, \(reading.text)"
        case .live: return "Time left in round \(reading.text)"
        case .bomb: return "Time to bomb explosion \(reading.text)"
        }
    }

    // MARK: - Kill feed

    /// Over the radar (top right corner, `ZStack` in `body`), takes no separate
    /// space in the layout.
    private var killFeed: some View {
        let recent = round.events.kills
            .filter { $0.tick <= clock.tick }
            .suffix(5)
            .reversed()

        return VStack(alignment: .trailing, spacing: 4) {
            ForEach(Array(recent.enumerated()), id: \.offset) { _, kill in
                HStack(spacing: 4) {
                    Text(playerName(kill.killer))
                        .foregroundStyle(teamColor(for: kill.killer))
                    Image(systemName: WeaponNames.icon(kill.weapon(in: match)).rawValue)
                        .font(.caption2)
                        .accessibilityHidden(true)
                    Text("[\(WeaponNames.displayName(kill.weapon(in: match)))]")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if kill.flags & Kill.headshot != 0 {
                        Image(systemName: "staroflife.fill")
                            .font(.caption2)
                            .accessibilityHidden(true)
                    }
                    Text(playerName(kill.victim))
                        .foregroundStyle(teamColor(for: kill.victim))
                }
                .font(.caption)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(killAccessibilityLabel(kill))
            }
        }
    }

    private func killAccessibilityLabel(_ kill: Kill) -> String {
        let weapon = WeaponNames.displayName(kill.weapon(in: match))
        let headshot = kill.flags & Kill.headshot != 0 ? ", headshot" : ""
        return "\(playerName(kill.killer)) killed \(playerName(kill.victim)) with \(weapon)\(headshot)"
    }

    /// Colour of the player's team in this round (as the dot on the radar); `nil` (the world, no data
    /// about the side) leaves the default colour.
    private func teamColor(for playerIndex: Int) -> Color {
        guard round.teams.indices.contains(playerIndex), let team = round.teams[playerIndex] else {
            return .primary
        }
        return team == .t ? .orange : .blue
    }

    // MARK: - Legend

    private struct LegendRow: Identifiable {
        let id = UUID()
        let swatch: AnyView
        let text: String
    }

    private func legendDot(_ color: Color) -> AnyView {
        AnyView(Circle().fill(color).frame(width: 12, height: 12).accessibilityHidden(true))
    }

    private func legendIcon(_ name: String) -> AnyView {
        AnyView(
            Image(systemName: name)
                .font(.system(size: 11))
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
        )
    }

    private func legendLine(_ color: Color, dashed: Bool = false) -> AnyView {
        AnyView(
            Rectangle()
                .fill(color)
                .frame(width: 16, height: dashed ? 1 : 2)
                .accessibilityHidden(true)
        )
    }

    private var playerLegendRows: [LegendRow] {
        [
            LegendRow(swatch: legendDot(.orange), text: "Player, T"),
            LegendRow(swatch: legendDot(.blue), text: "Player, CT"),
            LegendRow(swatch: legendIcon("circle.dashed"), text: "Dim dot: dead"),
            LegendRow(swatch: legendLine(.orange), text: "Line from a dot: view direction"),
            LegendRow(swatch: legendIcon("circle.circle"), text: "Yellow ring: flashed"),
            LegendRow(swatch: legendLine(.red, dashed: true), text: "Line: kill (fades out)"),
            LegendRow(swatch: legendIcon(WeaponNames.Icon.gun.rawValue), text: "Weapon kill"),
            LegendRow(swatch: legendIcon("staroflife.fill"), text: "Headshot"),
        ]
    }

    private var grenadeLegendRows: [LegendRow] {
        [
            LegendRow(swatch: legendDot(.red), text: "Bomb (square)"),
            LegendRow(swatch: legendDot(.gray), text: "Smoke grenade / smoke area"),
            LegendRow(swatch: legendDot(.red), text: "HE Grenade"),
            LegendRow(swatch: legendDot(.yellow), text: "Flashbang"),
            LegendRow(swatch: legendDot(.orange), text: "Molotov / incendiary, fire area"),
            LegendRow(swatch: legendDot(.purple), text: "Decoy"),
        ]
    }

    private var timelineLegendRows: [LegendRow] {
        [
            LegendRow(swatch: legendDot(.red), text: "Kill"),
            LegendRow(swatch: legendDot(.green), text: "End of freeze time"),
            LegendRow(swatch: legendDot(.yellow), text: "Bomb planted"),
            LegendRow(swatch: legendDot(.blue), text: "Bomb defused"),
        ]
    }

    private var legend: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Legend").font(.title3.bold())
                ForEach(playerLegendRows) { row in
                    HStack(spacing: 8) {
                        row.swatch
                        Text(row.text).font(.caption)
                    }
                }
                Divider()
                Text("Grenades and bomb").font(.subheadline.bold())
                ForEach(grenadeLegendRows) { row in
                    HStack(spacing: 8) {
                        row.swatch
                        Text(row.text).font(.caption)
                    }
                }
                Divider()
                Text("Timeline marks").font(.subheadline.bold())
                ForEach(timelineLegendRows) { row in
                    HStack(spacing: 8) {
                        row.swatch
                        Text(row.text).font(.caption)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func playerName(_ index: Int) -> String {
        guard index >= 0, let player = match.players.first(where: { $0.index == index }) else {
            return "world"
        }
        return player.name
    }

    private static func loadImage(_ calibration: RadarCalibration) -> UIImage? {
        let name = (calibration.image as NSString).deletingPathExtension
        let ext = (calibration.image as NSString).pathExtension
        guard let path = Bundle.main.path(forResource: name, ofType: ext.isEmpty ? "png" : ext) else {
            return nil
        }
        return UIImage(contentsOfFile: path)
    }
}

private extension Kill {
    /// `weapon` in events is an index in `MatchModel.weapons`, the value there is the game's
    /// internal name (`ak47`), suitable for `WeaponNames`.
    func weapon(in match: MatchModel) -> String {
        match.weapons.indices.contains(weapon) ? match.weapons[weapon] : ""
    }
}
