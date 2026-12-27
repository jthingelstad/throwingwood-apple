import CryptoKit
import Foundation
import Testing

@testable import KubbEngine

@Suite struct EngineTests {
  @Test func pairedSnapshotWhenAdvertisedAndOnOlderEngines() throws {
    let engine = try Engine(appVersion: testAppVersion)
    _ = try engine.call("new", json: #"{"mode":"match","seed":4001}"#)
    let head = try engine.snapshotWithHash()
    let expected = try engine.call("snapshot")
    let hash = try engine.hash()
    #expect(head.snap.utf8.elementsEqual(expected.utf8))
    #expect(head.hash == hash)

    let next = try Engine(appVersion: testAppVersion)
    try next.run("""
      function kubbCall(method)
        if method == "engineVersion" then return '{"features":["snapshotWithHash"]}' end
        assert(method == "snapshotWithHash")
        return tw.web.json.encode {snap = '{"value":1.0}', hash = "abcdef12"}
      end
      """, name: "paired-reply")
    let pair = try next.snapshotWithHash()
    #expect(pair.snap == #"{"value":1.0}"#)
    #expect(pair.hash == "abcdef12")
  }

  /// The vendored Lua is what engine.json says, byte for byte
  /// (scripts/vendor-engine.sh check does the same from the shell).
  @Test func vendoredFilesMatchTheManifest() throws {
    let dir = try Engine.bundled()
    let engine = try Engine(appVersion: testAppVersion)
    #expect(engine.manifest.name == "kubb-engine")
    #expect(engine.manifest.files.count > 40)
    for (name, sha) in engine.manifest.files {
      let data = try Data(contentsOf: dir.appending(path: name))
      let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
      #expect(digest == sha, "\(name)")
    }
  }

  /// The host's calls at start: the version matches engine.json, the tune is
  /// loaded (so `new` runs) and the label is in the game file.
  @Test func theEngineStartsAsAHost() throws {
    let engine = try Engine(appVersion: "1.2")
    #expect(engine.engineVersion == engine.manifest.version)
    #expect(engine.engineVersion.split(separator: ".").count == 3)
    _ = try engine.call("new", json: #"{"mode":"match","seed":7,"cpu":"both","maxTurns":1}"#)
    var need = try engine.call("need")
    for _ in 0..<100_000 where !need.contains(#""kind":"over""#) {
      _ = try engine.call("frame", json: #"{"dt":0.016666666666666666}"#)
      need = try engine.call("need")
    }
    #expect(need.contains("Throwing Wood ios 1.2"))
  }

  // outside the test: Swift 6.4 calls the `try` that decodes a type of the function's own unneeded
  private struct Sheet: Decodable { let text: String }

  /// A score sheet written here says it was played at throwingwood.com, and
  /// the Location line changes no hash: an engine set back to the default
  /// ("Playdate") plays the same match to the same hashes.
  @Test func theSheetSaysThrowingwoodCom() throws {
    let options = #"{"mode":"match","seed":42,"cpu":"both","maxTurns":2}"#
    let app = try Engine(appVersion: testAppVersion)
    let plain = try Engine(appVersion: testAppVersion)
    _ = try plain.call("setClient", json: #"{"label":"ios test"}"#)
    _ = try app.call("new", json: options)
    _ = try plain.call("new", json: options)
    for _ in 0..<600 {
      _ = try app.call("frame", json: #"{"dt":0.05}"#)
      _ = try plain.call("frame", json: #"{"dt":0.05}"#)
      try #require(try app.hash() == plain.hash())
    }
    func text(_ e: Engine) throws -> String {
      try JSONDecoder().decode(Sheet.self, from: Data(e.call("sheet").utf8)).text
    }
    #expect(try text(app).contains(#"[Location "throwingwood.com"]"#))
    #expect(try text(plain).contains(#"[Location "Playdate"]"#))
  }

  @Test func aMatchStartsAndHashesTheSameEveryTime() throws {
    let options = #"{"mode":"match","seed":42,"cpu":"both","maxTurns":4}"#
    let a = try Engine(appVersion: testAppVersion)
    let b = try Engine(appVersion: testAppVersion)
    _ = try a.call("new", json: options)
    _ = try b.call("new", json: options)
    let hash = try a.hash()
    #expect(hash.count == 8)
    #expect(try b.hash() == hash)
    // A snapshot restored elsewhere is the same match.
    let c = try Engine(appVersion: testAppVersion)
    _ = try c.call("restore", json: a.call("snapshot"))
    #expect(try c.hash() == hash)
  }

  @Test func refusalsAreErrors() throws {
    let engine = try Engine(appVersion: testAppVersion)
    #expect {
      try engine.call("snapshot")
    } throws: { error in
      guard case EngineError.call(let method, let message) = error else { return false }
      return method == "snapshot" && message.contains("no session")
    }
    #expect(throws: EngineError.self) { try engine.call("noSuchMethod") }
  }

  /// The physics runs in C for the engine the C was made from, and only for it.
  @Test func onlyTheEngineTheCWasMadeFromRunsIt() throws {
    let manifest = try Engine.manifest(in: Engine.bundled())
    #expect(manifest.hasPhysics)
    var other = manifest
    other.native?["native/phys_gen.h"] = "another"
    #expect(!other.hasPhysics)
    #expect(!EngineManifest(name: manifest.name, version: "4.1.7", files: [:], native: manifest.native).hasPhysics)
    let engine = try Engine(appVersion: testAppVersion)
    try engine.run("function nativePhysics() return tostring(tw.world.native == true) end", name: "=native")
    #expect(try engine.callGlobal("nativePhysics", "") == "true")
  }

  @Test func aBrokenModuleFailsToLoad() throws {
    let manifest = EngineManifest(name: "kubb-engine", version: "0.0.0", files: [:])
    #expect(throws: EngineError.self) {
      try Engine(sources: ["session/api": "this is not lua"], manifest: manifest, appVersion: testAppVersion)
    }
  }
}

/// The Tournament's neighbours (engine 0.15.1) run in a Lua state of their own, with the
/// host's clock (which every state has since engine 1.7.0's sliced throws) and none of the
/// session's host calls.
@Suite struct NeighboursEngineTests {
  /// The neighbours' state has the clock (`budgetMs` works) and no tune: a match will not
  /// start on it, and the player's engine is untouched by it.
  @Test func theNeighboursHaveAStateAndAClockOfTheirOwn() throws {
    let field = try Engine.neighbours()
    #expect(field.role == .neighbours)
    #expect(field.engineVersion == field.manifest.version)
    let open = try field.call("neighbours.open", json: #"{"seed":5,"scene":"tournament"}"#)
    #expect(open.contains(#""count":8"#))
    // a clock budget is refused without __kubbClock, so this answer proves the clock is there
    let advance = try field.call("neighbours.advance", json: #"{"now":0.5,"budgetMs":2}"#)
    #expect(advance.contains(#""ms":"#))
    // the clock is monotonic milliseconds
    try field.run("__clockA = __kubbClock()", name: "=probe")
    try field.run("for i = 1, 200000 do end __clockB = __kubbClock()", name: "=probe")
    try field.run("assert(__clockB >= __clockA and __clockB - __clockA < 5000)", name: "=probe")
    // no tune on this state: a match cannot start on it
    #expect(throws: (any Error).self) {
      _ = try field.call("new", json: #"{"mode":"match","seed":7,"cpu":"both"}"#)
    }
    // the player's engine has the clock too (engine 1.7.0: a sliced throw's budget) and no
    // neighbours of its own
    let player = try Engine(appVersion: testAppVersion)
    #expect(player.role == .session)
    try player.run("assert(type(__kubbClock) == 'function')", name: "=probe")
    _ = try player.call("neighbours.open", json: "{}")
    _ = try field.call("neighbours.close", json: "{}")
  }
}
