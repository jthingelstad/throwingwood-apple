import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// Sliced throws (engine 1.7.0, docs/RENDER.md "Sliced throws"): a throw computed a slice a
/// frame plays and keeps exactly the match the whole throw does, hash for hash, and no
/// frame waits on a whole throw.
@MainActor struct SliceTests {
  static func armPoints(_ d: DialState) throws -> [CGPoint] {
    let dt = 1.0 / 60
    let back = try #require(d.powerLo.flatMap { lo in d.powerHi.map { (lo + $0) / 2 } })
    let stop = try #require(d.releaseLo.flatMap { lo in d.releaseHi.map { (lo + $0) / 2 } })
    var a = -5.0
    var angles = [0.0, a]
    while a > -back {
      a = max(-back, a - 400 * dt)
      angles.append(a)
    }
    while a < stop {
      a = min(stop, a + 2400 * dt)
      angles.append(a)
    }
    return angles.map { a in CGPoint(x: sin(a * .pi / 180), y: cos(a * .pi / 180)) }
  }

  struct Played {
    var entries: [TrailEntry] = []
    var hash = ""
    /// The longest frame (`tick`) and the longest one that released a throw, in ms.
    var worstTick = 0.0
    var flights = 0
    var worstSlice = 0.0
    var end = ""
  }

  /// The match of `snapshot` played by the person (an honest swing on the dial each throw,
  /// raising automatically) against the computer, every frame at 60 Hz, with the throws
  /// sliced or whole, to the end or `actions` actions.
  static func play(_ snapshot: String, sliced: Bool, now: Date, actions: Int) throws -> Played {
    let dir = URL.temporaryDirectory.appending(path: "slice-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let app = try PitchSession(appVersion: "test")
    app.slicing = sliced
    // under a quarter of the app's budget, so a throw is surely computed over several frames
    app.sliceBudgetMs = 1
    app.clockNow = { now }
    try app.restore(snapshot, save: save)
    var out = Played()
    func timed(_ f: () throws -> Void) rethrows {
      let t0 = DispatchTime.now().uptimeNanoseconds
      let was = app.inFlight
      try f()
      let ms = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6
      out.worstTick = max(out.worstTick, ms)
      if !was, app.inFlight { out.flights += 1 }
    }
    var frames = 0
    while app.need?.kind != "over", (save.readTrail()?.trail.entries.count ?? 0) < actions, frames < 400_000 {
      app.dismissHandoff()
      if app.canAim, app.need?.cpu != true {
        for p in try armPoints(app.dial) {
          app.sample(p)
          try timed { try app.tick(1.0 / 60) }
          frames += 1
        }
        app.sample(nil)
      }
      try timed { try app.tick(1.0 / 60) }
      frames += 1
      if let w = app.lastFlight?.worstMs { out.worstSlice = max(out.worstSlice, w) }
    }
    try app.finishFlight()
    // a match over has its trail in the finished match's file
    out.entries = save.readTrail()?.trail.entries ?? save.finishedMatch()?.entries ?? []
    out.end = "\(app.need?.kind ?? "-") cpu \(app.need?.cpu ?? false) canAim \(app.canAim) playing \(app.playing) raise \(app.raiseShowing) frames \(frames)"
    out.hash = try app.engine.hash()
    return out
  }

  /// A solo match (the throw to go on, raising automatically) played sliced and whole: the
  /// same actions with the same hashes, the same save, and the sliced run's frames never
  /// wait for a whole throw.
  @Test func aSlicedMatchIsTheWholeOne() throws {
    let start = try PitchSession(appVersion: "test")
    #expect(start.engine.features.contains("slices"))
    try start.startSolo(name: "Mighty Maple", selections: ["raising": "auto"], save: nil)
    let snapshot = try start.engine.call("snapshot")
    let now = Date()
    let whole = try Self.play(snapshot, sliced: false, now: now, actions: 24)
    let sliced = try Self.play(snapshot, sliced: true, now: now, actions: 24)
    // the throw to go, the person's batons and the computer's, raises among them
    #expect(whole.entries.count >= 6, "\(whole.entries.count) actions, \(whole.end)")
    #expect(sliced.entries == whole.entries)
    #expect(sliced.hash == whole.hash)
    #expect(whole.flights == 0 && sliced.flights > 0)
    print(
      "slices: \(whole.entries.count) actions; whole worst frame \(whole.worstTick) ms; sliced worst frame \(sliced.worstTick) ms, worst slice \(sliced.worstSlice) ms, \(sliced.flights) flights"
    )
  }

  /// The sliced SKIP of the computer's turn (`cpuPlay` with `slice`) makes the turn the
  /// whole one makes, each throw in the trail with its own hash.
  @Test func aSlicedSkipIsTheWholeOne() throws {
    let start = try PitchSession(appVersion: "test")
    try start.startSolo(name: "Mighty Maple", selections: start.options.withoutTogo, save: nil)
    // the person's first throw, so the computer is to throw
    var n = 0
    while !(start.need?.kind == "throw" && start.need?.cpu == true && !start.playing && !start.raiseShowing), n < 20_000 {
      start.dismissHandoff()
      if start.playing {
        try start.skipPlayback()
      } else if start.canAim, start.need?.cpu != true {
        for p in try Self.armPoints(start.dial) {
          start.sample(p)
          try start.tick(1.0 / 60)
        }
        start.sample(nil)
        try start.tick(1.0 / 60)
      } else {
        try start.tick(0.05)
      }
      n += 1
    }
    let snapshot = try start.engine.call("snapshot")
    let now = Date()
    var results: [String] = []
    for sliced in [false, true] {
      let app = try PitchSession(appVersion: "test")
      app.slicing = sliced
      app.sliceBudgetMs = 0.5
      app.clockNow = { now }
      try app.restore(snapshot, save: nil)
      app.dismissHandoff()
      try app.skipComputer()
      #expect(app.inFlight == sliced || !sliced)
      var frames = 0
      while app.inFlight, frames < 100_000 {
        #expect(app.playing && !app.canAim)
        try app.tick(1.0 / 60)
        frames += 1
      }
      #expect(!app.inFlight && app.need?.cpu != true)
      results.append(try app.engine.hash())
    }
    #expect(results[0] == results[1])
  }

  /// Going to the background (or leaving) mid-throw: `finishFlight` completes it at once,
  /// and its action is in the save, as a whole throw's is at the release.
  @Test func finishingInFlightKeepsTheAction() throws {
    let dir = URL.temporaryDirectory.appending(path: "slice-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let app = try PitchSession(appVersion: "test")
    app.sliceBudgetMs = 0.5
    try app.startSolo(name: "Mighty Maple", selections: app.options.withoutTogo, save: save)
    app.dismissHandoff()
    let before = try #require(save.readTrail()?.trail.entries.count)
    var released = false
    for p in try Self.armPoints(app.dial) {
      app.sample(p)
      try app.tick(1.0 / 60)
      if app.inFlight {
        released = true
        break
      }
    }
    if !released {
      app.sample(nil)
      try app.tick(1.0 / 60)
    }
    try #require(app.inFlight, "the release did not slice")
    // held until it is complete: nothing kept, and the hash refused
    #expect(save.readTrail()?.trail.entries.count == before)
    #expect(throws: EngineError.self) { try app.engine.hash() }
    try app.finishFlight()
    #expect(!app.inFlight && app.playing)
    #expect(save.readTrail()?.trail.entries.count == before + 1)
    #expect(try save.read() == app.engine.call("snapshot"))
  }
}

extension SliceTests {
  /// The web's advantage position (`Fixtures/solo/advantage.json`: four field kubbs lying
  /// together off the advantage line) with a fifth moved in beside them and the match put
  /// on the newest engine: a group of five for a baton (engine 1.7.0's faithful pieces are
  /// dearest where pieces touch).
  static func groupOfFive() throws -> String {
    let url = try #require(Bundle.module.url(forResource: "advantage", withExtension: "json", subdirectory: "Fixtures/solo"))
    var snap = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    var save = try #require(snap["save"] as? [String: Any])
    var game = try #require(save["game"] as? [String: Any])
    var kubbs = try #require(game["kubbs"] as? [String: Any])
    var b1 = try #require(kubbs["b1"] as? [String: Any]), b2 = try #require(kubbs["b2"] as? [String: Any])
    var pose = try #require(b1["pose"] as? [String: Any])
    pose["x"] = (pose["x"] as! Double) - 0.10
    pose["y"] = (pose["y"] as! Double) - 0.21
    b2["pose"] = pose
    b2["half"] = b1["half"]
    kubbs["b2"] = b2
    game["kubbs"] = kubbs
    save["game"] = game
    var debris = try #require(save["debris"] as? [String: Any])
    var exact = try #require(debris["exact"] as? [String: Any])
    var d = try #require(exact["b1"] as? [String: Any])
    for k in ["x", "ex"] { d[k] = (d[k] as! Double) - 0.10 }
    for k in ["y", "ey"] { d[k] = (d[k] as! Double) - 0.21 }
    exact["b2"] = d
    debris["exact"] = exact
    save["debris"] = debris
    snap["save"] = save
    snap["engine"] = ["name": "kubb-engine", "match": Engine.newest]
    return String(decoding: try JSONSerialization.data(withJSONObject: snap, options: [.sortedKeys]), as: UTF8.self)
  }

  /// The frame time of a baton into the group of five, once whole and once sliced, half a
  /// millisecond a frame: the longest frame of each and the longest slice, printed.
  @Test func aBatonIntoAGroup() throws {
    let snapshot = try Self.groupOfFive()
    struct Result { var worstFrame = 0.0, worstSlice = 0.0, frames = 0, inFlight = 0, hash = "", down = 0 }
    func run(sliced: Bool) throws -> Result {
      let app = try PitchSession(appVersion: "test")
      app.slicing = sliced
      // (the C physics does a whole throw inside a frame's own budget: a small one cuts it up)
      app.sliceBudgetMs = 0.5
      try app.restore(snapshot, save: nil)
      #expect(app.engine.minor == Engine.newest)
      app.dismissHandoff()
      try app.replan("setTarget", #"{"x":1.75,"y":4.45,"snap":true}"#)
      let points = try Self.armPoints(app.dial)
      var r = Result()
      var i = 0
      while r.frames < 4000 {
        if i < points.count { app.sample(points[i]) } else if i == points.count { app.sample(nil) }
        i += 1
        let t0 = DispatchTime.now().uptimeNanoseconds
        try app.tick(1.0 / 60)
        r.worstFrame = max(r.worstFrame, Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
        r.frames += 1
        if app.inFlight { r.inFlight += 1 }
        if let w = app.lastFlight?.worstMs { r.worstSlice = max(r.worstSlice, w) }
        if i > points.count + 1, !app.playing { break }
      }
      r.hash = try app.engine.hash()
      return r
    }
    let whole = try run(sliced: false)
    let sliced = try run(sliced: true)
    #expect(sliced.hash == whole.hash)
    #expect(sliced.inFlight > 0)
    print(
      "group: whole worst frame \(whole.worstFrame) ms; sliced worst frame \(sliced.worstFrame) ms, worst slice \(sliced.worstSlice) ms, \(sliced.inFlight) frames in flight of \(sliced.frames)"
    )
  }
}
