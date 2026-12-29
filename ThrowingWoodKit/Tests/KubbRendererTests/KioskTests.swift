import Foundation
import Testing

@testable import KubbRenderer

/// The Apple TV kiosk's clocks and decisions (Kiosk.swift, docs/TVOS.md "Attract mode"),
/// each on a clock the test moves by hand.
struct KioskTests {
  /// The buttons fade after a minute with no press; a press starts the wait again.
  @Test func theMenuFadesAfterTheIdleTime() {
    var idle = KioskIdle(now: 100)
    #expect(!idle.idle(100))
    #expect(!idle.idle(159.9))
    #expect(idle.idle(160))
    idle.input(130)
    #expect(!idle.idle(160))
    #expect(!idle.idle(189.9))
    #expect(idle.idle(190))
    // a press stamped earlier never takes the clock back
    idle.input(50)
    #expect(idle.lastInput == 130)
  }

  /// A mode covers the menu: that is no idle menu, and the wait starts again once it has gone.
  @Test func theMenuWaitsBehindAMode() {
    var idle = KioskIdle(now: 0)
    do { let faded = idle.idle(600, behind: .mode); #expect(!faded) }
    do { let faded = idle.idle(601, behind: .menu); #expect(!faded) }
    do { let faded = idle.idle(659, behind: .menu); #expect(!faded) }
    do { let faded = idle.idle(661, behind: .menu); #expect(faded) }
    #expect(KioskFront.menu.keepsPitch)
    #expect(!KioskFront.mode.keepsPitch, "nobody can join a pitch the TV does not show")
  }

  /// A watched game keeps the TV awake whatever it is; the menu only as a kiosk.
  @Test func aGameKeepsTheTVAwake() {
    #expect(KioskFront.mode.awake(kiosk: false))
    #expect(!KioskFront.menu.awake(kiosk: false) && KioskFront.menu.awake(kiosk: true))
  }

  /// The screensaver's words move a few points every three minutes and come round again.
  @Test func theWordsDrift() {
    #expect(KioskTune.driftAt(0) == (0, 0))
    #expect(KioskTune.driftAt(179) == (0, 0))
    let next = KioskTune.driftAt(180)
    #expect(next != (0, 0))
    #expect(KioskTune.driftAt(180 * Double(KioskTune.drift.count)) == (0, 0))
    for d in KioskTune.drift { #expect(abs(d.x) <= 8 && abs(d.y) <= 8) }
  }

  /// One pitch is made at once, kept while it lives, and made again when it dies, after
  /// the next step of the backoff; never two within `minGap`, never a tight loop.
  @Test func thePitchIsKeptAndMadeAgainWithBackoff() {
    var k = KioskPitchKeeper()
    do { let ok = k.step(.none, now: 0) == .make; #expect(ok) }
    do { let ok = k.step(.none, now: 1) == .none; #expect(ok) }  // the pitch is being made: not twice
    do { let ok = k.step(.starting, now: 2) == .none; #expect(ok) }
    do { let ok = k.step(.live, now: 3) == .none; #expect(ok) }
    // live for an hour: nothing more is made
    for t in stride(from: 4.0, to: 3600, by: 0.25) { let ok = k.step(.live, now: t) == .none; #expect(ok) }
    #expect(k.made == [0])
    #expect(KioskPitchKeeper.shows(.live))
    #expect(!KioskPitchKeeper.shows(.waiting) && !KioskPitchKeeper.shows(.starting) && !KioskPitchKeeper.shows(.dead))

    // the server forgot it (restarted): dropped, and the next made after the first step
    do { let ok = k.step(.dead, now: 3600) == .drop; #expect(ok) }
    do { let ok = k.step(.none, now: 3600.25) == .none; #expect(ok) }
    do { let ok = k.step(.none, now: 3614.9) == .none; #expect(ok) }
    do { let ok = k.step(.none, now: 3615) == .make; #expect(ok) }
    // that one dies too, at once: the wait doubles
    do { let ok = k.step(.dead, now: 3616) == .drop; #expect(ok) }
    do { let ok = k.step(.none, now: 3645.9) == .none; #expect(ok) }
    do { let ok = k.step(.none, now: 3646) == .make; #expect(ok) }
    #expect(k.made == [0, 3615, 3646])
    // TRY AGAIN: the minute's wait is over, but never sooner than the gap
    do { let ok = k.step(.dead, now: 3650) == .drop; #expect(ok) }
    k.tryNow(now: 3651)
    do { let ok = k.step(.none, now: 3660.9) == .none; #expect(ok) }
    do { let ok = k.step(.none, now: 3661) == .make; #expect(ok) }

    // a server that is gone: each try waits longer, up to five minutes, and in an hour of
    // ticks four times a second it is asked a handful of times, never a loop
    var down = KioskPitchKeeper()
    var t = 0.0
    var health = KioskPitchKeeper.Health.none
    while t < 3600 {
      switch down.step(health, now: t) {
      case .make: health = .starting
      case .drop: health = .none
      case .none: break
      }
      t += 0.25
    }
    #expect(down.made.count <= 20)
    let gaps = zip(down.made.dropFirst(), down.made).map { $0 - $1 }
    #expect(gaps.allSatisfy { $0 >= KioskTune.minGap })
    #expect(gaps.suffix(5).allSatisfy { $0 >= 300 })
    // no minute has more than a few
    for start in stride(from: 0.0, to: 3600, by: 60) {
      #expect(down.made.filter { $0 >= start && $0 < start + 60 }.count <= 4)
    }
  }

  /// A live pitch whose connection drops is waited on (its code hidden), and given up
  /// only after `patience`; one that comes back is kept, and once settled the backoff is
  /// forgotten.
  /// (3.0) The api refusing to make the screensaver's Quick Pitch (thirty an hour from one
  /// network) is waited out as a pitch that died: an hour of refusals is a handful of asks.
  @Test func anApiThatWillNotMakeThePitchIsAskedRarely() {
    var k = KioskPitchKeeper()
    for t in stride(from: 0.0, to: 3600, by: 0.25) where k.step(.none, now: t) == .make {
      k.makeFailed(now: t)
    }
    #expect(k.made.count <= 16 && k.made.count >= 10)
    #expect(zip(k.made, k.made.dropFirst()).allSatisfy { $1 - $0 >= 15 })
  }

  @Test func aDroppedConnectionIsWaitedOn() {
    var k = KioskPitchKeeper()
    _ = k.step(.none, now: 0)
    _ = k.step(.live, now: 1)
    do { let ok = k.step(.waiting, now: 10) == .none; #expect(ok) }
    do { let ok = k.step(.waiting, now: 69) == .none; #expect(ok) }
    do { let ok = k.step(.live, now: 70) == .none; #expect(ok) }  // back: the same pitch
    do { let ok = k.step(.waiting, now: 100) == .none; #expect(ok) }
    do { let ok = k.step(.waiting, now: 160) == .drop; #expect(ok) }  // a minute without it: a new one
    #expect(k.failures == 1)
    do { let ok = k.step(.none, now: 175) == .make; #expect(ok) }
    _ = k.step(.live, now: 176)
    do { let ok = k.step(.live, now: 236) == .none; #expect(ok) }
    #expect(k.failures == 0)
    // a server that takes newer builds only: one try, then half an hour
    do { let ok = k.step(.refused, now: 300) == .drop; #expect(ok) }
    do { let ok = k.step(.none, now: 1000) == .none; #expect(ok) }
    do { let ok = k.step(.none, now: 300 + KioskTune.refusedWait) == .make; #expect(ok) }
  }

  /// A pitch everyone has left goes back to the start: its lobby at once, a match after
  /// long enough for phones that only locked, its winner card in between; at once when the
  /// pitch is gone, and after two minutes of this display's connection lost. Never while a
  /// player is on it, and a press on the remote waits again.
  @Test func anEmptyPitchGoesBackToTheStart() {
    var w = KioskWatch()
    for t in stride(from: 0.0, to: 3600, by: 0.5) { let ok = !w.update(t, stage: .match, people: 1); #expect(ok) }
    for t in stride(from: 3600.0, to: 7200, by: 0.5) { let ok = !w.update(t, stage: .over, people: 1); #expect(ok) }
    #expect(w.left(7200, stage: .over) == nil)

    for (stage, wait) in [(KioskWatch.Stage.lobby, KioskTune.emptyLobby), (.match, KioskTune.emptyMatch), (.over, KioskTune.emptyOver)] {
      var e = KioskWatch()
      do { let ok = !e.update(0, stage: stage, people: 0); #expect(ok) }
      #expect(e.left(0, stage: stage) == Int(wait))
      do { let ok = !e.update(wait - 1, stage: stage, people: 0); #expect(ok) }
      e.input(wait - 1)  // a press on the remote
      do { let ok = !e.update(wait, stage: stage, people: 0); #expect(ok) }
      do { let ok = !e.update(wait + 1, stage: stage, people: 1); #expect(ok) }  // someone is back
      #expect(e.left(wait + 1, stage: stage) == nil)
      do { let ok = !e.update(wait + 2, stage: stage, people: 0); #expect(ok) }
      do { let ok = e.update(2 * wait + 2, stage: stage, people: 0); #expect(ok) }
    }
    #expect(KioskTune.emptyLobby < KioskTune.emptyOver && KioskTune.emptyOver < KioskTune.emptyMatch)

    var g = KioskWatch()
    do { let ok = g.update(0, stage: .gone, people: 2); #expect(ok) }

    var x = KioskWatch()
    do { let ok = !x.update(0, stage: .lost, people: 0); #expect(ok) }
    do { let ok = !x.update(119, stage: .lost, people: 0); #expect(ok) }
    do { let ok = !x.update(119.5, stage: .match, people: 1); #expect(ok) }
    do { let ok = !x.update(120, stage: .lost, people: 0); #expect(ok) }
    do { let ok = x.update(240, stage: .lost, people: 0); #expect(ok) }
  }
}
