import CoreGraphics
import Foundation
import Testing
@testable import KubbPitch
@testable import KubbRenderer

/// Power's moves on the pitch and its moments over it (PowerMarks.swift, PowerMoments.swift).
private func bitmap(_ w: Int, _ h: Int) -> CGContext {
  CGContext(
    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

@MainActor struct PowerMarksTests {
  private func event(_ raw: String) throws -> PowerEvent { try JSONDecoder().decode(PowerEvent.self, from: Data(raw.utf8)) }
  private func score(_ more: String) throws -> PowerScore {
    let raw = #"{"moves":[],"power":{"A":0,"B":0},"cap":600,"frame":"A"\#(more)}"#
    return try JSONDecoder().decode(PowerScore.self, from: Data(raw.utf8))
  }

  @Test func anEmptyListFromTheEngineIsRead() throws {
    // a Lua table with nothing in it has no kind: the engine writes {} for it
    let none = try score(#","effects":{},"events":{}"#)
    #expect(none.effects?.list == [] && none.events?.list == [])
    #expect(PowerMarks(none, turn: 1, was: nil, first: true)?.isEmpty == true)
    #expect(PowerMarks(nil, turn: 1, was: nil, first: true) == nil)
    let some = try score(#","effects":[{"id":1,"move":"shield","side":"A","starts":2,"ends":2,"kubb":"k3"}],"events":[{"kind":"buy","side":"A","move":"shield","cost":120}]"#)
    #expect(some.effects?.list.first?.kubb == "k3" && some.events?.list.first?.cost == 120)
    #expect(PowerMarks(some, turn: 1, was: nil, first: true)?.shields == [.init(kubb: "k3", x: nil, y: nil)])
  }

  @Test func aBoulderIsMarkedUntilItsTurnThenComesDown() throws {
    let view = try score(#","effects":[{"id":4,"move":"boulder","side":"A","starts":3,"ends":3,"x":1,"y":2,"r":0.354}],"boulder":{"r":0.354,"hx":0.25,"hy":0.25,"hz":0.22}"#)
    // bought on turn 2: only its place is marked
    let marked = try #require(PowerMarks(view, turn: 2, was: nil, first: false))
    #expect(marked.rock?.up == false && marked.rock?.half == 0.25 && marked.rock?.age == nil)
    // the other side's turn: it comes down from over the floor, and lands
    var up = try #require(PowerMarks(view, turn: 3, was: marked, first: false))
    #expect(up.rock?.up == true && up.rock?.age == 0 && up.moments.map(\.kind) == ["landed"])
    #expect(up.rock?.lift(reduced: false) == PowerMarks.drop && up.rock?.lift(reduced: true) == 0)
    var moved = up.tick(0.1)
    #expect(moved)
    let part = try #require(up.rock?.lift(reduced: false))
    #expect(part > 0 && part < PowerMarks.drop)
    // a later view of the same boulder does not drop it again
    #expect(PowerMarks(view, turn: 3, was: up, first: false)?.rock?.age == up.rock?.age)
    moved = up.tick(0.3)
    #expect(moved && up.rock?.lift(reduced: false) == 0)
    // the dust goes, and then nothing changes
    moved = up.tick(1)
    #expect(moved && up.moments.isEmpty)
    moved = up.tick(0.1)
    #expect(!moved)
    // a game opened with it standing: no drop
    #expect(PowerMarks(view, turn: 3, was: nil, first: true)?.rock?.age == nil)
    // seen from the other end the place is turned back to Team A's
    let back = try JSONDecoder().decode(PowerScore.self, from: Data(#"{"moves":[],"power":{"A":0,"B":0},"cap":600,"frame":"B","effects":[{"id":4,"move":"boulder","side":"A","starts":3,"ends":3,"x":-1,"y":6}]}"#.utf8))
    // the other side buys its own while this one stands: both are kept, one standing, one marked
    let both = try score(#","effects":[{"id":4,"move":"boulder","side":"A","starts":3,"ends":3,"x":1,"y":2,"r":0.354},{"id":5,"move":"boulder","side":"B","starts":4,"ends":4,"x":-1,"y":6,"r":0.354}]"#)
    let two = try #require(PowerMarks(both, turn: 3, was: up, first: false))
    #expect(two.rocks.map(\.id) == [4, 5] && two.rocks.map(\.up) == [true, false] && two.moments.isEmpty)
    let later = try #require(PowerMarks(both, turn: 4, was: two, first: false))
    #expect(later.rocks.map(\.up) == [true, true] && later.rocks[1].age == 0 && later.moments.map(\.kind) == ["landed"])
    let turned = try #require(PowerMarks(back, turn: 3, was: nil, first: true)?.rock)
    #expect(turned.x == 1 && turned.y == 2)
  }

  @Test func aShieldThatStoppedABatonFliesApartAndAHealedKubbStands() throws {
    let shielded = try score(#","totals":{"A":{"earned":10,"spent":120},"B":{"earned":0,"spent":0}},"effects":[{"id":1,"move":"shield","side":"A","starts":2,"ends":2,"kubb":"k3"}],"events":[{"kind":"buy","side":"A","move":"shield","cost":120},{"kind":"effect","id":1,"move":"shield","side":"A","kubb":"k3"}]"#)
    let was = try #require(PowerMarks(shielded, turn: 1, was: nil, first: true))
    // (a purchase's own effect is no end)
    #expect(PowerMarks(shielded, turn: 1, was: PowerMarks(try score(""), turn: 1, was: nil, first: true), first: false)?.moments.isEmpty == true)
    let hit = try score(#","totals":{"A":{"earned":10,"spent":120},"B":{"earned":5,"spent":0}},"effects":{},"events":[{"kind":"earn","side":"B","amount":5,"why":"baton"},{"kind":"effect","move":"shield","side":"A","kubb":"k3","t":1.2}]"#)
    var after = try #require(PowerMarks(hit, turn: 2, was: was, first: false))
    #expect(after.shields.isEmpty && after.moments == [.init(kind: "broke", kubb: "k3", x: nil, y: nil, r: nil)])
    // the same view again shows it once
    #expect(PowerMarks(hit, turn: 2, was: after, first: false)?.moments.count == 1)
    var moved = after.tick(0.5)
    #expect(moved && after.moments.count == 1)
    moved = after.tick(0.5)
    #expect(moved && after.moments.isEmpty)
    let healed = try score(#","totals":{"A":{"earned":10,"spent":500},"B":{"earned":5,"spent":0}},"events":[{"kind":"buy","side":"A","move":"heal","cost":380},{"kind":"effect","move":"heal","side":"A","kubb":"k2","x":1,"y":0}]"#)
    #expect(PowerMarks(healed, turn: 3, was: after, first: false)?.moments.map(\.kind) == ["stood"])
  }

  @Test func aBoughtShieldAndBoulderAreOnThePitchAndTheMap() throws {
    try PowerTrayTests.offered("shield") { g in
      let move = try #require(g.power?.moves.first { $0.id == "shield" })
      let spots = PowerSpots(move, frame: try #require(g.power?.frame), shown: g.board.scene.frameSide ?? "A", items: g.board.scene.items)
      #expect(g.board.scene.marks?.isEmpty == true)
      try g.buy("shield", kubb: spots.kubbs[0].id)
      #expect(g.board.scene.marks?.shields.first?.kubb == spots.kubbs[0].id)
      #expect(g.power?.events?.list.contains { $0.kind == "buy" && $0.move == "shield" && $0.side == "A" } == true)
      // drawn without a fault, on the pitch and on the small map
      let size = CGSize(width: 393, height: 852)
      let camera = g.board.shownCamera
      func pixels(_ scene: PitchScene) throws -> Data {
        let ctx = bitmap(393, 852)
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        PitchRenderer.draw(in: ctx, size: size, camera: camera, scene: scene)
        scene.drawMap(in: ctx, rect: CGRect(x: 300, y: 100, width: 70, height: 100))
        return try #require(ctx.makeImage()?.dataProvider?.data) as Data
      }
      var bare = g.board.scene
      bare.marks = nil
      #expect(try pixels(g.board.scene) != pixels(bare))
    }
    try PowerTrayTests.offered("boulder") { g in
      let move = try #require(g.power?.moves.first { $0.id == "boulder" })
      let spots = PowerSpots(move, frame: try #require(g.power?.frame), shown: "A", items: g.board.scene.items)
      let free = try #require(spots.steps().first)
      try g.buy("boulder", at: spots.sent(free.x, free.y))
      let rock = try #require(g.board.scene.marks?.rock)
      #expect(!rock.up && abs(rock.x - free.x) < 0.011 && abs(rock.y - free.y) < 0.011)
      #expect(g.board.scene.items.allSatisfy { $0.id != "boulder" })
      // it stands once the other side's turn has come
      for i in 2000...2400 {
        if g.board.scene.marks?.rock?.up == true || g.board.scene.marks?.rock == nil { break }
        try PowerTrayTests.step(g, i)
      }
      #expect(g.board.scene.marks?.rock?.up == true)
    }
  }

  @Test func aThrowsEarningsAreSaidOnceEachAndTheLastOfSeveralSaysHowMany() throws {
    let events = try [
      #"{"kind":"earn","side":"A","amount":20,"why":"field","kubb":"k1"}"#, #"{"kind":"earn","side":"A","amount":20,"why":"field","kubb":"k2"}"#,
      #"{"kind":"earn","side":"B","amount":10,"why":"lost","kubb":"k1"}"#, #"{"kind":"earn","side":"A","amount":0,"why":"baton"}"#,
      #"{"kind":"earn","side":"A","amount":20,"why":"extra"}"#, #"{"kind":"buy","side":"B","move":"bandit","cost":280}"#,
    ].map(event)
    let amounts = PowerPay.amounts(events)
    #expect(amounts.map(\.text) == ["+20", "+20", "+10", "DOUBLE +20"])
    #expect(amounts.map(\.under) == [false, false, true, false])
    #expect(amounts.map(\.big) == [false, false, false, true])
    #expect(amounts[0].size == 32 && amounts[2].size == 25 && amounts[3].size == 42)
    #expect(PowerPay.size(50) == 46 && PowerPay.size(30) == 37)
    #expect(PowerPay.multi(1) == "" && PowerPay.multi(3) == "TRIPLE" && PowerPay.multi(4) == "FOUR DOWN" && PowerPay.multi(7) == "7 DOWN")
  }

  @Test func anAmountStandsOverWhatPaidItThenFliesToTheMeter() throws {
    let from = CGPoint(x: 200, y: 400), to = CGPoint(x: 30, y: 600)
    let rise = PowerLook.tune("rise"), fly = PowerLook.tune("fly")
    #expect(rise > 0 && fly > 0)
    let stood = try #require(PowerPay.flight(rise * 0.9, from: from, to: to, reduced: false))
    #expect(stood.at.x == from.x && abs(stood.at.y - (from.y - 8)) < 0.01)
    let half = try #require(PowerPay.flight(rise + fly / 2, from: from, to: to, reduced: false))
    #expect(half.at.x < from.x && half.at.x > to.x && half.scale < stood.scale)
    #expect(PowerPay.flight(rise + fly, from: from, to: to, reduced: false) == nil)
    #expect(PowerPay.flight(-0.1, from: from, to: to, reduced: false) == nil)
    // reduced motion: it stands where it was paid, then goes
    #expect(PowerPay.flight(rise + fly * 0.9, from: from, to: to, reduced: true)?.at.x == from.x)
  }

  @Test func aPurchaseIsCalledOutYoursByWhatItDoesTheirsByWhatItCost() throws {
    let moves = #"[{"id":"bandit","name":"Baton Bandit","words":"Their next turn has one baton fewer, yours one more.","kind":"turn","ok":false,"cost":280},{"id":"bomb","name":"Bomb Baton","words":"Goes off where it stops.","kind":"baton","ok":false,"cost":220}]"#
    func view(_ events: String, armed: String = "null") throws -> PowerScore {
      try JSONDecoder().decode(PowerScore.self, from: Data(#"{"moves":\#(moves),"power":{"A":0,"B":0},"cap":600,"frame":"A","armed":\#(armed),"events":\#(events)}"#.utf8))
    }
    let size = CGSize(width: 393, height: 852)
    let moments = PowerMoments()
    moments.release(try view(#"[{"kind":"buy","side":"B","move":"bandit","cost":280}]"#), me: "A", size: size, tall: true, low: false, name: { $0 == "B" ? "Beginner Bot" : nil }) { _ in nil }
    #expect(moments.call?.small == "Beginner Bot spent 280" && moments.call?.name == "Baton Bandit" && moments.call?.side == "B")
    moments.release(try view(#"[{"kind":"buy","side":"A","move":"bandit","cost":280}]"#), me: "A", size: size, tall: true, low: false, name: { _ in nil }) { _ in nil }
    #expect(moments.call?.small == "Their next turn has one baton fewer, yours one more." && moments.call?.side == "A")
    // a move that rides the baton is shown on the baton, not called out
    let before = moments.call
    moments.release(try view(#"[{"kind":"buy","side":"A","move":"bomb","cost":220}]"#, armed: #""bomb""#), me: "A", size: size, tall: true, low: false, name: { _ in nil }) { _ in nil }
    #expect(moments.call == before)
    // amounts of one place stand over one another, inside the screen
    moments.release(
      try view(#"[{"kind":"earn","side":"A","amount":20,"why":"field","kubb":"k1"},{"kind":"earn","side":"A","amount":20,"why":"extra"}]"#), me: "A", size: size,
      tall: true, low: false, name: { _ in nil }) { _ in CGPoint(x: 380, y: 300) }
    #expect(moments.flights.count == 2)
    #expect(moments.flights[0].from.y > moments.flights[1].from.y && moments.flights.allSatisfy { $0.from.x <= size.width - 70 })
    #expect(moments.flights[1].start > moments.flights[0].start)
  }

  /// A see-through trail is one ribbon: stretches share an edge, so none is painted twice.
  @Test func aTrailIsOneRibbon() {
    func at(_ x: Double, _ y: Double) -> Ribbon.Point { .init(CGPoint(x: x, y: y), half: 2) }
    let ages = [0.5, 0.4, 0.3, 0.2, 0.1]
    let line = [at(0, 0), at(10, 0), at(20, 5), at(20, 5), at(30, 20)]
    let parts = Ribbon.stretches(line, ages: ages).map(\.0)
    #expect(parts.count == 4)
    for (was, now) in zip(parts, parts.dropFirst()) { #expect(now[0] == was[1] && now[3] == was[2]) }
    // the old end goes, and a point behind the camera leaves a gap
    #expect(Ribbon.stretches(line, ages: ages.map { $0 + 0.1 }).count == 3)
    #expect(Ribbon.stretches([at(0, 0), nil, at(9, 9), at(12, 9)], ages: [0, 0, 0, 0]).count == 1)
  }
}
