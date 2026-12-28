import Foundation
import KubbEngine
import Testing

@testable import KubbPitch

/// The line under the header when the member whose turn it is has gone (the web's
/// pitch.js `awayLine`): who acts now, or that everyone waits; nothing for the one away.
// ci-reads: PitchController
@Suite @MainActor struct AwayLineTests {
  /// One on one with a watcher, and the player whose throw it is leaves. The engine's
  /// seats give the throw to the host when the owner's side has nobody connected: the
  /// host throws for them (YOU … for the host, the host's name for the watcher), or, when
  /// the one who left is the host, everyone waits. Side A throws first: the host takes A,
  /// then B.
  @Test(arguments: ["A", "B"]) func theOthersAreToldWhoPlaysForTheOneWhoLeft(_ hostSide: String) async throws {
    do {
      let fake = FakePitch()
      let a = try await player(fake, "Member_A1")
      let b = try await player(fake, "Member_B1")
      let w = try await player(fake, "Member_W1")  // in the lobby, no seat: watches
      defer {
        a.close()
        b.close()
        w.close()
      }
      try await a.joinTeam(hostSide)
      try await b.joinTeam(hostSide == "A" ? "B" : "A")
      try await eventually { a.pitch.version == 2 && w.pitch.version == 2 }
      #expect(try await a.start(seed: 7, at: startAt))
      try await eventually { b.state == .match && w.state == .match }
      #expect(a.awayLine == "" && b.awayLine == "" && w.awayLine == "", "nobody is away")
      let thrower = a.mayAct ? a : b
      let other = thrower === a ? b : a
      let name = other.nameOf(thrower.pitch.you).uppercased()
      thrower.close()
      try await eventually {
        other.pitch.members.contains { $0["id"]?.string == thrower.pitch.you && $0["connected"]?.bool == false }
          && w.pitch.members.contains { $0["id"]?.string == thrower.pitch.you && $0["connected"]?.bool == false }
      }
      #expect(thrower === (hostSide == "A" ? a : b), "side A throws first")
      if thrower === a {
        // the host left: nobody may throw for them
        #expect(other.awayLine == "\(name) IS AWAY. WAITING FOR THEM TO COME BACK.")
        #expect(w.awayLine == "\(name) IS AWAY. WAITING FOR THEM TO COME BACK.")
      } else {
        // the host throws for them
        #expect(other.awayLine == "\(name) IS AWAY. YOU THROW FOR THEM.")
        let host = w.nameOf(other.pitch.you).uppercased()
        #expect(w.awayLine == "\(name) IS AWAY. \(host) THROWS FOR THEM.")
      }
    }
  }

  /// Outside a match (the lobby), and against the computer, there is no line.
  @Test func noLineInTheLobbyOrForTheComputer() async throws {
    let fake = FakePitch()
    let a = try await player(fake, "Member_A1")
    let w = try await player(fake, "Member_W1")
    defer {
      a.close()
      w.close()
    }
    fake.botsThrow = false
    try await a.joinTeam("A")
    #expect(a.awayLine == "")
    #expect(try await a.start(seed: 3, at: startAt))
    try await eventually { w.state == .match }
    // play A's throws until the computer's turn, then A leaves
    for _ in 0..<20 where a.mayAct {
      guard let action = try honestThrow(a) else { break }
      #expect(try await a.take(action))
      try await eventually { a.outstanding.isEmpty }
    }
    a.close()
    try await eventually {
      w.pitch.members.contains { $0["id"]?.string == "Member_A1" && $0["connected"]?.bool == false }
    }
    let need = try JSONNode.parse(w.need)
    #expect(need["cpu"]?.bool == true, "the computer's turn")
    #expect(w.awayLine == "", "the computer's turn says nothing, though the host is away")
  }
}
