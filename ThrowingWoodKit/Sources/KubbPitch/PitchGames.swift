import Foundation

/// A pitch's games (2.1.2, No Games setting; the canvas's "A pitch over time"; the web's
/// src/replay/games.js and src/ui/games-list.js, their words and rules). Every START is
/// one game, and the pitch keeps the evening's running score. The api lists a pitch's
/// finished games on every replay answer (API.md "replay": `games`); each line's `v` is
/// when the match ended, and only a verified result (`winner`) counts.
public struct GameLine: Equatable, Sendable, Identifiable {
  public let n: Int
  /// When the match ended (ms), nil when the line has none.
  public let v: Int?
  /// "A" or "B" once the result is verified, else nil.
  public let winner: String?
  public let turn: Int?
  /// Each side's name, or "Team A" / "Team B" where the line's does not pass.
  public let a, b: String
  /// The game's tag (3.0, "#K7QM3RXT"), or nil when the line has none.
  public let tag: String?
  public var id: Int { n }
  public init(n: Int, v: Int?, winner: String?, turn: Int?, a: String, b: String, tag: String? = nil) {
    self.n = n
    self.v = v
    self.winner = winner
    self.turn = turn
    self.a = a
    self.b = b
    self.tag = tag
  }
}

public enum PitchGames {
  /// The api's bound on a match number.
  public static let mostGames = 9999
  /// A new evening after an hour with no game ending (the web's EVENING_GAP_MS).
  public static let eveningGap = 60 * 60 * 1000
  /// A side's run of this many wins in an evening is a streak.
  public static let streakFrom = 3
  /// Asking again while a result is being verified: every 5 s, at most 12 times.
  public static let resultLook: Duration = .seconds(5)
  public static let resultLooks = 12

  // MARK: - The words (the web's GAMES_WORDS)

  public static var open: String { gameText("THIS PITCH'S GAMES") }
  public static func title(_ name: String?) -> String { name.map { gameText("\($0)'s games") } ?? gameText("This pitch's games") }
  public static var done: String { gameText("DONE") }
  public static var replay: String { gameText("REPLAY") }
  public static var share: String { gameText("SHARE") }
  public static func won(_ line: GameLine) -> String { line.winner.map { gameText("Team \($0) won") } ?? gameText("Over") }
  /// "Brave Birch v Club Bot · 18 turns": the sides as a screen shows them (`shown`).
  public static func who(_ line: GameLine, shown: (String) -> String = { $0 }) -> String {
    ["\(shown(line.a)) v \(shown(line.b))", line.turn.map { $0 == 1 ? gameText("1 turn") : gameText("\($0) turns") }]
      .compactMap { $0 }.joined(separator: " · ")
  }
  public static func streak(_ run: Int) -> String { gameText("STREAK \(run)") }
  /// "Tonight: Team A 2 · Team B 1".
  public static func tonightWords(_ t: (a: Int, b: Int)) -> String { gameText("Tonight: Team A \(t.a) · Team B \(t.b)") }
  /// The pitch record owns availability. A replay can outlive the pitch.
  public static func head(scene: String?, quick: Bool, fadesAt: Int?) -> String {
    let until = fadesAt.map { day(Date(timeIntervalSince1970: Double($0) / 1000), weekday: false) }
    let availability = quick ? gameText("today only") : until.map { gameText("open until \($0)") }
    return [scene, availability].compactMap { $0 }.joined(separator: " · ")
  }

  // MARK: - Reading the answer (the web's gameLines)

  /// The answer's lines, each checked: a whole number, an end time, a side or none, and
  /// names that `passes` (anything else is the side's default). One line a game, by game.
  public static func lines(_ answer: JSONNode, passes: (String) -> Bool = { _ in true }) -> [GameLine] {
    guard let list = answer["games"], list.kind == .array else { return [] }
    var seen = Set<Int>()
    var out: [GameLine] = []
    for g in list.items where g.kind == .object {
      guard let d = g["n"]?.double, d.rounded() == d, d >= 1, d <= Double(mostGames) else { continue }
      let n = Int(d)
      guard seen.insert(n).inserted else { continue }
      func side(_ k: String) -> String {
        if let t = g["names"]?[k]?.string, passes(t) { return t }
        return gameText("Team \(k)")
      }
      let v = g["v"]?.double.flatMap { $0 > 0 && $0.rounded() == $0 && $0 < 9_007_199_254_740_992 ? Int($0) : nil }
      let w = g["winner"]?.string
      let t = g["turn"]?.double.flatMap { $0 > 0 && $0.rounded() == $0 && $0 < 100_000 ? Int($0) : nil }
      out.append(
        GameLine(
          n: n, v: v, winner: w == "A" || w == "B" ? w : nil, turn: t, a: side("A"), b: side("B"),
          tag: Tags.read(g["tag"]?.string)))
    }
    return out.sorted { $0.n < $1.n }
  }

  /// The lines with each name judged by `passes` (anything else is the side's default).
  public static func checked(_ lines: [GameLine], passes: (String) -> Bool) -> [GameLine] {
    lines.map {
      GameLine(
        n: $0.n, v: $0.v, winner: $0.winner, turn: $0.turn, a: passes($0.a) ? $0.a : gameText("Team A"),
        b: passes($0.b) ? $0.b : gameText("Team B"), tag: $0.tag)
    }
  }

  // MARK: - Evenings (the web's evenings, tonight, streaks, eveningTitle)

  public struct Evening: Equatable, Sendable {
    /// Newest first.
    public var lines: [GameLine]
    public var a = 0, b = 0
    /// When its last game ended, nil when none says.
    public var end: Int?
  }

  /// Runs of games with at most an hour between one's end and the next's, newest first.
  public static func evenings(_ lines: [GameLine]) -> [Evening] {
    var out: [Evening] = []
    var lastV: Int?
    for line in lines.sorted(by: { $0.n < $1.n }) {
      if out.isEmpty || (line.v != nil && lastV != nil && line.v! - lastV! > eveningGap) {
        out.append(Evening(lines: []))
      }
      out[out.count - 1].lines.append(line)
      if line.winner == "A" { out[out.count - 1].a += 1 }
      if line.winner == "B" { out[out.count - 1].b += 1 }
      if let v = line.v {
        lastV = v
        out[out.count - 1].end = v
      }
    }
    for i in out.indices { out[i].lines.reverse() }
    return out.reversed()
  }

  /// Tonight's score: the last evening while its last game ended under an hour ago.
  public static func tonight(_ lines: [GameLine], now: Int) -> (a: Int, b: Int)? {
    guard let last = evenings(lines).first, let end = last.end, now - end <= eveningGap else { return nil }
    return (last.a, last.b)
  }

  /// The game that ends a run of three or more wins by one side in an evening, and the
  /// run's length.
  public static func streaks(_ lines: [GameLine]) -> [Int: Int] {
    var marks: [Int: Int] = [:]
    for e in evenings(lines) {
      let inOrder = Array(e.lines.reversed())
      var side: String?
      var run = 0
      for (i, line) in inOrder.enumerated() {
        if let w = line.winner, w == side {
          run += 1
        } else {
          side = line.winner
          run = line.winner == nil ? 0 : 1
        }
        let ends = i + 1 == inOrder.count || inOrder[i + 1].winner != side
        if ends && run >= streakFrom { marks[line.n] = run }
      }
    }
    return marks
  }

  /// An evening's heading: "TONIGHT · TEAM A 2 · TEAM B 1", or its day's ("TUESDAY 8 DEC
  /// · TEAM A 4 · TEAM B 1").
  public static func eveningTitle(_ e: Evening, now: Int) -> String {
    let score = gameText("TEAM A \(e.a) · TEAM B \(e.b)")
    guard let end = e.end else { return score }
    if now - end <= eveningGap { return gameText("TONIGHT · \(score)") }
    let day = day(Date(timeIntervalSince1970: Double(end) / 1000), weekday: true).uppercased()
    return "\(day) · \(score)"
  }

  /// "Tuesday 8 Dec" or "8 Dec", the web's en-GB day, in the device's time zone.
  static func day(_ at: Date, weekday: Bool) -> String {
    let f = DateFormatter()
    f.locale = ScreenWords.shared.locale(english: "en_GB")
    f.dateFormat = weekday ? "EEEE d MMM" : "d MMM"
    return f.string(from: at)
  }
}
