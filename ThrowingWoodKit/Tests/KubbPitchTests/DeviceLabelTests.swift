import Foundation
import Testing

@testable import KubbPitch

/// The device a member plays from (web f6aaa1c7, PROTOCOL.md `c`): an iPhone `ios`, an
/// iPad `ipados`, the Mac app `mac`, an Apple TV `tvos`, on the join and every action.
/// The Vision Pro keeps the `ios` it has always sent (frozen).
// ci-reads: PitchClient
@Suite(.tags(.everyChange)) @MainActor struct DeviceLabelTests {
  @Test(arguments: AppleDevice.allCases)
  func theJoinAndEveryActionNameTheDevice(_ device: AppleDevice) async throws {
    let fake = FakePitch()
    let pitch = try makeClient(fake.factory, device: device)
    defer { pitch.close() }
    pitch.connect()
    try await pitch.ready()
    let said = device == .visionos ? "ios" : device.rawValue
    #expect(fake.links[0].sent("join")[0]["c"]?.string == said)
    fake.match = .init(n: 1, meta: JSONText("{}"), h0: "h0", at: 0, h: "h0", snap: "s0")
    pitch.act(id: "act-one-1", n: 1, seq: 1, a: JSONText(#"{"type":"x"}"#), h: "h1", snap: "s1", over: false)
    try await eventually { !fake.links[0].sent("act").isEmpty }
    #expect(fake.links[0].sent("act")[0]["c"]?.string == said)
  }

  /// What the build alone says, in the kit's tests (macOS): an iPhone, until the app says.
  @Test func theBuildSaysAnIPhoneUntilTheAppSaysOtherwise() {
    #expect(AppleDevice.built == .ios)
  }
}
