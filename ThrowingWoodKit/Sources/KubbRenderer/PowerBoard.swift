import Foundation
import KubbPitch
import SwiftUI

/// Power Kubb's score as the app draws it in Kubb's own strip (its ScoreStrip): the two
/// sides, yours first, and the pill's thrower and turn.
public struct ModeStrip: Equatable {
  public struct Side: Equatable {
    public var name: String, face: PitchFace, team: String, pips: Int?
  }
  /// Nobody but you in a lesson.
  public var us: Side, them: Side?
  public var pillFace: PitchFace?
  public var pillName = "", pillLine = "", counts: String?
  /// The gold tab before the pill (`PitchSession.statusTab`).
  public var tab: TurnTab?
}

/// Power's words (the web's modes/power/pages.js), from the engine's totals and lines.
enum PowerWords {
  /// "Your best move took 4 kubbs"; nil when none took more than one.
  static func best(_ best: PowerScore.Best?, me: String?, name: (String) -> String) -> String? {
    guard let best, best.move != nil, let side = best.side, let n = best.felled, n > 1 else { return nil }
    return side == me ? gameText("Your best move took \(n) kubbs") : gameText("\(name(side))'s best move took \(n) kubbs")
  }
  /// How it ended when the king did not simply fall at the end. `said`: the engine's name
  /// for each side, `name` the one shown.
  static func how(_ lines: [String]?, said: [String: String], name: (String) -> String) -> String? {
    for line in lines ?? [] {
      for (side, raw) in said {
        if line == raw + " resigned" { return gameText("\(name(side)) resigned") }
        if line == raw + "'s bomb took the king" { return gameText("\(name(side))'s bomb took the king") }
        if line == raw + "'s bomb took the king too soon" { return gameText("\(name(side))'s bomb took the king too soon") }
      }
    }
    return nil
  }
}

private func paint(_ p: SkinPaint) -> Color { Color(.sRGB, red: p.r, green: p.g, blue: p.b, opacity: p.a) }
func powerTeam(_ side: String) -> Color { paint(side == "B" ? SceneSkin.day.teamB : SceneSkin.day.teamA) }
// the web's own, from its power/style.css (PowerLook): never typed here
private var powerInk: Color { PowerLook.ink }
private var powerPaper: Color { PowerLook.paper }
private var powerGold: Color { PowerLook.color("spend") }
private func powerFace(_ size: CGFloat) -> Font { .custom("LondrinaSolid-Black", fixedSize: size) }

/// A move's icon on a paper disc in ink (the web's `.pw-disc`), 34 pt across.
struct PowerDisc: View {
  let id: String
  var size: CGFloat = 34
  var body: some View {
    PowerIcon(id: id, size: size - 13)
      .frame(width: size, height: size)
      .background(powerPaper, in: Circle())
      .overlay(Circle().strokeBorder(powerInk, lineWidth: 2.5))
  }
}

/// Both sides' power on one scale, yours wide and theirs thin, ten cells each (the web's
/// power/hud.js dock), with SPEND under it when a move can be bought.
struct PowerMeters: View {
  let power: PowerScore
  let me: String
  let tall: CGFloat
  let ready: Bool
  /// The tray is out: the pill closes it.
  var open = false
  /// Kubbs are raised or placed: nothing is bought, and the disc would stand on them.
  var quiet = false
  /// A room's display is on neither side: both tubes are one size.
  var even = false
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    // the next move to save for, at its price beside the tubes (hud.js `nextUp`); not
    // while the tray is out or a move rides the baton
    let next = open || power.armed != nil ? nil : PowerPay.next(power.moves, have: power.power[me] ?? 0)
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .bottom, spacing: 7) {
        tube(me, width: 34, number: 30, column: 46)
        tube(me == "A" ? "B" : "A", width: even ? 34 : 16, number: even ? 30 : 19, column: even ? 46 : 32)
      }
      .overlay(alignment: .bottomTrailing) {
        if let next, !quiet {
          HStack(spacing: -7) {
            powerPaper.frame(width: 12, height: 3).overlay(Rectangle().strokeBorder(powerInk, lineWidth: 1.5).padding(-1.5))
            PowerDisc(id: next.id)
          }
          .opacity(0.94)
          .offset(x: 34 - 8 - 1, y: 17 - tall * CGFloat(next.cost) / CGFloat(max(1, power.cap)))
          .animation(reduced ? nil : .easeOut(duration: 0.25), value: next.cost)
          .accessibilityHidden(true)
        }
      }
      Text((open ? gameText("Close") : gameText("Spend")).uppercased()).font(powerFace(20)).foregroundStyle(powerInk)
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(.horizontal, 12).frame(width: 104, height: 36)
        .background(open ? PowerLook.color("spendOpen") : powerGold, in: Capsule())
        .overlay(Capsule().strokeBorder(powerInk, lineWidth: 3))
        .background(Capsule().fill(powerInk).offset(x: 3, y: 3))
        .opacity(ready ? 1 : 0)
    }
    .contentShape(Rectangle())
  }

  private func tube(_ side: String, width: CGFloat, number: CGFloat, column: CGFloat) -> some View {
    let n = power.power[side] ?? 0
    let full = min(1, max(0, Double(n) / Double(max(1, power.cap))))
    let shape = RoundedRectangle(cornerRadius: width > 20 ? 10 : 8)
    return VStack(spacing: 2) {
      InkWord(text: String(n), size: number, edge: width > 20 ? 3 : 2).frame(width: column)
      ZStack(alignment: .bottom) {
        powerInk.opacity(0.5)
        powerTeam(side).frame(height: tall * full).animation(reduced ? nil : .easeOut(duration: 0.4), value: n)
        VStack(spacing: 0) {
          ForEach(0..<10, id: \.self) { _ in
            Color.clear.overlay(alignment: .top) { powerInk.opacity(0.55).frame(height: 2) }
          }
        }
      }
      .frame(width: width, height: tall)
      .clipShape(shape)
      .overlay(shape.strokeBorder(powerInk, lineWidth: 3))
    }
  }
}

/// What each side earned and spent, and the move that did the most (the web's end page).
struct PowerFinal: View {
  let power: PowerScore
  let me: String?
  let names: [String: String]
  /// The sides in a sentence: "Your side" where several play on it.
  let said: [String: String]
  private func name(_ side: String) -> String { names[side] ?? "" }

  var body: some View {
    let order = me == "B" ? ["B", "A"] : ["A", "B"]
    let most = max(1, order.compactMap { power.totals?[$0]?.earned }.max() ?? 1)
    VStack(alignment: .leading, spacing: 14) {
      ForEach(order, id: \.self) { side in
        if let t = power.totals?[side] { line(side, earned: t.earned, spent: t.spent, most: most) }
      }
      if let words = PowerWords.best(power.totals?.best, me: me, name: { [said] in said[$0] ?? "" }) {
        HStack(spacing: 12) {
          if let id = power.totals?.best?.move { PowerIcon(id: id, size: 60 * HandScale.of) }
          VStack(alignment: .leading, spacing: 2) {
            if let move = power.moves.first(where: { $0.id == power.totals?.best?.move }) {
              Text(ScreenWords.shared.label(move.name)).font(.setupDisplay(26))
            }
            Text(words).font(.setup(16)).fixedSize(horizontal: false, vertical: true)
          }
        }
        .accessibilityElement(children: .combine)
      }
    }
    .accessibilityIdentifier("hand.power")
  }

  private func line(_ side: String, earned: Int, spent: Int, most: Int) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .firstTextBaseline) { said(side); Spacer(minLength: 10); numbers(earned, spent) }
        VStack(alignment: .leading) { said(side); numbers(earned, spent) }
      }
      GeometryReader { area in
        let wide = area.size.width * Double(earned) / Double(most)
        ZStack(alignment: .leading) {
          Color(.sRGB, red: 0xe9 / 255, green: 0xdf / 255, blue: 0xc8 / 255)
          powerTeam(side).frame(width: wide)
          let used = wide * min(1, Double(spent) / Double(max(1, earned)))
          powerPaper.opacity(0.62).frame(width: max(0, wide - used)).offset(x: used)
          powerInk.frame(width: 3).offset(x: max(3, wide - 3))
        }
      }
      .frame(height: 26)
      .clipShape(RoundedRectangle(cornerRadius: 8))
      .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(powerInk, lineWidth: 3))
    }
    .accessibilityElement(children: .combine)
  }
  private func said(_ side: String) -> some View { Text(name(side)).font(.setup(16, .bold)).lineLimit(1) }
  private func numbers(_ earned: Int, _ spent: Int) -> some View {
    Text(gameText("earned \(earned), spent \(spent)")).font(.setup(16)).monospacedDigit()
  }
}
