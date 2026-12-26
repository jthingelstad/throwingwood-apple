import Foundation
import Testing
@testable import KubbPitch

@Suite(.tags(.everyChange)) @MainActor struct BaseballWireTests {
  let lobby = #"{"variant":"baseball","settings":{"scene":"ballpark"}}"#

  private func make(_ transport: MockTransport, watch: Bool) throws -> PitchClient {
    let client = try PitchClient(
      url: URL(string: "ws://127.0.0.1:1")!, pitch: "abcdefghjkmn", appVersion: "4.0-local",
      store: MemoryID(), observing: watch, create: !watch, baseball: true,
      timing: fastTiming(), identities: ObserverPitchIdentities(), factory: { _ in transport })
    client.speaksCards = true
    client.card = { "tw1.test" }
    return client
  }

  private func joined(doc: String, revision: Int = 3, card: Bool = true) -> String {
    #"{"t":"joined","s":1,"v":1,"key":"test","you":"AccountSeat","doc":\#(doc),"rev":\#(revision),"card":{"taken":\#(card)}}"#
  }

  @Test(arguments: [true, false]) func playerAndObserver(watch: Bool) async throws {
    let socket = MockTransport()
    let client = try make(socket, watch: watch)
    defer { client.close() }
    client.connect()
    try await eventually { socket.sent.count == 1 }
    let join = try #require(socket.sent.first)
    #expect(join["role"]?.string == (watch ? "observer" : "player"))
    #expect(join["create"]?.bool == (watch ? nil : true))
    #expect(join["matchPay"]?.int == (watch ? nil : 1))
    #expect(join["rev"]?.int == 3)
    #expect(join["card"]?.string == "tw1.test")
    #expect(join["variant"]?.string == "baseball")
    client.receive(joined(doc: lobby))
    #expect(client.status == .open)
    #expect(client.you == "AccountSeat")
    client.receive(#"{"t":"start","s":2,"v":2,"doc":{"variant":"baseball","settings":{"scene":"ballpark"},"started":true,"match":{"engine":"3.3"}}}"#)
    #expect(client.status == .closed)
    #expect(client.finalError?.code == "variant")
  }

  /// A mode needs no account: a card the pitch did not take leaves a guest, and the pitch open.
  @Test func aGuestGetsIn() throws {
    let client = try make(MockTransport(), watch: false)
    client.receive(joined(doc: lobby, card: false))
    #expect(client.status == .open)
    #expect(client.finalError == nil)
  }

  @Test func cannotEnterAnOrdinaryPitch() throws {
    for frame in [
      joined(doc: lobby, revision: 2), joined(doc: "{}"),
      joined(doc: #"{"variant":"baseball","settings":{"scene":"day"}}"#),
      joined(doc: #"{"variant":"speed","settings":{"scene":"ballpark"}}"#),
    ] {
      let client = try make(MockTransport(), watch: false)
      client.receive(frame)
      #expect(client.status == .closed)
      #expect(client.finalError?.code == "variant")
    }
  }
}
