import Foundation
import KubbEngine
import KubbPitch
import KubbRenderer
import Testing

@MainActor struct SocialContractTests {
  @Test func sameExamplesAsWeb() throws {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/social-contract", withExtension: "json"))
    let f = try JSONNode.parse(String(contentsOf: url, encoding: .utf8))
    let engine = try Engine(appVersion: "test")
    let seats = f["seats"]!
    for member in ["a", "b", "observer"] {
      let args = JS.object([("ctx", .raw(seats["ctx"]!.raw)), ("need", .raw(seats["need"]!.raw)), ("me", .string(member))])
      let answer = try JSONNode.parse(engine.call("pitch.mayAct", json: args.ascii))
      #expect(answer["value"]?.bool == seats["allowed"]?[member]?.bool)
    }
    let mixed = try JSONNode.parse(engine.call("pitch.engineFor", json: f["mixed"]!.raw.text))
    #expect(mixed["value"]?["engine"]?.string == f["engine"]?.string)
    for row in f["redact"]!.items {
      #expect(ErrorScrub.message(row.items[0].string!) == row.items[1].string!)
    }
    var rows: [PitchRow] = []
    for page in f["pages"]!.items {
      rows = PitchListPage(pitches: page.items.compactMap { PitchRow.read($0) }).appending(to: rows)
    }
    #expect(rows.map { $0.action.rawValue } == f["actions"]!.items.compactMap(\.string))
    let now = Date(timeIntervalSince1970: Double(rows[0].last!) / 1000)
    #expect(rows[0].lineText(sceneName: { $0 }, now: now).contains("4 days ago"))
    let claim = f["claim"]!
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = GuestBackyardGames(defaults: defaults)
    let key = "\(claim["code"]!.string!)#\(claim["n"]!.int!)"
    for (i, owner) in claim["owners"]!.items.enumerated() {
      let reserved = store.reservePitchClaims([key], for: owner.string!, now: now)
      #expect(!reserved.isEmpty == claim["sends"]!.items[i].bool!)
    }
  }
}
