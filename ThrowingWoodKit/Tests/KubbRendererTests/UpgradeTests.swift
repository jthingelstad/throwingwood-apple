import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// A device that played 3.2 or 3.3 opens 4.0. Fixtures/upgrade/<version> was written by the
/// kits of those versions themselves (tag v3.2.0, and 3.3.0 at 94665a79): their defaults,
/// a finished solo match, and the next one left unfinished.
@MainActor struct UpgradeTests {
  private func kept(_ version: String, _ body: (UserDefaults, MatchSave) throws -> Void) throws {
    let from = try #require(
      Bundle.module.url(forResource: version, withExtension: nil, subdirectory: "Fixtures/upgrade"))
    let dir = URL.temporaryDirectory.appending(path: "upgrade-" + UUID().uuidString)
    try FileManager.default.copyItem(at: from, to: dir)
    defer { try? FileManager.default.removeItem(at: dir) }
    let suite = "upgrade-" + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let all = try PropertyListSerialization.propertyList(
      from: Data(contentsOf: dir.appending(path: "defaults.plist")), format: nil)
    defaults.setPersistentDomain(try #require(all as? [String: Any]), forName: suite)
    try body(defaults, MatchSave(file: dir.appending(path: "solo-match.json")))
  }

  @Test(arguments: ["3.2", "3.3"]) func whatWasPickedIsStillPicked(_ version: String) throws {
    try kept(version) { d, _ in
      let app = try PitchSession(appVersion: "4.0.0")
      #expect(PlayerName.load(d, names: Names(engine: app.engine)) == "Mighty Maple")
      #expect(ThrowChoice.load(d) == "hard")
      #expect(CpuSpeed.load(d) == 2)
      let picked = app.options.load(d)
      #expect(picked["scene"] == "beach" && picked["wind"] == "light" && picked["togo"] == "off")
      #expect(picked["computer"] == "pro" && picked["stacking"] == "off")
      let lineup = Backyard.load(computer: picked["computer"], from: d)
      #expect(lineup.a == ["club"] && lineup.b == ["pro", "beginner"])
      let host = OnlinePitch.keptOptions(d)
      #expect(host["scene"] == "mars" && host["raising"] == "auto")
      #expect(DeviceMemberIDStore(defaults: d).load() == "p_upgrade")
      // they have thrown: home shows them the modes, and the hand starts at their throw
      #expect(HandMilestones(defaults: d) { _ in }.played)
      let hand = try HandGame(
        appVersion: "4.0.0", defaults: d, directory: URL.temporaryDirectory.appending(path: "unused"))
      #expect(hand.level == "hard")
    }
  }

  @Test(arguments: ["3.2", "3.3"]) func theirGamesAreStillListed(_ version: String) throws {
    try kept(version) { d, _ in
      let games = OnlineGames.list(d)
      #expect(games.map(\.n) == [2, 1])
      #expect(games.last?.winner == "A" && games.first?.end == nil)
      #expect(games.first?.names == ["A": "Mighty Maple", "B": "Lucky Larch"])
      let mine = GuestBackyardGames(defaults: d).today(now: Date(timeIntervalSince1970: 1_798_000_000))
      #expect(mine.map(\.key) == ["0badf00d"] && mine.first?.message == "{}")
    }
  }

  /// 4.0 carries 4.1 alone (Jamie, 2026-12-26: "Drop both, then upload"): their matches are
  /// old matches. Neither the unfinished one nor the finished one's replay opens, and once
  /// dropped a new match is kept in their place.
  @Test(arguments: ["3.2", "3.3"]) func theirMatchIsAnOldMatch(_ version: String) throws {
    try kept(version) { _, save in
      let snapshot = try #require(try save.read())
      let app = try PitchSession(appVersion: "4.0.0")
      #expect(throws: OldMatch(engine: version)) { try app.restore(snapshot, save: save) }
      #expect(VersionWords.oldKept(snapshot) == VersionWords.oldSave)
      let before = try #require(save.finishedMatch())
      #expect(throws: OldMatch(engine: version)) { try SoloReplay(match: before, appVersion: "4.0.0") }
      save.dropOld(engine: version)
      #expect(try save.read() == nil)
      try app.startSolo(name: "Mighty Maple", selections: [:], throw: "easy", save: save, seed: 41)
      #expect(PitchSession.engineOf(try #require(try save.read())) == Engine.newest)
    }
  }
}
