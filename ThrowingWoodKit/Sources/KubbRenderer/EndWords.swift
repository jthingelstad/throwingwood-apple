import Foundation
import KubbEngine
import KubbPitch

/// The end of a game since the 3.0 polish (the MatchEnd board, Jamie, 2026-12-11: "one
/// card in place of three"), the web's src/ui/end-card.js and src/game/end-sides.js: the
/// head (the pitch's name, "Quick Pitch · today only", "Backyard"), the result ("You
/// win!", "Kai wins"), one sentence of how, and the two sides with "vs", yours first.
public enum EndWords {
  public static var youWin: String { gameText("You win!") }
  public static func wins(_ name: String) -> String { gameText("\(name) wins") }
  /// Over a replay's winner: how it ended in the engine's words ("KING DOWN"), as the web's.
  public static func kicker(_ need: MatchNeed) -> String {
    need.short.flatMap { $0.isEmpty ? nil : ScreenWords.shared.label($0) } ?? gameText("GAME")
  }
  public static var vs: String { gameText("vs") }
  public static var quick: String { gameText("Quick Pitch · today only") }
  public static var backyard: String { gameText("Backyard") }
  public static var follow: String { gameText("FOLLOW") }
  public static var following: String { gameText("FOLLOWING") }
  public static var newLevels: String { gameText("New badge levels") }
  public static var guest: String { gameText("Sign in and games like this earn badges.") }
  public static var signIn: String { gameText("SIGN IN") }
  public static var share: String { gameText("SHARE") }
  public static var replay: String { gameText("REPLAY") }
  public static var again: String { gameText("PLAY AGAIN") }
  public static var lobby: String { gameText("LOBBY") }
  /// back to the main screen, last on the card (web 3.1.25)
  public static var home: String { gameText("HOME") }
  public static var you: String { gameText("You") }
  public static func onTurn(_ t: Int) -> String { gameText(" on turn \(t).") }
  public static func left(_ who: String, _ n: Int) -> String { gameText("\(who) had \(n) \(n == 1 ? gameText("kubb") : gameText("kubbs")) left.") }

  /// How a game ended as the engine says it: the words after a side's name, longest
  /// first, and whose they are ("toppled the king with a kubb" is the loser's).
  static let how: [(String, winner: Bool)] = [
    (" toppled the king with a kubb", false),
    (" hit the king too soon", false),
    (" resigned", false),
    (" toppled the king", true),
  ]

  /// The sentence under the result (the web's `endSentence`): "You toppled the king on
  /// turn 9. Club Bot had 2 kubbs left." `names` are the sides as the card shows them;
  /// `me` the side that reads "You".
  public static func sentence(
    winner: String?, turns: Int?, how: String?, standing: [String: Int]?, names: [String: String], me: String?
  ) -> String {
    let said = how ?? ""
    guard let win = winner, win == "A" || win == "B" else { return said }
    let lose = win == "A" ? "B" : "A"
    func who(_ s: String) -> String { s == me ? you : names[s] ?? SeatWords.team(s) }
    let turn = turns.flatMap { $0 > 0 ? $0 : nil }
    let tail = turn.map(onTurn) ?? "."
    guard let hit = Self.how.first(where: { said.hasSuffix($0.0) }) else {
      return said.isEmpty ? "" : said + tail
    }
    var text = who(hit.winner ? win : lose) + ScreenWords.shared.label(hit.0) + tail
    if hit.winner, hit.0 == " toppled the king", let left = standing?[win], left > 0 {
      text += " " + Self.left(who(lose), left)
    }
    return text
  }

  /// How it ended with the names as the engine says them (the web's `resultWords`).
  public static func how(_ said: String) -> String {
    guard let end = Self.how.first(where: { said.hasSuffix($0.0) })?.0 else { return said }
    return said.dropLast(end.count) + ScreenWords.shared.label(end)
  }

  /// "12 turns  ·  7 min  ·  baton hits 38%": a length that cannot be true says nothing.
  public static func stats(_ w: MatchNeed.Winner) -> String {
    var out = ["\(w.turns) \(w.turns == 1 ? gameText("turn") : gameText("turns"))"]
    if let m = w.minutes, (1...1440).contains(m) { out.append("\(m) min") }
    if let thrown = w.thrown, thrown > 0 {
      out.append(gameText("baton hits \(Int((Double(100 * (w.hits ?? 0)) / Double(thrown)).rounded()))%"))
    }
    return out.joined(separator: "  ·  ")
  }

  /// The headline (the web's `endTitle`): "You win!" for this device's side, else the
  /// winner's short name (an account's first name, a made name or a bot's whole), or the
  /// side's name when several played it.
  public static func title(winner: String?, me: String?, sides: [String: [EndPerson]], names: [String: String])
    -> String
  {
    guard let win = winner else { return wins("") }
    if win == me { return youWin }
    let ps = sides[win] ?? []
    return wins(ps.count == 1 ? ps[0].short : names[win] ?? SeatWords.team(win))
  }
}

/// One player on the end card: name, the headline's short name, face, and who they are
/// for the profile a tap opens.
public struct EndPerson: Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    case me
    case bot(level: String)
    /// Another member of a pitch, by their id there, with their card when signed in.
    case member(id: String, card: MemberCard?)
  }
  public let name: String
  public let short: String
  public let face: PitchFace
  public let kind: Kind
  public init(name: String, short: String? = nil, face: PitchFace, kind: Kind) {
    self.name = name
    self.short = short ?? name
    self.face = face
    self.kind = kind
  }
}

/// Who played a game, as the end card shows them.
public struct EndSides: Equatable, Sendable {
  public var people: [String: [EndPerson]] = ["A": [], "B": []]
  public var names: [String: String] = [:]
  /// The side this device played; nil for a watcher.
  public var me: String?
  public init() {}

  /// The two sides in the card's order: yours first.
  public var order: [String] { me == "B" ? ["B", "A"] : ["A", "B"] }

  /// The sides of a match on this device (the web's `soloSides`): from the match's first
  /// snapshot (its `opts.teams` and `opts.cpu`), the person by the name they played
  /// under, each bot "<Level> Bot" with its level's face. A side of several under the
  /// engine's default name goes by its players, "Marta & Club Bot".
  public static func solo(start: String, name: String, face: PitchFace) -> EndSides {
    var out = EndSides()
    let s = try? JSONNode.parse(start)
    let o = s?["opts"]?.kind == .object ? s?["opts"] : s
    let cpu = Set((o?["cpu"]?.items ?? []).compactMap(\.string))
    for side in ["A", "B"] {
      let t = o?["teams"]?[side]
      let ps = t?["players"]?.items ?? []
      for p in ps {
        let pname = p["name"]?.string ?? ""
        let bot = cpu.contains(side) || p["cpu"]?.bool == true || pname == "Computer" || SeatWords.saysBot(pname)
        if bot {
          let lvl = p["level"]?.string
          let level = ["beginner", "club", "pro"].contains(lvl ?? "") ? lvl! : "club"
          let n = SeatWords.saysBot(pname) ? SeatWords.seatLabel(pname) : SeatWords.botName(level)
          out.people[side, default: []].append(EndPerson(name: n, face: .bot(level: level), kind: .bot(level: level)))
        } else {
          if out.me == nil { out.me = side }
          out.people[side, default: []].append(EndPerson(name: name, face: face, kind: .me))
        }
      }
      let tname = t?["name"]?.string ?? ""
      out.names[side] =
        tname == "Computer"
        ? SeatWords.botName(ps.first?["level"]?.string)
        : tname.isEmpty ? SeatWords.team(side) : tname
    }
    for side in ["A", "B"] where out.names[side] == SeatWords.team(side) {
      let ps = out.people[side] ?? []
      if ps.count > 1, let last = ps.last {
        out.names[side] = ps.dropLast().map(\.name).joined(separator: ", ") + " & " + last.name
      }
    }
    return out
  }

  /// A shared match opened by its code (a sealed pitch): its sides by the match's own
  /// team names, a bot by its name, and nobody is you.
  public static func watched(teams: [String: String]?, level: String? = nil) -> EndSides {
    var out = EndSides()
    for side in ["A", "B"] {
      let name = teams?[side].flatMap { $0.isEmpty ? nil : $0 } ?? SeatWords.team(side)
      let named = ["beginner", "club", "pro"].first { name.lowercased().hasPrefix($0 + " bot") }
      if let named {
        out.people[side] = [EndPerson(name: name, face: .bot(level: named), kind: .bot(level: named))]
      } else if name == "Computer" {
        let level = level ?? "club"
        out.people[side] = [EndPerson(name: SeatWords.botName(level), face: .bot(level: level), kind: .bot(level: level))]
      } else {
        out.people[side] = [EndPerson(name: name, face: .guest, kind: .member(id: "shared-\(side)", card: nil))]
      }
      out.names[side] = out.people[side]?.first?.name ?? name
    }
    return out
  }
}
