import Foundation
import Testing

@testable import KubbPitch

/// A guest's Backyard games of today (the web's src/net/guest-games.js, its `device`
/// kind): kept on this device, at most eight, today's only, the same game once, a big
/// game shown but not kept to send, and reserved for the first player to sign in.
@MainActor @Suite(.tags(.everyChange)) struct GuestBackyardGamesTests {
  let defaults: UserDefaults
  let store: GuestBackyardGames
  // 2026-12-11 15:00 Central
  let noon = Date(timeIntervalSince1970: 1_797_022_800)

  init() {
    let name = "guest-backyard-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Chicago")!
    store = GuestBackyardGames(defaults: defaults, calendar: c)
  }

  func game(_ minutesAgo: Int, key: String? = nil, message: String? = #"{"mode":"solo"}"#, from: Date? = nil)
    -> GuestBackyardGame
  {
    let at = Int(((from ?? noon).timeIntervalSince1970 - Double(minutesAgo * 60)) * 1000)
    return GuestBackyardGame(
      at: at, won: true, vs: ["Club Bot"], with: [], scene: "day", key: key ?? "k\(minutesAgo)", message: message)
  }

  @Test func keptNewestFirstAtMostEight() {
    for m in 1...10 { store.keep(game(m * 5), now: noon) }
    let today = store.today(now: noon)
    #expect(today.count == GuestBackyardGames.mostKept)
    #expect(today.map(\.at) == today.map(\.at).sorted(by: >))
  }

  @Test func theSameGameOnce() {
    store.keep(game(5, key: "same"), now: noon)
    store.keep(game(4, key: "same"), now: noon)
    let kept = store.today(now: noon)
    #expect(kept.count == 1)
    #expect(kept.first?.at == game(5).at, "not redated by its end card shown again")
  }

  @Test func aGameThatWentWithASignInDoesNotComeBack() {
    store.keep(game(5, key: "gone"), now: noon)
    #expect(store.reserve(for: "A", now: noon).count == 1)
    store.keep(game(1, key: "gone"), now: noon)
    #expect(store.today(now: noon).isEmpty)
  }

  @Test func todaysOnly() {
    store.keep(game(60 * 20), now: noon)  // yesterday evening, Central
    store.keep(game(5), now: noon)
    #expect(store.today(now: noon).count == 1)
  }

  @Test func aBigGameIsShownButNotKeptToSend() {
    let big = "\"" + String(repeating: "a", count: GuestBackyardGames.messageMost) + "\""
    store.keep(game(5, message: big), now: noon)
    let kept = store.today(now: noon)
    #expect(kept.count == 1)
    #expect(kept.first?.message == nil)
  }

  @Test func onlyTheSamePlayerCanResumeAnInterruptedSend() {
    store.keep(game(5), now: noon)
    store.keep(game(9), now: noon)
    let list = store.reserve(for: "A", now: noon)
    #expect(list.count == 2)
    #expect(store.today(now: noon).isEmpty)
    store.keep(game(1), now: noon)
    store.finished(list[0])
    #expect(store.reserve(for: "B", now: noon).map(\.key) == ["k1"])
    #expect(store.reserve(for: "A", now: noon) == [list[1]])
    store.finished(list[1])
    #expect(store.reserve(for: "A", now: noon).isEmpty)
    #expect(store.reserve(for: "B", now: noon.addingTimeInterval(86_400)).isEmpty)
  }

  @Test func aPitchClaimRetriesOnlyForItsOwnerToday() {
    let keys = ["k7mpq2rstwxz#2", "b4cdf6ghjk2m#5"]
    #expect(store.reservePitchClaims(keys, for: "A", now: noon) == keys)
    store.finishedPitch(keys[0], for: "A", now: noon)
    #expect(store.reservePitchClaims(keys, for: "B", now: noon).isEmpty)
    #expect(store.reservePitchClaims(keys, for: "A", now: noon) == [keys[1]])
    let tomorrow = noon.addingTimeInterval(86_400)
    #expect(store.reservePitchClaims(keys, for: "B", now: tomorrow) == keys)
  }

  @Test func namesAsTheWebKeepsThem() {
    let g = GuestBackyardGame(
      at: 1, won: nil, vs: ["  Pro Bot ", "", String(repeating: "x", count: 60)] + Array(repeating: "Club Bot", count: 6),
      with: [], scene: nil, key: nil, message: nil)
    #expect(g.vs.first == "Pro Bot")
    #expect(g.vs.count == 6)
    #expect(g.vs[1].count == 40)
  }

  @Test func aRowIsTheBackyard() {
    let row = game(5).row
    #expect(row.kind == .device)
    #expect(row.pitchTitle == GamesWords.backyard)
    #expect(row.scene == "day")
    #expect(row.vs.map(\.shown) == ["Club Bot"])
  }
}
