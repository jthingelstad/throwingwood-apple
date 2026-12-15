import KubbEngine
import KubbRenderer
import SwiftUI

/// The board beside the pitch: whose turn and the score, with the few controls a match
/// needs. It changes with what is happening (a match, a replay, an inspected moment).
struct MatchPanel: View {
  @Bindable var game: Game
  let place: Game.Place
  let switchPlace: () -> Void
  let goHome: () -> Void
  var turnTable: ((Float) -> Void)? = nil
  /// At life size: bring the board to where the person is looking.
  var moveBoard: (() -> Void)? = nil
  @State private var sheet: ScoreSheet?
  @State private var confirmResign = false
  @State private var confirmNew = false

  var body: some View {
    let _ = game.revision
    VStack(alignment: .leading, spacing: 14) {
      // always on the board: life size has no window bar, so this is the way out and the way
      // to bring the board back within reach (the match is kept, as the Digital Crown keeps it)
      HStack(spacing: 10) {
        Spacer()
        if let moveBoard {
          Button(action: moveBoard) { Label("Move board here", systemImage: "arrow.down.forward.and.arrow.up.backward") }
            .accessibilityIdentifier("move-board")
        }
        Button(action: goHome) { Label("Home", systemImage: "house") }
          .accessibilityIdentifier("board-home")
      }
      .font(.callout)
      if let message = game.message {
        Text(message).font(.title3)
        Button("Back") { game.message = nil }
      } else if let sheet {
        sheetView(sheet)
      } else if confirmResign {
        Text("Resign this match? The bot wins.").font(.title2.weight(.semibold))
        HStack(spacing: 12) {
          Button("Keep playing") { confirmResign = false }.buttonStyle(.borderedProminent)
          Button("Resign", role: .destructive) { confirmResign = false; game.resign() }
            .accessibilityIdentifier("confirm-resign")
        }
      } else if confirmNew {
        Text("Start a new match? This one stays kept until the new one starts.").font(.title2.weight(.semibold))
        HStack(spacing: 12) {
          Button("Keep playing") { confirmNew = false }.buttonStyle(.borderedProminent)
          Button("New match") { confirmNew = false; goHome() }
            .accessibilityIdentifier("confirm-new-match")
        }
      } else if let i = game.inspection {
        InspectorControls(game: game, inspection: i, turnTable: turnTable)
      } else if let r = game.replay {
        ReplayControls(game: game, replay: r, life: place == .life)
      } else {
        score
        actions
      }
    }
    .padding(26)
    .frame(width: 560, alignment: .leading)
    .glassBackgroundEffect()
  }

  private var score: some View {
    let b = game.board
    return VStack(alignment: .leading, spacing: 8) {
      Text(b.scene.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        .accessibilityIdentifier("board-scene")
      Text(b.title).font(.system(size: 34, weight: .bold, design: .rounded))
        .accessibilityIdentifier("board-title")
      if !b.teamA.isEmpty {
        HStack(spacing: 14) {
          team(b.teamA, base: b.baseA, tint: Color(color(SceneSkin.day.teamA)), ink: Color(color(SceneSkin.day.onTeamA)))
          team(b.teamB, base: b.baseB, tint: Color(color(SceneSkin.day.teamB)), ink: Color(color(SceneSkin.day.onTeamB)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(b.countsLabel)
      }
      Text(b.line).font(.title2).lineLimit(2)
        .accessibilityIdentifier("board-line")
    }
  }

  /// A team and its kubbs standing, the count on the team's colour (the iPhone's header).
  private func team(_ name: String, base: Int?, tint: Color, ink: Color) -> some View {
    HStack(spacing: 10) {
      if let base {
        Text("\(base)").font(.system(size: 26, weight: .heavy, design: .rounded).monospacedDigit())
          .foregroundStyle(ink)
          .frame(minWidth: 44, minHeight: 44)
          .background(tint, in: .rect(cornerRadius: 10))
      }
      Text(name).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
    }
  }

  @ViewBuilder private var actions: some View {
    let b = game.board
    if game.handsOff, let lines = game.hands.boardLines {
      // the swing cannot be used: why, how to allow it, and the throw that needs no hands
      VStack(alignment: .leading, spacing: 8) {
        ForEach(lines, id: \.self) { Text($0).font(.callout).fixedSize(horizontal: false, vertical: true) }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("hands-off")
    }
    if game.canThrow {
      PressThrow(game: game)
    }
    HStack(spacing: 12) {
      if b.over {
        if let again = game.lastStart {
          Button("Play again") { game.startMatch(scene: again.scene, level: again.level) }.buttonStyle(.borderedProminent)
        }
        Button("Score sheet") { sheet = game.sheet() }
      } else {
        if game.session?.computerTurn == true || game.session?.raiseShowing == true {
          Button("Skip") { game.skipComputer() }.buttonStyle(.borderedProminent)
            .accessibilityIdentifier("skip-computer")
        }
        if game.lastTrack != nil {
          Button("Replay") { game.startReplay() }
        }
        Button("Inspect") { game.inspect() }
        Button(place == .life ? "Tabletop" : "Life-size", action: switchPlace)
          .accessibilityIdentifier("switch-place")
        Menu("More") {
          if game.kind == .match {
            // back to Home, where the scene is chosen; the kept match stays until a new one starts
            Button("New match…") { confirmNew = true }
            Button("Score sheet") { sheet = game.sheet() }
            Button("Resign", role: .destructive) { confirmResign = true }
          } else {
            Menu("Change scene") {
              ForEach(game.scenes, id: \.id) { s in
                Button {
                  game.scene = s.id
                  game.practice(scene: s.id)
                } label: {
                  if s.id == game.session?.spatialLook { Label(s.name, systemImage: "checkmark") } else { Text(s.name) }
                }
              }
            }
            .accessibilityIdentifier("change-scene")
          }
          if let version = game.session?.versionLabel.text { Text(version) }
        }
        .accessibilityIdentifier("more")
      }
    }
  }

  private func sheetView(_ s: ScoreSheet) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Score sheet").font(.title.bold())
      ScrollView {
        Text(s.shown.joined(separator: "\n")).font(.system(.body, design: .monospaced))
          .frame(maxWidth: .infinity, alignment: .leading)
      }.frame(height: 260)
      HStack {
        Button("Back") { sheet = nil }
        ShareLink("Share", item: s.text)
      }
    }
  }
}

/// THROW: the web's timed backswing on three presses (Jamie, 2026-12-14), for anyone who
/// cannot pull and pinch in space, without hand tracking, and for VoiceOver and Switch
/// Control, whose activate is a press. THROW drops the ring on its own (the display by the
/// wood shows it reach the stripes), POWER in the stripes starts the swing, RELEASE on the
/// solid mark throws. The button carries the word for the next press, as the iPhone's does.
struct PressThrow: View {
  let game: Game

  var body: some View {
    let next = game.pressNext
    let lit = next != "THROW"
    Button {
      game.press(at: Game.now)
    } label: {
      Text(next).font(.title2.bold())
        .frame(maxWidth: .infinity, minHeight: 64)
    }
    .buttonStyle(.bordered)
    .tint(lit ? .accentColor : nil)
    .accessibilityIdentifier("press-throw")
    .accessibilityLabel("Throw")
    .accessibilityValue(next)
    .accessibilityHint(HandAccess.pressHow)
  }
}

struct ReplayControls: View {
  let game: Game
  @Bindable var replay: Replay
  let life: Bool

  var body: some View {
    let _ = game.revision
    VStack(alignment: .leading, spacing: 14) {
      Text("The last throw").font(.system(size: 30, weight: .bold, design: .rounded))
      Text(replay.time >= replay.track.duration ? (replay.track.headline ?? "") : String(format: "%.2f s of %.2f s", replay.time, replay.track.duration))
        .font(.title3.monospacedDigit())
        .accessibilityIdentifier("replay-time")
      if life {
        Picker("Watch from", selection: $replay.viewpoint) {
          ForEach(Replay.Viewpoint.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented)
      }
      HStack(spacing: 12) {
        if replay.time >= replay.track.duration {
          Button("Again") { replay.restart() }
        } else {
          Button(replay.playing ? "Pause" : "Play") { replay.playing.toggle() }
            .accessibilityIdentifier("replay-play")
        }
        Toggle("Slow", isOn: $replay.slow).toggleStyle(.button)
        Button("Inspect") { game.inspect() }
        Button("Done") { game.endReplay() }.buttonStyle(.borderedProminent)
          .accessibilityIdentifier("replay-done")
      }
    }
  }
}

struct InspectorControls: View {
  let game: Game
  @Bindable var inspection: Inspection
  let turnTable: ((Float) -> Void)?

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(inspection.at.map { String(format: "Held at %.2f s", $0) } ?? "This position")
        .font(.system(size: 30, weight: .bold, design: .rounded))
        .accessibilityIdentifier("inspector-title")
      HStack {
        Toggle("Shapes", isOn: $inspection.shapes)
        Toggle("Contacts", isOn: $inspection.contacts)
          .accessibilityIdentifier("toggle-contacts")
        Toggle("Path", isOn: $inspection.path)
      }.toggleStyle(.button)
      if let surface = game.session?.spatialSurface {
        SurfaceReadout(surface: surface)
      }
      if let id = inspection.selected, let p = inspection.pieces.first(where: { $0.id == id }) {
        PoseText(piece: p)
      } else {
        Text("Look at a piece and pinch to read its pose.").font(.callout).foregroundStyle(.secondary)
      }
      HStack {
        if let turnTable {
          Button { turnTable(-.pi / 4) } label: { Image(systemName: "rotate.left") }.accessibilityLabel("Turn left")
          Button { turnTable(.pi / 4) } label: { Image(systemName: "rotate.right") }.accessibilityLabel("Turn right")
        }
        Spacer()
        Button("Done") { game.endInspection() }.buttonStyle(.borderedProminent)
          .accessibilityIdentifier("inspector-done")
      }
    }
  }
}

/// A piece's pose exactly as the engine gave it.
struct PoseText: View {
  let piece: SpatialPiece
  var body: some View {
    let e = piece.engine
    VStack(alignment: .leading, spacing: 2) {
      Text("\(piece.kind.capitalized) \(piece.id)\(piece.team.map { " · team \($0)" } ?? "") · \(piece.upright ? "standing" : "lying")")
        .font(.headline)
      Text(String(format: "x %.4f  y %.4f  z %.4f m  (frame %@)", e.x, e.y, e.z, e.frame))
      Text(String(format: "q w %.5f  x %.5f  y %.5f  z %.5f", e.qw, e.qx, e.qy, e.qz))
    }
    .font(.system(.callout, design: .monospaced))
    .accessibilityIdentifier("pose-text")
  }
}

/// A numbered end on a lying kubb: pinch it to stand the kubb on that end.
struct RaiseEndButton: View {
  let game: Game
  let end: SpatialRaiseEnd

  var body: some View {
    Button { game.raise(end: end.index) } label: {
      Text("\(end.index + 1)").font(.system(size: 30, weight: .heavy, design: .rounded))
        .frame(width: 60, height: 60)
    }
    .buttonBorderShape(.circle)
    .opacity(end.ok ? 1 : 0.45)
    .accessibilityLabel("Raise end \(end.index + 1)\(end.ok ? "" : ", not allowed")")
    .accessibilityIdentifier("raise-end-\(end.index + 1)")
  }
}

struct PlaceKubbButton: View {
  let game: Game
  let ok: Bool
  var body: some View {
    Button("Place kubb") { game.placePunishment() }
      .font(.title3.bold())
      .disabled(!ok)
      .accessibilityIdentifier("place-kubb")
  }
}

/// The numbered end `index` of the lying kubb, while there is one to raise.
struct RaiseEndSlot: View {
  let game: Game
  let index: Int
  var body: some View {
    let _ = game.revision
    if let end = game.session?.spatialRaiseEnds.first(where: { $0.index == index }), game.inspection == nil, game.replay == nil {
      RaiseEndButton(game: game, end: end)
    }
  }
}

/// Place kubb, while a punishment kubb waits to be placed.
struct PlaceKubbSlot: View {
  let game: Game
  var body: some View {
    let _ = game.revision
    if let p = game.session?.spatialPunishment, game.inspection == nil, game.replay == nil {
      PlaceKubbButton(game: game, ok: p.ok)
    }
  }
}

/// How the pitch's surface treats wood: the engine's own constants for it.
struct SurfaceReadout: View {
  let surface: Surface
  @State private var numbers: [String: Double]?

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let n = numbers {
        Text("\(surface.name): friction \(f(n["mu"])) · bounce \(f(n["e"])) · rolling \(f(n["roll"], 3))")
          .font(.headline.monospacedDigit())
        let rest = n.keys.filter { !["mu", "e", "roll"].contains($0) }.sorted()
        if !rest.isEmpty {
          Text(rest.map { "\($0) \(f(n[$0], 3))" }.joined(separator: "  "))
            .font(.system(.footnote, design: .monospaced)).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      } else {
        Text(surface.name).font(.headline)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("surface-readout")
    .task(id: surface) { numbers = (try? PieceSpecs.load())?.surfaces[surface.rawValue] }
  }

  private func f(_ v: Double?, _ digits: Int = 2) -> String {
    v.map { String(format: "%.\(digits)f", $0) } ?? "–"
  }
}

/// The coach's line by the wood (Game.coachLine), while there is one.
struct CoachChip: View {
  let game: Game
  var body: some View {
    let _ = game.revision
    let line = game.coachLine
    if !line.isEmpty {
      Text(line)
        .font(.title3.weight(.semibold))
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .glassBackgroundEffect()
        .accessibilityIdentifier("coach")
    }
  }
}

/// The two raise numbers kept apart where the kubb is drawn small (AGENTS.md, RaiseTouch.apart):
/// two points pushed out along the line between them to at least `minimum` apart.
enum RaiseButtons {
  static func apart(_ points: [SIMD3<Float>], minimum: Float) -> [SIMD3<Float>] {
    guard points.count == 2 else { return points }
    let mid = (points[0] + points[1]) / 2
    var d = points[1] - points[0]
    d.y = 0
    let length = simd_length(d)
    guard length < minimum else { return points }
    let dir = length > 1e-5 ? d / length : SIMD3<Float>(1, 0, 0)
    return [mid - dir * minimum / 2, mid + dir * minimum / 2]
  }
}
