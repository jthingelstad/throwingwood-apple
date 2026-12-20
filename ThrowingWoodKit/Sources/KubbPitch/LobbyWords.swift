import Foundation

/// The lobby's words (3.1, the web's src/ui/lobby-words.js `LOBBY_TEXT`): the seats under
/// Us and Them, the one pill of facts, a centred card for every seat, the pitch menu and
/// PLAY. READY and Sides are the web's alone (Jamie, 2026-12-15): no words for them here.
public enum LobbyWords {
  public static let back = "Back"
  public static let menu = "Pitch menu"
  public static let play = "PLAY"

  // MARK: the note over PLAY (the LWait board)

  public static func openSeats(_ n: Int) -> String {
    n == 1 ? "1 seat open: tap it to fill" : "\(n) seats open: tap to fill"
  }
  public static let tapSeat = "Tap a seat to play"
  public static func emptySide(_ side: String, _ bot: String) -> String { "\(side): \(bot) plays" }
  public static func starts(_ host: String) -> String { "\(host) starts the game" }
  public static let hostStarts = "The host starts the game"

  // MARK: the head

  public static let quick = "Quick Pitch"
  public static let quickLine = "today only"
  public static let quickNote = "Sign in to make a pitch that lasts."
  public static let house = "House"
  public static let pin = "PIN"
  public static func modeWord(_ mode: PitchVisibility) -> String {
    switch mode {
    case .invite: "Invite only"
    case .open: "Open pitch"
    case .nearby: "Nearby"
    }
  }

  // MARK: a seat (the GSeat part)

  public static let fill = "Tap to fill"
  public static let sit = "Tap to sit"
  public static let you = "you"
  public static let host = "host"
  public static let guest = "guest"
  public static let bot = "bot"
  public static let away = "away"
  /// "Easy throw", "Standard throw", "Hard throw".
  public static func throwLine(_ level: String?) -> String {
    let word = ["easy": "Easy", "standard": "Standard", "hard": "Hard"][level ?? "standard"] ?? "Standard"
    return "\(word) throw"
  }

  // MARK: the box's foot

  public static let game = "This game"
  public static let watching = "Watching"
  public static let watchNone = "Nobody"
  /// You with no seat and nobody else watching (web 3.1.21).
  public static let watchYou = "You"
  /// Where nobody is off the teams (the TV's lobby).
  public static let noneWatching = "No one watching"
  public static func more(_ n: Int) -> String { "and \(n) more" }

  // MARK: the seat cards (LSeatOpen, LSeatPerson, LSeatBot)

  public static let fillTitle = "Fill this seat"
  public static let invite = "INVITE BY LINK"
  public static let tellTag = "Or tell them the tag"
  public static let orBot = "Or add a bot"
  public static let sitHere = "SIT HERE"
  public static let profile = "VIEW PROFILE"
  /// "MOVE TO THEM", "MOVE TO US".
  public static func moveTo(_ side: String) -> String { "MOVE TO \(side.uppercased())" }
  public static let remove = "REMOVE FROM PITCH"
  public static let removeBot = "REMOVE BOT"
  public static let level = "Level"
  public static let done = "DONE"
  public static let cancel = "CANCEL"
  /// "with us", "with Them" (a side's word, or its team name to a watcher).
  public static func withSide(_ side: String) -> String { "with \(side == SideWord.us ? "us" : side)" }
  public static let yourThrow = "Your throw"
  /// Why the throw cannot change: a match on a pitch this device plays has started
  /// (Jamie, 2026-12-19; OnlinePitch.throwLocked).
  public static let throwLocked = "Locked until this game ends."
  // FOLLOW in the lobby's head (Follow a pitch, the web's src/ui/lobby.jsx, 2026-12-19)
  public static let follow = "FOLLOW"
  public static let following = "FOLLOWING"
  public static let followOn = "Following. You'll get a notification when a player comes."
  /// Followed, but iOS's notifications are off for the app (the web's says the browser's).
  public static func followDenied(device: String) -> String {
    "Following. Notifications are off for Throwing Wood in the \(device)'s Settings."
  }
  public static let followQuiet = "Following. Find it under Following on Pick a pitch."
  public static let followTooMany = "You follow 50 pitches, the most there can be. Unfollow one first."
  public static let followFailed = "Couldn't do that. Try again."
  public static let unfollowed = "Not following this pitch."
  public static let sitOut = "SIT OUT"
  public static let mute = "MUTE HOLLERS"
  public static let unmute = "UNMUTE HOLLERS"
  public static let noProfile = "No profile yet."
  /// The kick's question (the Confirms board).
  public static func removeQuestion(_ name: String) -> String { "Remove \(name)?" }
  public static func removeDetail(_ name: String) -> String {
    "\(name) leaves this pitch and cannot join it again. Anyone else can still join with the link."
  }

  // MARK: the pitch menu (LMenu)

  public static func madeBy(_ name: String) -> String { "made by \(name)" }
  public static let share = "Share"
  public static func shareLine(_ tag: String?) -> String { tag.map { "Link and tag \($0)" } ?? "The link" }
  public static let shareGo = "SHARE"
  public static let options = "Options"
  public static func optionsLine(_ line: String) -> String { "For this game: \(line)" }
  public static let edit = "EDIT"
  public static let view = "VIEW"
  public static let changeScene = "Change scene"
  public static let change = "CHANGE"
  public static let pinLine = "Set when the pitch was made"
  public static let pinOn = "ON"
  public static let shuffle = "Shuffle teams"
  public static let shuffled = "Teams shuffled."
  public static let noShuffle = "Could not shuffle. Try again."
  public static let shuffleGo = "SHUFFLE"
  public static let lastGame = "Last game"
  public static let replayLine = "Watch the replay"
  public static let card = "This pitch"
  public static let cardLine = "Follow, players, games"
  public static let open = "OPEN"
  public static let games = "Games"

  // MARK: the options card (LOptions)

  public static let optionsTitle = "This game"
  public static let optionsSub = "For the next game only"
  public static func setBy(_ host: String) -> String { "\(host) sets these." }
  /// "Them plays as" over a side's team name.
  public static func teamName(_ side: String) -> String { "\(side) plays as" }
  public static func watchingTitle(_ n: Int) -> String { "Watching · \(n)" }
  /// A setting the newest engine has and the next game's does not (the web's
  /// `newerValue`, `newerNote`, `newerOff`; docs/ENGINES.md): kept, shown, never dropped.
  public static let newerValue = "Not on this pitch"
  public static func newerNote(_ version: String) -> String { "Needs every player on version \(version)." }
  /// Under the seats while such a setting is on: no names, nobody at fault.
  public static func newerOff(_ names: [String]) -> String {
    let list = names.count < 2 ? (names.first ?? "") : names.dropLast().joined(separator: ", ") + " and " + names.last!
    return "\(list) \(names.count > 1 ? "are" : "is") off for this game: not every player has the newest Throwing Wood."
  }

  /// The game's rows as the lobby names them, in its order, the empty side's last.
  public static let order = ["opening", "raising", "wind", "togo", "stacking", "computer"]
  public static let rows = [
    "opening": "First turns", "raising": "Raising", "wind": "Wind", "togo": "Throw for first",
    "stacking": "Kubb Stacking",
  ]
  /// Kubb Stacking's note (engine 3.3.0), on or off: Jamie's words for the setting
  /// (2026-12-20), the web's `LOBBY_TEXT.notes.stacking`.
  public static let stackingNote =
    "When thrown kubbs touch in the opposing half, stand them together as a stack where they landed, making them easier to knock down."
  public static let values = [
    "opening": ["2-4-6": "2-4-6", "six": "6 batons"],
    "raising": ["hand": "By hand", "auto": "Auto"],
  ]
  public static let notes = [
    "opening": [
      "2-4-6": "The first team throws 2 batons, the next 4, then 6 each.",
      "six": "Every turn is 6 batons, the first one too.",
    ],
    "togo": ["on": "A throw at the king picks who goes first.", "off": "Team A throws first."],
    "stacking": ["on": stackingNote, "off": stackingNote],
  ]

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
  /// "2-4-6 · wind off · throw for first · kubb stacking" (the box's foot and the menu's
  /// Options row); Kubb Stacking only when it is on.
  /// `wind` is the wind row's own word for its value. The web leads with its Sides
  /// ("2 v 2"), which the Apple apps do not have.
  public static func gameLine(_ options: [String: String], wind: String?) -> String {
    let opening = ["2-4-6": "2-4-6", "six": "6 batons"][options["opening"] ?? ""]
    let raising = options["raising"] == "auto" ? "raise auto" : nil
    let windWord = options["wind"] != nil ? "wind \((wind ?? options["wind"] ?? "").lowercased())" : nil
    let togo = options["togo"] == "on" ? "throw for first" : nil
    let stacking = options["stacking"] == "on" ? "kubb stacking" : nil
    return [opening, raising, windWord, togo, stacking].compactMap { $0 }.joined(separator: " · ")
  }

  // MARK: bots

  /// How each level plays (the web's `BOT_PLAYS`): a bot's card's line, and with `more`
  /// the Add a bot rows' elsewhere.
  public static let botPlays: [String: (line: String, more: String?)] = [
    "beginner": ("Tosses its kubbs and misses plenty.", "Good for learning."),
    "club": ("Hits its share and drops its kubbs in loose groups.", nil),
    "pro": ("Rarely misses. Drops tight groups.", "Bring your best."),
  ]
  public static let botLevels = [("beginner", "Beginner"), ("club", "Club"), ("pro", "Pro")]
  public static func levelWord(_ level: String) -> String {
    botLevels.first { $0.0 == level }?.1 ?? (level == "kid" ? "Kid" : level.capitalized)
  }
  /// "Club Bot" (the web's `botLevelName`).
  public static func botName(_ level: String) -> String {
    "\(botLevels.first { $0.0 == level }?.1 ?? "Club") Bot"
  }
}

/// The two sides as the lobby names them (the web's `SIDE_WORD`): yours is Us, the other
/// Them; to someone with no seat, the team names.
public enum SideWord {
  public static let us = "Us"
  public static let them = "Them"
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

  /// The web's `seatPlan` at one seat a side (the Apple apps have no Sides): a side with
  /// nobody shows one open seat; a viewer with no seat (`unseated`) gets a seat to tap on
  /// any side with room, which never keeps PLAY off. The host gets no extra seat: only the
  /// seats the mode has, as the web shows them without its Sides row (Jamie, 2026-12-15).
  public static func seats(_ ids: [String: [String]], unseated: Bool) -> Plan {
    var plan = Plan()
    for side in ["A", "B"] {
      let list = ids[side] ?? []
      var row: [String?] = list
      var free = max(0, 1 - list.count)
      if list.isEmpty { plan.empty.append(side) }
      if unseated, free == 0, list.count < teamMax { free = 1 }
      row += Array(repeating: nil, count: free)
      if side == "A" { plan.A = row } else { plan.B = row }
    }
    return plan
  }

  /// A person's line under their name: "you · host", "away", "Hard throw", "guest".
  public static func personLine(you: Bool, host: Bool, away: Bool, throwLevel: String?, guest: Bool) -> String {
    var words = [you ? LobbyWords.you : nil, host ? LobbyWords.host : nil, away ? LobbyWords.away : nil]
      .compactMap { $0 }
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

  /// The one line over PLAY (the web's `hintOf`, without READY).
  public static func hint(
    host: Bool, mySide: String?, hostName: String?, players: Int, plan: Plan, words: [String: String],
    emptyBot: String
  ) -> String? {
    if !host {
      if mySide == nil { return LobbyWords.tapSeat }
      return hostName.map(LobbyWords.starts) ?? LobbyWords.hostStarts
    }
    if players == 0 { return LobbyWords.tapSeat }
    if plan.open > 0 { return LobbyWords.openSeats(plan.open) }
    if let side = plan.empty.first { return LobbyWords.emptySide(words[side] ?? side, emptyBot) }
    return nil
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
