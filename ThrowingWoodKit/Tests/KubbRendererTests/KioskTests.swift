import Foundation
import Testing

@testable import KubbRenderer

/// The Apple TV kiosk's clocks and decisions (Kiosk.swift, docs/TVOS.md "Attract mode"),
/// each on a clock the test moves by hand.
struct KioskTests {
  /// The menu fades after 20 s with no press; a press starts the wait again.
  @Test func theMenuFadesAfterTheIdleTime() {
    var idle = KioskIdle(now: 100)
    #expect(!idle.idle(100))
    #expect(!idle.idle(119.9))
    #expect(idle.idle(120))
    idle.input(115)
    #expect(!idle.idle(120))
    #expect(!idle.idle(134.9))
    #expect(idle.idle(135))
    // a press stamped earlier never takes the clock back
    idle.input(50)
    #expect(idle.lastInput == 115)
  }

  /// The sign-in card asks for a phone, and a mode covers the menu: neither is an idle menu,
  /// and the wait starts again once each has gone.
  @Test func theMenuWaitsForAPhoneAndBehindAMode() {
    for front in [KioskFront.signIn, .mode] {
      var idle = KioskIdle(now: 0)
      do { let faded = idle.idle(600, behind: front); #expect(!faded) }
      do { let faded = idle.idle(601, behind: .menu); #expect(!faded) }
      do { let faded = idle.idle(619, behind: .menu); #expect(!faded) }
      do { let faded = idle.idle(621, behind: .menu); #expect(faded) }
    }
    #expect(KioskFront.menu.keepsPitch && KioskFront.signIn.keepsPitch)
    #expect(!KioskFront.mode.keepsPitch, "nobody can join a pitch the TV does not show")
  }

  /// A watched game keeps the TV awake whatever it is; the menu only as a kiosk.
  @Test func aGameKeepsTheTVAwake() {
    #expect(KioskFront.mode.awake(kiosk: false))
    #expect(!KioskFront.menu.awake(kiosk: false) && KioskFront.menu.awake(kiosk: true))
    #expect(KioskFront.signIn.awake(kiosk: false), "the code is read for up to ten minutes")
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

  /// The countdown starts with the first person on a side, starts again whenever the
  /// lineup changes, stops while nobody is on a side or someone on a side is away, and
  /// fires once, when START would be taken.
  @Test func theCountdownStartsTheMatch() {
    var c = KioskCountdown()
    let len = KioskTune.countdown
    // someone on the pitch, no side yet
    do { let ok = !c.update(0, lineup: .init(people: ["A": [], "B": []]), startable: false, length: len); #expect(ok) }
    #expect(c.left(0) == nil)
    // they take Team A
    let one = KioskCountdown.Lineup(people: ["A": ["p1"], "B": []])
    do { let ok = !c.update(1, lineup: one, startable: true, length: len); #expect(ok) }
    #expect(c.left(1) == 20)
    #expect(c.left(1.5) == 20)
    #expect(c.left(10) == 11)
    // a second person joins Team B at 10 s: from the top
    let two = KioskCountdown.Lineup(people: ["A": ["p1"], "B": ["p2"]])
    do { let ok = !c.update(10, lineup: two, startable: true, length: len); #expect(ok) }
    #expect(c.left(10) == 20)
    do { let ok = !c.update(29.9, lineup: two, startable: true, length: len); #expect(ok) }
    // the same people in another order are the same lineup
    do { let ok = !c.update(29.95, lineup: .init(people: ["B": ["p2"], "A": ["p1"]]), startable: true, length: len); #expect(ok) }
    do { let ok = c.update(30, lineup: two, startable: true, length: len); #expect(ok) }
    // once
    do { let ok = !c.update(31, lineup: two, startable: true, length: len); #expect(ok) }
    #expect(c.left(31) == nil)

    // a change of side restarts it; a computer player added does too
    var d = KioskCountdown()
    _ = d.update(0, lineup: one, startable: true, length: len)
    _ = d.update(5, lineup: .init(people: ["A": [], "B": ["p1"]]), startable: true, length: len)
    #expect(d.left(5) == 20)
    _ = d.update(8, lineup: .init(people: ["A": [], "B": ["p1"]], seats: ["A": ["cpu:1"]]), startable: true, length: len)
    #expect(d.left(8) == 20)
    // the person leaves: no countdown
    do { let ok = !d.update(9, lineup: .init(people: ["A": [], "B": []], seats: ["A": ["cpu:1"]]), startable: false, length: len); #expect(ok) }
    #expect(d.left(9) == nil)
    // someone on a side is away: held, and from the top once they are back
    _ = d.update(10, lineup: one, startable: true, length: len)
    do { let ok = !d.update(20, lineup: .init(people: ["A": ["p1"]], away: 1), startable: true, length: len); #expect(ok) }
    #expect(d.left(20) == nil)
    _ = d.update(25, lineup: one, startable: true, length: len)
    #expect(d.left(25) == 20)
    // time up while START would be refused (a lobby write in flight): it waits at 0 and
    // fires as soon as START is taken
    do { let ok = !d.update(45, lineup: one, startable: false, length: len); #expect(ok) }
    #expect(d.left(46) == 0)
    do { let ok = d.update(47, lineup: one, startable: true, length: len); #expect(ok) }

    // after a match here, back in the lobby: the longer countdown
    var r = KioskCountdown()
    _ = r.update(0, lineup: two, startable: true, length: KioskTune.rematchCountdown)
    #expect(r.left(0) == 30)
  }

  /// A kiosk pitch goes back to the screensaver: two minutes after every person left
  /// mid-match, 15 s after they left the lobby or the winner card, a minute after the
  /// winner card with nobody acting, at once when the pitch is gone, and after two minutes
  /// of this TV's connection lost. A press on the remote waits again.
  @Test func thePitchGoesBackToTheScreensaver() {
    var w = KioskWatch()
    // a match with a person on it: never
    for t in stride(from: 0.0, to: 600, by: 0.5) { let ok = !w.update(t, stage: .match, people: 1); #expect(ok) }
    #expect(w.left(600, stage: .match) == nil)
    // everyone leaves mid-match: two minutes
    do { let ok = !w.update(600, stage: .match, people: 0); #expect(ok) }
    #expect(w.left(600, stage: .match) == 120)
    do { let ok = !w.update(719, stage: .match, people: 0); #expect(ok) }
    // someone is back: the clock is off again
    do { let ok = !w.update(719.5, stage: .match, people: 1); #expect(ok) }
    #expect(w.left(719.5, stage: .match) == nil)
    do { let ok = !w.update(720, stage: .match, people: 0); #expect(ok) }
    do { let ok = w.update(840, stage: .match, people: 0); #expect(ok) }

    // the winner card: a minute with nobody acting, though the players are connected
    var o = KioskWatch()
    do { let ok = !o.update(0, stage: .over, people: 2); #expect(ok) }
    #expect(o.left(0, stage: .over) == 60)
    do { let ok = !o.update(30, stage: .over, people: 2); #expect(ok) }
    o.input(30)  // a press on the remote
    do { let ok = !o.update(89, stage: .over, people: 2); #expect(ok) }
    do { let ok = o.update(90, stage: .over, people: 2); #expect(ok) }
    // PLAY AGAIN HERE: the lobby again, the winner card's clock off
    var p = KioskWatch()
    _ = p.update(0, stage: .over, people: 1)
    do { let ok = !p.update(59, stage: .lobby, people: 1); #expect(ok) }
    do { let ok = !p.update(200, stage: .lobby, people: 1); #expect(ok) }

    // the lobby emptied: 15 s
    var l = KioskWatch()
    do { let ok = !l.update(0, stage: .lobby, people: 0); #expect(ok) }
    do { let ok = !l.update(14.9, stage: .lobby, people: 0); #expect(ok) }
    do { let ok = l.update(15, stage: .lobby, people: 0); #expect(ok) }

    // the pitch gone: at once
    var g = KioskWatch()
    do { let ok = g.update(0, stage: .gone, people: 2); #expect(ok) }

    // this TV's connection lost: two minutes, then given up
    var x = KioskWatch()
    do { let ok = !x.update(0, stage: .lost, people: 0); #expect(ok) }
    do { let ok = !x.update(119, stage: .lost, people: 0); #expect(ok) }
    do { let ok = !x.update(119.5, stage: .match, people: 1); #expect(ok) }
    do { let ok = !x.update(120, stage: .lost, people: 0); #expect(ok) }
    do { let ok = x.update(240, stage: .lost, people: 0); #expect(ok) }
  }
}
