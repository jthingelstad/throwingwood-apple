import Foundation
import KubbEngine
import KubbPitch
import Testing
@testable import KubbRenderer

@Suite(.tags(.everyChange)) @MainActor struct HandGameTests {
  private func fixture(_ suffix: String = "") throws -> JSONNode {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/baseball-hand" + suffix, withExtension: "json"))
    return try JSONNode.parse(String(contentsOf: url, encoding: .utf8))
  }

  // The production bundle never takes the web's private 4.0 preview. The
  // second run is enabled on a host with an exported tag, for parity work.
  @Test func taggedBaseball() throws { try reference(catalog: .bundled, suffix: "-4.3") }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["TW_BASEBALL_40_DIR"] != nil, "needs an engine exported by hand (TW_BASEBALL_40_DIR)"))
  func webPreviewBaseball() throws {
    let path = try #require(ProcessInfo.processInfo.environment["TW_BASEBALL_40_DIR"])
    try reference(catalog: EngineCatalog(newest: URL(fileURLWithPath: path)), suffix: "")
  }

  private func reference(catalog: EngineCatalog, suffix: String) throws {
    let web = try fixture()
    let pins = try fixture(suffix)
    let strokes = try #require(web["strokes"]?.items)
    let setup = try #require(web["setup"])
    let at = try #require(setup["start"]?.raw.text)
    let log = try #require(web["log"]?.items)
    let hashes = pins["hashes"]?.items.compactMap(\.string) ?? log.compactMap { $0["h"]?.string }
    let shelf = try EngineShelf(appVersion: "test", catalog: catalog)
    let e = shelf.newest
    #expect(Engine.majorMinor(e.engineVersion) == Engine.majorMinor(pins["engine"]?.string))
    func press(_ stroke: JSONNode) throws -> JSONNode? {
      let view = try JSONNode.parse(e.call("view"))
      let dial = try #require(view["dial"])
      let d = try JSONDecoder().decode(DialState.self, from: Data(dial.raw.text.utf8))
      let timing = try #require(stroke["timing"])
      #expect(d.timing == (try JSONDecoder().decode(HandTiming.self, from: Data(timing.raw.text.utf8))))
      let lag = try #require(stroke["lagMs"]?.double)
      var hand = try #require(HandThrow(dial: d, guided: stroke["guided"]?.bool == true, lag: lag / 1000))
      var event: HandThrow.Event?
      for time in stroke["pressesMs"]?.items ?? [] {
        event = hand.press(.space, at: try #require(time.double) / 1000)
        hand.lift(.space)
      }
      if stroke["event"]?.string == "letdown" {
        #expect(event == .letDown(.soon))
        return nil
      }
      guard case .release(let value) = event else { throw HandGame.Failure.refused }
      let released = try JSONNode.parse(e.call("frame", json:
        #"{"dt":0.016666666666666666,"hand":{"back":\#(value.back),"stop":\#(value.stop)},"at":\#(at)}"#))
      #expect(released["event"]?.string == "release")
      #expect(released["recording"]?["result"]?["down"]?.int == stroke["down"]?.int)
      _ = try e.call("finish")
      return released["action"]
    }
    let field = try #require(web["practice"]?.raw.text)
    _ = try e.call("new", json: field)
    _ = try press(strokes[0])
    _ = try e.call("new", json: field)
    #expect(try press(strokes[1]) == nil)
    _ = try press(strokes[2])
    _ = try e.call("new", json: setup.raw.text)
    let start = try e.snapshotWithHash()
    #expect(start.hash == pins["h0"]?.string)
    #expect(start.snap == pins["start"]?.string)
    let opening = try #require(try press(strokes[3]))
    #expect(opening["type"]?.string == "togo")
    var actions = [opening.raw.text]
    var game = e
    for i in log.indices {
      if i == 1 || i == log.count - 1 {
        let action = try #require(log[i]["a"]?.raw.text)
        _ = try game.call("apply", json: action)
        actions.append(action)
      } else if i > 0 {
        let need = try JSONNode.parse(game.call("need"))
        #expect(need["cpu"]?.bool == true)
        for _ in 0..<300 {
          let f = try JSONNode.parse(game.call("frame", json: #"{"dt":0.016666666666666666,"speed":8,"at":\#(at)}"#))
          guard let action = f["action"] else { continue }
          #expect(action["swing"] != nil)
          #expect(action["scripted"] != nil)
          actions.append(action.raw.text)
          _ = try game.call("finish")
          break
        }
      }
      #expect(actions.count == i + 1)
      #expect(try game.hash() == hashes[i])
      if i + 1 == pins["save"]?["after"]?.int {
        let saved = try game.snapshotWithHash()
        #expect(saved.snap == pins["save"]?["snap"]?.string)
        let fresh = try EngineShelf(appVersion: "test", catalog: catalog)
        game = fresh.newest
        let restore = JS.object([("snap", .string(saved.snap)), ("strict", .bool(true)), ("names", .string("check"))])
        _ = try game.call("restore", json: restore.ascii)
        #expect(try game.hash() == saved.hash)
      }
    }
    let rawLog = zip(actions, hashes).map { #"{"a":\#($0),"h":"\#($1)"}"# }.joined(separator: ",")
    let facts = try JSONNode.parse(e.call("modeFacts", json:
      JS.object([("start", .string(start.snap)), ("log", .raw(JSONText("[" + rawLog + "]")))]).ascii))
    #expect(facts["ok"]?.bool == true)
    #expect(facts["winner"]?.string == "B")
    #expect(facts["seats"]?["A"]?["runs"]?.int == 0)
    #expect(facts["seats"]?["B"]?["runs"]?.int == 5)
    print("Baseball \(e.engineVersion): \(start.hash) \(hashes.joined(separator: " ")), 0–5")
  }

  private func temporary(_ body: (UserDefaults, URL) throws -> Void) throws {
    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    try body(defaults, dir)
  }

  private func stroke(_ game: HandGame, _ times: [Double]) throws {
    for t in times {
      try game.down(.touch, at: t, onButton: !game.swinging)
      game.up(.touch)
    }
  }

  /// The throw to go is counted in, and its swing starts by itself: then the presses, each
  /// so long after that start. Returns when it was.
  @discardableResult private func strokeToGo(_ game: HandGame, at time: Double, _ after: [Double] = []) throws -> Double {
    var now = time
    for _ in 0..<600 where !game.swinging {
      try game.tick(dt: 1 / 60, at: now)
      if !game.swinging { now += 1 / 60 }
    }
    try #require(game.swinging, "the count started nothing")
    try stroke(game, after.map { now + $0 })
    return now
  }

  /// The lesson's own throw that misses says what to change, not the line before it again.
  @Test func aLessonMissSaysWhatToChange() throws {
    func says(_ power: Double, _ release: Double, side: Double = 0, down: Int = 0, hit: String = "null") throws -> String? {
      let json = #"{"hit":\#(hit),"down":\#(down),"verdicts":{"power":"x","powerV":\#(power),"releaseV":\#(release),"sideV":\#(side)}}"#
      return HandGame.correction(try JSONDecoder().decode(ThrowResult.self, from: Data(json.utf8)))
    }
    #expect(try says(-1, 0) == "short" && says(1, 0) == "long" && says(1, 1) == nil)
    #expect(try says(0, -1, side: 1) == "right" && says(0, 1, side: -1) == "left")
    #expect(try says(0, 0) == "aimAgain" && says(-1, 0, down: 1) == nil)
    #expect(try says(0, 0, hit: "3") == nil && says(0, 0, hit: #""king""#) == nil)
    try temporary { defaults, dir in
      let g = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .baseball, seed: 7))
      try stroke(g, [1, 3.5, 4.7])
      try g.board.skipPlayback()
      try g.tick(dt: 1 / 60, at: 5)
      let words = HandWords(languages: ["en"])
      #expect(g.cue(at: 6, words: words) == words.message("timedHand.moving"))
      try stroke(g, [12, 13.924, 14.614]) // a late release, which pulls it left
      try #require(g.board.playing)
      try g.board.skipPlayback()
      try #require(g.board.result?.down == 0)
      try g.tick(dt: 1 / 60, at: 15)
      #expect(g.lesson == .repeatField && g.fumbles == 1)
      #expect(g.cue(at: 20, words: words) == words.message("timedHand.left"))
      try g.close()
    }
  }

  /// A game says why a swing was let down, and nothing while it waits: "Pick a target" is
  /// Practice's, and Power's SPEND stands where it was.
  @Test func aGameSaysNothingUntilASwingIsLetDown() throws {
    try temporary { defaults, dir in
      let g = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .baseball, seed: 7))
      try g.finishLesson()
      let words = HandWords(languages: ["en"])
      try #require(g.canThrow)
      #expect(g.cue(at: 1, words: words) == nil)
      let start = try strokeToGo(g, at: 2)
      #expect(g.cue(at: start + 0.2, words: words) == words.message("timedHand.white"))
      var now = start
      while g.swinging, now < start + 20 {
        now += 1 / 60
        try g.tick(dt: 1 / 60, at: now)
      }
      // let by: a throw to go that is a miss, which the pitch says and the hand does not
      #expect(!g.swinging && now < start + 20)
      #expect(g.cue(at: now + 0.1, words: words) == nil)
      try g.close()

      // Practice says it for a moment, and then no more
      try g.begin(.init(mode: .practice))
      try g.finishLesson()
      try stroke(g, [102])
      try g.tick(dt: 1 / 60, at: 120)
      #expect(g.cue(at: 120.5, words: words) == words.message("timedHand.missedPower"))
      #expect(g.cue(at: 124, words: words) == nil)
      try g.close()
    }
  }

  /// The two opening throws the Apple TV's tests ask for by name (ModeRemoteTests).
  @Test(arguments: ["won", "lost"])
  func aNamedOpeningThrowIsWonOrLost(_ name: String) throws {
    let opening = try #require(HandGame.testThrow(name))
    try temporary { defaults, dir in
      defaults.set(true, forKey: HandGame.learned)
      let g = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .baseball, seed: opening.seed))
      #expect(g.board.togoToThrow)
      let contact = try #require(g.board.beginMeterInput())
      #expect(try g.board.applyHand(opening.hand(#require(g.board.dial.timing)), contact: contact, lesson: false))
      try g.board.skipPlayback()
      #expect(g.choosing == (name == "won"))
      #expect(g.score?.chooser == (name == "won" ? "A" : "B"))
      try g.close()
    }
    #expect(HandGame.testThrow(nil) == nil && HandGame.testThrow("else") == nil)
  }

  @Test func guidedFieldBotAndRelaunch() throws {
    try temporary { defaults, dir in
      let g = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      let at = try #require(try fixture()["setup"]?["start"]?.raw)
      // The web recording supplies a wall-clock stamp without a UTC offset.
      g.board.actionClock = { _, _ in .raw(at) }
      #expect(g.level == "easy")
      try g.begin(.init(mode: .baseball, seed: 7, start: .raw(at)))
      #expect(g.lesson == .guided)
      #expect(try g.save(.baseball).read() == nil)
      try stroke(g, [1, 3.5, 4.7])
      try g.board.skipPlayback()
      #expect(g.board.result?.down == 1)
      try g.tick(dt: 1 / 60, at: 5)
      #expect(g.lesson == .repeatField)
      try stroke(g, [9, 10.924, 11.004])
      #expect(!g.board.playing && !g.swinging)
      try stroke(g, [12, 13.924, 14.524])
      try g.board.skipPlayback()
      #expect(g.board.result?.down == 1)
      try g.tick(dt: 1 / 60, at: 15)
      #expect(g.lesson == nil && defaults.bool(forKey: HandGame.learned))
      #expect(g.board.togoToThrow)
      let before = try g.board.engine.hash()
      // (this game played on the web's own engine, kubb.wasm of 4.3.4, makes these hashes)
      #expect(before == "311cfd2c")
      try strokeToGo(g, at: 20, [1.485, 2.069])
      try g.board.skipPlayback()
      try #require(g.choosing)
      try g.bat(first: false)
      g.board.cpuSpeed = 4
      for _ in 0..<200 where !g.board.playing { try g.tick(dt: 1 / 60, at: 28) }
      #expect(g.board.playing)
      try g.close()
      let hash = try g.board.engine.hash()
      #expect(hash == "e62952e3")
      let trail = try #require(g.save(.baseball).readTrail()?.trail)
      try #require(trail.entries.count == 3)
      if let to = ProcessInfo.processInfo.environment["HAND_TRAIL"] {  // for the web's engine to play
        let e = trail.entries.map { #"{"a":\#($0.action.text),"h":"\#($0.hash)"}"# }.joined(separator: ",")
        try #"{"start":\#(trail.start),"h0":"\#(trail.startHash)","log":[\#(e)]}"#.write(toFile: to, atomically: true, encoding: .utf8)
      }
      #expect(trail.lastHash == hash)
      let action = try JSONNode.parse(trail.entries[2].action)
      #expect(action["swing"] != nil)
      #expect(action["scripted"] != nil)
      let resumed = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      try resumed.resume(.baseball)
      #expect(resumed.lesson == nil && resumed.board.need?.cpu == true)
      #expect(try resumed.board.engine.hash() == hash)
      try resumed.board.skipComputer()
      try resumed.board.finishFlight()
      #expect(resumed.score?.line["B"]?.R == 5)
      #expect(resumed.board.need?.side == "A")
    }
  }

  @Test func practiceAndKubbKeepTheSwingAndTheOldSaveSeparate() throws {
    try temporary { defaults, dir in
      let old = MatchSave(file: dir.appending(path: "solo-match.json"))
      let legacy = try PitchSession(appVersion: "test")
      try legacy.startSolo(name: "Brave Birch", selections: [:], throw: "hard", save: old, seed: 41)
      let original = try #require(try old.read())
      defaults.set("hard", forKey: ThrowChoice.key)
      let g = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      #expect(g.level == "hard")
      try g.begin(.init(mode: .practice, level: "hard"))
      try g.finishLesson()
      #expect(g.board.dial.timing?.descent == 90)
      let timing = try #require(g.board.dial.timing)
      try g.down(.space, at: 2)
      try g.down(.space, at: 2.8)
      #expect(g.hand?.step == .power)
      try g.pause()
      #expect(!g.swinging && !g.board.playing)
      try stroke(g, [5, 5 + timing.back / timing.descent, 5 + timing.back / timing.descent + (timing.back + timing.stop) / timing.sweep])
      try g.board.skipPlayback()
      #expect(g.board.landings > 0)
      try g.close()
      try g.begin(.init(mode: .kubb, level: "easy", seed: 7))
      #expect(g.lesson == nil && g.board.togoToThrow)
      let raw = try g.board.engine.hash()
      // a press starts nothing while it is counted in, and the aim can be set meanwhile
      try g.tick(dt: 1 / 60, at: 10)
      try stroke(g, [10.1])
      #expect(!g.swinging && !g.board.playing)
      #expect(try g.board.engine.hash() == raw)
      try g.step(1, size: CGSize(width: 400, height: 800))
      let plan = try #require(g.board.dial.timing)
      let power = plan.back / plan.descent
      try strokeToGo(g, at: 10.2, [power, power + (plan.back + plan.stop) / plan.sweep])
      try g.board.skipPlayback()
      let first = try g.board.engine.hash()
      #expect(first != raw)
      try g.close()
      let fresh = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      try fresh.resume(.kubb)
      #expect(try fresh.board.engine.hash() == first)
      #expect(try old.read() == original)
      let firstSave = try #require(try g.save(.kubb).read())
      try g.save(.baseball).write(firstSave)
      #expect(throws: HandGame.Failure.self) { try g.resume(.baseball) }
    }
  }

  @Test func gamepadDirectionNeedsNeutralBetweenPowerAndRelease() throws {
    try temporary { defaults, dir in
      let g = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .practice))
      let size = CGSize(width: 1920, height: 1080)
      try g.direction(-1, at: 0.2, size: size)
      try g.direction(0, at: 0.3, size: size)
      #expect(!g.swinging)
      try g.down(.controllerA, at: 1)
      g.up(.controllerA)
      try g.direction(1, at: 3.5, size: size)
      #expect(g.hand?.step == .release)
      try g.direction(-1, at: 4.5, size: size)
      #expect(g.hand?.step == .release)
      try g.direction(0, at: 4.6, size: size)
      try g.direction(-1, at: 4.7, size: size)
      try g.direction(0, at: 4.8, size: size)
      #expect(g.board.playing)
      try g.board.skipPlayback()
      #expect(g.board.result?.down == 1)
    }
  }

  @Test func fullLengthOptionAndResignation() throws {
    try temporary { defaults, dir in
      defaults.set(true, forKey: HandGame.learned)
      let g = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .baseball, computer: "pro", innings: 9, seed: 13))
      #expect(g.score?.innings == 9)
      try g.close()
      #expect(throws: HandGame.Failure.self) { try g.begin(.init(mode: .baseball)) }
      try g.resume(.baseball)
      #expect(g.score?.innings == 9)
      try g.board.resign()
      #expect(g.board.need?.kind == "over")
      try g.close()
      try g.begin(.init(mode: .baseball, innings: 8, seed: 7))
      #expect(g.score?.innings == 8)
    }
  }
}
