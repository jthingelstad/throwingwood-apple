import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// The bots' emotes (engine 3.2.1 `banter`; docs/EMOTES.md "Bots"): the engine is asked
/// once a landing, a bot answers a person's emote within its caps, and `PitchEmotes.bot`
/// plays it across the pitch in a match on this device alone.
@MainActor struct BotBanterTests {
  private func solo() throws -> PitchSession {
    let app = try PitchSession(appVersion: "test")
    try app.startSolo(name: "Mighty Maple", selections: app.options.withoutTogo, save: nil)
    return app
  }

  @Test func theEngineOffersIt() throws {
    #expect(BotBanter.offered(try solo()))
  }

  @Test func askedOnceALanding() throws {
    let app = try solo()
    let banter = BotBanter()
    _ = banter.after(app)
    // nothing new: the engine is not asked again, and nothing comes back
    for _ in 0..<5 { #expect(banter.after(app) == nil) }
  }

  @Test func theBotIsNamedAsTheScreenNamesIt() {
    // the match's "Computer" is its level's bot, as the header says; a seat's own name stays
    #expect(BotEmote(side: "B", id: "ready", name: "Computer", level: "beginner", delay: 0).shownName == "Beginner Bot")
    #expect(BotEmote(side: "B", id: "ready", name: "Oak Bot", level: "club", delay: 0).shownName == "Oak Bot")
  }

  @Test func aBotAnswersWithinItsGap() throws {
    let app = try solo()
    let banter = BotBanter()
    var got: [(Int, BotEmote)] = []
    for i in 1...30 {
      let now = i * 1000
      if let e = banter.answer(app, emote: i.isMultiple(of: 2) ? "pitch-wave" : "laughing-kubb", side: "A", now: now) {
        got.append((now, e))
      }
    }
    #expect(!got.isEmpty)
    for (i, g) in got.enumerated() {
      #expect(g.1.side == "B")
      #expect(g.1.withPerson == false)
      #expect(g.1.delay > 0)
      if i > 0 { #expect(g.0 - got[i - 1].0 >= 6000) }
    }
  }

  @Test func playedAcrossThePitch() async throws {
    let clock = ManualClock()
    let emotes = PitchEmotes(clock: clock)
    emotes.review(mine: nil, playing: [])
    emotes.local = .near
    // a bot's emote waits its delay, on the clock
    emotes.bot(BotEmote(side: "B", withPerson: false, id: "pitch-wave", name: "Oak Bot", delay: 1200))
    await clock.sleepers()
    await clock.advance(by: .milliseconds(1199))
    #expect(emotes.places[.far] == nil)
    await clock.advance(by: .milliseconds(1))
    #expect(emotes.places[.far]?.id == "pitch-wave")
    #expect(emotes.places[.far]?.tag == "OAK BOT")
    // a bot on the person's side plays at the near place; a throw in flight drops it
    emotes.bot(BotEmote(side: "A", withPerson: true, id: "ready", name: "Elm Bot", delay: 0))
    await clock.until { emotes.places[.near] != nil }
    #expect(emotes.places[.near]?.id == "ready")
    emotes.botQuiet = { true }
    emotes.bot(BotEmote(side: "B", withPerson: false, id: "crown-tip", name: "Oak Bot", delay: 500))
    await clock.sleepers()
    await clock.advance(by: .milliseconds(500))
    #expect(emotes.places[.far]?.id == "pitch-wave")
  }
}
