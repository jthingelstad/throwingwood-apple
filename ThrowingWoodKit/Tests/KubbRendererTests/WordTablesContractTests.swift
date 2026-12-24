import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

/// The word tables of the web's contract/words.json beyond the lobby, sides, active and
/// games (WordsContractTests in KubbPitchTests checks those): pin, chips, pitchCard, you,
/// end, outOfStep, scene, update and away (AwayWords). Every key of each table is the app's own word,
/// equal to the web's (plain, or case for case for a function word), or listed in
/// `notHere` with the reason. A new web word fails here when scripts/vendor-words.sh
/// moves REF, until the app follows or lists it.
@Suite(.tags(.everyChange)) struct WordTablesContractTests {
  /// One argument of a sampled function word.
  enum Arg: Decodable, Sendable {
    case int(Int), text(String), bool(Bool), none
    init(from decoder: Decoder) throws {
      let c = try decoder.singleValueContainer()
      if c.decodeNil() {
        self = .none
      } else if let b = try? c.decode(Bool.self) {
        self = .bool(b)
      } else if let n = try? c.decode(Int.self) {
        self = .int(n)
      } else {
        self = .text(try c.decode(String.self))
      }
    }
    var int: Int { if case .int(let n) = self { n } else { -1 } }
    var text: String? { if case .text(let s) = self { s } else { nil } }
    var string: String { text ?? "" }
    var bool: Bool { if case .bool(let b) = self { b } else { false } }
  }

  struct Case: Decodable { let args: [Arg]; let text: String }
  struct Made: Decodable { let cases: [Case] }

  typealias Word = @Sendable ([Arg]) -> String

  /// One table: the app's plain words, its function words and the web words it leaves out.
  struct Table: Sendable {
    var plain: [String: String] = [:]
    var made: [String: Word] = [:]
    /// Nested plain tables (pitchCard.modes).
    var nested: [String: [String: String]] = [:]
    var notHere: [String: String] = [:]
  }

  /// The vendored contract (KubbPitchTests/Fixtures/words.json, scripts/vendor-words.sh).
  static func contract() throws -> [String: Any] {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appending(path: "../KubbPitchTests/Fixtures/words.json").standardized
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    #expect(object["schema"] as? Int == 1)
    return object
  }

  static let tables: [String: Table] = [
    "pin": Table(
      plain: [
        "back": PinWords.back, "boxes": PinWords.boxes, "delete": PinWords.deleteKey,
        "hidden": PinWords.hidden, "hide": PinWords.hide, "join": PinWords.join, "label": PinWords.label,
        "noPin": PinWords.noPin, "none": PinWords.none, "optional": PinWords.optional,
        "playingNow": PinWords.playingNow, "rowHas": PinWords.rowHas, "rowHasHost": PinWords.fixedHasHost,
        "rowNoteNone": PinWords.fixedNoteNone, "rowNoteOn": PinWords.fixedNoteOn,
        "rowTitle": PinWords.rowTitle, "show": PinWords.show, "title": PinWords.title, "watch": PinWords.watch,
      ],
      made: [
        "has": { PinWords.has($0[0].text) },
        "line": { PinWords.line($0[0].text, host: $0[1].text) },
        "wait": { PinWords.wait($0[0].int) },
        "wrong": { _ in PinWords.wrong() },
      ]),
    "chips": Table(
      plain: ["empty": ChipsWords.empty, "gift": ChipsWords.gift, "title": ChipsWords.title],
      made: [
        "badge": { ChipsWords.badge($0[0].string, $0[1].string) },
        "balance": { ChipsWords.balance($0[0].int) },
        "bought": { ChipsWords.bought($0[0].string) },
        "down": { ChipsWords.down($0[0].int) },
        "earned": { ChipsWords.amount($0[0].int) },
        "fresh": { ChipsWords.fresh($0[0].int) },
        "giftEmote": { ChipsWords.giftEmote($0[0].string) },
        "kubbs": { ChipsWords.kubbs($0[0].int, $0[1].int) },
        "left": { ChipsWords.left($0[0].int) },
        "lost": { ChipsWords.lost($0[0].string) },
        "spent": { ChipsWords.amount(-$0[0].int) },
        "streak": { ChipsWords.streak($0[0].int) },
        "won": { ChipsWords.won($0[0].string) },
      ]),
    "pitchCard": Table(
      plain: [
        "againFailed": PitchCardWords.againFailed, "back": PitchCardWords.back,
        "changeScene": PitchCardWords.changeScene, "done": PitchCardWords.done,
        "fadedText": PitchCardWords.fadedText, "fadedTitle": PitchCardWords.fadedTitle,
        "failed": PitchCardWords.failed, "fixed": PitchCardWords.fixed, "follow": PitchCardWords.follow,
        "followFailed": PitchCardWords.followFailed, "followTooMany": PitchCardWords.followTooMany,
        "following": PitchCardWords.following, "followingNote": PitchCardWords.followingNote,
        "kicker": PitchCardWords.kicker, "loading": PitchCardWords.loading, "madeBy": PitchCardWords.madeBy,
        "madeItRow": PitchCardWords.madeItRow, "none": PitchCardWords.none,
        "notFollowing": PitchCardWords.notFollowing, "notFollowingNote": PitchCardWords.notFollowingNote,
        "open": PitchCardWords.open, "openAgain": PitchCardWords.openAgain, "pin": PitchCardWords.pin,
        "pinNote": PitchCardWords.pinNote, "playedHere": PitchCardWords.playedHere,
        "playedNone": PitchCardWords.playedNone, "quick": PitchCardWords.quick,
        "sceneNote": PitchCardWords.sceneNote, "share": PitchCardWords.share, "shared": YouWords.shared,
        "sortGames": PitchCardWords.sortGames, "sortLast": PitchCardWords.sortLast,
        "stakes": PitchCardWords.stakes, "stakesDone": PitchCardWords.stakesDone,
        "stakesFailed": PitchCardWords.stakesFailed, "stakesNotOwner": PitchCardWords.stakesNotOwner,
        "stakesStops": PitchCardWords.stakesStops, "tryAgain": PitchCardWords.tryAgain,
        "unfollow": PitchCardWords.unfollow, "you": PitchCardWords.you, "yours": PitchCardWords.yours,
      ],
      made: [
        "games": { PitchCardWords.games($0[0].int) },
        "lastOne": { PitchCardWords.lastOne($0[0].string) },
        "madeIt": { PitchCardWords.madeIt($0[0].string) },
        "on": { PitchCardWords.on($0[0].int) },
        "pinDigits": { PitchCardWords.pinDigits($0[0].string) },
        "playedFacts": { PitchCardWords.playedFacts(players: $0[0].int, games: $0[1].int) },
        "playedTitle": { PitchCardWords.playedTitle($0[0].string) },
        "players": { PitchCardWords.players($0[0].int) },
        "scene": { PitchCardWords.scene($0[0].string) },
        "seeAll": { PitchCardWords.seeAll($0[0].int) },
        "showMore": { PitchCardWords.showMore($0[0].int) },
        "stakesStays": { PitchCardWords.stakesStays($0[0].int) },
        "stakesTitle": { PitchCardWords.stakesTitle($0[0].string) },
        "youPlayed": { PitchCardWords.youPlayed($0[0].int) },
      ],
      nested: [
        "modes": [
          "invite": PitchCardWords.mode(.invite), "open": PitchCardWords.mode(.open),
          "nearby": PitchCardWords.mode(.nearby),
        ]
      ],
      notHere: [
        "followOff": "gap: a refused FOLLOW says only that it did not work (found by this contract, 2026-12-24)",
        "followPin": "gap: a refused FOLLOW says only that it did not work (found by this contract, 2026-12-24)",
        "playedHidden": "gap: the card shows no reason for a hidden list yet (found by this contract, 2026-12-24)",
      ]),
    "you": Table(
      plain: [
        "all": YouWords.all, "back": YouWords.back, "badges": YouWords.badges, "cancel": PinWords.cancel,
        "done": YouWords.done, "edit": YouWords.edit, "faded": YouWords.faded, "failed": YouWords.failed,
        "following": YouWords.following, "followingGroup": YouWords.followingGroup, "gone": YouWords.gone,
        "guest": PlayerWords.guest, "loading": YouWords.loading, "madeByYou": YouWords.madeByYou,
        "madeIt": YouWords.madeIt, "noBadgesOwn": YouWords.noBadgesOwn,
        "noBadgesTheirs": YouWords.noBadgesTheirs, "noGames": YouWords.noGames,
        "noGamesCap": YouWords.noGamesCap, "noPitchesOwn": YouWords.noPitchesOwn,
        "noPitchesTheirs": YouWords.noPitchesTheirs, "pin": YouWords.pin, "pitches": YouWords.pitches,
        "playedOn": YouWords.playedOn, "player": YouWords.player, "playsOn": YouWords.playsOn,
        "share": YouWords.share, "shared": YouWords.shared, "tryAgain": YouWords.tryAgain,
        "whatPlayersSee": YouWords.whatPlayersSee, "withoutGame": YouWords.withoutGame,
        "youPlayHere": YouWords.youPlayHere, "yourTitle": YouWords.yourTitle,
      ],
      made: [
        "badgesOwn": { YouWords.badgesOwn($0[0].int, of: $0[1].int) },
        "badgesTheirs": { YouWords.badgesTheirs($0[0].int) },
        "fadesIn": { YouWords.fadesIn($0[0].int) },
        "games": { YouWords.games($0[0].int) },
        "lastGame": { YouWords.lastGame($0[0].string) },
        "lastGameCap": { YouWords.lastGameCap($0[0].string) },
        "pitchCount": { YouWords.pitchCount($0[0].int) },
        "seeAll": { YouWords.seeAll($0[0].int) },
        "showMore": { YouWords.showMore($0[0].int) },
        "withYou": { YouWords.withYou($0[0].int) },
        "youPlayedCap": { YouWords.youPlayedCap($0[0].int) },
        "yourLead": { YouWords.yourLead($0[0].int) },
      ]),
    "end": Table(
      plain: [
        "again": EndWords.again, "backyard": EndWords.backyard, "follow": EndWords.follow,
        "following": EndWords.following, "guest": EndWords.guest, "home": EndWords.home,
        "newLevels": EndWords.newLevels, "quick": EndWords.quick, "replay": EndWords.replay,
        "share": EndWords.share, "signIn": EndWords.signIn, "vs": EndWords.vs, "you": EndWords.you,
        "youWin": EndWords.youWin,
      ],
      made: [
        "balance": { ChipsWords.number($0[0].int) },
        "chips": { ChipsWords.paid($0[0].int) },
        "left": { EndWords.left($0[0].string, $0[1].int) },
        "onTurn": { EndWords.onTurn($0[0].int) },
        "wins": { EndWords.wins($0[0].string) },
      ]),
    "outOfStep": Table(
      plain: [
        "host": TrustWords.host, "leave": TrustWords.leave, "line": TrustWords.status,
        "newMatch": TrustWords.newMatch, "text": TrustWords.player, "title": TrustWords.title,
        "wait": TrustWords.wait,
      ],
      made: ["takeOff": { TrustWords.takeOff($0[0].string) }]),
    "scene": Table(
      plain: [
        "cancel": SceneWords.cancel, "change": SceneWords.change, "changeFailed": PitchCardWords.sceneFailed,
        "changeNotOwner": PitchCardWords.sceneNotOwner, "done": SceneWords.done, "pick": SceneWords.pick,
      ],
      made: [
        "changeScene": { SceneWords.changeScene($0[0].string) },
        "changed": { PitchCardWords.sceneChanged($0[0].string) },
      ]),
    "update": Table(
      notHere: [
        "olderMatch":
          "VersionWords.cardText(newer: false) is the app's case; theOlderMatchCasesAreTheApps checks it"
      ]),
    "away": Table(
      plain: ["waiting": AwayWords.waiting],
      made: [
        "away": { AwayWords.away($0[0].string) },
        "you": { AwayWords.you($0[0].string) },
        "other": { AwayWords.other($0[0].string, $0[1].string) },
      ]),
  ]

  @Test(arguments: tables.keys.sorted())
  func everyWebWordIsTheAppsOrListed(_ name: String) throws {
    let table = try #require(Self.tables[name])
    let web = try #require(try Self.contract()[name] as? [String: Any], "the web has no \(name) table")
    let known = Set(table.plain.keys).union(table.made.keys).union(table.nested.keys).union(table.notHere.keys)
    let unknown = Set(web.keys).subtracting(known).sorted()
    #expect(unknown.isEmpty, "\(name) words the app neither has nor lists: \(unknown)")
    let gone = known.subtracting(web.keys).sorted()
    #expect(gone.isEmpty, "\(name) words listed here that the web no longer has: \(gone)")
  }

  @Test(arguments: tables.keys.sorted())
  func wordsAreTheWebsCaseForCase(_ name: String) throws {
    let table = try #require(Self.tables[name])
    let web = try #require(try Self.contract()[name] as? [String: Any])
    for (key, mine) in table.plain {
      #expect(web[key] as? String == mine, "\(name).\(key): app \"\(mine)\", web \(web[key] ?? "none")")
    }
    for (key, mine) in table.nested {
      #expect(web[key] as? [String: String] == mine, "\(name).\(key)")
    }
    for (key, make) in table.made {
      let entry = try #require(web[key] as? [String: Any], "\(name).\(key) is not a function word on the web")
      let made = try JSONDecoder().decode(Made.self, from: JSONSerialization.data(withJSONObject: entry))
      #expect(!made.cases.isEmpty, "\(name).\(key) has no cases")
      for c in made.cases {
        #expect(make(c.args) == c.text, "\(name).\(key)(\(c.args)): app \"\(make(c.args))\", web \"\(c.text)\"")
      }
    }
  }

  /// update.olderMatch: the app's card is the web's case for an app that can watch; the
  /// page's case is the web's alone, and an app that cannot watch has no such card.
  @Test func theOlderMatchCasesAreTheApps() throws {
    let update = try #require(try Self.contract()["update"] as? [String: Any])
    let entry = try #require(update["olderMatch"] as? [String: Any])
    let made = try JSONDecoder().decode(Made.self, from: JSONSerialization.data(withJSONObject: entry))
    let app = made.cases.filter { $0.args.first?.text == "app" && $0.args.last?.bool == true }
    #expect(app.count == 1)
    for c in app { #expect(VersionWords.cardText(newer: false) == c.text) }
  }
}
