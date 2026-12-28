import Foundation
import KubbEngine
import Testing

@testable import KubbPitch
@testable import KubbRenderer

@MainActor private final class WatcherID: MemberIDStore {
  var id: String?
  init(_ id: String) { self.id = id }
  func load() -> String? { id }
  func save(_ id: String) { self.id = id }
}

@MainActor private func soon(_ test: () -> Bool) async throws {
  for _ in 0..<5000 {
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

// ci-reads: OnlinePitch
/// Someone arriving at a pitch whose match is under way (a watcher, or a player opening the
/// app again) is given the match from the pitch's log, and the pitch's engine rebuilds it a
/// slice at a time (engine 1.7.0). The app's frames run only while `OnlinePitch.tick` says
/// there is something to do (BoardView pauses its display link otherwise, and nothing is
/// drawn until the match is there), so a rebuild in flight has to keep asking for frames, and
/// its end has to put the match on the screen without waiting for another event from the
/// pitch. Before, the first frame after the log said nothing was happening, the frames
/// stopped, and the rebuild crept on at one slice per 200 ms presence tick: an empty pitch
/// with no controls for a minute and more (QA, 2026-12-02).
@Suite(.tags(.fullMatch)) @MainActor struct WatcherMidMatchTests {
  /// A host's match six actions in, and a watcher not yet connected to it, its `changed`
  /// noting whether the screen was told at a moment the match was on the board.
  @MainActor private final class MidMatch {
    let fake = FakePitch()
    let host: PitchController
    var made = 0
    let watcher: OnlinePitch
    var woken = false
    var shown = false
    var showable: Bool {
      watcher.stage == .match && watcher.controller.state == .match && watcher.board.need != nil
    }

    /// `plays`: the pitch plays the match; else the watcher makes it again from its log.
    init(plays: Bool = true) async throws {
      fake.plays = plays
      host = try PitchController(
        pitch: PitchClient(
          url: URL(string: "ws://127.0.0.1:1")!, pitch: fake.code, appVersion: "0.0-test",
          store: WatcherID("Host_Member"), timing: quick(), factory: fake.factory),
        engines: EngineShelf(appVersion: "0.0-test"))
      host.connect()
      fake.botsThrow = false
      watcher = try OnlinePitch(
        url: URL(string: "ws://127.0.0.1:1")!, link: try #require(PitchLink(fake.code)).observing(true),
        create: false,
        name: "Brave Birch", appVersion: "0.0-test", store: WatcherID("Phone_Member"),
        observerStore: WatcherID("Watch_Member"), timing: quick(),
        defaults: UserDefaults(suiteName: "watcher-\(UUID().uuidString)")!, factory: fake.factory)
      try await host.pitch.ready()
      #expect(try await host.prepareLobby(options: [:]))
      try await host.joinTeam("A")
      _ = try await host.reduce(
        "setOptions", fields: [("options", .object([("raising", .string("auto")), ("togo", .string("off"))]))])
      let start = JSONText(#"{"year":2026,"month":12,"day":2,"hour":3,"min":0,"utcOffset":-360}"#)
      #expect(try await host.start(seed: 1001, at: start))
      try await soon { self.host.state == .match }
      for _ in 0..<40 where made < 6 {
        let cpu = try JSONNode.parse(host.need)["cpu"]?.bool == true
        if cpu, plays {
          fake.botThrows()
        } else {
          guard let action = try honestThrow(host) else { break }
          #expect(try await host.take(action, computer: cpu))
        }
        try await soon { self.host.outstanding.isEmpty && self.host.sequence == self.fake.match?.seq }
        made = host.sequence
      }
      try #require(made >= 6)
      // a frame each time the screen is told something changed (SwiftUI's update wakes the
      // board), and then on only while the last frame asked for the next
      watcher.changed = { [unowned self] in
        woken = true
        if showable { shown = true }
      }
    }

    func close() {
      watcher.close()
      host.close()
    }

    func expectTheMatch(_ how: String) throws {
      #expect(watcher.stage == .match, "\(how)")
      #expect(watcher.controller.state == .match, "the rebuild finished (\(how))")
      #expect(watcher.board.need != nil, "the match is on the board (\(how))")
      #expect(shown, "the screen was told the match is there (\(how))")
      #expect(watcher.controller.sequence == made)
      #expect(try watcher.controller.engine.hash() == host.engine.hash())
    }
  }

  @Test func aWatcherArrivingMidMatchIsShownItOnFramesItAsksFor() async throws {
    let m = try await MidMatch()
    defer { m.close() }
    let watcher = m.watcher
    watcher.connect()
    try await soon { watcher.controller.inFlight || watcher.controller.state == .match }
    var frames = 0
    var wantsFrame = true
    for _ in 0..<20_000 {
      if m.showable { break }
      if m.woken || wantsFrame {
        m.woken = false
        wantsFrame = try watcher.tick(1.0 / 60)
        frames += 1
      } else {
        break  // the board's display link would be paused now, with nothing on the screen
      }
      await Task.yield()
    }
    try m.expectTheMatch("frames: \(frames)")
  }

  /// The rebuild's last slice run by the presence clock (`PitchController.tick`, every
  /// 200 ms) and not by a frame: what a slow device catching up on a long match does, and
  /// what the release gate's loaded run did (2026-12-02). The frame after it saw no job end
  /// and the screen was never told; the end of the job tells it, whoever ran the slice.
  @Test func aRebuildTheClockFinishesStillTellsTheScreen() async throws {
    let m = try await MidMatch(plays: false)
    defer { m.close() }
    let watcher = m.watcher
    watcher.controller.sliceBudgetMs = 1
    watcher.connect()
    try await soon { watcher.controller.inFlight || watcher.controller.state == .match }
    try #require(watcher.controller.inFlight, "the rebuild did not slice")
    // no frame at all: only the clock runs the slices
    var ticks = 0
    while watcher.controller.inFlight, ticks < 100_000 {
      watcher.controller.tick()
      ticks += 1
    }
    try m.expectTheMatch("clock ticks: \(ticks)")
  }
}
