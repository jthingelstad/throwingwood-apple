import Foundation
import KubbPitch
import SwiftUI

/// A throw's earnings as they are shown (the web's modes/power/moves.js `payout` and
/// `multiWord`, hud.js `release`): one amount a kubb and one for the baton, the last of a
/// baton that took two or more said with DOUBLE or TRIPLE before it.
enum PowerPay {
  struct Amount: Equatable {
    let side: String
    let amount: Int
    /// "+20", or "DOUBLE +20".
    let text: String
    /// Its type's size, pt, before the screen's scale.
    let size: Double
    /// It lands hard: fifty or more, or a baton that took several.
    let big: Bool
    /// The kubb that paid it, or the baton (`why` "baton").
    let kubb, why: String?
    /// What the other side gets goes under the kubb, the thrower's over it.
    var under: Bool { why == "lost" }
  }

  /// DOUBLE, TRIPLE, FOUR DOWN, FIVE DOWN, then "6 DOWN".
  static func multi(_ n: Int) -> String {
    switch n {
    case ..<2: ""
    case 2: gameText("DOUBLE")
    case 3: gameText("TRIPLE")
    case 4: gameText("FOUR DOWN")
    case 5: gameText("FIVE DOWN")
    default: gameText("\(n) DOWN")
    }
  }

  /// An amount's type: the web's sizes for 10, 20 and 50, between and beyond by its rule.
  static func size(_ amount: Int) -> Double {
    PowerLook.file?.sizes?[String(amount)] ?? 25 + min(26, Double(amount) * 0.4)
  }

  static func amounts(_ events: [PowerEvent]) -> [Amount] {
    let earns = events.filter { $0.kind == "earn" && ($0.amount ?? 0) > 0 }
    let felled = earns.filter { ["field", "base", "baseline"].contains($0.why ?? "") }.count
    let extra = earns.lastIndex { $0.why == "extra" }
    return earns.enumerated().map { i, e in
      let amount = e.amount ?? 0
      let word = i == extra ? multi(felled) : ""
      return Amount(
        side: e.side ?? "A", amount: amount, text: word.isEmpty ? "+\(amount)" : "\(word) +\(amount)",
        size: size(amount) + (word.isEmpty ? 0 : 10), big: amount >= 50 || !word.isEmpty, kubb: e.kubb, why: e.why)
    }
  }

  /// The moves whose cost lies in (was, now]: what an earning just brought within reach,
  /// cheapest first (moves.js `reached`).
  static func reached(_ moves: [PowerScore.Move], was: Int, now: Int) -> [PowerScore.Move] {
    moves.filter { $0.cost > was && $0.cost <= now }.sorted { $0.cost < $1.cost }
  }

  /// The next move to save for: the cheapest one still out of reach (moves.js `nextUp`).
  static func next(_ moves: [PowerScore.Move], have: Int) -> PowerScore.Move? {
    moves.filter { $0.cost > have }.min { $0.cost < $1.cost }
  }

  /// Easing, the web's `smooth`.
  static func smooth(_ u: Double) -> Double { u * u * (3 - 2 * u) }

  /// Where a flying amount is `t` seconds after it appeared, and how large: it pops up
  /// over what paid it, stands, then arcs to the meter (hud.js `step`). Nil once it is in.
  static func flight(_ t: Double, from: CGPoint, to: CGPoint, reduced: Bool) -> (at: CGPoint, scale: Double)? {
    let rise = PowerLook.tune("rise"), fly = PowerLook.tune("fly")
    guard t >= 0, t < rise + fly else { return nil }
    let u = reduced ? 0 : smooth(max(0, (t - rise) / fly))
    let pop = min(1, t / 0.12)
    let x = from.x + (to.x - from.x) * u
    let y = from.y + (to.y - from.y) * u - sin(.pi * u) * 46 - pop * 8
    return (CGPoint(x: x, y: y), (0.5 + 0.5 * pop + 0.18 * sin(.pi * pop)) * (1 - 0.45 * u))
  }
}

/// What a view's events show over the pitch: the amounts on their way to the meter, and a
/// purchase called out (your own by what it does, the other side's by what it cost).
@MainActor @Observable final class PowerMoments {
  struct Flight: Identifiable {
    let id: Int
    let amount: PowerPay.Amount
    let start: Date
    var from: CGPoint
  }
  struct Call: Equatable {
    let move, side, small, name: String
    let born: Date
  }
  /// A move an earning brought within reach, named at its price on the meter.
  struct Got: Identifiable, Equatable {
    let id, name: String
    let cost: Int
  }
  private(set) var flights: [Flight] = []
  private(set) var call: Call?
  private(set) var got: [Got] = []
  @ObservationIgnored private var next = 0
  @ObservationIgnored private var gone: Task<Void, Never>?
  @ObservationIgnored private var named: Task<Void, Never>?

  /// A new view's events. `spot`: where an amount starts, on the screen; `names`: the
  /// sides' names as shown.
  func release(
    _ power: PowerScore, me: String, size: CGSize, tall: Bool, low: Bool, name: (String) -> String?,
    spot: (PowerPay.Amount) -> CGPoint?, now: Date = Date()
  ) {
    let events = power.events?.list ?? []
    let stagger = PowerLook.tune("stagger")
    var fresh: [Flight] = []
    for (i, amount) in PowerPay.amounts(events).enumerated() {
      let half = Double(amount.text.count) * amount.size * 0.28 + 8
      let p = spot(amount) ?? CGPoint(x: size.width / 2, y: size.height * 0.42)
      let from = CGPoint(
        x: max(half, min(size.width - half, max(40, min(size.width - 70, p.x)))), y: max(90, min(size.height - 90, p.y)))
      fresh.append(Flight(id: next, amount: amount, start: now.addingTimeInterval(Double(i) * stagger), from: from))
      next += 1
    }
    // the amounts of one place stand over one another
    let roof: Double = tall ? 236 : low ? 70 : 90
    var piles: [String: [Int]] = [:]
    for (i, f) in fresh.enumerated() { piles["\(Int((f.from.x / 90).rounded()))\(f.amount.under ? "u" : "")", default: []].append(i) }
    for (key, pile) in piles {
      let under = key.hasSuffix("u")
      let high = pile.reduce(0) { $0 + fresh[$1].amount.size + 2 }
      var y = fresh[pile[0]].from.y + (under ? 34 : -18)
      if !under { y = max(y, min(roof + high, size.height - 120)) }
      for i in pile {
        fresh[i].from.y = y
        y += (under ? 1 : -1) * (fresh[i].amount.size + 2)
      }
    }
    flights.removeAll { now.timeIntervalSince($0.start) > 2 }
    flights += fresh
    // what this throw brought within reach: the last three, named once the amounts are in
    let mine = power.power[me] ?? 0
    let earned = fresh.filter { $0.amount.side == me }.reduce(0) { $0 + $1.amount.amount }
    let reach = earned > 0 && !events.contains { $0.kind == "buy" } ? PowerPay.reached(power.moves, was: mine - earned, now: mine).suffix(3) : []
    named?.cancel()
    got = []
    if !reach.isEmpty {
      let wait = Double(fresh.count - 1) * stagger + PowerLook.tune("rise") + PowerLook.tune("fly")
      let tiles = reach.map { Got(id: $0.id, name: ScreenWords.shared.label($0.name), cost: $0.cost) }
      named = Task { @MainActor [weak self] in
        try? await Task.sleep(for: .milliseconds(Int(wait * 1000)))
        guard !Task.isCancelled, let self else { return }
        self.got = tiles
        try? await Task.sleep(for: .milliseconds(Int(PowerLook.tune("got") * 1000)))
        guard !Task.isCancelled else { return }
        self.got = []
      }
    }
    for e in events where e.kind == "buy" {
      guard let id = e.move, let side = e.side else { continue }
      let own = side == me
      // (what `armed` shows is on the baton already)
      if own, power.armed == id { continue }
      let move = power.moves.first { $0.id == id }
      let words = ScreenWords.shared
      let small = own ? words.label(move?.words ?? "") : gameText("\(name(side) ?? gameText("The other side")) spent \(e.cost ?? move?.cost ?? 0)")
      call = Call(move: id, side: side, small: small, name: move.map { words.label($0.name) } ?? gameText("Power"), born: now)
      let shown = call
      gone?.cancel()
      gone = Task { @MainActor [weak self] in
        try? await Task.sleep(for: .milliseconds(Int(PowerLook.tune("call"))))
        guard !Task.isCancelled, let self, self.call == shown else { return }
        self.call = nil
      }
    }
  }

  /// The amounts that are in the meter are forgotten.
  func settle(_ now: Date) {
    let life = PowerLook.tune("rise") + PowerLook.tune("fly")
    if flights.contains(where: { now.timeIntervalSince($0.start) >= life }) {
      flights.removeAll { now.timeIntervalSince($0.start) >= life }
    }
  }
}

/// Power's moments over the pitch (the web's power/hud.js): what a throw earned flies from
/// the kubb that paid it to the side's meter, a baton that took several says DOUBLE or
/// TRIPLE, and a purchase is called out in the middle. It takes no touch.
struct PowerCalls: View {
  let power: PowerScore
  let me: String
  let game: HandGame
  /// The foot of the score, on the screen.
  let foot: CGFloat
  let names: [String: String]
  /// Nothing is in the air: the baton in hand shows the move it carries, to both sides.
  let still: Bool
  /// Told while moves are named, as the next one's disc makes way for them.
  let pick: PowerPick
  @State private var moments = PowerMoments()
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    GeometryReader { area in
      let size = area.size, box = area.frame(in: .global)
      let shape = PowerShape(size)
      ZStack(alignment: .topLeading) {
        if !moments.flights.isEmpty {
          TimelineView(.animation) { time in
            ZStack(alignment: .topLeading) {
              ForEach(moments.flights) { f in
                let t = time.date.timeIntervalSince(f.start)
                if let at = PowerPay.flight(t, from: f.from, to: tip(f.amount.side, box: box, shape: shape), reduced: reduced) {
                  amount(f.amount).scaleEffect(at.scale).position(at.at)
                }
              }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onChange(of: time.date) { _, now in moments.settle(now) }
          }
        }
        // the move this baton carries, beside the hand (hud.js `drawArmed`)
        if let id = power.armed, still {
          let hand = game.board.scene.arc?.first.flatMap { game.board.scene.projection(size, game.board.shownCamera).project($0) }
          let under: CGFloat = shape == .tall ? 206 : shape == .low ? 164 : 150
          let x = max(150, min(size.width - 110, (hand?.x ?? size.width / 2) - 64))
          let y = max(120, min(size.height - under, (hand?.y ?? size.height) - 30))
          TimelineView(.animation(paused: reduced)) { time in
            PowerArmed(id: id, moves: power.moves).position(x: x, y: y + 45 + (reduced ? 0 : sin(time.date.timeIntervalSinceReferenceDate * 2.6) * 3))
          }
          .transition(reduced ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
        }
        // the moves an earning brought within reach, each at its price on the meter (hud.js `name`)
        if !moments.got.isEmpty, !game.spotting {
          let dock = PowerLayer.place(box: box, foot: foot, shape: shape)
          let tops = heights(moments.got, floor: size.height - dock.low - 36 - 8, tall: dock.tall)
          ForEach(Array(moments.got.enumerated()), id: \.element.id) { i, tile in
            reachable(tile)
              .offset(x: dock.lead + 46 + 7 + 24 + 8, y: tops[i])
              .transition(reduced ? .opacity : .asymmetric(
                insertion: .scale(scale: 0.3, anchor: .leading).combined(with: .opacity).animation(.spring(duration: 0.28, bounce: 0.4).delay(Double(i) * 0.12)),
                removal: .scale(scale: 0.4, anchor: .leading).combined(with: .opacity)))
          }
        }
        if let call = moments.call {
          PowerCalled(call: call, wide: size.width)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .padding(.top, shape == .tall ? max(size.height * 0.27, 268) : size.height * (shape == .low ? 0.30 : 0.27))
            .id(call.born)
            .transition(reduced ? .opacity : .asymmetric(insertion: .scale(scale: 0.6).combined(with: .opacity), removal: .offset(y: -14).combined(with: .opacity)))
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .animation(reduced ? nil : .spring(duration: 0.3, bounce: 0.35), value: moments.call)
      .animation(reduced ? nil : .easeOut(duration: 0.25), value: moments.got)
      .animation(reduced ? nil : .spring(duration: 0.42, bounce: 0.4), value: power.armed)
      .onChange(of: moments.got.isEmpty, initial: true) { _, none in pick.naming = !none }
      .onChange(of: PowerAction(power)) { _, _ in
        let scene = game.board.scene
        let projection = scene.projection(size, game.board.shownCamera)
        moments.release(power, me: me, size: size, tall: shape == .tall, low: shape == .low, name: { names[$0] }) { amount in
          let piece = amount.kubb.flatMap { id in scene.items.first { $0.id == id } } ?? scene.items.last { $0.kind == "baton" }
          return piece.flatMap { projection.project(V3($0.x, $0.y, projection.height($0.x, $0.y) + 0.12)) }
        }
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(moments.call == nil && power.armed == nil)
  }

  /// The top of a side's power in its tube, where an amount lands (PowerLayer's layout).
  private func tip(_ side: String, box: CGRect, shape: PowerShape) -> CGPoint {
    let dock = PowerLayer.place(box: box, foot: foot, shape: shape)
    let mine = side == me
    let level = min(1, max(0, Double(power.power[side] ?? 0) / Double(max(1, power.cap))))
    return CGPoint(x: dock.lead + (mine ? 23 : 46 + 7 + 16), y: box.height - dock.low - 36 - 8 - dock.tall * level)
  }

  private func amount(_ a: PowerPay.Amount) -> some View {
    let size = a.size * HandScale.of
    return HStack(spacing: 1) {
      PowerInk(text: a.text, font: powerFlying(size), edge: 3)
      if let bolt = PowerLook.icon("bolt-plain") {
        Image(decorative: bolt, scale: 1).resizable().renderingMode(.template).interpolation(.high)
          .foregroundStyle(powerTeam(a.side))
          .frame(width: size * 0.86, height: size * 0.86)
      }
    }
    .fixedSize()
  }

  /// Each tile's top: at its price on the tube, at least 50 pt over the one before, never
  /// over the score.
  private func heights(_ tiles: [PowerMoments.Got], floor: CGFloat, tall: CGFloat) -> [CGFloat] {
    var y = CGFloat.infinity
    return tiles.map { tile in
      let at = floor - tall * CGFloat(tile.cost) / CGFloat(max(1, power.cap)) - 23
      y = max(120, min(at, y - 50))
      return y
    }
  }

  private func reachable(_ tile: PowerMoments.Got) -> some View {
    HStack(spacing: 6) {
      PowerIcon(id: tile.id, size: 33)
        .padding(4)
        .background(PowerLook.gold, in: Circle())
        .overlay(Circle().strokeBorder(PowerLook.ink, lineWidth: 2.5))
      PowerInk(text: tile.name, font: powerFlying(25 * HandScale.of), edge: 3)
    }
    .fixedSize()
    .accessibilityHidden(true)
  }
}

/// What tells one action's events from the last's, though they read the same.
struct PowerAction: Equatable {
  let events: [PowerEvent]
  let earned, spent: [Int]
  init(_ power: PowerScore) {
    events = power.events?.list ?? []
    earned = ["A", "B"].map { power.totals?[$0]?.earned ?? 0 }
    spent = ["A", "B"].map { power.totals?[$0]?.spent ?? 0 }
  }
}

/// A disc with the icon of the move the baton in hand carries, over its name.
struct PowerArmed: View {
  let id: String
  let moves: [PowerScore.Move]
  var scale: CGFloat = HandScale.of
  var body: some View {
    let move = moves.first { $0.id == id }
    return VStack(spacing: 2) {
      PowerIcon(id: id, size: 48)
        .padding(6)
        .background(PowerLook.paper, in: Circle())
        .overlay(Circle().strokeBorder(PowerLook.ink, lineWidth: 3))
      PowerInk(text: move.map { ScreenWords.shared.label($0.name) } ?? gameText("Power"), font: powerFlying(21 * scale), edge: 2.5)
    }
    .fixedSize()
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("hand.power.armed")
  }
}

/// A purchase called out: the move's icon in its side's colour, who spent what, its name.
struct PowerCalled: View {
  let call: PowerMoments.Call
  let wide: CGFloat
  var scale: CGFloat = HandScale.of
  var body: some View {
    let tone = powerTeam(call.side)
    let type = min(56, max(34, wide * 0.11))
    let disc = PowerIcon(id: call.move, size: 66)
      .padding(9)
      .background(PowerLook.paper, in: Circle())
      .overlay(Circle().strokeBorder(PowerLook.ink, lineWidth: 3.5))
      .padding(5)
      .background(tone, in: Circle())
      .background(Circle().fill(PowerLook.ink).offset(x: 4, y: 4))
    let words = VStack(alignment: .leading, spacing: 3) {
      if !call.small.isEmpty {
        PowerInk(text: call.small, font: .setup(16, .bold), edge: 2, lines: 3)
      }
      PowerInk(text: call.name, font: powerFlying(type * scale), edge: 4.5).minimumScaleFactor(0.6)
    }
    // the two are as wide as their words, so they stand in the middle; words too long for
    // the screen take what there is and wrap
    return ViewThatFits(in: .horizontal) {
      HStack(spacing: 12) { disc; words.fixedSize() }
      HStack(spacing: 12) {
        disc
        words.frame(maxWidth: max(120, wide - 128 - 24), alignment: .leading).fixedSize(horizontal: false, vertical: true)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(call.small.isEmpty ? call.name : "\(call.small). \(call.name)")
    .accessibilityIdentifier("hand.power.call")
  }
}

/// The game's display face at a size that does not follow the reader's text size: a
/// moment over the pitch, sized to the pitch.
func powerFlying(_ size: CGFloat) -> Font { .custom("LondrinaSolid-Black", fixedSize: size) }

/// Paper words with an ink edge all round (the web's `.pw-word`): read over any ground.
struct PowerInk: View {
  let text: String
  let font: Font
  var edge: CGFloat = 3
  var lines = 1
  var body: some View {
    let face = Text(text).font(font).lineLimit(lines).multilineTextAlignment(.leading)
    ZStack {
      ForEach(0..<12, id: \.self) { i in
        let a = Double(i) * .pi / 6
        face.foregroundStyle(PowerLook.ink).offset(x: cos(a) * edge, y: sin(a) * edge)
      }
      .accessibilityHidden(true)  // the edge is the word again, twelve times
      face.foregroundStyle(PowerLook.paper)
    }
    .padding(edge)
  }
}
