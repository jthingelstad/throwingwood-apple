import Foundation
import KubbPitch
import SwiftUI

/// Every word Baseball's play screen and end card say (the web's modes/baseball/words.js),
/// from the engine's view, the need and the two sides' names.
struct BaseballWords {
  let score: BaseballScore
  /// Whose throw it is, where several play on the side at bat.
  var batter: String?
  /// A side as a sentence starts with it: its name, or "Your side" where several play on it.
  let name: (String) -> String

  /// A side after a sentence's first word: "No runs for your side" (the web's `within`).
  func within(_ side: String) -> String {
    let name = name(side)
    return [SeatWords.yourSide, SeatWords.otherSide].contains(name) ? name.prefix(1).lowercased() + name.dropFirst() : name
  }

  static func other(_ side: String) -> String { side == "A" ? "B" : "A" }

  static func count(_ n: Int) -> String {
    let words = [
      gameText("no"), gameText("one"), gameText("two"), gameText("three"), gameText("four"), gameText("five"),
      gameText("six"), gameText("seven"), gameText("eight"), gameText("nine"),
    ]
    return words.indices.contains(n) ? words[n] : String(n)
  }
  /// "3rd", as an inning is numbered: Spanish has its own form for one.
  static func ordinal(_ n: Int) -> String {
    ScreenWords.shared.language == .es ? "\(n).ª" : BadgeWords.ordinal(n)
  }
  /// Dutch keeps the accents of "één", but not on the capital: "Eén".
  static func cap(_ s: String) -> String {
    s.hasPrefix("één") ? "Eén" + s.dropFirst(3) : s.prefix(1).uppercased() + s.dropFirst()
  }

  var half: String {
    (score.half == "bottom" ? gameText("Bottom") : gameText("Top")) + " " + Self.inning(score.inning, half: true)
  }

  /// The game in a few words, yours first: "Bottom of the 4th, 3 to 3".
  var brief: String {
    let runs = gameText("\(score.line["A"]?.R ?? 0) to \(score.line["B"]?.R ?? 0)")
    switch score.phase {
    case "lag", "choose": return gameText("The lag")
    case "throwoff": return gameText("Throw-off, \(runs)")
    case "over": return gameText("Final, \(score.line["A"]?.R ?? 0) to \(score.line["B"]?.R ?? 0)")
    default:
      let half = score.half == "bottom" ? gameText("Bottom") : gameText("Top")
      return gameText("\(half) of the \(Self.ordinal(score.inning)), \(runs)")
    }
  }

  /// The line under the score: the half and who does what.
  func status(_ need: MatchNeed?) -> String {
    switch score.phase {
    case "lag": return gameText("The lag · closest to the king wins it")
    case "choose": return gameText("\(name(score.chooser ?? "A")) won the lag")
    case "over": return gameText("Final")
    case "throwoff": return gameText("Throw-off, round \(score.throwoff?.round ?? 1) · \(batter ?? name(score.batting))")
    default: break
    }
    if score.phase == "place" { return gameText("\(half) · \(name(score.place?.side ?? score.batting)) places a kubb") }
    let up = batter ?? name(score.batting)
    let field = name(need?.side ?? Self.other(score.batting))
    if need?.kind == "raise" { return gameText("\(half) · \(field) raises") }
    if need?.kind == "punish" { return gameText("\(half) · \(field) places a kubb") }
    if let setup = need?.setup {
      if setup.projectile == "kubb" {
        return setup.of > 0 ? gameText("\(half) · \(up) inkasts, \(setup.n) of \(setup.of)") : gameText("\(half) · \(up) inkasts")
      }
      if setup.kingShot == true { return gameText("\(half) · \(up), at the king") }
    }
    return score.strikes == 2 ? gameText("\(half) · \(up), one strike to go") : gameText("\(half) · \(up) at bat")
  }

  /// Under the status while a field kubb stands on the baseline: it is painted red.
  func firstLine(_ need: MatchNeed?) -> String? {
    guard let n = score.first?.count, n > 0, need?.kind == "throw", need?.setup?.projectile != "kubb" else { return nil }
    return n == 1 ? gameText("Hit the red kubb first") : gameText("Hit the red kubbs first")
  }

  /// The lag, once its winner has chosen: who won it and what they took.
  func lag(wonBy side: String) -> String {
    gameText("\(name(side)) won the lag and bats \(side == score.away ? gameText("first") : gameText("last"))")
  }

  /// The score said in a line: for VoiceOver, and where there is no room for the table.
  var spoken: String {
    let sides = score.sides.map { "\(name($0)) \(score.line[$0]?.R ?? 0)" }.joined(separator: " – ")
    guard score.phase == "play" else { return sides }
    return [sides, gameText("\(score.batonsLeft) batons left"), gameText("\(score.strikes) of 3 strikes")]
      .joined(separator: " · ")
  }

  /// Who won and how: the end card's title and the line under it.
  func finish(winner won: String, me: String?) -> (title: String, line: String) {
    let lost = Self.other(won)
    let r = score.line[won]?.R ?? 0, l = score.line[lost]?.R ?? 0
    let innings = Self.count(score.innings), last = Self.inning(score.innings)
    let who = won == me ? gameText("You win") : gameText("\(name(won)) wins")
    switch score.how {
    case "resigned":
      let loser = lost == me && name(lost) != SeatWords.yourSide ? gameText("You") : name(lost)
      return (who, gameText("\(loser) resigned in the \(Self.inning(score.inning))."))
    case "throwoff":
      return (gameText("\(who) the throw-off"),
        gameText("Tied \(r) to \(l) after \(innings), and level on kings. Settled in round \(score.throwoff?.round ?? 1)."))
    case "kings":
      let k = score.line[won]?.K ?? 0, j = score.line[lost]?.K ?? 0
      let kings = Self.cap(Self.count(k) + " " + (k == 1 ? gameText("king") : gameText("kings")))
      return (gameText("\(who) on kings"),
        gameText("Tied \(r) to \(l) after \(innings). \(kings) to \(Self.count(j)) settles it."))
    case "walkoff":
      return (gameText("\(who) \(r) to \(l)"), gameText("A walk-off in the bottom of the \(last)."))
    default:
      let skipped = score.line[score.home]?.runs(score.innings) == nil
      return (gameText("\(who) \(r) to \(l)"), skipped
        ? gameText("Home led after the top of the \(last), so the bottom wasn't needed.")
        : gameText("\(Self.cap(innings)) full innings."))
    }
  }
}

extension BaseballScore {
  var home: String { BaseballWords.other(away) }
  /// The rows, away first.
  var sides: [String] { [away, home] }
  /// The side at bat; in a throw-off away until it has thrown.
  var batting: String {
    if phase == "throwoff", let throwoff { return throwoff.said(away) == nil ? away : home }
    return half == "bottom" ? home : away
  }
  /// The side that won on kings, tied on runs: its K is what decided the game.
  func onKings(_ winner: String?) -> String? {
    guard how == "kings" else { return nil }
    return winner ?? ((line["A"]?.K ?? 0) > (line["B"]?.K ?? 0) ? "A" : "B")
  }

  struct Cell: Equatable { var text = "", now = false }
  /// A side's innings: what each shows, and which one is being played.
  func cells(_ side: String) -> [Cell] {
    (1...max(1, innings)).map { n in
      // nobody bats before the lag's winner has chosen
      if phase == "lag" || phase == "choose" { return Cell() }
      let runs = line[side]?.runs(n)
      let now = phase == "play" && batting == side && n == inning
      // home's last inning, not needed
      let skipped = phase == "over" && n == innings && runs == nil && side == home && inning == innings && how != "resigned"
      return Cell(text: runs.map(String.init) ?? (now ? "0" : skipped ? "X" : ""), now: now)
    }
  }
}

// MARK: - The line score

let boardInk = Color(red: 0x16 / 255, green: 0x13 / 255, blue: 0x0f / 255)
let boardPaper = Color(red: 0xfb / 255, green: 0xf6 / 255, blue: 0xea / 255)
private let boardHead = Color(red: 0xd9 / 255, green: 0xcb / 255, blue: 0xa8 / 255)
let boardGold = Color(red: 0xf2 / 255, green: 0xb7 / 255, blue: 0x05 / 255)
let cardBrown = Color(red: 0x5b / 255, green: 0x4a / 255, blue: 0x2c / 255)
/// Team B's ring round a face.
private let boardThem: Color = {
  let p = SceneSkin.day.teamB
  return Color(.sRGB, red: p.r, green: p.g, blue: p.b, opacity: p.a)
}()
private let boardViolet = Color(red: 0xb0 / 255, green: 0x6f / 255, blue: 0xce / 255)

/// A table's row: each cell its share of the width.
private struct ShareRow: Layout {
  let shares: [CGFloat], height: CGFloat
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    CGSize(width: proposal.width ?? 300, height: height)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX
    for (view, share) in zip(subviews, shares) {
      let width = bounds.width * share
      view.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: height))
      x += width
    }
  }
}

/// A row a side, away first, a column an inning, then R (runs), K (kings) and LS (field
/// kubbs left standing): the web's `.bb-line`.
struct BaseballLine: View {
  let score: BaseballScore
  let name: (String) -> String
  var winner: String?
  var row: CGFloat = 23, head: CGFloat = 16, type: CGFloat = 17, label: CGFloat = 15

  private var shares: [CGFloat] {
    let name: CGFloat = score.innings > 7 ? 0.24 : 0.28
    let totals: [CGFloat] = [0.076, 0.076, 0.084]
    let n = max(1, score.innings)
    return [name] + Array(repeating: (1 - name - totals.reduce(0, +)) / CGFloat(n), count: n) + totals
  }

  var body: some View {
    let decided = score.onKings(winner)
    VStack(spacing: 0) {
      ShareRow(shares: shares, height: head) {
        Color.clear
        ForEach(1...max(1, score.innings), id: \.self) { cell(String($0), size: head * 0.875, color: boardHead) }
        ForEach(["R", "K", "LS"], id: \.self) { cell($0, size: head * 0.875, color: $0 == "R" ? boardGold : boardHead) }
      }
      ForEach(score.sides, id: \.self) { side in
        let line = score.line[side]
        ShareRow(shares: shares, height: row) {
          HStack(spacing: 5) {
            Rectangle().fill(side == "B" ? boardViolet : boardGold).frame(width: 5, height: label + 2)
            Text(name(side)).font(.custom("LondrinaSolid-Black", fixedSize: label)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
          }
          .foregroundStyle(boardPaper)
          .frame(maxHeight: .infinity)
          ForEach(Array(score.cells(side).enumerated()), id: \.offset) { _, c in
            cell(c.text, size: type, color: c.now ? boardInk : boardPaper)
              .background(c.now ? boardGold : .clear, in: RoundedRectangle(cornerRadius: 4))
          }
          cell(String(line?.R ?? 0), size: type, color: boardGold).modifier(BaseballBump(value: line?.R ?? 0))
          cell(String(line?.K ?? 0), size: type, color: decided == side ? boardGold : boardPaper)
            .modifier(BaseballBump(value: line?.K ?? 0))
            .overlay { if decided == side { RoundedRectangle(cornerRadius: 4).strokeBorder(boardGold, lineWidth: 2) } }
          cell(String(line?.LS ?? 0), size: type, color: boardPaper)
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(spoken)
  }

  private func cell(_ text: String, size: CGFloat, color: Color) -> some View {
    Text(text).font(.custom("LondrinaSolid-Black", fixedSize: size)).foregroundStyle(color)
      .lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var spoken: String {
    ([gameText("Line score")] + score.sides.map { side in
      let line = score.line[side]
      return name(side) + ": " + gameText("Runs") + " \(line?.R ?? 0), " + gameText("Kings") + " \(line?.K ?? 0), "
        + gameText("Left standing") + " \(line?.LS ?? 0)"
    }).joined(separator: ". ")
  }
}

/// The score in the place of Kubb's strip (the web's baseball/hud.js): the line score, its
/// lights for batons and strikes, and under it the pill with the half and who does what.
struct BaseballHeader: View {
  let score: BaseballScore
  let status: String
  /// A line of its own under the pill: who is away, who is choosing.
  var note: String?
  /// "Hit the red kubb first", in red.
  var first: String?
  let names: [String: String]
  /// A short screen: a phone on its side, and a small one.
  var short = false
  /// The gold tab under the pill (`PitchSession.statusTab`).
  var tab: TurnTab?
  /// The board's own width at the usual text size; the menu stands beside it.
  nonisolated static let width: CGFloat = 330

  var body: some View {
    Sized(score: score, status: status, note: note, first: first, names: names, short: short, tab: tab)
      .dynamicTypeSize(.xSmall ... .accessibility1)
  }

  // Inside the text size's limit, so the metric reads the size as limited.
  private struct Sized: View {
    let score: BaseballScore, status: String, note, first: String?, names: [String: String], short: Bool, tab: TurnTab?
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    private func name(_ side: String) -> String { names[side] ?? "" }

    var body: some View {
      VStack(alignment: .leading, spacing: short ? 4 : 7) {
        VStack(spacing: short ? 2 : 4) {
          BaseballLine(score: score, name: name, row: (short ? 18 : 23) * scale, head: (short ? 14 : 16) * scale,
                       type: (short ? 16 : 17) * scale, label: 15 * scale)
          Rectangle().fill(Color(red: 0x4c / 255, green: 0x44 / 255, blue: 0x38 / 255)).frame(height: 1)
          foot.font(.custom("LondrinaSolid-Black", fixedSize: 14 * scale)).foregroundStyle(boardHead)
            .frame(minHeight: (short ? 14 : 18) * scale)
        }
        .padding(.horizontal, 7).padding(.top, 3).padding(.bottom, 5)
        .background(boardInk, in: RoundedRectangle(cornerRadius: 8))
        .background(RoundedRectangle(cornerRadius: 8).fill(boardInk.opacity(0.35)).offset(x: 3, y: 3))
        .frame(maxWidth: BaseballHeader.width)
        .padding(.trailing, 54) // the menu
        pill(status)
        if let first { pill(first, firstFill) }
        if let tab { StatusTab(tab) }
        if let note { pill(note) }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel([status, first, note, BaseballWords(score: score, name: name).spoken].compactMap { $0 }.joined(separator: ". "))
    }

    /// The red kubbs' own dark side.
    private var firstFill: Color {
      guard let c = ParkPaint.read.map({ SkinPaint($0.first.shade.rgb) }) else { return boardInk }
      return Color(red: c.r, green: c.g, blue: c.b)
    }

    private func pill(_ text: String, _ fill: Color = boardInk) -> some View {
      Text(text).font(.custom("LondrinaSolid-Black", fixedSize: (short ? 14 : 15) * scale)).foregroundStyle(boardPaper)
        .lineLimit(2).minimumScaleFactor(0.8)
        .padding(.horizontal, 12).padding(.vertical, short ? 2 : 4)
        .background(fill, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var foot: some View {
      switch score.phase {
      case "lag", "choose":
        ViewThatFits(in: .horizontal) {
          HStack { oneBaton; Spacer(minLength: 10); length }
          VStack(alignment: .leading) { oneBaton; length }.frame(maxWidth: .infinity, alignment: .leading)
        }
      case "throwoff":
        HStack {
          ForEach(score.sides, id: \.self) { side in
            let said = score.throwoff?.said(side)
            if side == score.home { Spacer(minLength: 10) }
            Text(name(side)).lineLimit(1)
            Text(said == "hit" ? gameText("Hit") : said == "miss" ? gameText("Miss") : "–")
              .foregroundStyle(said == "hit" ? Color(red: 0.56, green: 0.82, blue: 0.42)
                : said == "miss" ? Color(red: 1, green: 0.54, blue: 0.5) : boardPaper)
              .layoutPriority(1)
          }
        }
      default:
        ViewThatFits(in: .horizontal) {
          HStack { batons; Spacer(minLength: 10); strikes }
          VStack(alignment: .leading, spacing: 3) { batons; strikes }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }
    private var oneBaton: some View { Text(gameText("One baton each at the king")).lineLimit(1) }
    @ViewBuilder private var length: some View {
      if score.innings != 6 { Text(gameText("\(score.innings) innings")).lineLimit(1).foregroundStyle(boardPaper) }
    }

    private var batons: some View {
      HStack(spacing: 6) {
        Text(gameText("Batons")).fixedSize()
        HStack(spacing: 3) {
          ForEach(0..<6, id: \.self) { i in
            let on = i < score.batonsLeft
            RoundedRectangle(cornerRadius: 2)
              .fill(on ? Color(red: 0xec / 255, green: 0xd0 / 255, blue: 0x9a / 255) : .clear)
              .strokeBorder(on ? Color(red: 0xec / 255, green: 0xd0 / 255, blue: 0x9a / 255)
                : Color(red: 0x8b / 255, green: 0x80 / 255, blue: 0x69 / 255), lineWidth: 2)
              .frame(width: 8 * scale, height: (short ? 11 : 14) * scale)
          }
        }
        // batons keep coming in the last inning
        if score.unlimited == true { Text(verbatim: "+6").foregroundStyle(boardGold).fixedSize() }
      }
    }
    private var strikes: some View {
      HStack(spacing: 6) {
        Text(gameText("Strikes")).fixedSize()
        HStack(spacing: 3) {
          ForEach(0..<3, id: \.self) { i in
            let on = i < score.strikes
            Circle().fill(on ? Color(red: 0xe2 / 255, green: 0x48 / 255, blue: 0x3d / 255) : .clear)
              .strokeBorder(on ? Color(red: 1, green: 0x6a / 255, blue: 0x5e / 255)
                : Color(red: 0x8b / 255, green: 0x80 / 255, blue: 0x69 / 255), lineWidth: 2)
              .frame(width: (short ? 11 : 13) * scale, height: (short ? 11 : 13) * scale)
          }
        }
      }
    }
  }
}

/// Each side's face, for a table that names them.
extension EnvironmentValues { @Entry var sideFaces: [String: PitchFace] = [:] }

/// The final's two tables and the letters' key (the web's baseball/end.js `scores`).
struct BaseballFinal: View {
  let score: BaseballScore
  let names: [String: String]
  let winner: String?
  @Environment(\.sideFaces) private var faces
  @Environment(\.displayScale) private var scale
  private static let columns = ["B", "H", "R", "K", "SO", "LS"]
  private func name(_ side: String) -> String { names[side] ?? "" }

  var body: some View {
    BaseballLine(score: score, name: name, winner: winner, row: 29, head: 20, type: 20, label: 17)
      .padding(.horizontal, 8).padding(.vertical, 7)
      .background(boardInk, in: RoundedRectangle(cornerRadius: 8))
      .background(RoundedRectangle(cornerRadius: 8).fill(boardInk.opacity(0.35)).offset(x: 3, y: 3))
      .accessibilityIdentifier("hand.lineScore")
    box
      .padding(.horizontal, 12).padding(.vertical, 2)
      .background(.white, in: RoundedRectangle(cornerRadius: 8))
      .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(boardInk, lineWidth: 3))
      .background(RoundedRectangle(cornerRadius: 8).fill(boardInk).offset(x: 5, y: 5))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(spoken)
      .accessibilityIdentifier("hand.boxScore")
    Text(gameText("B batons thrown · H batons that toppled wood · R runs · K kings · SO halves ended by three strikes · LS field kubbs left standing"))
      .font(.setup(14)).lineSpacing(3).foregroundStyle(cardBrown).fixedSize(horizontal: false, vertical: true)
  }

  /// `.bb-face`: ringed in the side's colour.
  @ViewBuilder private func face(_ side: String) -> some View {
    if let face = faces[side], let image = Art.face(face, points: 30, scale: scale) {
      Image(decorative: image, scale: 1).resizable().interpolation(.high)
        .grayscale(face == .guest ? 1 : 0).opacity(face == .guest ? 0.55 : 1)
        .frame(width: 24, height: 24).clipShape(Circle()).padding(3)
        .overlay(Circle().strokeBorder(side == "B" ? boardThem : boardGold, lineWidth: 3))
    }
  }

  private var shares: [CGFloat] { [0.47] + Array(repeating: 0.53 / 6, count: 6) }
  private var box: some View {
    let decided = score.onKings(winner)
    return VStack(spacing: 0) {
      ShareRow(shares: shares, height: 34) {
        Text(gameText("Player")).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        ForEach(Self.columns, id: \.self) { Text(verbatim: $0).frame(maxWidth: .infinity, maxHeight: .infinity) }
      }
      .font(.plate(14, .bold))
      ForEach(score.sides, id: \.self) { side in
        Rectangle().fill(boardInk).frame(height: 2)
        ShareRow(shares: shares, height: 46) {
          HStack(spacing: 8) { face(side); Text(name(side)).bold() }.padding(.trailing, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
          ForEach(Array(values(side).enumerated()), id: \.offset) { i, value in
            Text(String(value)).monospacedDigit().bold(i == 2 || (i == 3 && decided == side))
              .underline(i == 3 && decided == side, color: boardGold)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
          }
        }
        .font(.plate(16))
      }
    }
    .lineLimit(1).minimumScaleFactor(0.6)
  }
  private func values(_ side: String) -> [Int] {
    guard let b = score.box?[side] else { return Array(repeating: 0, count: 6) }
    return [b.batons, b.hits, b.runs, b.kings, b.strikeouts, b.left]
  }
  private var spoken: String {
    ([gameText("Box score")] + score.sides.map { side in
      name(side) + ": " + zip(Self.columns, values(side)).map { "\($0) \($1)" }.joined(separator: ", ")
    }).joined(separator: ". ")
  }
}

/// A number that jumps when it changes: `.bb-bump`.
struct BaseballBump: ViewModifier {
  let value: Int
  @Environment(\.accessibilityReduceMotion) private var reduced
  func body(content: Content) -> some View {
    content.keyframeAnimator(initialValue: 1.0, trigger: value) { [reduced] view, scale in
      view.scaleEffect(reduced ? 1 : scale)
    } keyframes: { _ in
      CubicKeyframe(1.5, duration: 0.15)
      CubicKeyframe(1, duration: 0.35)
    }
  }
}
