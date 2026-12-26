import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

/// A mode's kept game, King Race's calls and the baton passing inside a team, as on the web
/// (src/modes/solo.js, src/modes/speed/moments.js, src/ui/cards.js).
@MainActor struct ModeKeptTests {
  private func game() throws -> HandGame {
    let name = "kept-" + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.removePersistentDomain(forName: name)
    defaults.set(true, forKey: HandGame.learned)
    return try HandGame(appVersion: "test", defaults: defaults, directory: URL.temporaryDirectory.appending(path: name))
  }

  @Test(arguments: [
    ("baseball", 6, "The lag"), ("baseball", 9, "The lag · 9 innings"), ("power", 6, "Power 0 to 0"),
    ("kingrace", 6, "0 of 5 down"), ("many", 6, "0 of 3 cracks, 8 of 8 in"),
  ])
  func whereItStandsIsKeptWithIt(mode: String, innings: Int, words: String) throws {
    let game = try game(), mode = try #require(HandGame.Mode(rawValue: mode))
    try game.begin(.init(mode: mode, level: "standard", innings: innings, seed: 7))
    game.keepBrief()
    #expect(game.brief(mode) == words)
    #expect(game.brief(.kubb) == nil)
  }

  private func race(a: String = "", b: String = "", many: Bool = false) throws -> RaceScore {
    func lane(_ name: String, _ more: String) -> String {
      #"{"name":"\#(name)","left":0,"batons":3,"clock":0,"known":0,"cpu":false,"kingOpen":false\#(more)}"#
    }
    let json = #"{"game":"\#(many ? "many" : "kingrace")","phase":"race","countdown":3000,"limit":300000,"kubbs":5,"lanes":{"A":\#(lane("Ada", a)),"B":\#(lane("Bo", b))}\#(many ? #","many":{"cracksOut":3,"pressure":0}"# : "")}"#
      .replacing(#""kingOpen":false,"kingOpen""#, with: #""kingOpen""#).replacing(#""known":0,"cpu":false,"kingOpen":true,"known""#, with: #""cpu":false,"kingOpen":true,"known""#)
    return try JSONDecoder().decode(RaceScore.self, from: Data(json.utf8))
  }

  @Test func kingRaceCallsEachMomentOnce() throws {
    var calls = RaceCalls()
    let open = #","kingOpen":true"#
    #expect(calls.hear(try race(), me: "A", at: 0).isEmpty)
    #expect(calls.hear(try race(a: open), me: "A", at: 1).map(\.words) == [["King's open"]])
    #expect(calls.hear(try race(a: open), me: "A", at: 2).isEmpty)
    #expect(calls.hear(try race(a: open, b: open), me: "A", at: 3).map(\.words) == [["Bo's king is open"]])
    let mine = calls.hear(try race(a: open + #","time":31450"#, b: open), me: "A", at: 4)
    #expect(mine.map(\.words) == [["Finish", "31.45"]] && mine.first?.mine == true)
    let theirs = calls.hear(try race(a: open + #","time":31450"#, b: open + #","time":32000"#), me: "A", at: 5)
    #expect(theirs.map(\.words) == [["Bo 32.00"]] && theirs.first?.mine == false)
  }

  @Test func anEarlyKingIsSaidAndInKubb99OnlyYours() throws {
    let early = #","out":"early""#
    var calls = RaceCalls()
    _ = calls.hear(try race(), me: "A", at: 0)
    #expect(calls.hear(try race(a: early, b: early), me: "A", at: 1).map(\.words) == [["Early king"], ["Bo toppled the king early"]])
    var many = RaceCalls()
    _ = many.hear(try race(many: true), me: "A", at: 0)
    #expect(many.hear(try race(a: #","kingOpen":true"#, many: true), me: "A", at: 1).isEmpty)
    #expect(many.hear(try race(a: early, b: early, many: true), me: "A", at: 2).map(\.words) == [["Early king"]])
  }

  @Test func whatWasAlreadySoIsNoNews() throws {
    var calls = RaceCalls()
    #expect(calls.hear(try race(a: #","kingOpen":true"#), me: "A", at: 0).isEmpty)
  }

  @Test func theBatonPassingInsideATeamIsSaid() throws {
    let app = try PitchSession(appVersion: "test")
    app.handoffCues = true
    try app.startSolo(name: "Mighty Maple", selections: app.options.withoutTogo.merging(["raising": "auto"]) { $1 }, throw: "easy", save: nil,
                      lineup: Backyard(sides: 2, a: ["club"], b: ["pro", "beginner"]), seed: 7)
    var said: MatchNeed.Pass?
    for _ in 0..<20000 where said == nil {
      if app.playing { try app.skipPlayback() }
      try app.tick(1.0 / 60)
      said = app.passCue // before the press of the throw, which puts it away
      if said == nil, app.canAim, app.need?.cpu != true, let lo = app.dial.powerLo, let hi = app.dial.powerHi,
        let from = app.dial.releaseLo, let to = app.dial.releaseHi, let contact = app.beginMeterInput() {
        try app.applyTimedThrow(back: (lo + hi) / 2, stop: (from + to) / 2, contact: contact)
      }
    }
    let pass = try #require(said)
    #expect(app.cue == nil)
    #expect(HandoffWords.pass(pass).title == "Over to \(SeatWords.shown(pass.name, level: pass.level))")
    #expect(HandoffWords.pass(.init(name: "Bo", team: "Us", kind: "batons", from: 3, to: 4, level: nil)).line == "Bo throws batons 3 to 4")
    #expect(HandoffWords.pass(.init(name: "Bo", team: "Us", kind: "batons", from: 6, to: 6, level: nil)).line == "Bo throws baton 6")
    #expect(HandoffWords.pass(.init(name: "Bo", team: "Us", kind: "kubbs", from: nil, to: nil, level: nil)).line == "Bo throws the kubbs in")
    app.cueAway()
    #expect(app.passCue == nil)
  }
}
