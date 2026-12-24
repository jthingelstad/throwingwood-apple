import Foundation
import KubbPitch
import Testing
@testable import KubbRenderer

@Suite(.tags(.everyChange)) @MainActor struct BaseballPitchTests {
  @Test func testServerNeverAcceptsLiveEndpointsOrProductionSessions() throws {
    let socket = URL(string: "ws://127.0.0.1:45678")!
    let api = URL(string: "http://127.0.0.1:45679/api")!
    let local = try BaseballPitch.Server(pitch: socket, api: api)
    _ = try local.account(cookie: "tw_session=local", version: "debug")
    for wrong in ["__Host-tw_session=secret", "tw_session=", "tw_session=a;b", "tw_session=bad\nheader"] {
      #expect(throws: PitchError.self) { try local.account(cookie: wrong, version: "debug") }
    }
    for wrong in ["ws://localhost:88", "wss://example.invalid:443", "ws://127.0.0.1:0", "ws://127.0.0.1:1/redirect"] {
      #expect(throws: PitchError.self) { try BaseballPitch.Server(pitch: URL(string: wrong)!, api: api) }
    }
    #expect(throws: PitchError.self) {
      try BaseballPitch.Server(pitch: socket, api: URL(string: "https://example.invalid:443/api")!)
    }
  }

  #if DEBUG
  @Test func localProfilesAndLinksAreOptIn() throws {
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    func profile(_ env: [String: String]) -> BaseballPlayer? {
      BaseballPlayer(environment: env, version: "debug", defaults: defaults)
    }
    #expect(profile([:]) == nil)
    #expect(profile(["TW_SHARED_PORT": "0"]) == nil)
    #expect(profile(["TW_SHARED_PORT": "45678", "TW_SHARED_PLAYER": "a@example.invalid"]) == nil)
    let local = try #require(profile(["TW_SHARED_PORT": "45678", "TW_SHARED_PLAYER": "3"]))
    #expect(local.email == "apple-3@example.invalid")
    let code = try #require(PitchLink("abcdefghjkmn"))
    #expect(local.invitation(code) == "ABCDEFGHJKMN")
    let withWeb = try #require(profile(["TW_SHARED_PORT": "45678", "TW_SHARED_PLAY_PORT": "3000"]))
    let link = withWeb.invitation(code)
    #expect(link == "http://127.0.0.1:3000/p/abcdefghjkmn?variant=baseball")
    #expect(JoinCode.read(link) == code.code)
  }
  #endif
}
