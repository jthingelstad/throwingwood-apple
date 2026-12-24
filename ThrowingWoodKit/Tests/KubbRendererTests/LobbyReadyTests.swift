import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

// READY and Sides in the lobby as the web has them (its src/net/pitch.js setReady and
// setSides, src/ui/lobby.js; PROTOCOL.md "me"), on the in-process pitch server.

@MainActor private final class ReadyID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

@MainActor private func soon(_ test: () -> Bool) async throws {
  for _ in 0..<3000 {
    if test() { return }
    try await Task.sleep(for: .milliseconds(2))
  }
  throw PitchError("test-timeout")
}

private func quick() -> PitchClient.Timing {
  var t = PitchClient.Timing()
  t.firstRetry = .milliseconds(2)
  t.retry = .milliseconds(2)
  t.retryMax = .milliseconds(5)
  t.answer = .seconds(600)
  t.ping = .seconds(600)
  return t
}

@MainActor private func phone(_ fake: FakePitch, _ id: String, _ name: String, create: Bool) throws -> OnlinePitch {
  try OnlinePitch(
    url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)), create: create,
    name: name, appVersion: "0.0-test", store: ReadyID(id), timing: quick(),
    defaults: UserDefaults(suiteName: "ready-\(UUID().uuidString)")!, factory: fake.factory)
}

@Suite @MainActor struct LobbyReadyTests {
  /// The host on Team A and a guest on Team B, both in the lobby.
  private func two(_ fake: FakePitch) async throws -> (host: OnlinePitch, guest: OnlinePitch) {
    let host = try phone(fake, "Host_Member", "Brave Birch", create: true)
    host.connect()
    try await soon { host.stage == .lobby && host.isHost }
    try await host.team("A")
    let guest = try phone(fake, "Guest_Member", "Lucky Larch", create: false)
    guest.connect()
    try await soon { guest.stage == .lobby && host.members.count == 2 }
    try await guest.team("B")
    try await soon { host.players("B").count == 1 && guest.members.first(where: \.you)?.side == "B" }
    return (host, guest)
  }
  /// The document's own `sides`, nil while the host has picked none.
  private func written(_ fake: FakePitch) throws -> Int? { try JSONNode.parse(fake.doc)["sides"]?.int }
  /// What the pitch keeps of a member's `me.ready`.
  private func kept(_ fake: FakePitch, _ id: String) -> JS? { fake.members[id]?.me.first { $0.0 == "ready" }?.1 }

  /// A guest's READY is its own `me.ready`: true when pressed, null to take it away, and
  /// nothing else in the message. Everyone's lobby shows it on the seat.
  @Test func aGuestsReadyIsItsOwnMeField() async throws {
    let fake = FakePitch()
    let (host, guest) = try await two(fake)
    defer {
      host.close()
      guest.close()
    }
    let link = try #require(fake.links.last)
    guest.ready(true)
    #expect(guest.readyMe && guest.members.first(where: \.you)?.ready == true, "at once on this device")
    try await soon { host.members.first { $0.id == "Guest_Member" }?.ready == true }
    #expect(link.sent("me").last?["me"]?.raw.text == #"{"ready":true}"#)
    #expect(kept(fake, "Guest_Member") != nil)
    // the host's line once the seats are filled
    #expect(
      LobbyPlan.hint(
        host: true, mySide: "A", hostName: nil, players: 2,
        plan: LobbyPlan.seats(["A": ["Host_Member"], "B": ["Guest_Member"]], sides: host.sides, unseated: false),
        words: [:], emptyBot: "", ready: host.members.filter(\.ready).count) == "1 friend ready")
    guest.ready(false)
    try await soon { host.members.first { $0.id == "Guest_Member" }?.ready == false }
    #expect(link.sent("me").last?["me"]?.raw.text == #"{"ready":null}"#)
    #expect(kept(fake, "Guest_Member") == nil && !guest.readyMe)
  }

  /// The host is never ready (the host starts the game), and nobody is without a seat.
  @Test func onlyASeatedGuestIsReady() async throws {
    let fake = FakePitch()
    let (host, guest) = try await two(fake)
    defer {
      host.close()
      guest.close()
    }
    host.ready(true)
    #expect(!host.readyMe && kept(fake, "Host_Member") == nil)
    try await guest.team(nil)
    try await soon { guest.members.first(where: \.you)?.side == nil }
    guest.ready(true)
    #expect(!guest.readyMe && kept(fake, "Guest_Member") == nil)
  }

  /// A READY left on goes off when the member leaves its seat.
  @Test func readyGoesOffWithTheSeat() async throws {
    let fake = FakePitch()
    let (host, guest) = try await two(fake)
    defer {
      host.close()
      guest.close()
    }
    guest.ready(true)
    try await soon { host.members.first { $0.id == "Guest_Member" }?.ready == true }
    try await guest.team(nil)
    try await soon { !guest.readyMe && kept(fake, "Guest_Member") == nil }
    try await soon { host.members.first { $0.id == "Guest_Member" }?.ready == false }
  }

  /// READY is for one game: off again as the match starts.
  @Test func readyGoesOffAsTheMatchStarts() async throws {
    let fake = FakePitch()
    let (host, guest) = try await two(fake)
    defer {
      host.close()
      guest.close()
    }
    guest.ready(true)
    try await soon { host.members.first { $0.id == "Guest_Member" }?.ready == true && host.canStart }
    let start = JSONText(#"{"year":2026,"month":12,"day":24,"hour":12,"min":0,"utcOffset":-360}"#)
    #expect(try await host.start(seed: 7, at: start))
    try await soon { guest.stage == .match }
    try await soon { !guest.readyMe && kept(fake, "Guest_Member") == nil }
  }

  /// The host's Sides are the document's own top-level `sides`, 1, 2, 3 or 6, and never
  /// fewer than a side already has. Everyone reads them; only the host writes them.
  @Test func theHostsSidesAreTheDocuments() async throws {
    let fake = FakePitch()
    let (host, guest) = try await two(fake)
    defer {
      host.close()
      guest.close()
    }
    #expect(host.sides == 1 && guest.sides == 1)
    #expect(try written(fake) == nil, "nothing written until the host picks")
    try await host.sides(2)
    #expect(try written(fake) == 2 && host.sides == 2)
    try await soon { guest.sides == 2 }
    // the engine's own lobby writes keep it: a seat left and taken again
    try await guest.team(nil)
    try await guest.team("B")
    try await soon { host.players("B").count == 1 }
    #expect(try written(fake) == 2 && guest.sides == 2)
    // the seats and the engine's lobby are as they were
    #expect(host.players("A").count == 1 && host.players("B").count == 1 && host.isOpen == guest.isOpen)
    // an open seat on a side someone sits on keeps PLAY off
    let plan = LobbyPlan.seats(["A": ["Host_Member"], "B": ["Guest_Member"]], sides: host.sides, unseated: false)
    #expect(plan.open == 2 && plan.A == ["Host_Member", nil] && plan.B == ["Guest_Member", nil])
    // not a guest's to change, and only the four choices
    try await guest.sides(3)
    try await host.sides(4)
    #expect(try written(fake) == 2 && host.sides == 2)
    #expect(try await host.controller.setSides(2) == false, "nothing changes: nothing is written")
    #expect(try await guest.controller.setSides(3) == false)
    try await host.sides(6)
    try await soon { guest.sides == 6 }
    try await host.sides(1)
    try await soon { guest.sides == 1 }
    #expect(try written(fake) == 1)
  }
}
