import Foundation

/// The lobby's words (3.1, the web's src/ui/lobby-words.js `LOBBY_TEXT`): the seats under
/// Us and Them, the one pill of facts, a centred card for every seat, the pitch menu and
/// PLAY, everyone else's READY and the host's Sides (Jamie, 2026-12-24: "Follow the web on
/// all of those").
public enum LobbyWords {
  public static var back: String { gameText("Back") }
  public static var menu: String { gameText("Pitch menu") }
  public static var play: String { gameText("PLAY") }
  /// Everyone's but the host's button under the seats; pressed it reads "READY ✓".
  public static var ready: String { gameText("READY") }
  public static var notReady: String { gameText("NOT READY") }
  public static func readyButton(on: Bool) -> String { on ? "\(ready) ✓" : ready }

  // MARK: the note over PLAY (the LWait board)

  public static func openSeats(_ n: Int) -> String {
    n == 1 ? gameText("1 seat open: tap it to fill") : gameText("\(n) seats open: tap to fill")
  }
  public static var tapSeat: String { gameText("Tap a seat to play") }
  public static func emptySide(_ side: String, _ bot: String) -> String { gameText("\(side): \(bot) plays") }
  /// A race with places nobody took.
  public static var fills: String { gameText("Bots take the empty places.") }
  public static func starts(_ host: String) -> String { gameText("\(host) starts the game") }
  public static var hostStarts: String { gameText("The host starts the game") }
  /// The host's line once every seat is filled: how many have pressed READY.
  public static func readyCount(_ n: Int) -> String {
    n == 1 ? gameText("1 friend ready") : gameText("\(n) friends ready")
  }

  // MARK: the head

  public static var quick: String { gameText("Quick Pitch") }
  public static var quickLine: String { gameText("today only") }
  public static var quickNote: String { gameText("Sign in to make a pitch that lasts.") }
  public static var house: String { gameText("House") }
  public static let pin = "PIN"
  public static func modeWord(_ mode: PitchVisibility) -> String {
    switch mode {
    case .invite: gameText("Invite only")
    case .open: gameText("Open pitch")
    case .nearby: gameText("Nearby")
    }
  }

  // MARK: a seat (the GSeat part)

  public static var fill: String { gameText("Tap to fill") }
  public static var sit: String { gameText("Tap to sit") }
  public static var you: String { gameText("you") }
  public static var host: String { gameText("host") }
  public static var guest: String { gameText("guest") }
  public static var bot: String { gameText("bot") }
  public static var away: String { gameText("away") }
  /// On the seat of someone who pressed READY.
  public static var isReady: String { gameText("ready") }
  /// "Easy throw", "Standard throw", "Hard throw".
  public static func throwLine(_ level: String?) -> String {
    let word = ["easy": gameText("Easy"), "standard": gameText("Standard"), "hard": gameText("Hard")][level ?? "standard"] ?? gameText("Standard")
    return gameText("\(word) throw")
  }

  // MARK: the box's foot

  public static var game: String { gameText("This game") }
  public static var watching: String { gameText("Watching") }
  public static var watchNone: String { gameText("Nobody") }
  /// You with no seat and nobody else watching (web 3.1.21).
  public static var watchYou: String { gameText("You") }
  /// Where nobody is off the teams (the TV's lobby).
  public static var noneWatching: String { gameText("No one watching") }
  public static func more(_ n: Int) -> String { gameText("and \(n) more") }

  // MARK: the seat cards (LSeatOpen, LSeatPerson, LSeatBot)

  public static var fillTitle: String { gameText("Fill this seat") }
  public static var invite: String { gameText("INVITE BY LINK") }
  public static var tellTag: String { gameText("Or tell them the tag") }
  public static var orBot: String { gameText("Or add a bot") }
  public static var sitHere: String { gameText("SIT HERE") }
  public static var profile: String { gameText("VIEW PROFILE") }
  /// "MOVE TO THEM", "MOVE TO US".
  public static func moveTo(_ side: String) -> String { gameText("MOVE TO \(side.uppercased())") }
  public static var remove: String { gameText("REMOVE FROM PITCH") }
  public static var removeBot: String { gameText("REMOVE BOT") }
  public static var level: String { gameText("Level") }
  public static var done: String { gameText("DONE") }
  public static var cancel: String { gameText("CANCEL") }
  /// "with us", "with Them" (a side's word, or its team name to a watcher).
  public static func withSide(_ side: String) -> String { gameText("with \(side == SideWord.us ? gameText("us") : side)") }
  public static var yourThrow: String { gameText("Your throw") }
  /// Why the throw cannot change: a match on a pitch this device plays has started
  /// (Jamie, 2026-12-19; OnlinePitch.throwLocked).
  public static var throwLocked: String { gameText("Locked until this game ends.") }
  // FOLLOW in the lobby's head (Follow a pitch, the web's src/ui/lobby.jsx, 2026-12-19)
  public static var follow: String { gameText("FOLLOW") }
  public static var following: String { gameText("FOLLOWING") }
  public static var followOn: String { gameText("Following. You'll get a notification when a player comes.") }
  /// Followed, but iOS's notifications are off for the app (the web's says the browser's).
  public static func followDenied(device: String) -> String {
    gameText("Following. Notifications are off for Throwing Wood in the \(device)'s Settings.")
  }
  public static var followQuiet: String { gameText("Following. Find it under Following on Pitches.") }
  public static var followTooMany: String { gameText("You follow 50 pitches, the most there can be. Unfollow one first.") }
  public static var followFailed: String { gameText("Couldn't do that. Try again.") }
  public static var followPin: String { gameText("This pitch has a PIN. Play here first, then follow it.") }
  public static var followOff: String { gameText("The host took you off this pitch, so you can't follow it.") }
  public static var unfollowed: String { gameText("Not following this pitch.") }
  public static var sitOut: String { gameText("SIT OUT") }
  public static var noProfile: String { gameText("No profile yet.") }
  /// The kick's question (the Confirms board).
  public static func removeQuestion(_ name: String) -> String { gameText("Remove \(name)?") }
  public static func removeDetail(_ name: String) -> String {
    gameText("\(name) leaves this pitch and cannot join it again. Anyone else can still join with the link.")
  }

  // MARK: the pitch menu (LMenu)

  public static func madeBy(_ name: String) -> String { gameText("made by \(name)") }
  public static var share: String { gameText("Share") }
  public static func shareLine(_ tag: String?) -> String { tag.map { gameText("Link and tag \($0)") } ?? gameText("The link") }
  public static var shareGo: String { gameText("SHARE") }
  public static var options: String { gameText("Options") }
  public static func optionsLine(_ line: String) -> String { gameText("For this game: \(line)") }
  public static var edit: String { gameText("EDIT") }
  public static var view: String { gameText("VIEW") }
  public static var changeScene: String { gameText("Change scene") }
  public static var change: String { gameText("CHANGE") }
  public static var pinLine: String { gameText("Set when the pitch was made") }
  public static var pinOn: String { gameText("ON") }
  public static var shuffle: String { gameText("Shuffle teams") }
  public static var shuffled: String { gameText("Teams shuffled.") }
  public static var noShuffle: String { gameText("Could not shuffle. Try again.") }
  public static var shuffleGo: String { gameText("SHUFFLE") }
  public static var lastGame: String { gameText("Last game") }
  public static var replayLine: String { gameText("Watch the replay") }
  public static var card: String { gameText("This pitch") }
  public static var cardLine: String { gameText("Follow, players, games") }
  public static var open: String { gameText("OPEN") }
  public static var games: String { gameText("Games") }

  // MARK: the options card (LOptions)

  public static var optionsTitle: String { gameText("This game") }
  public static var optionsSub: String { gameText("For the next game only") }
  /// The card's first row: how many seats each side shows, "1 v 1" to "6 v 6".
  public static var sides: String { gameText("Sides") }
  public static func sidesChoice(_ n: Int) -> String { gameText("\(n) v \(n)") }
  public static func setBy(_ host: String) -> String { gameText("\(host) sets these.") }
  /// "Them plays as" over a side's team name.
  public static func teamName(_ side: String) -> String { gameText("\(side) plays as") }
  public static func watchingTitle(_ n: Int) -> String { gameText("Watching · \(n)") }
  /// A setting the newest engine has and the next game's does not (the web's
  /// `newerValue`, `newerNote`, `newerOff`; docs/ENGINES.md): kept, shown, never dropped.
  public static var newerValue: String { gameText("Not on this pitch") }
  public static func newerNote(_ version: String) -> String { gameText("Needs every player on version \(version).") }
  /// Under the seats while such a setting is on: no names, nobody at fault.
  public static func newerOff(_ names: [String]) -> String {
    let list = names.count < 2 ? (names.first ?? "") : names.dropLast().joined(separator: ", ") + gameText(" and ") + names.last!
    return gameText("\(list) \(names.count > 1 ? gameText("are") : gameText("is")) off for this game: not every player has the newest Throwing Wood.")
  }

  /// The game's rows as the lobby names them, in its order, the empty side's last.
  public static let order = ["opening", "raising", "wind", "togo", "stacking", "computer"]
  public static var rows: [String: String] {
    [
      "opening": gameText("First turns"), "raising": gameText("Raising"), "wind": gameText("Wind"), "togo": gameText("Throw for first"),
      "stacking": gameText("Kubb Stacking"),
    ]
  }
  /// Kubb Stacking's note (engine 3.3.0), on or off: Jamie's words for the setting
  /// (2026-12-20), the web's `LOBBY_TEXT.notes.stacking`.
  public static var stackingNote: String {
    gameText("When thrown kubbs touch in the opposing half, stand them together as a stack where they landed, making them easier to knock down.")
  }
  public static var values: [String: [String: String]] {
    [
      "opening": ["2-4-6": "2-4-6", "six": gameText("6 batons")],
      "raising": ["hand": gameText("By hand"), "auto": gameText("Auto")],
    ]
  }
  public static var notes: [String: [String: String]] {
    [
      "opening": [
        "2-4-6": gameText("The first team throws 2 batons, the next 4, then 6 each."),
        "six": gameText("Every turn is 6 batons, the first one too."),
      ],
      "togo": ["on": gameText("A throw at the king picks who goes first."), "off": gameText("Team A throws first.")],
      "stacking": ["on": stackingNote, "off": stackingNote],
    ]
  }

  /// The head's pill: "Beach · Nearby" with the PIN after it (the lock is drawn) and the
  /// tag when the title is the pitch's name; a house pitch's "Park · House · Club"; a
  /// Quick Pitch's "Park · today only".
  public static func headFacts(
    scene: String, mode: PitchVisibility?, pin: Bool, quick: Bool, house: String?, tag: String? = nil
  ) -> (words: String, pin: Bool, tag: String?) {
    if quick { return ([scene, quickLine].joined(separator: " · "), false, nil) }
    if let house { return ([scene, Self.house, levelWord(house)].joined(separator: " · "), false, nil) }
    return ([scene, mode.map(modeWord)].compactMap { $0 }.joined(separator: " · "), pin, tag)
  }
  /// The pill as VoiceOver reads it, one element: "Beach · Nearby · PIN · #PK7MPQ2R", then
  /// "Reconnecting…" while it is. Combining the pill's pieces would read each " · " as an
  /// empty part ("Beach · Nearby,  · ,  PIN").
  public static func headSpoken(
    _ f: (words: String, pin: Bool, tag: String?), status: String? = nil
  ) -> String {
    [f.words, f.pin ? pin : nil, f.tag, status].compactMap { $0 }.joined(separator: " · ")
  }
  /// "Lea Moss, Tom Reyes and 4 more"; "Nobody".
  public static func watchingLine(_ names: [String]) -> String {
    if names.isEmpty { return watchNone }
    if names.count <= 2 { return names.joined(separator: ", ") }
    return "\(names.prefix(2).joined(separator: ", ")) \(more(names.count - 2))"
  }
  /// "2 v 2 · 2-4-6 · wind off · throw for first · kubb stacking" (the box's foot and the
  /// menu's Options row); Kubb Stacking only when it is on. `wind` is the wind row's own
  /// word for its value; `sides` the lobby's Sides, which leads the line where there is one.
  /// A side with more on it than the host's Sides is counted as it sits, the viewer's own
  /// first (`seated`): "2 v 1".
  public static func gameLine(
    _ options: [String: String], wind: String?, sides: Int? = nil, seated: [Int] = []
  ) -> String {
    let opening = ["2-4-6": "2-4-6", "six": gameText("6 batons")][options["opening"] ?? ""]
    let raising = options["raising"] == "auto" ? gameText("raise auto") : nil
    let windWord = options["wind"] != nil ? gameText("wind \((wind ?? options["wind"] ?? "").lowercased())") : nil
    let togo = options["togo"] == "on" ? gameText("throw for first") : nil
    let stacking = options["stacking"] == "on" ? gameText("kubb stacking") : nil
    let over = seated.count == 2 && (seated.max() ?? 0) > (sides ?? .max)
    let size = over ? gameText("\(max(1, seated[0])) v \(max(1, seated[1]))") : sides.map(sidesChoice)
    return [size, opening, raising, windWord, togo, stacking].compactMap { $0 }
      .joined(separator: " · ")
  }

  // MARK: bots

  /// How each level plays (the web's `BOT_PLAYS`): a bot's card's line, and with `more`
  /// the Add a bot rows' elsewhere.
  public static var botPlays: [String: (line: String, more: String?)] {
    [
      "beginner": (gameText("Tosses its kubbs and misses plenty."), gameText("Good for learning.")),
      "club": (gameText("Hits its share and drops its kubbs in loose groups."), nil),
      "pro": (gameText("Rarely misses. Drops tight groups."), gameText("Bring your best.")),
    ]
  }
  public static var botLevels: [(String, String)] { [("beginner", gameText("Beginner")), ("club", gameText("Club")), ("pro", gameText("Pro"))] }
  public static func levelWord(_ level: String) -> String {
    botLevels.first { $0.0 == level }?.1 ?? (level == "kid" ? gameText("Kid") : level.capitalized)
  }
  /// "Club Bot" (the web's `botLevelName`).
  public static func botName(_ level: String) -> String {
    // whole names: German and Swedish do not put them together from the level's word
    switch level {
    case "beginner": gameText("Beginner Bot")
    case "pro": gameText("Pro Bot")
    default: gameText("Club Bot")
    }
  }
}

/// The two sides as the lobby names them (the web's `SIDE_WORD`): yours is Us, the other
/// Them; to someone with no seat, the team names.
public enum SideWord {
  public static var us: String { gameText("Us") }
  public static var them: String { gameText("Them") }
  public static func of(_ mySide: String?, teamName: (String) -> String) -> [String: String] {
    switch mySide {
    case "A": ["A": us, "B": them]
    case "B": ["A": them, "B": us]
    default: ["A": teamName("A"), "B": teamName("B")]
    }
  }
}

/// The lobby's rules for what the screen shows (the web's src/ui/lobby-words.js
/// `seatPlan` and `shuffled`, src/ui/lobby.js's seat lines and `hintOf`), pure.
public enum LobbyPlan {
  public static let teamMax = 6

  /// The seats as the screen lays them out: each side's players in throwing order (an id
  /// each), then its open seats (nil). `open` counts the seats that keep PLAY off; `empty`
  /// the sides nobody sits on (a bot plays them).
  public struct Plan: Equatable {
    public var A: [String?] = [], B: [String?] = []
    public var open = 0
    public var empty: [String] = []
    public subscript(side: String) -> [String?] { side == "A" ? A : B }
  }

  /// The Sides the host may pick (the web's `SIDES`, the Backyard's own).
  public static let sides = [1, 2, 3, 6]
  /// How many seats a side shows: the host's Sides, the document's own top-level `sides`
  /// (`PitchController.setSides`), else one (the web's `sidesOf`).
  public static func sidesOf(_ kept: Int?) -> Int { kept.flatMap { sides.contains($0) ? $0 : nil } ?? 1 }
  /// The Sides bar's parts: none smaller than a side already is (`off`; the web's
  /// `sidesChoices`).
  public static func sidesChoices(_ ids: [String: [String]]) -> [(n: Int, text: String, off: Bool)] {
    let most = max(ids["A"]?.count ?? 0, ids["B"]?.count ?? 0)
    return sides.map { ($0, LobbyWords.sidesChoice($0), $0 < most) }
  }

  /// The web's `seatPlan`: each side's players, then its open seats up to the host's
  /// Sides. The open seats on a side someone sits on keep PLAY off (`open`); a side with
  /// nobody is played by a bot, so its seats wait for nobody. A viewer with no seat
  /// (`unseated`) gets a seat to tap on any side with room, which never keeps PLAY off.
  public static func seats(_ ids: [String: [String]], sides: Int = 1, unseated: Bool, most: Int = teamMax) -> Plan {
    var plan = Plan()
    for side in ["A", "B"] {
      let list = ids[side] ?? []
      var row: [String?] = list
      var free = max(0, min(most, sides) - list.count)
      if !list.isEmpty { plan.open += free }
      if list.isEmpty { plan.empty.append(side) }
      if unseated, free == 0, list.count < most { free = 1 }
      row += Array(repeating: nil, count: free)
      if side == "A" { plan.A = row } else { plan.B = row }
    }
    return plan
  }

  /// The people of a race in the order they take their lanes (the engine's lineup): A1, B1,
  /// A2, B2.
  public static func lanes<T>(_ a: [T], _ b: [T]) -> [T] {
    (0..<max(a.count, b.count)).flatMap { i in [a, b].compactMap { i < $0.count ? $0[i] : nil } }
  }

  /// A person's line under their name: "you · host", "ready", "away", "Hard throw",
  /// "guest". The host is never ready: the host starts the game.
  public static func personLine(
    you: Bool, host: Bool, ready: Bool = false, away: Bool, throwLevel: String?, guest: Bool
  ) -> String {
    var words = [
      you ? LobbyWords.you : nil, host ? LobbyWords.host : nil, ready && !host ? LobbyWords.isReady : nil,
      away ? LobbyWords.away : nil,
    ].compactMap { $0 }
    if words.count <= (you ? 1 : 0) {
      if let t = throwLevel {
        words.append(LobbyWords.throwLine(t))
      } else if guest {
        words.append(LobbyWords.guest)
      }
    }
    return words.joined(separator: " · ")
  }
  /// A bot's line: "bot" under a name that says it ("Club Bot"), else "bot · Club"; a
  /// Kid match's "Kid".
  public static func botLine(named: Bool, level: String, kid: Bool) -> String {
    if kid { return LobbyWords.levelWord("kid") }
    return named ? LobbyWords.bot : "\(LobbyWords.bot) · \(LobbyWords.levelWord(level))"
  }

  /// The one line over PLAY or READY (the web's `hintOf`): for the host what keeps PLAY
  /// off, then the empty side's bot, then how many seats are ready.
  public static func hint(
    host: Bool, mySide: String?, hostName: String?, players: Int, plan: Plan, words: [String: String],
    emptyBot: String, ready: Int = 0, race: Bool = false, fillers: Bool = false
  ) -> String? {
    if !host {
      if mySide == nil { return LobbyWords.tapSeat }
      return hostName.map(LobbyWords.starts) ?? LobbyWords.hostStarts
    }
    if players == 0 { return LobbyWords.tapSeat }
    if race { return fillers ? LobbyWords.fills : ready > 0 ? LobbyWords.readyCount(ready) : nil }
    if plan.open > 0 { return LobbyWords.openSeats(plan.open) }
    if let side = plan.empty.first { return LobbyWords.emptySide(words[side] ?? side, emptyBot) }
    return ready > 0 ? LobbyWords.readyCount(ready) : nil
  }

  /// Watching's line: "You" when you are the only one watching, else the others' names.
  /// Nil when nobody watches (the line is not shown, web 3.1.21).
  public static func watchingLine(_ watchers: [(name: String, you: Bool)]) -> String? {
    if watchers.isEmpty { return nil }
    if watchers.allSatisfy(\.you) { return LobbyWords.watchYou }
    return LobbyWords.watchingLine(watchers.filter { !$0.you }.map(\.name))
  }

  /// The same players dealt to the two sides at random, each side keeping its size (the
  /// web's `shuffled`, Fisher-Yates).
  public static func shuffled(
    _ ids: [String: [String]], random: (Int) -> Int = { Int.random(in: 0..<$0) }
  ) -> [String: [String]] {
    var all = (ids["A"] ?? []) + (ids["B"] ?? [])
    var i = all.count - 1
    while i > 0 {
      let j = random(i + 1)
      all.swapAt(i, j)
      i -= 1
    }
    let n = ids["A"]?.count ?? 0
    return ["A": Array(all.prefix(n)), "B": Array(all.dropFirst(n))]
  }
}
