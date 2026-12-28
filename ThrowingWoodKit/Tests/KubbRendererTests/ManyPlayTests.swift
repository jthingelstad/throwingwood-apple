import CoreGraphics
import Foundation
import Testing
@testable import KubbRenderer

@MainActor @Suite(.serialized) struct ManyPlayTests {
  /// Kubb 99 with you in lane A and three bots, each lane's own fields over the plain ones.
  static func race(_ lanes: [String: String] = [:], attacks: String = "", phase: String = "race") throws -> RaceScore {
    let all = try ["A", "B", "C", "D"].enumerated().map { i, id -> String in
      var fields: [String: Any] = [
        "name": i == 0 ? "Brave Birch" : "Club Bot \(i)", "left": 5, "batons": 0, "clock": 0, "known": 0, "cpu": i > 0, "kingOpen": false,
        "cracks": 0, "clears": 0,
      ]
      let more = try #require(JSONSerialization.jsonObject(with: Data("{\(lanes[id] ?? "")}".utf8)) as? [String: Any])
      fields.merge(more) { $1 }
      return "\"\(id)\":" + String(decoding: try JSONSerialization.data(withJSONObject: fields), as: UTF8.self)
    }.joined(separator: ",")
    return try JSONDecoder().decode(RaceScore.self, from: Data(#"""
      {"game":"many","phase":"\#(phase)","lane":"A","countdown":3000,"limit":300000,"kubbs":5,"lanes":{\#(all)},
       "many":{"cracksOut":3,"pressure":1,"fieldMax":5,"landGap":3000,"graceUntil":0,"attacks":[\#(attacks)]}}
      """#.utf8))
  }
  private func said(_ was: RaceScore, _ now: RaceScore) -> [String] { now.callouts(since: was, me: "A").map(\.text) }

  @Test func whatHappenedIsSaidInAFewWords() throws {
    let was = try Self.race()
    #expect(said(was, try Self.race(["B": #""cracks":1,"landing":{"t":900,"from":"A","cracked":true}"#])) == ["You cracked Bot 1"])
    #expect(said(was, try Self.race(["B": #""cracks":1,"landing":{"t":900,"from":"C","cracked":true}"#])).isEmpty)
    #expect(said(was, try Self.race(["B": #""cracks":3,"out":"cracked","by":"A""#])) == ["You put Bot 1 out"])
    #expect(said(was, try Self.race(["B": #""cracks":3,"out":"cracked","by":"C""#])) == ["Bot 1 is out"])
    #expect(said(was, try Self.race(attacks: #"{"from":"A","to":"C","at":5000,"n":1},{"from":"B","to":"A","at":5000,"n":2}"#))
      == ["Bot 1 sent you 2", "Sent 1 to Bot 2"])
    #expect(said(was, try Self.race(["A": #""batons":1,"last":{"t":900,"took":2,"blocked":2}"#])) == ["Double! Blocked 2"])
    #expect(said(was, try Self.race(["A": #""batons":1,"last":{"t":900,"early":["b1"]}"#])) == ["Field kubbs first"])
    #expect(said(was, try Self.race(["A": #""batons":1,"out":"early""#])).isEmpty)
    #expect(said(was, try Self.race(["A": #""batons":1,"out":"cracked""#])).isEmpty)
    let cracked = try Self.race(["A": #""cracks":1,"landing":{"t":900,"from":"B","cracked":true}"#])
    #expect(said(was, cracked) == ["Field full: cracked · 2 left"])
    #expect(said(cracked, try Self.race(["A": #""clears":1,"batons":1,"last":{"t":1900}"#])) == ["Cleared, crack healed"])
    let two = try Self.race(["B": #""out":"cracked""#, "C": #""out":"cracked""#])
    #expect(said(try Self.race(["B": #""out":"cracked""#]), two) == ["Only Bot 3 left", "Bot 2 is out"])
  }

  @Test func theColoursAreTheWebs() throws {
    let paint: ManyPaint = try Places.read("kubb99"), race = try Self.race()
    #expect(paint.rivals.count == 11 && Set(paint.rivals.map(\.rgb)).count == 11)
    #expect(race.tone("A", me: "A") == paint.mine.rgb && race.tone("C", me: "A") == paint.rivals[1].rgb)
  }

  @Test func oneCalloutAtATime() {
    var calls = ManyCalls()
    func call(_ text: String, _ rank: Double) -> ManyCall { .init(text: text, kind: .good, rank: rank) }
    calls.push([call("low", 1), call("mid", 2)], at: 0)
    #expect(calls.shown(at: 0)?.text == "mid" && calls.shown(at: 1)?.text == "mid")
    // news of your own waits only a moment
    calls.push([call("mine", 4)], at: 1)
    #expect(calls.shown(at: 1)?.text == "mine")
    #expect(calls.shown(at: 2.4)?.text == "low")
    #expect(calls.shown(at: 6) == nil)
  }

  @Test func aTipComesOnceOnADevice() throws {
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let race = try Self.race()
    func run(_ tips: inout ManyTips, _ from: Double, _ to: Double) -> [String] {
      var seen: [String] = []
      for t in stride(from: from, to: to, by: 0.05) {
        if let tip = tips.shown(race, me: "A", now: t, free: true), seen.last != tip { seen.append(tip) }
      }
      return seen
    }
    var tips = ManyTips(defaults: defaults)
    #expect(run(&tips, 0, 1) == ["Last one standing wins."])
    // not read yet: it comes again
    tips = ManyTips(defaults: defaults)
    #expect(run(&tips, 0, 8) == ["Last one standing wins."] && tips.shown(race, me: "A", now: 9, free: true) == nil)
    tips = ManyTips(defaults: defaults)
    #expect(run(&tips, 0, 8).isEmpty)
  }

  @Test func theNearestRivalsStandBesideYou() throws {
    let race = try Self.race()
    #expect(race.besides("A") == ["D", "B"])
    let out = try Self.race(["B": #""out":"cracked""#])
    #expect(out.besides("A", was: ["D", "B"]) == ["D", "C"])
    #expect(try Self.race(["B": #""out":"cracked""#, "C": #""out":"cracked""#]).besides("A", was: ["D", "C"]) == ["D", "C"])
  }

  /// A replay never runs the race's clock: a kubb sent to you stands all the same.
  @Test func aReplayKeepsTheKubbsSentToYou() throws {
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let clock = RaceClock(defaults: defaults)
    let race = try Self.race(["A": #""clock":9000,"field":[{"id":"f1","from":"B","at":5000,"x":1,"y":6}]"#])
    func dressed(replaying: Bool) throws -> [Piece] {
      var scene = try JSONDecoder().decode(PitchScene.self, from: Data(#"{"surface":"grass","set":"classic","items":[]}"#.utf8))
      scene.items = [Piece(id: "f1", kind: "kubb", team: "B", x: 1, y: 6, z: 0.075, qw: 1, qx: 0, qy: 0, qz: 0)]
      clock.many.look(race, ms: clock.raced(race, replaying: replaying), now: 1)
      clock.dress(&scene, race, reduced: false, replaying: replaying)
      return scene.items
    }
    #expect(try dressed(replaying: false).isEmpty)
    #expect(try dressed(replaying: true).first?.sent?.from == "B")
  }

  /// A pitch can end a race later than this screen's clock had come: the times shown run on
  /// to the last one of the race, and never back.
  @Test func aRaceThatIsOverIsShownAtItsEnd() throws {
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let clock = RaceClock(defaults: defaults)
    let lanes = ["A": #""clock":9000"#, "B": #""clock":7000,"out":"cracked","outAt":31000"#]
    #expect(clock.raced(try Self.race(lanes)) == clock.ms)
    #expect(clock.raced(try Self.race(lanes, phase: "over")) == 31000)
  }

  /// A replay's clock stops at your throw's release, before the time what it did is known:
  /// the throw it shows has landed, so its crack is told at once.
  @Test func aReplayTellsAThrowAsItLands() throws {
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let was = try Self.race()
    let landed = try Self.race(["A": #""batons":1,"clock":9000,"known":9800,"cracks":1,"last":{"t":9000},"landing":{"t":9000,"from":"B","cracked":true,"full":[{"id":"f1","from":"B","at":5000,"x":1,"y":6}]}"#])
    func told(replaying: Bool) -> ManyPlay {
      let clock = RaceClock(defaults: defaults)
      clock.many.look(was, ms: 0, now: 1, replaying: replaying)
      clock.many.look(landed, ms: 9000, now: 2, replaying: replaying)
      return clock.many
    }
    let live = told(replaying: false), replay = told(replaying: true)
    #expect(live.seen == was && live.cracking(at: 2) == nil)
    #expect(replay.seen == landed && replay.cracking(at: 2)?.stage == 0)
  }

  /// BACK in a replay: the throw gone back to is not told again, and what comes after it is.
  @Test func goingBackInAReplayTellsNothingTwice() throws {
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let was = try Self.race()
    let first = try Self.race(["A": #""batons":1,"clock":9000,"known":9800,"cracks":1,"last":{"t":9000},"landing":{"t":9000,"from":"B","cracked":true,"full":[{"id":"f1","from":"B","at":5000,"x":1,"y":6}]}"#])
    let second = try Self.race(["A": #""batons":2,"clock":12000,"known":12800,"cracks":1,"last":{"t":12000,"took":2},"field":[{"id":"f2","from":"B","at":11000,"x":1,"y":6}]"#])
    let many = RaceClock(defaults: defaults).many
    many.look(was, ms: 0, now: 1, replaying: true)
    many.look(first, ms: 9000, now: 2, replaying: true)
    #expect(many.cracking(at: 2) != nil)
    many.look(second, ms: 12000, now: 10, replaying: true)
    let told = many.call
    #expect(told != nil)
    many.look(first, ms: 9000, now: 20, replaying: true)
    #expect(many.seen == first && many.cracking(at: 20) == nil && many.call == nil)
    many.look(second, ms: 12000, now: 30, replaying: true)
    #expect(many.call == told)
  }

  @Test func numbersNeverLieOverEachOther() {
    let kubbs = (0..<4).map { (id: "\($0)", box: CGRect(x: 100 + Double($0) * 6, y: 100, width: 10, height: 20)) }
    let laid = Painter.laid(kubbs.map { ($0.id, $0.box.midX, 100, 20, 16) }, over: kubbs)
    for (i, a) in laid.enumerated() {
      #expect(!laid.dropFirst(i + 1).contains { $0.intersects(a) } && !kubbs.contains { $0.box.intersects(a) })
    }
  }

  /// A whole game against the bundled engine's bots: the kubbs sent to you come in their
  /// senders' colours, and a crack shows the field over full before it is swept.
  @Test func aGameIsToldAsItIsPlayed() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try game.begin(.init(mode: .many, computer: "pro", seed: 7))
    var said: [String] = [], tips: Set<String> = [], sent = 0, falling = false, twice = false, stages: Set<Int> = [], beside = 0
    var presses: [Double] = []
    for t in stride(from: 0.0, to: 200, by: 1.0 / 60) {
      try game.tick(dt: 1.0 / 60, at: t)
      let many = game.clock.many
      if let call = many.call?.text, said.last != call { said.append(call) }
      if let tip = many.tip { tips.insert(tip) }
      if let show = many.cracking(at: t) { stages.insert(show.stage) }
      if game.race?.phase == "over" || game.race?.lanes["A"]?.done == true { break }
      if let at = presses.first {
        if t >= at { try game.down(.space, at: t); game.up(.space); presses.removeFirst() }
      } else if game.canThrow, !game.swinging, let dial = game.board.dial.timing {
        let p = t + 0.3 + dial.back / dial.descent
        presses = [t + 0.3, p, p + (dial.back + dial.stop * 0.4) / dial.sweep]
      }
      guard Int(t * 60) % 6 == 0 else { continue }
      let scene = game.picture(selected: .many, aiming: true), mine = scene.items.filter { $0.sent != nil }
      sent = max(sent, mine.count)
      let tagged = mine.filter { $0.sent?.tag != nil }
      if tagged.indices.contains(where: { i in tagged[..<i].contains { hypot($0.x - tagged[i].x, $0.y - tagged[i].y) < 0.02 } }) { twice = true }
      if mine.contains(where: { $0.z > 0.5 && $0.sent?.tag != nil }) { falling = true }
      beside = max(beside, scene.sidePitches?.values.flatMap { $0 }.filter { $0.sent != nil }.count ?? 0)
    }
    #expect(sent > 1 && falling && beside > 0 && !twice)
    #expect(!said.isEmpty && !tips.isEmpty && stages == [0, 1], "\(said)")
    try game.close()
  }

  /// A throw's words go in their time while the race runs on, for whoever throws no more
  /// (they stood over the rivals' lanes until the next throw).
  @Test func aThrowsWordsGoInTheirTime() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let suite = UUID().uuidString, defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: dir) }
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try game.begin(.init(mode: .many, computer: "beginner", seed: 7))
    var presses: [Double]?, shown = 0.0
    for t in stride(from: 0.0, to: 20, by: 1.0 / 60) {
      try game.tick(dt: 1.0 / 60, at: t)
      if let at = presses?.first {
        if t >= at { try game.down(.space, at: t); game.up(.space); presses?.removeFirst() }
      } else if presses == nil, game.canThrow, let dial = game.board.dial.timing {
        let p = t + 0.3 + dial.back / dial.descent
        presses = [t + 0.3, p, p + (dial.back + dial.stop * 0.4) / dial.sweep]
      }
      if game.board.result != nil, !game.board.playing { shown += 1.0 / 60 }
    }
    #expect(game.thrown == 1 && game.race?.phase == "race")
    #expect(shown > 1 && shown <= Pacing.verdictShown + 0.1, "\(shown)")
    #expect(game.board.result == nil)
    try game.close()
  }
}
