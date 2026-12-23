import Foundation
import KubbPitch

/// Your online games (the owner, 2026-12-04: kept on each device, nothing sent; the web's
/// src/net/history.js, field for field): every game this device plays a side in on a
/// shared pitch, with its own link, `https://play.throwingwood.com/p/<code>#<n>`. Kept
/// in UserDefaults as one JSON list, at most `mostKept`, newest first; never sent,
/// never synced. The names are the ones the game showed (already the engine's); they
/// are judged again when shown.
public struct OnlineGame: Codable, Equatable, Identifiable, Sendable {
  public var code: String
  public var n: Int
  /// When the game started, ms since 1970.
  public var at: Int
  /// The side this device played, "A" or "B".
  public var side: String?
  public var names: [String: String]
  /// A series' length (1: one game) and this game's place in it.
  public var of: Int
  public var game: Int?
  public var winner: String?
  /// When it ended, ms; nil while unfinished.
  public var end: Int?

  public var id: String { "\(code)#\(n)" }
  /// The game's own link (the web's `gameLink`): its replay on the game's host.
  public var url: URL { PitchLink.gameURL(code: code, n: n) }
  /// Its replay alone, as WATCH shows it.
  public var replayURL: URL { PitchLink.replayURL(code: code, n: n) }

  public init(
    code: String, n: Int, at: Int, side: String?, names: [String: String], of: Int = 1,
    game: Int? = nil, winner: String? = nil, end: Int? = nil
  ) {
    self.code = code
    self.n = n
    self.at = at
    self.side = side
    self.names = names
    self.of = of
    self.game = game
    self.winner = winner
    self.end = end
  }

  /// The line as kept, or nil when a field is not in shape (a list from another build,
  /// or one edited by hand): the web's `clean`.
  func cleaned() -> OnlineGame? {
    guard PitchLink(code)?.code == code, (1...9999).contains(n), at >= 0 else { return nil }
    let sides: Set<String> = ["A", "B"]
    var g = self
    g.side = side.flatMap { sides.contains($0) ? $0 : nil }
    g.names = names.reduce(into: [:]) { out, kv in
      let t = kv.value.trimmingCharacters(in: .whitespacesAndNewlines)
      if sides.contains(kv.key), !t.isEmpty { out[kv.key] = String(t.prefix(40)) }
    }
    g.of = (1...9).contains(of) ? of : 1
    g.game = g.of > 1 ? game.flatMap { (1...g.of).contains($0) ? $0 : nil } : nil
    g.winner = winner.flatMap { sides.contains($0) ? $0 : nil }
    g.end = end.flatMap { $0 >= at ? $0 : nil }
    return g
  }
}

@MainActor public enum OnlineGames {
  public static let mostKept = 200
  static let key = "pitch.onlineGames"

  /// Newest first.
  public static func list(_ d: UserDefaults = .standard) -> [OnlineGame] {
    guard let data = d.data(forKey: key),
      let raw = try? JSONDecoder().decode([OnlineGame].self, from: data)
    else { return [] }
    return raw.compactMap { $0.cleaned() }.sorted { ($0.at, $0.n) > ($1.at, $1.n) }
  }

  private static func keep(_ list: [OnlineGame], _ d: UserDefaults) {
    guard let data = try? JSONEncoder().encode(Array(list.prefix(mostKept))) else { return }
    d.set(data, forKey: key)
  }

  /// A game this device plays a side in; a reconnect or a second call keeps its start.
  public static func started(
    code: String, n: Int, side: String?, names: [String: String], of: Int = 1, game: Int? = nil,
    now: Int? = nil, in d: UserDefaults = .standard
  ) {
    let now = now ?? OnlinePitch.now()
    var all = list(d)
    let had = all.first { $0.code == code && $0.n == n }
    guard
      let line = OnlineGame(
        code: code, n: n, at: had?.at ?? now, side: side, names: names, of: of, game: game,
        winner: had?.winner, end: had?.end
      ).cleaned()
    else { return }
    all.removeAll { $0.code == code && $0.n == n }
    keep([line] + all, d)
  }

  /// Its result, once it is over (once: a later call changes nothing).
  public static func ended(
    code: String, n: Int, winner: String?, now: Int? = nil, in d: UserDefaults = .standard
  ) {
    let now = now ?? OnlinePitch.now()
    var all = list(d)
    guard let i = all.firstIndex(where: { $0.code == code && $0.n == n }), all[i].winner == nil
    else { return }
    var g = all[i]
    g.winner = winner
    g.end = now
    guard let line = g.cleaned() else { return }
    all[i] = line
    keep(all, d)
  }

  public static func forget(in d: UserDefaults = .standard) { d.removeObject(forKey: key) }
}

extension PitchLink {
  /// One game of a pitch (the web's src/replay/games.js): the pitch's link with `#<n>`.
  public static func gameURL(code: String, n: Int) -> URL {
    PitchEndpoints.link(code, game: n)
  }
  /// One game's replay alone (the web's embed, `/e/<code>#<n>`): read only, never
  /// joining the pitch, which is what WATCH opens in the app (the owner, 2026-12-04:
  /// the web's replay in the app until the app has a replay viewer of its own). On the
  /// game's host as `PitchEndpoints.game` gives it: this machine's on a simulator, never
  /// production while testing.
  public static func replayURL(code: String, n: Int, on origin: URL = PitchEndpoints.game) -> URL {
    URL(string: "\(origin.absoluteString.trimmingSuffix("/"))/e/\(code)#\(n)")!
  }
  /// The game a link names by its fragment (`#2`), or nil.
  public static func game(in input: String) -> Int? {
    guard let frag = URLComponents(string: input.trimmingCharacters(in: .whitespacesAndNewlines))?
      .fragment,
      frag.range(of: "^[1-9][0-9]{0,3}$", options: .regularExpression) != nil
    else { return nil }
    return Int(frag)
  }
}

/// Your online games' words (the web's src/ui/online-games.js and src/site/landing.mjs).
public enum OnlineGameWords {
  public static var title: String { gameText("Your online games") }
  public static var button: String { gameText("YOUR ONLINE GAMES") }
  public static var intro: String {
    gameText("The games you played on a pitch on this device, newest first. Each has its own link to watch it again or share it. The list stays on this device.")
  }
  public static var empty: String { gameText("No online games yet.") }

  /// "Brave Birch vs Lucky Larch": this device's side first. `passes` judges a kept name
  /// (the engine's `names`); one that fails, or none, is the side's default.
  public static func teams(_ g: OnlineGame, passes: (String) -> Bool) -> String {
    func side(_ k: String) -> String {
      if let t = g.names[k], passes(t) { return t }
      return gameText("Team \(k)")
    }
    let you = g.side ?? "A"
    return gameText("\(side(you)) vs \(side(you == "A" ? "B" : "A"))")
  }

  /// "Game 2 of best of 3 · You won".
  public static func result(_ g: OnlineGame) -> String {
    var parts: [String] = []
    if g.of > 1 { parts.append(g.game.map { gameText("Game \($0) of best of \(g.of)") } ?? gameText("Best of \(g.of)")) }
    parts.append(
      g.end == nil ? gameText("Not finished") : g.winner == nil ? gameText("Over") : g.winner == g.side ? gameText("You won") : gameText("You lost"))
    return parts.joined(separator: " · ")
  }
}

extension String {
  fileprivate func trimmingSuffix(_ suffix: String) -> String {
    hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
  }
}
