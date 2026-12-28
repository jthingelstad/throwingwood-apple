import Foundation
import Testing

import KubbEngine
@testable import KubbPitch

/// Typed names (3.0; the web's src/ui/typed-name.js and backend/api/API.md "Typed
/// names"): the engine's shape, the api's refusal, the card token's name and the switch.
@Suite @MainActor struct TypedNamesTests {
  let base = URL(string: "http://127.0.0.1:8798/api/")!

  @Test func theEngineJudgesTheShape() throws {
    let names = Names(engine: try Engine(appVersion: "0.0-test"))
    let good = names.typed(.player, "  Sunny   Sam ")
    #expect(good.ok && good.text == "Sunny Sam")
    #expect(names.typed(.player, "ab").why == "short")
    #expect(names.typed(.player, "someone@example.com").ok == false)
    #expect(names.typed(.pitch, "Kelp Cove Club").ok)
    #expect(TypedWords.live(nil) == TypedWords.hint)
    #expect(TypedWords.live(good) == TypedWords.ok)
    #expect(TypedWords.live(names.typed(.player, "ab")) == "That name is too short.")
  }

  @Test func aRefusalCarriesItsWhySuggestionsAndPicker() async throws {
    let fake = FakeAccountAPI()
    fake.answers["PUT /api/account/card"] = .init(
      status: 400,
      body: #"{"error":"bad-name","message":"That name is not family friendly.","why":"judged","suggestions":["Sunny Sam","Happy Sam"],"picker":false}"#)
    fake.answers["POST /api/pitches"] = .init(
      status: 400, body: #"{"error":"bad-name","message":"Pick a name the game makes.","why":"off","suggestions":[],"picker":true}"#)
    let session = MemoryAccountSession()
    session.kept = ("tw_session", "AAAAAAAAAAAAAAAA.tokentokentoken")
    let api = AccountAPI(base: base, appVersion: "3.0.0", session: session, fetch: fake.fetch)
    do {
      _ = try await api.saveCard(name: "Mean Words", king: "day-king", city: nil)
      Issue.record("saved")
    } catch let r as NameRefusal {
      #expect(r == NameRefusal(why: "judged", message: "That name is not family friendly.", suggestions: ["Sunny Sam", "Happy Sam"]))
      #expect(r.words == "That name is not family friendly.")
    }
    do {
      _ = try await api.makePitch(PitchMaking(name: "Kelp Cove Club"))
      Issue.record("made")
    } catch let r as NameRefusal {
      #expect(r.picker && r.suggestions.isEmpty && r.words == "Pick a name the game makes.")
    }
  }

  @Test func aCardTokenNamesItsName() {
    let payload = Data(#"{"v":1,"acct":"AAAAAAAAAAAAAAAA","name":"Sunny Sam","king":"day-king","iat":1,"exp":2}"#.utf8)
      .base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
    #expect(CardToken.name("tw1.\(payload).mac") == "Sunny Sam")
    #expect(CardToken.name("tw1.nope") == nil)
    #expect(CardToken.name(nil) == nil)
  }

  @Test func theSwitchShipsOff() throws {
    #expect(SocialPart.allCases.contains(.typedNames))
    #expect(Names.typedEngine("3.0") && Names.typedEngine("3.1") && !Names.typedEngine("2.1") && !Names.typedEngine("1.13"))
  }
}
