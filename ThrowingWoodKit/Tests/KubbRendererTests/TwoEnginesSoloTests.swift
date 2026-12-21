import Foundation
import KubbPitch
import Testing

@_spi(Testing) import KubbEngine
@testable import KubbRenderer

// ci-reads: PitchSession
/// The two-engine rule off a pitch (docs/ENGINES.md): a kept unfinished match against the
/// computer made on the previous release's engine is carried on on it (Jamie agreed: carry
/// it on with its own engine), and every new solo match and practice starts on the newest.
/// The older engine is made at test time, the newest's Lua one minor below.
@Suite(.serialized) @MainActor struct TwoEnginesSoloTests {
  static let folder = FileManager.default.temporaryDirectory.appending(path: "two-engines-solo-\(UUID().uuidString)")
  static let catalog = try! EngineCatalog.withOlderCopy(in: folder)
  static var old: String { catalog.carried[1] }
  private static let setup =
    #"{"mode":"match","seed":1001,"first":"B","cpu":"B","raising":"hand","surface":"grass","opening":"2-4-6","wind":"off","set":"classic","teams":{"A":{"name":"Mighty Maple","players":[{"name":"Mighty Maple","level":"club"}]},"B":{"name":"Computer","players":[{"name":"Computer","level":"club"}]}},"start":{"year":2026,"month":11,"day":17,"hour":12,"min":0}}"#

  func keptOnTheOlderEngine() throws -> (MatchSave, URL) {
    let dir = URL.temporaryDirectory.appending(path: "two-engines-save-" + UUID().uuidString)
    let save = MatchSave(file: dir.appending(path: "solo-match.json"))
    let app = try PitchSession(appVersion: "test", catalog: Self.catalog)
    try app.useEngine(minor: Self.old)
    try app.openMatch("new", json: Self.setup, save: save)
    try app.checkpoint()
    #expect(app.engine.minor == Self.old && app.need?.kind != "over")
    return (save, dir)
  }

  @Test func aKeptMatchOnThePreviousReleasesEngineCarriesOnOnIt() throws {
    let (save, dir) = try keptOnTheOlderEngine()
    defer { try? FileManager.default.removeItem(at: dir) }
    #expect(Engine.majorMinor(save.readTrail()?.trail.engine) == Self.old)
    let app = try PitchSession(appVersion: "test", catalog: Self.catalog)
    try app.resumeOrStartSolo(name: "Mighty Maple", selections: [:], save: save)
    #expect(app.engine.minor == Self.old && app.need != nil && app.need?.kind != "over")
    #expect(app.loadedEngines == [Engine.newest, Self.old])
    // the next match and practice start on the newest
    try app.startSolo(name: "Mighty Maple", selections: [:], save: nil)
    #expect(app.engine.minor == Engine.newest)
    try app.useEngine(minor: Self.old)
    try app.practice()
    #expect(app.engine.minor == Engine.newest)
  }

  /// A build that carries the newest alone says it is an old match, changing nothing.
  /// (The bundle itself carries 3.2 since app 3.3, so the build is the newest's folder alone.)
  @Test func aBuildWithoutThatEngineRefusesIt() throws {
    let (save, dir) = try keptOnTheOlderEngine()
    defer { try? FileManager.default.removeItem(at: dir) }
    let newestAlone = EngineCatalog(newest: Self.catalog.newestDirectory, older: [:])
    let app = try PitchSession(appVersion: "test", catalog: newestAlone)
    #expect(throws: OldMatch(engine: Self.old)) { try app.restore(#require(try save.read()), save: save) }
    #expect(app.engine.minor == Engine.newest && app.need == nil)
  }
}
