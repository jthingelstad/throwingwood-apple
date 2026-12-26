import Foundation
import KubbPitch
import SwiftUI

/// Power's moves as the tray says them (the web's modes/power/moves.js): their order, what
/// buying one leaves or why it cannot be bought, and what to tap while one is aimed. The
/// engine's view says which moves there are, what each costs and whether it may be bought.
enum PowerMoves {
  /// What can be bought first, then the rest, each cheapest first.
  static func order(_ moves: [PowerScore.Move]) -> [PowerScore.Move] {
    moves.enumerated().sorted { a, b in
      if a.element.ok != b.element.ok { return a.element.ok }
      if a.element.cost != b.element.cost { return a.element.cost < b.element.cost }
      return a.offset < b.offset
    }.map(\.element)
  }

  /// Why the engine will not sell a move, or take the spot it was aimed at.
  static func why(_ why: String?, id: String) -> String {
    switch why {
    case "turn": gameText("Not at this point")
    case "armed": gameText("One move a throw")
    case "used" where id == "bonus": gameText("Used up for this turn")
    case "used": gameText("Used up for this game")
    case "out": gameText("Yours is still in play")
    case "full": gameText("No more batons fit")
    case "none": gameText("Nothing to use it on")
    case "own": gameText("Only in your own half")
    case "king": gameText("Too close to the king")
    case "blocked": gameText("A kubb is in the way")
    case "target": gameText("Not there")
    default: gameText("Not right now")
    }
  }

  /// Under a move's price: what buying it leaves, or why it cannot be bought now. `can`:
  /// it is this player's throw.
  static func note(_ move: PowerScore.Move, have: Int, can: Bool) -> String {
    if move.ok { return can ? gameText("leaves \(have - move.cost)") : gameText("On your own throw") }
    if move.cost > have { return gameText("\(move.cost - have) more") }
    return why(move.why, id: move.id)
  }

  /// What to do while `move` is aimed.
  static func aim(_ move: PowerScore.Move) -> String {
    switch move.id {
    case "boulder": gameText("Tap the pitch to set the boulder")
    case "shield": gameText("Tap one of your kubbs to shield it")
    case "heal": gameText("Tap where it should stand")
    default: move.aim == "point" ? gameText("Tap a spot on the pitch") : gameText("Tap a kubb")
    }
  }

  /// The meter, for VoiceOver.
  static func meter(mine: Int, theirs: Int, ready: Bool) -> String {
    gameText("Power: you have \(mine), they have \(theirs).\(ready ? gameText(" Spend it") : "")")
  }
}

/// What marks a button for a keyboard or a controller, and presses it: the game view's own
/// (its HandMarker). Nil where the system moves the focus.
typealias PowerMark = (_ main: Bool, _ press: @escaping () -> Void) -> AnyView

func powerWord(_ size: CGFloat, relativeTo style: Font.TextStyle = .headline) -> Font {
  .custom("LondrinaSolid-Black", size: size * HandScale.of, relativeTo: style)
}

/// How the screen is shaped, as the web's power/hud.js `place` reads it.
enum PowerShape: Equatable {
  case tall, low, wide
  init(_ size: CGSize) { self = size.height > size.width * 1.05 ? .tall : size.height < 460 ? .low : .wide }
  /// The most a meter's tube stands.
  func tube(_ height: CGFloat) -> CGFloat {
    switch self {
    case .tall: max(90, min(270, height * 0.32))
    case .low: max(90, height - 112 - 84)
    case .wide: max(90, min(330, height - 186 - 130))
    }
  }
}

/// The meter as a button, and beside it, while it is open, the tray of moves (the web's
/// power/hud.js dock and tray): the pitch stays in view behind.
struct PowerDock: View {
  let power: PowerScore
  let me: String
  let tall: CGFloat
  /// It is this player's throw: a move may be bought.
  let can: Bool
  let open: Bool
  var shape = PowerShape.tall
  /// The room the tray may take, beside and over the meter.
  let room: CGSize
  /// A wide screen's height, how far the meters' foot is over its foot, and their top.
  var stage: (height: CGFloat, low: CGFloat, top: CGFloat)?
  let toggle: () -> Void
  let buy: (PowerScore.Move) -> Void
  var mark: PowerMark?
  var quiet = false
  /// A sentence beside the meters, low on the screen (PowerTips).
  var tip: String?

  var body: some View {
    let mine = power.power[me] ?? 0, theirs = power.power[me == "A" ? "B" : "A"] ?? 0
    let ready = can && power.moves.contains { $0.ok }
    HStack(alignment: .bottom, spacing: 6) {
      Button(action: toggle) {
        PowerMeters(power: power, me: me, tall: tall, ready: ready || open, open: open, quiet: quiet)
      }
      .buttonStyle(PowerPress())
      .disabled(!can && !open)
      #if canImport(UIKit) && !os(tvOS)
      // the controller's button for it, on the pill's corner (the keyboard has none here)
      .overlay(alignment: .bottomLeading) {
        if ready || open, InputMarks.shared.kind != .keys { InputMark(.moves).offset(x: -10, y: -18) }
      }
      #endif
      .overlay { if open, let mark { mark(false, toggle).allowsHitTesting(false).accessibilityHidden(true) } }
      // its own place: its frame else takes in the tip or the tray beside it, and its middle,
      // where Voice Control presses, is then on them
      .contentShape(.accessibility, Rectangle())
      .accessibilityLabel(PowerMoves.meter(mine: mine, theirs: theirs, ready: ready))
      .accessibilityIdentifier("hand.shop")
      if open {
        // two columns where the screen is low, as the web's
        let wide = shape == .low ? min(600 * HandScale.of, room.width - 110) : min(330 * HandScale.of, room.width - 112)
        let tray = PowerTray(moves: PowerMoves.order(power.moves), have: mine, can: can, columns: shape == .low ? 2 : 1, buy: buy, mark: mark)
          .frame(width: max(180, wide))
        if let stage {
          // on a wide screen from the top of the meters, and higher only as far as the last
          // move needs (the web's hud.js `place`)
          Color.clear.frame(width: max(180, wide), height: 1)
            .overlay(alignment: .bottom) {
              VStack(spacing: 0) {
                Color.clear.frame(minHeight: 12, maxHeight: max(12, stage.top)).layoutPriority(1)
                tray.layoutPriority(2)
                Spacer(minLength: 12)
              }
              .frame(height: stage.height).offset(y: stage.low)
            }
            .transition(.opacity)
        } else {
          tray.frame(maxHeight: max(120, room.height), alignment: .bottom)
            .padding(.bottom, 4)
            .transition(.opacity)
        }
      } else if let tip {
        Text(tip).font(.setup(15, .semibold)).foregroundStyle(PowerLook.paper)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 13).padding(.vertical, 9)
          .background(PowerLook.ink.opacity(0.84), in: RoundedRectangle(cornerRadius: 14))
          .frame(maxWidth: 220 * HandScale.of, alignment: .leading)
          .padding(.leading, 4).padding(.bottom, 4)
          .allowsHitTesting(false)
          .transition(.opacity)
          .accessibilityIdentifier("hand.tip")
      }
    }
  }
}

/// Two sentences, each once a game: what fills the meter, and that it can be spent (the
/// web's power/hud.js `teach`).
struct PowerTips: Equatable {
  var earn = false, spend = false

  /// What to say now; nil: nothing. `ready`: a move can be bought on this throw.
  mutating func say(power: Int, earned: Int, can: Bool, ready: Bool, armed: Bool) -> String? {
    if earned > 0 { earn = true }
    if !earn, can, power == 0 {
      earn = true
      return gameText("Every baton earns power. Kubbs earn more.")
    }
    if !spend, ready, power > 0, !armed {
      (earn, spend) = (true, true)
      return gameText("You have power. Spend it before you throw.")
    }
    return nil
  }
}

/// Power over the pitch: the meters at the left, over the buttons, and while the tray is
/// out a shade over the pitch that a tap closes (the web's power/hud.js `place`).
struct PowerLayer: View {
  let power: PowerScore
  let me: String
  /// It is this player's throw.
  let can: Bool
  let pick: PowerPick
  /// The foot of the score, on the screen.
  let foot: CGFloat
  let game: HandGame
  /// The raising panel has the foot: the meters stand over it, and nothing is bought.
  var panelled = false
  /// The meter was pressed while the tray is away.
  let open: () -> Void
  /// A move that needs no aim was chosen.
  let bought: (String) -> Void
  var mark: PowerMark?
  @State private var tip: String?
  @State private var saying = 0
  @Environment(\.accessibilityReduceMotion) private var reduced

  private var ready: Bool { can && power.moves.contains { $0.ok } }

  var body: some View {
    GeometryReader { area in
      let box = area.frame(in: .global), shape = PowerShape(box.size)
      let (lead, tall, low) = Self.place(box: box, foot: foot, shape: shape, panelled: panelled)
      ZStack(alignment: .bottomLeading) {
        if pick.open { PowerShade { pick.close(game) } }
        PowerDock(
          power: power, me: me, tall: tall, can: can, open: pick.open, shape: shape,
          room: CGSize(width: box.width - lead, height: box.height - low - max(0, foot - box.minY) - 8),
          stage: shape == .wide ? (box.height, low, box.height - low - tall - 36 - 44) : nil,
          toggle: { if pick.open { pick.close(game) } else { open() } },
          buy: { move in
            if move.targets != nil { pick.begin(move, in: game) } else {
              pick.close(game)
              bought(move.id)
            }
          }, mark: mark, quiet: pick.naming || (panelled && shape != .wide) || game.board.need?.kind == "over", tip: tip
        )
        .padding(.leading, lead).padding(.bottom, low)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
      .animation(reduced ? nil : .easeOut(duration: 0.16), value: pick.open)
      .animation(reduced ? nil : .easeOut(duration: 0.2), value: tip)
    }
    .onChange(of: [can, ready, pick.open, (power.power[me] ?? 0) > 0], initial: true) {
      if !can { tip = nil }
      guard !pick.open, !pick.aiming else { return }
      if let words = pick.tips.say(
        power: power.power[me] ?? 0, earned: power.totals?[me]?.earned ?? 0, can: can, ready: ready, armed: power.armed != nil)
      {
        tip = words
        saying += 1
      }
    }
    .task(id: saying) {
      guard tip != nil, (try? await Task.sleep(for: .seconds(6))) != nil else { return }
      tip = nil
    }
    // the turn went while the tray was out
    .onChange(of: can) { _, now in if !now, pick.open { pick.close(game) } }
    .onDisappear { if pick.open { pick.close(game) } }
  }

  /// Where the meters stand in `box` (the screen's): how far from its leading edge, how tall
  /// a tube is, and how far over the foot the pill under them is (the web's `.pw-dock`: over
  /// the bottom row upright, at the foot of a low screen, under the map on a wide one).
  /// `panelled`: the raising panel has the foot.
  static func place(box: CGRect, foot: CGFloat, shape: PowerShape, panelled: Bool = false)
    -> (lead: CGFloat, tall: CGFloat, low: CGFloat)
  {
    let top = max(0, foot - box.minY) + 4
    let pill: CGFloat = 36, number: CGFloat = 44
    let low: CGFloat = switch shape {
    case .tall: 96 + (panelled ? 136 : 0)
    case .low: 6 + (panelled ? 74 : 0)
    case .wide: 0
    }
    let tall = min(shape.tube(box.height), max(64, box.height - low - top - pill - number))
    guard shape == .wide else { return (shape == .low ? 8 : 10, tall, low) }
    return (14, tall, max(70, box.height - max(186, top) - number - tall - pill))
  }
}

/// The meters read the same while nothing can be bought.
private struct PowerPress: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 2 : 0)
  }
}

/// The dim over the pitch while the tray is open: darkest by the meter. A tap closes.
struct PowerShade: View {
  let close: () -> Void
  var body: some View {
    let tones = PowerLook.shade
    LinearGradient(
      stops: tones.count == 3
        ? [.init(color: tones[0], location: 0), .init(color: tones[1], location: 0.6), .init(color: tones[2], location: 1)]
        : [],
      startPoint: .leading, endPoint: .trailing
    )
    .ignoresSafeArea()
    .contentShape(Rectangle())
    .onTapGesture(perform: close)
    .accessibilityHidden(true)
  }
}

struct PowerTray: View {
  let moves: [PowerScore.Move]
  let have: Int
  let can: Bool
  var columns = 1
  let buy: (PowerScore.Move) -> Void
  var mark: PowerMark?
  @State private var shown = false
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    // more moves than fit scroll, from the first
    ViewThatFits(in: .vertical) {
      rows
      ScrollView { rows }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(gameText("Power moves"))
    .accessibilityIdentifier("hand.tray")
    .onAppear { shown = true }
  }

  private var rows: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: columns), spacing: 4) {
      ForEach(Array(moves.enumerated()), id: \.element.id) { i, move in
        PowerRow(move: move, have: have, can: can, buy: { buy(move) }, mark: mark)
          // each row slides in from the meter, one after another
          .opacity(shown || reduced ? 1 : 0)
          .offset(x: shown || reduced ? 0 : -18)
          .animation(reduced ? nil : .easeOut(duration: 0.2).delay(Double(i) * 0.018), value: shown)
      }
    }
  }
}

private struct PowerHeldKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
  fileprivate var powerHeld: Bool {
    get { self[PowerHeldKey.self] }
    set { self[PowerHeldKey.self] = newValue }
  }
}

/// A row under the finger turns gold, as the web's does under a pointer.
private struct PowerRowPress: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.environment(\.powerHeld, configuration.isPressed)
  }
}

/// One move: its icon, its name and what it does, its price and what that leaves.
private struct PowerRow: View {
  let move: PowerScore.Move
  let have: Int
  let can: Bool
  let buy: () -> Void
  var mark: PowerMark?

  var body: some View {
    let ok = move.ok && can
    Button(action: buy) { PowerRowFace(move: move, note: PowerMoves.note(move, have: have, can: can), ok: ok) }
      .buttonStyle(PowerRowPress())
      .disabled(!ok)
      .overlay { if ok, let mark { mark(false, buy).allowsHitTesting(false).accessibilityHidden(true) } }
      .accessibilityIdentifier("hand.buy." + move.id)
  }
}

private struct PowerRowFace: View {
  let move: PowerScore.Move
  let note: String
  let ok: Bool
  @Environment(\.powerHeld) private var pressed
  @Environment(\.isFocused) private var focused

  var body: some View {
    let held = ok && (pressed || focused), k = HandScale.of
    let words = held ? PowerLook.color("rowHeldWords") : PowerLook.color("rowWords")
    let small = held ? PowerLook.color("rowHeldWords") : PowerLook.color("rowSmall")
    HStack(spacing: 9 * k) {
      PowerIcon(id: move.id, size: (ok ? 46 : 36) * k)
        .grayscale(ok ? 0 : 1).opacity(ok ? 1 : 0.75)
        .frame(width: 46 * k)
      VStack(alignment: .leading, spacing: 1) {
        Text(ScreenWords.shared.label(move.name)).font(powerWord(21)).foregroundStyle(words)
          .lineLimit(1).minimumScaleFactor(0.7)
        Text(ScreenWords.shared.label(move.words)).font(.plate(13 * k, .medium)).foregroundStyle(small)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .trailing, spacing: 1) {
        Text(String(move.cost)).font(powerWord(23)).monospacedDigit()
          .foregroundStyle(held ? words : PowerLook.color(ok ? "price" : "priceOff"))
        Text(note).font(.plate(13 * k, .medium)).foregroundStyle(small)
          .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("hand.why." + move.id)
      }
      // why it cannot be bought, in a narrow column: the move's own words keep theirs
      .frame(maxWidth: ok ? nil : 88 * k, alignment: .trailing)
      .fixedSize(horizontal: true, vertical: false)
    }
    .multilineTextAlignment(.leading)
    .padding(EdgeInsets(top: 3, leading: 3, bottom: 3, trailing: 12 * k))
    .frame(minHeight: (ok ? 52 : 44) * k)
    .background(held ? PowerLook.color("rowHeld") : PowerLook.color(ok ? "row" : "rowOff"), in: RoundedRectangle(cornerRadius: 27 * k))
    .contentShape(RoundedRectangle(cornerRadius: 27 * k))
  }
}
