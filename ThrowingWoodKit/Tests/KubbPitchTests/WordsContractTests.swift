import Foundation
import Testing

@testable import KubbPitch

/// The words contract: every lobby word in the web's contract/words.json (vendored by
/// scripts/vendor-words.sh at a web commit) is either one of `LobbyWords`' own, equal to the
/// web's, or listed below with the reason the app leaves it out or says it differently.
/// A new web word, or a changed one, fails here when REF moves, until the app follows.
@Suite(.tags(.everyChange)) struct WordsContractTests {
  /// One argument of a sampled function word: a number, a string or JSON null.
  enum Arg: Decodable, Sendable {
    case int(Int), text(String), list([String]), none
    init(from decoder: Decoder) throws {
      let c = try decoder.singleValueContainer()
      if c.decodeNil() { self = .none } else if let n = try? c.decode(Int.self) { self = .int(n) } else if let l = try? c.decode([String].self) {
        self = .list(l)
      } else {
        self = .text(try c.decode(String.self))
      }
    }
    var list: [String] { if case .list(let l) = self { l } else { [] } }
    var int: Int { if case .int(let n) = self { n } else { -1 } }
    var text: String? { if case .text(let s) = self { s } else { nil } }
  }

  struct Case: Decodable { let args: [Arg]; let text: String }

  /// The vendored contract, read as plain JSON: `lobby` and `sides`.
  static func contract() throws -> (lobby: [String: Any], sides: [String: String]) {
    let url = try #require(Bundle.module.url(forResource: "words", withExtension: "json", subdirectory: "Fixtures"))
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    #expect(object["schema"] as? Int == 1)
    return (try #require(object["lobby"] as? [String: Any]), try #require(object["sides"] as? [String: String]))
  }

  /// Plain words: the web's key and the app's text.
  static let plain: [String: String] = [
    "back": LobbyWords.back, "menu": LobbyWords.menu, "play": LobbyWords.play,
    "tapSeat": LobbyWords.tapSeat, "hostStarts": LobbyWords.hostStarts,
    "quick": LobbyWords.quick, "quickLine": LobbyWords.quickLine, "quickNote": LobbyWords.quickNote,
    "house": LobbyWords.house, "pin": LobbyWords.pin,
    "fill": LobbyWords.fill, "sit": LobbyWords.sit, "you": LobbyWords.you, "host": LobbyWords.host,
    "guest": LobbyWords.guest, "bot": LobbyWords.bot, "away": LobbyWords.away,
    "game": LobbyWords.game, "watching": LobbyWords.watching, "watchNone": LobbyWords.watchNone,
    "watchYou": LobbyWords.watchYou,
    "fillTitle": LobbyWords.fillTitle, "invite": LobbyWords.invite, "tellTag": LobbyWords.tellTag,
    "orBot": LobbyWords.orBot, "sitHere": LobbyWords.sitHere, "profile": LobbyWords.profile,
    "remove": LobbyWords.remove, "removeBot": LobbyWords.removeBot, "level": LobbyWords.level,
    "done": LobbyWords.done, "yourThrow": LobbyWords.yourThrow, "sitOut": LobbyWords.sitOut,
    "noProfile": LobbyWords.noProfile,
    "share": LobbyWords.share, "shareGo": LobbyWords.shareGo, "options": LobbyWords.options,
    "edit": LobbyWords.edit, "view": LobbyWords.view, "changeScene": LobbyWords.changeScene,
    "change": LobbyWords.change, "pinLine": LobbyWords.pinLine, "pinOn": LobbyWords.pinOn,
    "shuffle": LobbyWords.shuffle, "shuffled": LobbyWords.shuffled, "noShuffle": LobbyWords.noShuffle,
    "shuffleGo": LobbyWords.shuffleGo, "lastGame": LobbyWords.lastGame,
    "replayLine": LobbyWords.replayLine, "card": LobbyWords.card, "cardLine": LobbyWords.cardLine,
    "open": LobbyWords.open, "games": LobbyWords.games, "optionsTitle": LobbyWords.optionsTitle,
    "optionsSub": LobbyWords.optionsSub,
    "throwLocked": LobbyWords.throwLocked, "follow": LobbyWords.follow, "following": LobbyWords.following,
    "followOn": LobbyWords.followOn, "followQuiet": LobbyWords.followQuiet,
    "followTooMany": LobbyWords.followTooMany, "followFailed": LobbyWords.followFailed,
    "unfollowed": LobbyWords.unfollowed,
    "newerValue": LobbyWords.newerValue,
  ]

  /// Function words: the web's key and the app's function over the sampled arguments.
  static let made: [String: @Sendable ([Arg]) -> String] = [
    "openSeats": { LobbyWords.openSeats($0[0].int) },
    "emptySide": { LobbyWords.emptySide($0[0].text ?? "", $0[1].text ?? "") },
    "starts": { LobbyWords.starts($0[0].text ?? "") },
    "throwLine": { LobbyWords.throwLine($0[0].text) },
    "more": { LobbyWords.more($0[0].int) },
    "moveTo": { LobbyWords.moveTo($0[0].text ?? "") },
    "withSide": { LobbyWords.withSide($0[0].text ?? "") },
    "madeBy": { LobbyWords.madeBy($0[0].text ?? "") },
    "shareLine": { LobbyWords.shareLine($0[0].text) },
    "optionsLine": { LobbyWords.optionsLine($0[0].text ?? "") },
    "setBy": { LobbyWords.setBy($0[0].text ?? "") },
    "teamName": { LobbyWords.teamName($0[0].text ?? "") },
    "watchingTitle": { LobbyWords.watchingTitle($0[0].int) },
    "newerNote": { LobbyWords.newerNote($0[0].text ?? "") },
    "newerOff": { LobbyWords.newerOff($0[0].list) },
  ]

  /// Web words the app leaves out or says elsewhere, each with why. Shrink this list; never
  /// grow it to make a new web word pass without a reason.
  static let notHere: [String: String] = [
    "ready": "READY is the web's alone (Jamie, 2026-12-15)",
    "notReady": "READY is the web's alone (Jamie, 2026-12-15)",
    "readyCount": "READY is the web's alone (Jamie, 2026-12-15)",
    "isReady": "READY is the web's alone (Jamie, 2026-12-15)",
    "sides": "Sides is the web's alone (Jamie, 2026-12-15)",
    "sidesChoice": "Sides is the web's alone (Jamie, 2026-12-15)",
    "modes": "LobbyWords.modeWord, checked below",
    "rows": "LobbyWords.rows, checked below",
    "values": "LobbyWords.values, checked below",
    "notes": "LobbyWords.notes, checked below",
    "line": "LobbyWords.gameLine builds the line (LobbyWordsTests.thisGameIsOneLine)",
    "replay": "the app's REPLAY is EndWords.replay and YourGamesWords.replay",
    "owner": "gap: the app's seat line has no owner tag yet (found by this contract, 2026-12-19)",
    "followDenied": "LobbyWords.followDenied(device:) names the iPhone's or iPad's Settings, not a browser's",
    "followNoPush": "a browser that cannot show notifications; every iPhone and iPad can",
    "followOff": "gap: a refused FOLLOW says only that it did not work (found by this contract, 2026-12-24)",
    "followPin": "gap: a refused FOLLOW says only that it did not work (found by this contract, 2026-12-24)",
    "shuffleName": "gap: the app's seat card has no NEW NAME yet (found by this contract, 2026-12-19)",
  ]

  @Test func everyWebWordIsTheAppsOrListed() throws {
    let lobby = try Self.contract().lobby
    let known = Set(Self.plain.keys).union(Self.made.keys).union(Self.notHere.keys)
    let unknown = Set(lobby.keys).subtracting(known).sorted()
    #expect(unknown.isEmpty, "web words the app neither has nor lists: \(unknown)")
    let gone = known.subtracting(lobby.keys).sorted()
    #expect(gone.isEmpty, "words listed here that the web no longer has: \(gone)")
  }

  @Test func plainWordsAreTheWebs() throws {
    let lobby = try Self.contract().lobby
    for (key, mine) in Self.plain {
      guard let web = lobby[key] as? String else {
        Issue.record("\(key) is not a plain word on the web")
        continue
      }
      #expect(mine == web, "\(key): app \"\(mine)\", web \"\(web)\"")
    }
  }

  @Test func madeWordsAreTheWebsCaseForCase() throws {
    struct Made: Decodable { let cases: [Case] }
    let lobby = try Self.contract().lobby
    for (key, make) in Self.made {
      let entry = try #require(lobby[key] as? [String: Any], "\(key) is not a function word on the web")
      let data = try JSONSerialization.data(withJSONObject: entry)
      let made = try JSONDecoder().decode(Made.self, from: data)
      #expect(!made.cases.isEmpty, "\(key) has no cases")
      for c in made.cases {
        #expect(make(c.args) == c.text, "\(key)(\(c.args)): app \"\(make(c.args))\", web \"\(c.text)\"")
      }
    }
  }

  /// The device-in-use words (web 3.2.25), every one the app's.
  @Test func activeWordsAreTheWebs() throws {
    let url = try #require(Bundle.module.url(forResource: "words", withExtension: "json", subdirectory: "Fixtures"))
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let active = try #require(object["active"] as? [String: String])
    let mine = [
      "title": ActiveWords.title, "line": ActiveWords.line, "useHere": ActiveWords.useHere,
      "home": ActiveWords.home, "failed": ActiveWords.failed, "shop": ActiveWords.shop,
    ]
    #expect(active == mine)
  }

  /// Your games (`games`): every plain word and every sampled case, as the web's.
  @Test func gamesWordsAreTheWebs() throws {
    let url = try #require(Bundle.module.url(forResource: "words", withExtension: "json", subdirectory: "Fixtures"))
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let games = try #require(object["games"] as? [String: Any])
    typealias G = GamesWords
    let plain: [String: String] = [
      "aPitch": G.aPitch, "again": G.again, "back": G.back, "backyard": G.backyard, "copied": G.copied,
      "empty": G.empty, "failed": G.failed, "follow": G.follow, "following": G.following, "gone": G.gone,
      "guestStrip": G.guestStrip, "lost": G.lost, "more": G.more, "over": G.over, "play": G.play,
      "played": G.played, "replay": G.replay, "share": G.share, "signIn": G.signIn, "title": G.title,
      "tryAgain": G.tryAgain, "watched": G.watched, "won": G.won, "you": G.you, "youLost": G.youLost,
      "youWon": G.youWon,
    ]
    let made: [String: (Arg) -> String] = [
      "guestCome": { G.guestCome($0.int) }, "madeBy": { G.madeBy($0.text ?? "") },
      "sideWon": { G.sideWon($0.text ?? "") }, "team": { G.team($0.text ?? "") },
      "withYou": { G.withYou($0.int) },
    ]
    let hows = ["king", "king toppled early", "king toppled by a thrown kubb", "resigned"]
    #expect(Set(games.keys) == Set(plain.keys).union(made.keys).union(["how"]), "a games word the app lacks")
    for (key, text) in plain { #expect(games[key] as? String == text, "games.\(key)") }
    func cases(_ any: Any?) throws -> [Case] {
      let data = try JSONSerialization.data(withJSONObject: try #require(any as? [String: Any])["cases"] as Any)
      return try JSONDecoder().decode([Case].self, from: data)
    }
    for (key, word) in made {
      for c in try cases(games[key]) { #expect(word(c.args[0]) == c.text, "games.\(key)") }
    }
    let how = try #require(games["how"] as? [String: Any])
    #expect(Set(how.keys) == Set(hows))
    for h in hows {
      for c in try cases(how[h]) { #expect(G.how(h, turn: c.args[0].int) == c.text, "games.how.\(h)") }
    }
  }

  @Test func tablesAndSidesAreTheWebs() throws {
    let (lobby, sides) = try Self.contract()
    #expect(lobby["rows"] as? [String: String] == LobbyWords.rows)
    #expect(lobby["values"] as? [String: [String: String]] == LobbyWords.values)
    #expect(lobby["notes"] as? [String: [String: String]] == LobbyWords.notes)
    let modes = try #require(lobby["modes"] as? [String: String])
    #expect(modes["invite"] == LobbyWords.modeWord(.invite))
    #expect(modes["open"] == LobbyWords.modeWord(.open))
    #expect(modes["nearby"] == LobbyWords.modeWord(.nearby))
    #expect(sides["us"] == SideWord.us && sides["them"] == SideWord.them)
  }
}
