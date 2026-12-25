import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// The 1.0 design's shared pieces (kubb-sources design, the build list's "Shared by
/// every client" and "iPhone and iPad"): the tokens, the segmented bar's VoiceOver
/// words, the header's words, the Play the computer card's order and the scene table.
@Suite(.tags(.everyChange)) @MainActor struct DesignTests {
  // MARK: the tokens

  /// The day's skin is the system's tokens (design/system/tokens.json).
  @Test func theDayIsTheSystemsTokens() {
    let d = SceneSkin.day
    #expect(d.ink == SkinPaint(0x16130f) && d.drop == SkinPaint(0x16130f))
    #expect(d.paper == SkinPaint(0xf7f0de) && d.baton == SkinPaint(0xfbf6ea) && d.field == SkinPaint(0xffffff))
    #expect(d.header == SkinPaint(0xecd09a) && d.muted == SkinPaint(0x5b4a2c))
    #expect(d.accent == SkinPaint(0xf2b705) && d.onAccent == d.ink)
    #expect(d.teamA == SkinPaint(0xf2b705) && d.teamB == SkinPaint(0x8e44ad))
    // one dim over the pitch: ink at 50%
    #expect(d.dim == SkinPaint(0x16130f, 0.5))
  }

  /// Words on their ground are 4.5:1 or better in the day (the scenes' 7:1 is
  /// SceneSkinTests'); the system's own figures: ink on paper 16:1, muted 7.4:1, ink on
  /// marigold 10.2:1 (the system says 11), white on violet 5.6:1. The refused reason's
  /// red chip was 4.4:1 and is now 5:1.
  @Test func theDaysWordsReadAtFourAndAHalf() {
    for pair in SceneSkin.day.textPairs {
      let ratio = SkinPaint.contrast(pair.fg, pair.bg)
      #expect(ratio >= 4.5, "day \(pair.name): \(ratio)")
    }
    let d = SceneSkin.day
    #expect(SkinPaint.contrast(d.ink, d.paper) > 16)
    #expect(SkinPaint.contrast(d.muted, d.paper) > 7.3)
    // muted words on the header's baton plate
    #expect(SkinPaint.contrast(d.muted, d.baton) >= 4.5)
    #expect(SkinPaint.contrast(d.onAccent, d.accent) > 10)
    #expect(SkinPaint.contrast(d.onTeamB, d.teamB) > 5.5)
  }

  // MARK: the segmented bar

  /// Each part reads "Clock, selected, 1 of 2" (the design's VoiceOver words).
  @Test func aSegmentSpeaksItsChoiceStateAndPlace() {
    #expect(SegmentWords.spoken("Clock", index: 0, count: 2, selected: true) == "Clock, selected, 1 of 2")
    #expect(SegmentWords.spoken("Linear", index: 1, count: 2, selected: false) == "Linear, 2 of 2")
    #expect(SegmentWords.value(index: 2, count: 3, selected: true) == "selected, 3 of 3")
  }

  // MARK: the header

  /// "Turn N · baton n of m" where "2 batons left" was; the counts' spoken label.
  @Test func theHeaderCountsTheSameWayEverywhere() throws {
    #expect(HeaderWords.line(turn: 4, n: 2, of: 6, projectile: "baton", watching: false) == "Turn 4 · baton 2 of 6")
    // a computer's throw: the tail only for a pitch's computer seat (the web's isSeatKey);
    // a solo match's computer side is already "Club Bot" beside the line (3.2 play testing:
    // "Club Bot · TURN 2 · KUBB 1 OF 2 · BOT · CLUB")
    func cpu(_ name: String, key: String?) throws -> MatchNeed.Setup.Player {
      let k = key.map { #","key":"\#($0)""# } ?? ""
      return try JSONDecoder().decode(
        MatchNeed.Setup.Player.self, from: Data(#"{"name":"\#(name)","cpu":true,"level":"club"\#(k)}"#.utf8))
    }
    #expect(
      HeaderWords.line(turn: 2, n: 1, of: 2, projectile: "kubb", watching: true, thrower: try cpu("Computer", key: nil))
        == "Watch · turn 2 · kubb 1 of 2")
    #expect(
      HeaderWords.line(turn: 2, n: 1, of: 2, projectile: "kubb", watching: true, thrower: try cpu("Bold Birch", key: "cpu:1"))
        == "Watch · turn 2 · kubb 1 of 2 · bot · club")
    #expect(SeatWords.isSeatKey("cpu:12") && !SeatWords.isSeatKey("cpu:0") && !SeatWords.isSeatKey("m-abc"))
    #expect(HeaderWords.line(turn: 3, n: 1, of: 4, projectile: "kubb", watching: false) == "Turn 3 · kubb 1 of 4")
    #expect(HeaderWords.line(turn: 5, n: 6, of: 6, projectile: "baton", watching: true) == "Watch · turn 5 · baton 6 of 6")
    #expect(HeaderWords.line(turn: 1, n: nil, of: nil, projectile: nil, watching: false) == "Turn 1")
    #expect(
      HeaderWords.counts(a: 5, b: 4, teamA: "Mighty Maple", teamB: "Computer")
        == "Kubbs standing: Mighty Maple 5, Computer 4")
    #expect(HeaderWords.counts(a: 3, b: 5, teamA: nil, teamB: nil) == "Kubbs standing: Team A 3, Team B 5")
    #expect(HeaderWords.menu == "MENU" && HeaderWords.menuLabel == "Menu")
  }

  /// A long header line breaks between its parts on a phone, never inside one, and no
  /// line starts with "·" (QA 2.0: "baton 2 of 4 · 1 / field kubb", "/ · computer").
  @Test func theHeaderLineBreaksOnlyBetweenItsParts() {
    let nb = "\u{00A0}"
    let line = HeaderWords.line(turn: 2, n: 2, of: 4, projectile: "baton", watching: false, at: "FIELD 1")
    let shown = HeaderWords.wrapped(line)
    #expect(shown.replacingOccurrences(of: nb, with: " ") == line)
    // the only ordinary spaces are the ones after a "·"
    #expect(shown.components(separatedBy: " ").dropFirst().allSatisfy { !$0.isEmpty })
    #expect(shown.components(separatedBy: " ").count == line.components(separatedBy: " · ").count)
    #expect(!shown.contains(" ·"))
    #expect(HeaderWords.wrapped("Turn 1") == "Turn" + nb + "1")
  }

  /// Raising by hand (QA ios 5): "Turn 2 · raise 1 of 1" over the raising side's name as
  /// the score shows it, never "TURN 2" over the need's capitals; a punishment kubb likewise.
  @Test func aRaiseByHandSaysWhichRaiseOverTheSidesName() throws {
    for (fixture, line) in [("raise", "Turn 2 · raise"), ("punish", "Turn 2 · punishment kubb")] {
      let app = try PitchSession(appVersion: "test")
      let file = try #require(Bundle.module.url(forResource: fixture, withExtension: "json", subdirectory: "Fixtures/solo"))
      try app.restore(try String(contentsOf: file, encoding: .utf8), save: nil)
      let need = try #require(app.need)
      #expect(need.kind == fixture)
      let header = try #require(HeaderWords.handRaise(need))
      #expect(header.line.hasPrefix(line), "\(header.line)")
      if fixture == "raise" { #expect(header.line.firstMatch(of: /raise \d+ of \d+$/) != nil, "\(header.line)") }
      let name = try #require(header.name)
      #expect(name == need.teams?[need.side ?? ""] && name != name.uppercased(), "\(name)")
    }
    let throwing = try PitchSession(appVersion: "test")
    let aim = try #require(Bundle.module.url(forResource: "aim", withExtension: "json", subdirectory: "Fixtures/solo"))
    try throwing.restore(try String(contentsOf: aim, encoding: .utf8), save: nil)
    #expect(try HeaderWords.handRaise(#require(throwing.need)) == nil)
  }

  /// The app's header shows these words and no longer the old ones.
  @Test func theAppsHeaderUsesTheNewWords() throws {
    let text = try String(contentsOf: Self.app.appending(path: "MatchCards.swift"), encoding: .utf8)
    #expect(text.contains("HeaderWords.line(") && text.contains("HeaderWords.counts("))
    #expect(text.contains("HeaderWords.handRaise(n)?.line") && text.contains("HeaderWords.handRaise(n)?.name"))
    for old in ["batons left", "ellipsis.circle", "accessibilityLabel(\"Match menu\")", "You \\(counts"] {
      #expect(!text.contains(old), "MatchCards.swift still has \(old)")
    }
  }

  // MARK: Play the computer

  /// Scene first (engine 0.14's `optionRows`), Surface right under it only where the
  /// scene leaves one (Black & White), then Computer, Opening, Throw to go, Kubb Stacking
  /// (engine 3.3.0), Raising and Wind; no
  /// Kubbs row (the scene decides the set).
  @Test func theCardsRowsAreInTheDesignsOrder() throws {
    let app = try PitchSession(appVersion: "test")
    var chosen = app.options.defaults
    #expect(app.options.cardRows(chosen).map(\.id) == ["scene", "computer", "opening", "togo", "stacking", "raising", "wind"])
    // engine 1.10.0: a scene is its surface and set, so Black & White has no Surface row
    chosen = app.options.choosing(scene: "bw", chosen)
    #expect(app.options.cardRows(chosen).map(\.id) == ["scene", "computer", "opening", "togo", "stacking", "raising", "wind"])
    for scene in SceneID.catalogue.map(\.id) {
      #expect(!app.options.cardRows(app.options.choosing(scene: scene, chosen)).contains { $0.id == "set" })
    }
    // a set kept from before is not the match's: the scene's is
    var kept = app.options.defaults
    kept["set"] = "usa"
    kept["scene"] = "neon"
    let start = app.options.starting(kept)
    #expect(start["set"] == "classic" && start["scene"] == "neon" && start["surface"] == "grid")
    try app.startSolo(name: "Mighty Maple", selections: start, save: nil)
    let snapshot = try JSONNode.parse(app.engine.call("snapshot"))
    #expect(snapshot["opts"]?["set"]?.string == "classic")
  }

  /// Each scene's card, ground and set are the engine's: Beach brings sand, Minnesota
  /// snow and its own set, Tournament the USA set, Techno the grid, and a match started
  /// from the card plays them.
  @Test func aSceneBringsItsGroundAndSet() throws {
    let app = try PitchSession(appVersion: "test")
    for e in SceneID.catalogue {
      let chosen = app.options.choosing(scene: e.id, app.options.defaults)
      #expect(chosen["surface"] == e.surface.rawValue && chosen["set"] == e.set, "\(e.id)")
      try app.startSolo(name: "Mighty Maple", selections: chosen, save: nil)
      #expect(app.scene.surface == e.surface && app.scene.set == e.set && app.scene.look == e.id, "\(e.id)")
    }
    // Black & White is grass alone: a kept surface from before is the scene's own
    var bw = app.options.choosing(scene: "bw", app.options.defaults)
    bw["surface"] = "snow"
    #expect(app.options.starting(bw)["surface"] == "grass")
    // and an unknown scene is Park
    #expect(app.options.starting(["scene": "sunset"])["scene"] == "day")
  }

  /// An installation that kept a non-Classic set before the Kubbs row went (Codex on
  /// PR #41), or a surface the kept scene does not allow: loading goes through the scene,
  /// so the old set and ground never linger unseen, and a kept Kid computer (a level before
  /// engine 2.1; Kid mode is gone since) loads as the default level.
  @Test func aKeptSetFromBeforeIsNotPlayed() throws {
    let name = "solo-set-\(UUID().uuidString)"
    let d = try #require(UserDefaults(suiteName: name))
    defer { d.removePersistentDomain(forName: name) }
    d.set("wisconsin", forKey: "solo.option.set")
    d.set("sand", forKey: "solo.option.surface")
    d.set("night", forKey: "solo.option.scene")
    d.set("kid", forKey: "solo.option.computer")
    let app = try PitchSession(appVersion: "test")
    let loaded = app.options.load(d)
    #expect(loaded["set"] == "classic" && loaded["surface"] == "grass" && loaded["scene"] == "night")
    #expect(loaded["computer"] == app.options.defaults["computer"])
    // a new player meets the Beginner bot (the web's SOLO_DEFAULTS, 3.2.3)
    #expect(app.options.defaults["computer"] == "beginner")
    try app.startSolo(name: "Mighty Maple", selections: loaded, save: nil)
    let snapshot = try JSONNode.parse(app.engine.call("snapshot"))
    #expect(snapshot["opts"]?["set"]?.string == "classic" && snapshot["opts"]?["scene"]?.string == "night")
    app.options.keep(loaded, in: d)
    #expect(d.string(forKey: "solo.option.set") == "classic")
    #expect(app.options.load(d)["set"] == "classic")
    // the app's start path is these calls
    let model = try String(contentsOf: Self.app.appending(path: "GameModel.swift"), encoding: .utf8)
    #expect(model.contains("pitch.options.load(defaults)") && model.contains("pitch.options.keep(selections"))
  }

  /// The Backyard lobby (3.0 polish, the Backyard board) draws the head, the teams, SIDES,
  /// This game and PLAY in that order, the game's rows from the engine's card.
  @Test func theBackyardLobbyFollowsTheBoard() throws {
    let text = try String(contentsOf: Self.app.appending(path: "BackyardLobby.swift"), encoding: .utf8)
    let start = try #require(text.range(of: "struct BackyardLobby: View"))
    let body = String(text[start.upperBound...].prefix(4000))
    #expect(text.contains("options.cardRows(model.selections)") && text.contains("PickAScene("))
    let order = ["        head\n", "          teams\n", "          sides\n", "          thisGame\n"].map {
      body.range(of: "\n" + $0)?.lowerBound
    }
    #expect(order.allSatisfy { $0 != nil })
    #expect(zip(order, order.dropFirst()).allSatisfy { $0! < $1! })
    #expect(body.contains("BackyardWords.play.uppercased()") && body.contains("WoodButton(accent: true, big: true"))
  }

  @Test func sceneColumnsFollowTheCardWidthAndSceneCount() {
    #expect(SceneCard.columns(count: 7, width: 599) == 3)
    #expect(SceneCard.columns(count: 7, width: 600) == 4)
    #expect(SceneCard.columns(count: 9, width: 390) == 3)
    #expect(SceneCard.columns(count: 9, width: 850) == 3)
  }

  // MARK: the scenes' names

  /// The names a player sees are the engine's (its Scene row), and the app's catalogue
  /// carries them in the order offered for a new match.
  @Test func theScenesNamesAreTheEngines() throws {
    let app = try PitchSession(appVersion: "test")
    let row = try #require(app.options.cardRows(app.options.defaults).first)
    #expect(row.id == "scene" && row.label == "Scene")
    #expect(row.choices == SceneID.shownNames.map { [$0.id, $0.name] })
    #expect(SceneID.shownNames.map(\.name) == ["Park", "Beach", "Camping", "Tournament", "Court", "Snow", "Black & White", "Techno", "Mars"])
    #expect(SceneID.kubbs(of: "minnesota") == "minnesota" && SceneID.kubbs(of: "sunset") == "classic")
  }

  static var app: URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appending(path: "../../../ThrowingWood").standardized
  }
}
