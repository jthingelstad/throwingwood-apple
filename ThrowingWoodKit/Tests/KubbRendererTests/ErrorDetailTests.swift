import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

// Version 2 of the apps' error reports (the web's backend/api/API.md "Version 2"): the
// match with every name a placeholder still replays to the error, the crumbs are tokens
// from code alone, MetricKit's frames are offsets, and a report fits the api's limits. The
// web's tests/net/error-detail.test.mjs is the reference.
@Suite(.serialized) @MainActor struct ErrorDetailTests {
  static let names = ["Mighty Moose", "Gerda Fjord", "Ole Ask", "Oak Owls", "Bot Bjorn"]
  static let ids = ["gerda_fjord", "ole_ask", "bot_bjorn", "m_7f3a9c"]

  /// A match between two computers with typed-looking names and a member id, played some
  /// actions in: its start, its actions and the snapshot after them, as `ReportTrail` keeps.
  static let teams = #"""
    {"A":{"name":"Mighty Moose","players":[{"name":"Gerda Fjord","key":"m_7f3a9c"},{"name":"Ole Ask"}]},
     "B":{"name":"Oak Owls","players":[{"name":"Bot Bjorn"}]}}
    """#

  func matchTrail(steps: Int = 3, teams: String = ErrorDetailTests.teams) throws -> (
    engine: Engine, start: String, actions: [JSONText], now: String
  ) {
    let engine = try Engine(appVersion: "test")
    _ = try engine.call(
      "new",
      json: #"""
        {"mode":"match","first":"A","seed":11,"cpu":"both","maxTurns":3,"start":{"year":2026,"month":11,"day":16,"hour":9,"min":5},
         "teams":\#(teams)}
        """#)
    let start = try engine.call("snapshot")
    var actions: [JSONText] = []
    for _ in 0..<steps {
      let n = try JSONNode.parse(engine.call("need"))
      guard n["kind"]?.string != "over" else { break }
      if n["kind"]?.string == "throw" {
        let out = try JSONNode.parse(engine.call("cpuPlay", json: #"{"recordings":false}"#))
        actions += (out["steps"]?.items ?? []).compactMap { $0["a"]?.raw }
      } else if n["kind"]?.string == "raise" {
        let a = #"{"type":"raise"}"#
        _ = try engine.call("apply", json: a)
        actions.append(JSONText(a))
      } else {
        break
      }
    }
    return (engine, start, actions, try engine.call("snapshot"))
  }

  func noNames(_ text: String) {
    let lower = text.lowercased()
    for n in Self.names + Self.ids { #expect(!lower.contains(n.lowercased()), "\(n) is still in it") }
  }

  @Test func theMatchWithPlaceholdersReplaysToTheError() throws {
    let (engine, start, actions, now) = try matchTrail()
    let needNow = (try? engine.call("need")) ?? ""
    try #require(actions.count >= 2, "\(actions.count) actions; need \(needNow.prefix(300))")
    let game = try #require(ErrorGame.match(start: start, actions: actions, now: now, engine: engine.engineVersion))
    let text = game.ascii
    noNames(text)
    let g = try JSONNode.parse(text)
    #expect(g["kind"]?.string == "match" && g["engine"]?.string == engine.engineVersion)
    #expect(g["cut"] == nil)
    #expect(g["actions"]?.items.count == actions.count)
    let placed = try JSONNode.parse(try #require(g["now"]?.string))
    #expect(placed["opts"]?["teams"]?["A"]?["name"]?.string == "Team A")
    #expect(placed["opts"]?["teams"]?["A"]?["players"]?.items[0]["key"]?.string == "member1")
    let players = placed["save"]?["game"]?["teams"]?["A"]?["players"]?.items ?? []
    #expect(players.map { [$0["name"]?.string ?? "", $0["id"]?.string ?? ""] } == [["Player A1", "paa"], ["Player A2", "pab"]])
    // played again from its placeholder start on a fresh engine, it reaches the placeholder
    // snapshot taken at the error, hash for hash
    let replay = try Engine(appVersion: "test")
    _ = try replay.call("restore", json: try #require(g["start"]?.string))
    for a in g["actions"]?.items ?? [] {
      let r = try JSONNode.parse(replay.call("apply", json: a.raw.text))
      #expect(r["ok"]?.bool != false, "refused \(a.raw.text): \(r["why"]?.string ?? "")")
    }
    let reached = try replay.hash()
    _ = try replay.call("restore", json: try #require(g["now"]?.string))
    #expect(reached == (try replay.hash()))
    // and it is not the original's: the names are in the hash
    #expect(reached != (try engine.hash()))
  }

  @Test func aNameInsideOtherTextIsSwappedAsAWordAndALeakIsCut() throws {
    let sw = [("Oak Owls", "Team B"), ("Mighty Moose", "Team A"), ("gerda_fjord", "paa")]
    let out = ErrorGame.swapTokens(
      #"{"text":"Oak Owls resigned: Mighty Moose wins","id":"gerda_fjord","n":3.0,"x":"Oak Owlsome"}"#, sw)
    #expect(out == #"{"text":"Team B resigned: Team A wins","id":"paa","n":3.0,"x":"Oak Owlsome"}"#)
    #expect(!ErrorGame.leaks(out, sw))
    // a name the swap cannot see (escaped otherwise) is found by the parse and the part cut
    #expect(ErrorGame.leaks(#"{"t":"MIGHTY MOOSE"}"#, sw))
    let swapped = ErrorGame.swapTokens(#"{"note":"Mighty Moose"}"#, [("Mighty Moose", "Team A")])
    #expect(swapped == #"{"note":"Team A"}"#)
  }

  /// Codex on #339: a typed one-word name whose id is also the engine's own word.
  @Test func aNameThatIsAlsoTheEnginesWordIsSwappedOnlyWhereAPlayerStands() throws {
    let sw = [("Turn", "Player A1"), ("turn", "paa")]
    let text =
      #"{"save":{"game":{"turn":2,"phase":"turn","inkast":{"turn":1},"teams":{"A":{"players":[{"id":"turn","name":"Turn"}]}}},"order":{"ids":["turn"]},"text":"Turn throws"}}"#
    let out = ErrorGame.swapTokens(text, sw)
    #expect(
      out
        == #"{"save":{"game":{"turn":2,"phase":"turn","inkast":{"paa":1},"teams":{"A":{"players":[{"id":"paa","name":"Player A1"}]}}},"order":{"ids":["paa"]},"text":"Player A1 throws"}}"#
    )
    // the engine's own "turn" is still there, so the leak check cuts the part: never broken
    #expect(ErrorGame.leaks(out, sw))
    // a real match with that player: whatever is sent restores on the engine
    let (engine, start, actions, now) = try matchTrail(
      teams: #"{"A":{"name":"Mighty Moose","players":[{"name":"Turn"}]},"B":{"name":"Oak Owls","players":[{"name":"Bot Bjorn"}]}}"#)
    let g = ErrorGame.match(start: start, actions: actions, now: now, engine: engine.engineVersion)
    let node = try g.map { try JSONNode.parse($0.ascii) }
    for part in [node?["now"]?.string, node?["start"]?.string].compactMap({ $0 }) {
      let fresh = try Engine(appVersion: "test")
      #expect(throws: Never.self) { _ = try fresh.call("restore", json: part) }
    }
  }

  @Test func aSnapshotThatStillHoldsANameIsCutAndNothingIsSentWithoutOne() {
    // the name sits in a field the swaps do not come from, in another case
    let now = #"{"opts":{"teams":{"A":{"name":"Oak Owls"}}},"save":{"log":["OAK OWLS threw"]}}"#
    #expect(ErrorGame.match(start: nil, actions: [], now: now, engine: "3.2.0") == nil)
    let start = #"{"opts":{"teams":{"A":{"name":"Oak Owls"}}}}"#
    let g = ErrorGame.match(start: start, actions: [JSONText(#"{"type":"raise"}"#)], now: now, engine: "3.2.0")
    let text = g?.ascii ?? ""
    #expect(text.contains(#""cut":["now-names"]"#) && !text.lowercased().contains("oak owls"))
  }

  @Test func crumbsAreTokensFromCodeTheLastThirtyOldestFirst() {
    final class Clock: @unchecked Sendable { var t = Date(timeIntervalSince1970: 1_800_000_000) }
    let clock = Clock()
    let c = ErrorCrumbs(now: { clock.t })
    c.add("screen", "/home")
    c.add("tap", "Gerda Fjord")  // not a token: a space
    c.add("tap", "k7mpq2rs")  // shaped like a pitch code
    c.add("weird", "x")  // not a kind
    c.add("net", "open")
    c.played(#"{"type":"throw","seq":3}"#)
    clock.t += 2
    let read = c.read()
    #expect(read.map(\.ascii) == [
      #"{"t":-2000,"k":"screen","n":"/home"}"#, #"{"t":-2000,"k":"net","n":"open"}"#,
      #"{"t":-2000,"k":"play","n":"throw"}"#,
    ])
    #expect(c.conn == "open" && c.screen == "/home")
    for i in 0..<40 { c.add("count", "n\(i)") }
    let last = c.read()
    #expect(last.count == ErrorCrumbs.max)
    #expect(last.last?.ascii.contains(#""n":"n39""#) == true && last.first?.ascii.contains(#""n":"n10""#) == true)
  }

  @Test func aMetricKitStackIsBinaryOffsetsNeverAddresses() throws {
    let tree = #"""
      {"callStackPerThread":true,"callStacks":[
        {"threadAttributed":false,"callStackRootFrames":[{"binaryName":"libsystem_kernel.dylib","offsetIntoBinaryTextSegment":4,"address":7000}]},
        {"threadAttributed":true,"callStackRootFrames":[
          {"binaryUUID":"0A1B2C3D-0000-4000-8000-123456789ABC","binaryName":"ThrowingWood","offsetIntoBinaryTextSegment":1715004,"address":4296682556,
           "subFrames":[{"binaryName":"KubbRenderer","offsetIntoBinaryTextSegment":4096,"address":4300000000,
             "subFrames":[{"binaryName":"libswiftCore.dylib","offsetIntoBinaryTextSegment":255}]}]}]}]}
      """#
    let frames = CrashReports.frames(callStackTree: Data(tree.utf8))
    #expect(frames == ["ThrowingWood +0x1a2b3c", "KubbRenderer +0x1000", "libswiftCore.dylib +0xff"])
    // through the reporter's scrub they stay as they are
    let r = try #require(
      ErrorReport(message: "Crash: EXC_BAD_ACCESS SIGSEGV", stack: frames, version: "3.2.0", build: "877", engine: nil, client: .ios, mode: .other))
    #expect(r.stack == frames)
    #expect(CrashReports.frames(callStackTree: Data("{}".utf8)).isEmpty)
  }

  @Test func aReportCarriesVersionTwoAndFitsTheLimits() async throws {
    let sent = ErrorReportsTests.Sent()
    let r = ErrorReporter(
      allowed: true, url: URL(string: "http://127.0.0.1:9/api/report")!, version: "3.2.0", build: "877", client: .ios,
      store: ErrorReportsTests().freshStore(), send: { sent.add($0) }, now: { Date(timeIntervalSince1970: 1_800_000_000) })
    let (engine, start, actions, now) = try matchTrail()
    r.detail = {
      ErrorDetail(
        context: [("phase", .string("aim")), ("need", .string("throw")), ("side", .string("A")), ("turn", .int(1))],
        game: ErrorGame.match(start: start, actions: actions, now: now, engine: engine.engineVersion))
    }
    #expect(r.report(ErrorReportsTests.Boom(), engine: "3.2.0", mode: .solo, fileID: "M/F.swift", line: 9))
    await ErrorReportsTests().settle(sent, 1)
    let body = try #require(sent.requests.first?.httpBody)
    let text = String(decoding: body, as: UTF8.self)
    #expect(body.count <= ErrorReport.bodyMax)
    noNames(text)
    let rr = try #require(try JSONNode.parse(text)["r"])
    #expect(rr["v"]?.int == 2)
    let context = try #require(rr["context"])
    #expect(context["phase"]?.string == "aim" && context["side"]?.string == "A" && context["conn"] != nil)
    #expect(context["osVersion"]?.string?.wholeMatch(of: /\d{1,3}(\.\d{1,3}){0,2}/) != nil)
    #expect(context["since"]?.int != nil)
    #expect(rr["game"]?["kind"]?.string == "match")
    // the api's keys and nothing else
    let keys = Set(rr.members.map(\.key))
    #expect(keys.isSubset(of: ["kind", "source", "message", "stack", "version", "build", "engine", "client", "mode", "os", "v", "context", "crumbs", "game"]))

    // over the limit the game goes first, then the crumbs, then the stack
    var big = try #require(
      ErrorReport(message: "x", stack: (1...60).map { "M/F.swift:\($0)" }, version: "3.2.0", build: "1", engine: nil, client: .ios, mode: nil))
    big.context = .object([("since", .int(1))])
    big.crumbs = .array([.object([("t", .int(0)), ("k", .string("tap")), ("n", .string("go"))])])
    big.game = .object([("kind", .string("match")), ("now", .string(String(repeating: "a", count: ErrorReport.bodyMax)))])
    let fitted = try JSONNode.parse(big.fittedBody)["r"]
    #expect(fitted?["game"] == nil && fitted?["crumbs"] != nil && fitted?["stack"] != nil)
  }

  @Test func theLimitsAreTheApis() {
    #expect(ErrorReport.stackLines == 60 && ErrorReport.stackMax == 8000 && ErrorReport.bodyMax == 200 * 1024)
    #expect(ErrorGame.maxBytes == 180 * 1024)
  }

  @Test func aReportNamesTheMatchsTagsOnlyInTheirOneForm() {
    let both = ErrorContext.matchTags(pitch: "#K7QM3RXT", game: "#2B9CDXYZ")
    #expect(both.map(\.0) == ["pitchTag", "gameTag"])
    #expect(both.map { $0.1.ascii } == ["\"#K7QM3RXT\"", "\"#2B9CDXYZ\""])
    // not the form, lower case, a letter outside the alphabet, nothing: left out
    #expect(ErrorContext.matchTags(pitch: "K7QM3RXT", game: "#2b9cdxyz").isEmpty)
    #expect(ErrorContext.matchTags(pitch: "#K7QM3RXI", game: nil).isEmpty)
    #expect(ErrorContext.matchTags(pitch: nil, game: nil).isEmpty)
  }
}
