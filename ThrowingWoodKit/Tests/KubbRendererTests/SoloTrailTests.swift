import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// The solo match's replay trail on disk (SoloTrail.swift, docs/MATCH.md "The replay trail").
@MainActor struct SoloTrailTests {
  private static let setup =
    #"{"mode":"match","seed":1001,"first":"A","cpu":"B","raising":"hand","surface":"grass","opening":"2-4-6","wind":"off","set":"classic","teams":{"A":{"name":"Mighty Maple","players":[{"name":"Mighty Maple","level":"club"}]},"B":{"name":"Computer","players":[{"name":"Computer","level":"club"}]}},"start":{"year":2026,"month":11,"day":17,"hour":12,"min":0}}"#

  private func folder() -> URL {
    URL.temporaryDirectory.appending(path: "trail-" + UUID().uuidString)
  }

  private func fixture(_ name: String) throws -> String {
    let file = try #require(
      Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/solo"))
    return try String(contentsOf: file, encoding: .utf8)
  }

  /// The person's move as the app commits it: applied, then `committed`, then the view.
  private func person(_ app: PitchSession, _ json: String) throws {
    let r: PlacementCheck = try app.read("apply", json)
    try #require(r.ok, "refused \(json)")
    try app.committed(JSONText(json))
    try app.adopt(app.read("view"))
  }

  /// One decision of a solo match: the computer's throws through the display clock, the
  /// person's raises through `raise`, their throws planned by a second engine.
  private func step(_ app: PitchSession, planner: Engine) throws {
    let need = try #require(app.need)
    app.dismissHandoff()
    switch need.kind {
    case "throw" where need.cpu == true:
      for _ in 0..<4000 where !app.playing { try app.tick(0.05) }
      try #require(app.playing)
      try app.skipPlayback()
    case "throw":
      var snap =
        try JSONSerialization.jsonObject(with: Data(app.engine.call("snapshot").utf8))
        as! [String: Any]
      var opts = snap["opts"] as! [String: Any]
      opts["cpu"] = ["A", "B"]
      snap["opts"] = opts
      _ = try planner.call(
        "restore",
        json: String(decoding: try JSONSerialization.data(withJSONObject: snap), as: UTF8.self))
      var found: String?
      for _ in 0..<400 where found == nil {
        found = try JSONNode.parse(planner.call("frame", json: #"{"dt":0.1}"#))["action"]?.raw.text
      }
      try person(app, #require(found))
    case "raise":
      try #require(try app.raise())
    case "punish":
      let c = try #require(app.cursor)
      try person(app, #"{"type":"punish","x":\#(c.x),"y":\#(c.y)}"#)
    default:
      Issue.record("unexpected need \(need.kind)")
    }
  }

  // A whole match against the computer, closed and resumed from disk half way, then
  // played again from the kept trail by the engine's own replay to the same end.
  @Test func finishedMatchReplaysToTheSameEnd() async throws {
    try await checkFinishedMatch(catalog: .bundled)
  }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["KUBB_FIELD_PRACTICE"] == "1", "needs KUBB_FIELD_PRACTICE=1 and the trial engine it was written for (KUBB_DEVELOPMENT_ENGINE)"))
  func developmentPieceProfileBackyard() async throws {
    let env = ProcessInfo.processInfo.environment
    let folder = try #require(env["KUBB_DEVELOPMENT_ENGINE"])
    let catalog = EngineCatalog(newest: URL(fileURLWithPath: folder))
    try #require(catalog.carried == ["3.2"])
    try await checkFinishedMatch(catalog: catalog, backyard: true)
  }

  private func checkFinishedMatch(catalog: EngineCatalog, backyard: Bool = false) async throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let planner = try Engine(minor: nil, appVersion: "test", catalog: catalog)
    var app = try PitchSession(appVersion: "test", catalog: catalog)
    if backyard {
      try #require(app.railAt == "FIELD 5")
      #expect(app.versionLabel.also.isEmpty)
      let neighbours = TournamentNeighbours(catalog: app.catalog)
      neighbours.want(.init(seed: 1001))
      NeighbourTests.run(neighbours, seconds: 1) { neighbours.live }
      #expect(neighbours.live)
      #expect(try neighbours.onEngine { $0.manifest } == app.engine.manifest)
      neighbours.close()
      try app.startSolo(
        name: "Mighty Maple", selections: app.options.withoutTogo,
        save: save, lineup: Backyard(b: ["club"]), seed: 1001)
    } else {
      try app.openMatch("new", json: Self.setup, save: save)
      try app.checkpoint()
    }
    #expect(app.trailComplete)
    var decisions = 0, resumed = false, midBytes = 0
    while app.need?.kind != "over" && decisions < 3000 {
      try step(app, planner: planner)
      decisions += 1
      if decisions == (backyard ? 5 : 40) {
        // a cold launch: a new session from the save alone
        midBytes = try save.trailFile.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        app = try PitchSession(appVersion: "test", catalog: catalog)
        try app.restore(#require(try save.read()), save: save)
        #expect(app.trailComplete)
        resumed = true
      }
      await Task.yield()
    }
    try #require(resumed)
    let winner = try #require(app.need?.winner?.winner)
    let finalHash = try app.engine.hash()
    #expect(!FileManager.default.fileExists(atPath: save.trailFile.path()))

    let match = try #require(save.finishedMatch())
    #expect(match.complete && match.winner == winner)
    #expect(match.engine == app.engine.engineVersion)
    #expect(match.name == "Mighty Maple")
    #expect(match.log.count == match.entries.count && match.throwCount > 10)
    #expect(match.start == (try JSONNode.parse(match.replay)["start"]?.string))
    // every kubb throw keeps its launch's `scatter` (engine 0.11 on): the trail holds
    // the session's action as it came, so the replay below checks it too
    let kubbThrows = try match.entries.map { try JSONNode.parse($0.action.text) }
      .filter { $0["type"]?.string == "throw" && $0["how"]?.string == "drill" }
    #expect(!kubbThrows.isEmpty && kubbThrows.allSatisfy { $0["launch"]?["scatter"]?.double != nil })

    // the replay's own form: { start, log = [{ a }] }, no hashes
    let replay = try Engine(minor: nil, appVersion: "test", catalog: catalog)
    _ = try replay.call("replayLoad", json: match.replay.text)
    var steps = 0
    for _ in match.entries {
      let r = try JSONNode.parse(replay.call("replayStep"))
      try #require(r["ok"]?.bool == true, "step \(steps)")
      try #require(try replay.hash() == match.entries[steps].hash, "hash failure after \(steps)")
      steps += 1
    }
    #expect(try JSONNode.parse(replay.call("replayInfo"))["done"]?.bool == true)
    #expect(steps == match.entries.count)
    let need = try JSONNode.parse(replay.call("need"))
    #expect(need["kind"]?.string == "over")
    #expect(need["winner"]?["winner"]?.string == winner)
    #expect(try replay.hash() == finalHash)
    // the last snapshot kept beside it, sent as `final` (API.md "Badges")
    #expect(match.final == (try app.engine.call("snapshot")))

    // and with the kept hashes, every action lands on the hash the match had
    let checked = JS.object([
      ("start", .string(match.start)),
      ("log", .array(match.entries.map { JS.object([("a", .raw($0.action)), ("h", .string($0.hash))]) })),
    ])
    _ = try replay.call("replayLoad", json: checked.ascii)
    for _ in match.entries { _ = try replay.call("replayStep") }
    let info = try JSONNode.parse(replay.call("replayInfo"))
    #expect(info["differs"]?.bool == false && info["done"]?.bool == true)

    let bytes = try save.finishedFile.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    print(
      "solo trail: \(match.entries.count) actions, \(match.throwCount) throws, finished \(bytes) bytes, trail at restart \(midBytes) bytes"
    )
    if backyard {
      let player = try SoloReplay(match: match, appVersion: "test", catalog: app.catalog)
      for _ in 0..<200_000 {
        if player.ended { break }
        try player.tick(1.0 / 30)
      }
      #expect(player.ended && player.info.done && !player.info.differs)
      #expect(try player.board.engine.hash() == finalHash)
    }
  }

  /// Build 294 (8ec0c65, engine 1.4.1) wrote this save and trail after the first two
  /// decisions of `setup`. From app 1.7.0 the app carries the newest engine only, so it is
  /// an old match: refused, changing nothing, and dropped (docs/ENGINES.md).
  @Test func aBuild294SaveIsAnOldMatch() throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let fixture = try #require(
      Bundle.module.url(forResource: "build-294", withExtension: nil, subdirectory: "Fixtures/solo"))
    try FileManager.default.copyItem(at: fixture, to: dir)
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let original = try #require(save.readTrail()?.trail)
    #expect(Engine.majorMinor(original.engine) == "1.4")
    let app = try PitchSession(appVersion: "test")
    #expect(throws: OldMatch(engine: "1.4")) { try app.restore(#require(try save.read()), save: save) }
    #expect(app.need == nil && app.engine.minor == Engine.newest)
    save.dropOld(engine: "1.4")
    #expect(try save.read() == nil && save.readTrail() == nil)
  }

  private func computerThrows(_ app: PitchSession) throws {
    app.dismissHandoff()
    for _ in 0..<4000 where !app.playing { try app.tick(0.05) }
    try #require(app.playing)
    try app.skipPlayback()
  }

  // A save with no trail (from a build before this one), an unreadable trail, or one from
  // another match: the match resumes exactly as before and is marked not shareable.
  @Test(arguments: ["missing", "corrupt", "other"]) func resumeWithoutItsTrail(_ how: String)
    throws
  {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let snapshot = try fixture("computer")
    try save.write(snapshot)
    switch how {
    case "corrupt": try Data("\u{0}garbage\n{".utf8).write(to: save.trailFile)
    case "other":
      try save.beginTrail(start: fixture("aim"), hash: "0badf00d", engine: "0.7.2", complete: true)
    default: break
    }
    let app = try PitchSession(appVersion: "test")
    try app.restore(snapshot, save: save)
    let plain = try PitchSession(appVersion: "test")
    try plain.restore(snapshot, save: nil)
    #expect(try app.engine.hash() == plain.engine.hash())
    #expect(!app.trailComplete)
    // an unrelated trail names nothing: the save plays on the engine its snapshot names
    // (`PitchSession.engineOf`: the fixture's 1.13, carried as the previous release's), not
    // on 0.7
    let own = try #require(PitchSession.engineOf(snapshot))
    #expect(app.engine.minor == own && Engine.carried.contains(own))
    try computerThrows(app)
    try computerThrows(plain)
    #expect(try app.engine.hash() == plain.engine.hash())
    #expect(try save.read() == app.engine.call("snapshot"))
    // the trail from here on is kept, lines up on the next resume, and stays incomplete
    let kept = try #require(save.readTrail()?.trail)
    #expect(!kept.complete && kept.start == snapshot && kept.entries.count == 1)
    #expect(Engine.majorMinor(kept.engine) == own)
    let again = try PitchSession(appVersion: "test")
    try again.restore(#require(try save.read()), save: save)
    #expect(!again.trailComplete && save.readTrail()?.trail.entries.count == 1)
  }

  /// The engine's hash is FNV-1a of the snapshot, so the save names its engine through
  /// the files beside it with no engine at all (MatchSave.engineNamed).
  @Test func theSavesHashIsTheEnginesWithoutAnEngine() throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let app = try startSolo(save, name: "Mighty Maple")
    #expect(try MatchSave.fnv(#require(try save.read())) == app.engine.hash())
    #expect(try save.engineNamed(for: #require(try save.read())) == app.engine.engineVersion)
    try computerOrResign(app)
    #expect(try MatchSave.fnv(#require(try save.read())) == app.engine.hash())
    #expect(try save.engineNamed(for: #require(try save.read())) == app.engine.engineVersion)
    #expect(save.engineNamed(for: try fixture("aim")) == nil)
  }

  private func computerOrResign(_ app: PitchSession) throws {
    app.dismissHandoff()
    try app.resign()
  }

  /// A save, its trail and a finished match, all made on `engine` (an engine this build
  /// does not carry): the save is the solo "computer" fixture, the files name its hash.
  private func keptOn(_ engine: String, finished: Bool) throws -> (MatchSave, String, URL) {
    let dir = folder()
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let snapshot = try fixture("computer")
    try save.write(snapshot)
    if finished {
      let file = JS.object([
        ("v", .int(1)), ("engine", .string(engine)), ("complete", .bool(true)),
        ("winner", .string("B")), ("throws", .int(0)), ("start", .string(try fixture("aim"))),
        ("log", .array([JS.object([("a", .raw(JSONText(#"{"type":"resign","side":"A"}"#))), ("h", .string(MatchSave.fnv(snapshot)))])])),
      ])
      try Data(file.ascii.utf8).write(to: save.finishedFile)
    } else {
      try save.beginTrail(start: snapshot, hash: MatchSave.fnv(snapshot), engine: engine, complete: true)
    }
    return (save, snapshot, dir)
  }

  /// A kept unfinished match made on an engine this build no longer carries (0.18, the
  /// engine before 1.0, or 0.9, by an earlier build) is never played on another engine:
  /// the restore refuses it, changing nothing, so the app can drop it with
  /// VersionWords.oldMatch and start afresh.
  @Test(arguments: ["1.12.0", "1.11.0", "1.10.0", "1.0.0", "0.18.0", "0.9.0", "0.8.2", "0.7.4"]) func aKeptMatchOnAnOlderEngineIsRefused(_ engine: String)
    throws
  {
    let (save, snapshot, dir) = try keptOn(engine, finished: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    #expect(save.engineNamed(for: snapshot) == engine)
    let app = try PitchSession(appVersion: "test")
    let before = try app.engine.call("view")
    #expect(throws: OldMatch(engine: Engine.majorMinor(engine)!)) { try app.restore(snapshot, save: save) }
    // nothing broken: the session is the practice it was, on the newest
    #expect(app.engine.minor == Engine.newest && app.need == nil)
    #expect(try app.engine.call("view") == before)
    #expect(app.loadedEngines == [Engine.newest])
    // the app drops it, trail and all, and a new match starts on the newest
    save.dropOld(engine: Engine.majorMinor(engine)!)
    #expect(try save.read() == nil && save.readTrail() == nil)
    var choices = app.options.withoutTogo
    choices["computer"] = "pro"
    try app.startSolo(name: "Lucky Larch", selections: choices, save: save)
    #expect(Engine.majorMinor(save.readTrail()?.trail.engine) == Engine.newest)
  }

  /// The sentence for a kept match refused as old (QA ios 4): one still in progress "can no
  /// longer be continued", one that was over (reopened on its winner card) "can no longer
  /// be replayed", read from the snapshot's text with no engine; unreadable text counts as
  /// in progress.
  @Test func aRefusedKeptMatchIsContinuedOrReplayedByItsState() throws {
    #expect(VersionWords.oldKept(try fixture("computer")) == VersionWords.oldSave)
    #expect(VersionWords.oldKept("not json") == VersionWords.oldSave)
    #expect(VersionWords.oldKept("{}") == VersionWords.oldSave)
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let app = try startSolo(save, name: "Mighty Maple")
    #expect(VersionWords.oldKept(try #require(try save.read())) == VersionWords.oldSave)
    // the lobby asks before replacing it only while it can be gone on with (PLAY AGAIN on a
    // winner card used to say "You have an unfinished match")
    #expect(try save.holdsUnfinished())
    try computerOrResign(app)
    #expect(app.need?.kind == "over")
    #expect(try save.read() != nil && !save.holdsUnfinished())
    #expect(VersionWords.oldKept(try #require(try save.read())) == VersionWords.oldMatch)
    #expect(VersionWords.oldSave.hasSuffix("can no longer be continued."))
    #expect(VersionWords.oldMatch.hasSuffix("can no longer be replayed."))
  }

  /// A match finished on an older engine and reopened on its winner card: its
  /// finished-match file names the engine, so it is refused the same way, and the file
  /// goes with the save. A finished file of the newest engine stays.
  @Test(arguments: ["1.12.0", "1.11.0", "1.10.0", "1.0.0", "0.18.0", "0.9.0"]) func aFinishedMatchOnAnOlderEngineIsRefused(_ engine: String) throws {
    let old = Engine.majorMinor(engine)!
    let (save, snapshot, dir) = try keptOn(engine, finished: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    #expect(save.engineNamed(for: snapshot) == engine)
    let app = try PitchSession(appVersion: "test")
    #expect(throws: OldMatch(engine: old)) { try app.restore(snapshot, save: save) }
    #expect(app.shareableMatch(save: save) == nil)
    save.dropOld(engine: old)
    #expect(try save.read() == nil && save.finishedMatch() == nil)

    // a finished file of a carried engine (the fixture's own, 1.13) is not an older
    // match's, and stays
    let own = try #require(PitchSession.engineOf(snapshot))
    let version = try #require(EngineCatalog.bundled.versions.first { Engine.majorMinor($0) == own })
    let (kept, keptSnapshot, keptDir) = try keptOn(version, finished: true)
    defer { try? FileManager.default.removeItem(at: keptDir) }
    try app.restore(keptSnapshot, save: kept)
    #expect(app.engine.minor == own)
    kept.dropOld(engine: old)
    #expect(kept.finishedMatch() != nil)
  }

  /// A shared match's kept replay names its engine: one this build does not carry is
  /// refused, the carried one's (any patch) is shown on it, one naming none is shown on the
  /// engine its snapshot names, and a snapshot that names no engine was made by 1.4 or
  /// older: an old match too.
  @Test func aSharedReplayOnAnOlderEngineIsRefused() throws {
    let snapshot = try fixture("computer")
    let app = try PitchSession(appVersion: "test")
    #expect(throws: OldMatch(engine: "0.9")) { try app.restore(snapshot, save: nil, engine: "0.9.0") }
    #expect(throws: OldMatch(engine: "1.0")) { try app.restoreFromOutside(snapshot, replay: nil, engine: "1.0.0") }
    #expect(throws: OldMatch(engine: "1.12")) { try app.restore(snapshot, save: nil, engine: "1.12.0") }
    #expect(throws: OldMatch(engine: "1.11")) { try app.restore(snapshot, save: nil, engine: "1.11.0") }
    #expect(throws: OldMatch(engine: "1.10")) { try app.restore(snapshot, save: nil, engine: "1.10.0") }
    #expect(throws: OldMatch(engine: "1.9")) { try app.restore(snapshot, save: nil, engine: "1.9.1") }
    #expect(throws: OldMatch(engine: "1.4")) { try app.restore(snapshot, save: nil, engine: "1.4.0") }
    #expect(app.need == nil)
    // the fixture is a 1.13 match, carried as the previous release's engine
    let own = try #require(PitchSession.engineOf(snapshot))
    try app.restore(snapshot, save: nil, engine: own + ".0")
    #expect(app.engine.minor == own && app.need != nil)
    try app.restore(snapshot, save: nil, engine: nil)
    #expect(app.engine.minor == own)
    // a snapshot that names no engine (every one before 1.5)
    var untagged = try JSONSerialization.jsonObject(with: Data(snapshot.utf8)) as! [String: Any]
    untagged["engine"] = nil
    let old = String(decoding: try JSONSerialization.data(withJSONObject: untagged), as: UTF8.self)
    #expect(PitchSession.engineOf(old) == "1.4")
    let fresh = try PitchSession(appVersion: "test")
    #expect(throws: OldMatch(engine: "1.4")) { try fresh.restore(old, save: nil) }
    #expect(throws: OldMatch(engine: "1.4")) { try fresh.restoreFromOutside(old, replay: nil, engine: nil) }
  }

  private func startSolo(_ save: MatchSave, name: String) throws -> PitchSession {
    let app = try PitchSession(appVersion: "test")
    var choices = app.options.withoutTogo
    choices["computer"] = "pro"
    try app.startSolo(name: name, selections: choices, save: save)
    return app
  }

  // A finished match's `g` for POST /api/game (API.md "game"): the last snapshot as
  // `final`, the engine's own text, so the api pays at once; none when it does not line up
  // with the last action, when the file is from before, or when it would not fit the
  // api's limit, and the upload goes all the same.
  @Test func finishedMatchSendsItsLastSnapshotAsFinal() throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let app = try startSolo(save, name: "Mighty Maple")
    app.dismissHandoff()
    try app.resign()
    let match = try #require(save.finishedMatch())
    let snapshot = try app.engine.call("snapshot")
    #expect(match.final == snapshot)
    #expect(MatchSave.fnv(snapshot) == match.finalHash)
    let g = try JSONNode.parse(match.game(client: "ios").ascii)
    #expect(g["final"]?.string == snapshot)
    #expect(g["mode"]?.string == "solo" && g["client"]?.string == "ios")
    #expect(g["start"]?.string == match.start && g["engine"]?.string == match.engine)
    #expect(g["actions"]?.items.count == match.entries.count)
    #expect(g["hashes"]?.items.count == match.entries.count)
    // the engine takes it back as the match over
    let check = try Engine(appVersion: "test")
    _ = try check.call("restore", json: snapshot)
    #expect(try JSONNode.parse(check.call("need"))["kind"]?.string == "over")

    // a file from before, with no `final`: the same message without it
    let text = try String(contentsOf: save.finishedFile, encoding: .utf8)
    let stripped = JS.object(
      try JSONNode.parse(text).members.filter { $0.key != "final" }.map { ($0.key, JS.raw($0.value.raw)) })
    let before = try #require(FinishedSoloMatch(json: stripped.ascii))
    #expect(before.final == nil)
    #expect(try JSONNode.parse(before.game(client: "ios").ascii)["final"] == nil)
    // a snapshot that is not the one after the last action is not kept
    let other = text.replacingOccurrences(of: #""final":"#, with: #""final":"x"#)
    #expect(FinishedSoloMatch(json: other)?.final == nil)
  }

  // A match too long to send its last snapshot within the api's limit sends without it.
  @Test func anOversizedMatchLeavesOutFinal() throws {
    let start = String(repeating: "s", count: 200)
    let action = JSONText(#"{"type":"throw","pad":""# + String(repeating: "p", count: 1000) + #""}"#)
    let entries = (0..<250).map { TrailEntry(action: action, hash: String(format: "%08x", $0)) }
    let final = "{\"save\":1}"
    var trail = SoloTrail(engine: "3.2.0", complete: true, start: start, startHash: "0", entries: entries)
    trail.entries[trail.entries.count - 1] = TrailEntry(action: action, hash: MatchSave.fnv(final))
    let fits = FinishedSoloMatch(trail: trail, winner: "A", final: final)
    #expect(fits.final == final)
    #expect(try JSONNode.parse(fits.game(client: "ios").ascii)["final"]?.string == final)
    // the same match, its last snapshot past what the api takes
    let big = String(repeating: "f", count: FinishedSoloMatch.gameBytes)
    trail.entries[trail.entries.count - 1] = TrailEntry(action: action, hash: MatchSave.fnv(big))
    let over = FinishedSoloMatch(trail: trail, winner: "A", final: big)
    #expect(over.final == big)
    let g = try JSONNode.parse(over.game(client: "ios").ascii)
    #expect(g["final"] == nil && g["actions"]?.items.count == 250)
  }

  // The finished match outlives Home, a relaunch and a new match in progress; it is
  // replaced only when that one ends.
  @Test func finishedMatchSurvivesUntilTheNextOneEnds() throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    #expect(save.finishedMatch() == nil)
    let first = try startSolo(save, name: "Mighty Maple")
    first.dismissHandoff()
    try first.resign()
    let one = try #require(save.finishedMatch())
    #expect(one.complete && one.winner == "B" && one.throwCount == 0 && one.entries.count == 1)
    #expect(one.name == "Mighty Maple")
    // the resignation replays too
    let replay = try Engine(appVersion: "test")
    _ = try replay.call("replayLoad", json: one.replay.text)
    _ = try replay.call("replayStep")
    #expect(try JSONNode.parse(replay.call("need"))["kind"]?.string == "over")
    #expect(try replay.hash() == first.engine.hash())

    // the app closed on the winner card and opened twice: the save is the finished one
    for _ in 0..<2 {
      let reopened = try PitchSession(appVersion: "test")
      try reopened.restore(#require(try save.read()), save: save)
      #expect(reopened.need?.kind == "over")
      #expect(!FileManager.default.fileExists(atPath: save.trailFile.path()))
    }
    #expect(save.finishedMatch()?.start == one.start && save.finishedMatch()?.complete == true)
    try save.clear()  // Home after the win
    let relaunched = MatchSave(file: save.file)
    #expect(relaunched.finishedMatch()?.start == one.start)

    let second = try startSolo(relaunched, name: "Lucky Larch")
    #expect(relaunched.finishedMatch()?.start == one.start)
    second.dismissHandoff()
    try second.resign()
    let two = try #require(relaunched.finishedMatch())
    #expect(two.start != one.start && two.name == "Lucky Larch")
  }

  // Killed after the last save and before the finished match was written: the next
  // launch finds the trail lined up with a finished save and keeps it then.
  @Test func finishedOnTheNextLaunchAfterAKill() throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let app = try startSolo(save, name: "Mighty Maple")
    let head = try Data(contentsOf: save.trailFile)
    app.dismissHandoff()
    try app.resign()
    let done = try #require(save.finishedMatch())
    try FileManager.default.removeItem(at: save.finishedFile)
    let line = JS.object([("a", .raw(done.entries[0].action)), ("h", .string(done.entries[0].hash))])
    try (head + Data((line.ascii + "\n").utf8)).write(to: save.trailFile)
    let reopened = try PitchSession(appVersion: "test")
    try reopened.restore(#require(try save.read()), save: save)
    let kept = try #require(save.finishedMatch())
    #expect(kept.complete && kept.start == done.start && kept.winner == "B")
    #expect(!FileManager.default.fileExists(atPath: save.trailFile.path()))
  }

  // Practice and online play keep nothing on disk.
  @Test func practiceAndOnlineWriteNothing() throws {
    let dir = folder()
    defer { try? FileManager.default.removeItem(at: dir) }
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let app = try PitchSession(appVersion: "test")
    try app.practice()
    try app.committed(JSONText(#"{"type":"surface","surface":"sand"}"#))
    #expect(!FileManager.default.fileExists(atPath: dir.path()))
    // an online board: every action goes to the room
    let board = try PitchSession(appVersion: "test")
    var sent: [JSONText] = []
    try board.restore(fixture("aim"), save: nil)
    board.onlineAction = { sent.append($0) }
    board.save = save
    try board.committed(JSONText(#"{"type":"resign","side":"A"}"#))
    #expect(sent.count == 1)
    #expect(!FileManager.default.fileExists(atPath: dir.path()))
  }
}
