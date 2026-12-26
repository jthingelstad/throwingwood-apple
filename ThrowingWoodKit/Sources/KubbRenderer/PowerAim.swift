import CoreGraphics
import Foundation
import KubbPitch
import SwiftUI

/// Where a move's targets are, and what a touch on the pitch means (the web's
/// power/hud.js `targetsOf`, `boulderArea`, `spotOk` and `targetAt`). The engine gives a
/// move's places in the view's `frame`; the pitch may be drawn from the other end (the
/// whole-pitch view is the match's own frame), so each is turned to the frame the pieces
/// are shown in, and a chosen spot is turned back before it is sent. A picture only: the
/// engine takes or refuses what is chosen.
struct PowerSpots {
  struct Kubb: Equatable { let id: String; let x, y: Double }
  struct Keep: Equatable { let x, y, r: Double }
  struct Area: Equatable {
    let x0, x1, y0, y1, r: Double
    let keep: [Keep]
    func ok(_ x: Double, _ y: Double) -> Bool {
      if x < x0 || x > x1 || y < y0 || y > y1 { return false }
      return !keep.contains { hypot(x - $0.x, y - $0.y) < $0.r }
    }
  }
  /// The kubbs that may be named, where each stands (or would) as the pitch is shown.
  let kubbs: [Kubb]
  /// The ground a spot may be chosen on, as the pitch is shown; nil for a move of kubbs.
  let area: Area?
  /// The places are shown turned half round from the frame the engine gave them in.
  let turned: Bool

  /// `frame`: the Power view's. `shown`: the frame the scene's pieces are in.
  init(_ move: PowerScore.Move, frame: String, shown: String, items: [Piece] = []) {
    let turned = (frame == "B") != (shown == "B")
    self.turned = turned
    let length = PitchField.plain.length
    func turn(_ x: Double, _ y: Double) -> (x: Double, y: Double) { turned ? (-x, length - y) : (x, y) }
    switch move.targets {
    case .pieces(let list):
      kubbs = list.map { t in
        // a kubb on the pitch is ringed where it is drawn
        if let piece = items.first(where: { $0.id == t.kubb }) { return Kubb(id: t.kubb, x: piece.x, y: piece.y) }
        let p = turn(t.x, t.y)
        return Kubb(id: t.kubb, x: p.x, y: p.y)
      }
      area = nil
    case .area(let a):
      let p = turn(a.x0, a.y0), q = turn(a.x1, a.y1)
      kubbs = []
      area = Area(
        x0: min(p.x, q.x), x1: max(p.x, q.x), y0: min(p.y, q.y), y1: max(p.y, q.y), r: a.r,
        keep: a.keep.map { k in
          let at = turn(k.x, k.y)
          return Keep(x: at.x, y: at.y, r: k.r + a.r)
        })
    case nil:
      kubbs = []
      area = nil
    }
  }

  /// A spot of the shown pitch in the frame the engine asked in, to the centimetre.
  func sent(_ x: Double, _ y: Double) -> CGPoint {
    let p = turned ? (-x, PitchField.plain.length - y) : (x, y)
    return CGPoint(x: (p.0 * 100).rounded() / 100, y: (p.1 * 100).rounded() / 100)
  }

  /// The kubb a touch at `point` means: the nearest within `reach` pt, as each is drawn.
  func kubb(at point: CGPoint, reach: Double, project: (Kubb) -> CGPoint?) -> Kubb? {
    var best: Kubb?, near = reach
    for kubb in kubbs {
      guard let p = project(kubb) else { continue }
      let d = hypot(p.x - point.x, p.y - point.y)
      if d < near { (best, near) = (kubb, d) }
    }
    return best
  }

  /// A grid of spots over the area for a keyboard or a controller, the ones that look free.
  func steps(columns: Int = 5, rows: Int = 3) -> [Keep] {
    guard let a = area else { return [] }
    var out: [Keep] = []
    for row in 0..<rows {
      for column in 0..<columns {
        let x = a.x0 + (a.x1 - a.x0) * (Double(column) + 0.5) / Double(columns)
        let y = a.y0 + (a.y1 - a.y0) * (Double(row) + 0.5) / Double(rows)
        if a.ok(x, y) { out.append(Keep(x: x, y: y, r: a.r)) }
      }
    }
    return out
  }
}

/// Power's tray of moves, and the move being put on the pitch, if one is.
@MainActor @Observable final class PowerPick {
  /// The tray is out.
  private(set) var open = false
  /// The move aimed.
  private(set) var id: String?
  /// The moves just come within reach are named on the meter (PowerMoments.swift).
  var naming = false
  /// The finger or the pointer, on the screen.
  var at: CGPoint?
  /// Why the engine refused the last spot.
  var words: String?
  /// The sentences said so far in this game.
  var tips = PowerTips()
  /// The whole pitch stays up a moment to show where a move went.
  private(set) var looking = false
  /// The camera the pitch is drawn through meanwhile (WholePitch), which the rings and a
  /// touch go through too.
  private(set) var camera: Camera?
  /// A move is aimed, or the look at a placed one is up.
  var aiming: Bool { id != nil || looking }
  @ObservationIgnored private var after: Task<Void, Never>?
  @ObservationIgnored private var then: (() -> Void)?

  /// The tray out, on this player's throw: no throw starts while it is.
  func show(_ game: HandGame) {
    try? game.interrupt()
    game.spotting = true
    open = true
  }

  /// The tray away, back to the throw.
  func close(_ game: HandGame) {
    open = false
    if !aiming { game.spotting = false }
  }

  /// A move from the tray that goes on the pitch: the tray goes, the whole pitch shows.
  func begin(_ move: PowerScore.Move, in game: HandGame) {
    after?.cancel()
    (id, at, words, looking, open) = (move.id, nil, nil, false, false)
    game.spotting = true
  }

  /// Back to the throw's own view; `tray`: to the tray again, as Cancel goes on the web.
  func end(_ game: HandGame, tray: Bool = false) {
    after?.cancel()
    (id, at, words, looking, then) = (nil, nil, nil, false, nil)
    camera = nil
    game.board.whole = nil
    open = tray
    game.spotting = tray
  }

  /// Escape, or a controller's back: whether Power took it.
  func back(_ game: HandGame) -> Bool {
    if looking { end(game) } else if id != nil { end(game, tray: true) } else if open { close(game) } else { return false }
    return true
  }

  /// The whole pitch on a screen of `size`, as the web shows it while a move is aimed.
  func widen(_ game: HandGame, size: CGSize, safe: ScreenInsets) {
    let board = game.board
    // a Mac and an iPad show it already, fitted by the board's own size: the picture stays still
    camera = board.fittedWhole == nil ? WholePitch.camera(size: size, safe: safe, scene: board.scene) : nil
    board.whole = camera
  }

  /// A placed move is seen where it went for a moment, or until the player does anything;
  /// `then` runs when that is over.
  func placed(in game: HandGame, then: @escaping () -> Void) {
    (id, at, words) = (nil, nil, nil)
    looking = true
    self.then = then
    let wait = Int(PowerLook.tune("look"))
    after = Task { @MainActor [weak self, weak game] in
      try? await Task.sleep(for: .milliseconds(wait))
      guard !Task.isCancelled, let self, let game, self.looking else { return }
      let then = self.then
      self.end(game)
      then?()
    }
  }
}

/// Aiming a move on the pitch (the web's power/hud.js `startAim`): the whole pitch shows,
/// the kubbs that may be named are ringed or the ground that may be chosen is lit, and a
/// tap chooses. Cancel goes back to the tray.
struct PowerAim: View {
  let game: HandGame
  let pick: PowerPick
  /// The foot of the score, on the screen.
  let top: CGFloat
  /// A move was bought, or the look at it is over: the game's words are read again.
  let done: () -> Void
  var mark: PowerMark?
  @Environment(\.accessibilityReduceMotion) private var reduced

  private var move: PowerScore.Move? { pick.id.flatMap { id in game.power?.moves.first { $0.id == id } } }

  var body: some View {
    GeometryReader { area in
      let size = area.size, safe = area.safeAreaInsets
      ZStack(alignment: .top) {
        if let move, let power = game.power {
          let scene = game.board.scene
          let spots = PowerSpots(move, frame: power.frame, shown: scene.wide ? "A" : scene.frameSide ?? power.frame, items: scene.items)
          let projection = scene.projection(size, pick.camera ?? game.board.shownCamera)
          TimelineView(.animation(paused: reduced)) { time in
            let pulse = reduced ? 0.5 : 0.5 + 0.5 * sin(time.date.timeIntervalSinceReferenceDate * 5)
            Canvas { context, _ in draw(&context, spots, projection, pulse) }
          }
          .contentShape(Rectangle())
          #if !os(tvOS)
          .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
              .onChanged { pick.at = $0.location }
              .onEnded { choose($0.location, move, spots, projection) })
          .onContinuousHover(coordinateSpace: .local) { phase in
            if case .active(let p) = phase { pick.at = p } else { pick.at = nil }
          }
          #endif
          .accessibilityHidden(true)
          keys(move, spots, projection)
          // where the web asks: 126 px under the score on a tall screen, right under it on a wide one
          ask(move).padding(.top, max(top, safe.top) + (size.height > size.width * 1.05 ? 126 : 8)).padding(.horizontal, 10)
        } else {
          // the look at a placed move: anything the player does ends it
          Color.clear.contentShape(Rectangle()).onTapGesture { pick.end(game); done() }.accessibilityHidden(true)
        }
      }
      .onAppear { widen(size, safe) }
      .onChange(of: size) { _, new in if pick.aiming { widen(new, safe) } }
    }
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("hand.pick")
    // the turn is over, or the move was taken some other way: nothing is left to aim
    .onChange(of: move?.ok) { _, ok in
      if pick.id != nil, ok != true {
        pick.end(game)
        done()
      }
    }
    .onDisappear { if pick.aiming { pick.end(game) } }
  }

  private func widen(_ size: CGSize, _ safe: EdgeInsets) {
    pick.widen(game, size: size, safe: ScreenInsets(top: safe.top, left: safe.leading, bottom: safe.bottom, right: safe.trailing))
  }

  private func buy(_ move: PowerScore.Move, kubb: String? = nil, at point: CGPoint? = nil) {
    do {
      try game.buy(move.id, kubb: kubb, at: point)
      pick.placed(in: game, then: done)
      done()
    } catch {
      // aimed at the wrong spot: say why and leave the aim up for another
      pick.words = gameText("\(PowerMoves.why(game.refusal, id: move.id)). Try again")
    }
  }

  private func choose(_ point: CGPoint, _ move: PowerScore.Move, _ spots: PowerSpots, _ projection: PitchProjection) {
    pick.at = nil
    if spots.area != nil {
      // the colour under the finger is a hint: whether it may stand there is the engine's say
      guard let ground = projection.ground(point) else { return }
      buy(move, at: spots.sent(ground.x, ground.y))
    } else if let kubb = spots.kubb(at: point, reach: PowerLook.tune("pick"), project: { projection.project(V3($0.x, $0.y, 0.08)) }) {
      buy(move, kubb: kubb.id)
    }
  }

  private func circle(_ projection: PitchProjection, _ x: Double, _ y: Double, _ r: Double) -> Path {
    var path = Path()
    let n = 28
    for i in 0..<n {
      let t = Double(i) / Double(n) * 2 * .pi
      guard let p = projection.project(projection.surfacePoint(V3(x + cos(t) * r, y + sin(t) * r, 0))) else { return Path() }
      if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    path.closeSubpath()
    return path
  }

  private func draw(_ context: inout GraphicsContext, _ spots: PowerSpots, _ projection: PitchProjection, _ pulse: Double) {
    let ink = PowerLook.ink
    if let a = spots.area {
      var half = Path()
      let corners = [(a.x0, a.y0), (a.x1, a.y0), (a.x1, a.y1), (a.x0, a.y1)]
        .compactMap { projection.project(projection.surfacePoint(V3($0.0, $0.1, 0))) }
      if corners.count == 4 {
        half.addLines(corners)
        half.closeSubpath()
        var lit = context
        // the half, less a circle round each thing it must keep clear of
        for k in a.keep {
          var hole = half
          hole.addPath(circle(projection, k.x, k.y, k.r))
          lit.clip(to: hole, style: FillStyle(eoFill: true))
        }
        lit.fill(half, with: .color(PowerLook.color("area")))
      }
      if let at = pick.at, let ground = projection.ground(at) {
        let spot = circle(projection, ground.x, ground.y, a.r)
        context.fill(spot, with: .color(PowerLook.color(a.ok(ground.x, ground.y) ? "pickOk" : "pickBad")))
        context.stroke(spot, with: .color(ink), lineWidth: 2.4)
      }
    }
    let on = pick.at.flatMap { at in
      spots.kubb(at: at, reach: PowerLook.tune("pick")) { projection.project(V3($0.x, $0.y, 0.08)) }
    }
    for kubb in spots.kubbs {
      let chosen = kubb == on
      let ring = circle(projection, kubb.x, kubb.y, chosen ? 0.34 : 0.24 + 0.05 * pulse)
      context.stroke(ring, with: .color(ink), style: StrokeStyle(lineWidth: 7, lineJoin: .round))
      context.stroke(ring, with: .color(chosen ? PowerLook.gold : PowerLook.paper), style: StrokeStyle(lineWidth: 3.4, lineJoin: .round))
    }
  }

  /// Each kubb, or a grid of free spots: what a keyboard or a controller steps between, and
  /// what Voice Control and Switch Control can name. A touch goes through to the pitch.
  @ViewBuilder private func keys(_ move: PowerScore.Move, _ spots: PowerSpots, _ projection: PitchProjection) -> some View {
    let name = ScreenWords.shared.label(move.name)
    ForEach(Array(spots.kubbs.enumerated()), id: \.element.id) { i, kubb in
      if let p = projection.project(V3(kubb.x, kubb.y, 0.08)) {
        target(name + " · \(i + 1)", "hand.pick.kubb.\(i)", CGSize(width: 44, height: 56), p) { buy(move, kubb: kubb.id) }
      }
    }
    let steps = spots.steps()
    ForEach(steps.indices, id: \.self) { i in
      if let p = projection.project(projection.surfacePoint(V3(steps[i].x, steps[i].y, 0))) {
        target(name + " · \(i + 1)", "hand.pick.spot.\(i)", CGSize(width: 40, height: 30), p) {
          buy(move, at: spots.sent(steps[i].x, steps[i].y))
        }
      }
    }
  }

  private func target(_ label: String, _ id: String, _ size: CGSize, _ at: CGPoint, _ press: @escaping () -> Void) -> some View {
    Color.clear.frame(width: size.width, height: size.height)
      .overlay { if let mark { mark(false, press) } }
      .accessibilityElement()
      .accessibilityLabel(label)
      .accessibilityAddTraits(.isButton)
      .accessibilityAction(.default, press)
      .accessibilityIdentifier(id)
      .position(at)
      .allowsHitTesting(false)
  }

  private func ask(_ move: PowerScore.Move) -> some View {
    let k = HandScale.of
    let words = Text(pick.words ?? PowerMoves.aim(move))
      .font(.plate(15 * k, .semibold)).foregroundStyle(PowerLook.color("tipWords"))
    return HStack(spacing: 10) {
      PowerIcon(id: move.id, size: 50 * k)
      // as wide as its words, so the icon and CANCEL stand by them; longer words wrap
      ViewThatFits(in: .horizontal) {
        words.fixedSize()
        words.fixedSize(horizontal: false, vertical: true).frame(maxWidth: 330 * k)
      }
      .padding(.horizontal, 13).padding(.vertical, 9)
      .background(PowerLook.color("tip"), in: RoundedRectangle(cornerRadius: 14))
      .accessibilityIdentifier("hand.pick.words")
      Button { pick.end(game, tray: true) } label: {
        Text(gameText("Cancel").uppercased()).font(powerWord(20)).foregroundStyle(PowerLook.ink)
          .lineLimit(1).padding(.horizontal, 16).frame(minHeight: 48 * k)
          .background(PowerLook.color("cancel"), in: Capsule())
          .overlay(Capsule().strokeBorder(PowerLook.ink, lineWidth: 3))
      }
      .buttonStyle(.plain)
      .overlay { if let mark { mark(false) { pick.end(game, tray: true) }.allowsHitTesting(false).accessibilityHidden(true) } }
      .accessibilityIdentifier("hand.pick.cancel")
    }
  }
}
