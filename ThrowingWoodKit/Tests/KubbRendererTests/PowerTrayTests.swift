import CoreGraphics
import CryptoKit
import Foundation
import Testing
@testable import KubbPitch
@testable import KubbRenderer

/// Power's tray of moves and the aiming of one on the pitch (PowerTray.swift, PowerAim.swift).
@MainActor struct PowerTrayTests {
  static func move(_ id: String, cost: Int, ok: Bool, why: String? = nil, more: String = "") throws -> PowerScore.Move {
    let reason = why.map { #","why":"\#($0)""# } ?? ""
    let raw = #"{"id":"\#(id)","name":"","words":"","kind":"baton","ok":\#(ok),"cost":\#(cost)\#(reason)\#(more)}"#
    return try JSONDecoder().decode(PowerScore.Move.self, from: Data(raw.utf8))
  }

  static func temporary(_ body: (UserDefaults, URL) throws -> Void) throws {
    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    try body(defaults, dir)
  }

  private func offered(_ id: String, _ body: (HandGame) throws -> Void) throws { try Self.offered(id, body) }

  /// One timed throw, and the game run on until something is asked of the player again.
  static func step(_ g: HandGame, _ i: Int) throws {
    if g.canThrow {
      let dial = try #require(g.board.dial.timing), now = Double(i) * 4
      let p = now + dial.back / dial.descent
      for t in [now, p, p + (dial.back + dial.stop) / dial.sweep] {
        try g.down(.space, at: t)
        g.up(.space)
      }
    }
    try g.tick(dt: 0.05, at: Double(i) * 4 + 3)
    if g.board.playing { try g.board.skipPlayback() }
    if g.board.raiseShowing { try g.board.finishRaiseShows() }
    if g.board.raiseIsOurs { _ = try g.board.raise() }
  }

  /// A Power game against the computer at the player's throw with `id` on offer.
  static func offered(_ id: String, _ body: (HandGame) throws -> Void) throws {
    try Self.temporary { defaults, dir in
      let g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .power, seed: 7))
      for i in 1...1500 {
        if g.canThrow {
          if g.power?.moves.contains(where: { $0.ok && $0.id == id }) == true { return try body(g) }
        }
        try step(g, i)
      }
      Issue.record("\(id) never came on offer")
    }
  }

  /// On request: kept games with power to spend, for the look tests on a simulator
  /// (ThrowingWoodUITests/PowerTrayLookTests.swift). `TW_POWER_SCENES` names the folder.
  @Test func keepsGamesToLookAt() throws {
    guard let out = ProcessInfo.processInfo.environment["TW_POWER_SCENES"] else { return }
    let folder = URL(filePath: out)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for (name, id) in [("few", "shield"), ("many", "bomb")] {
      try offered(id) { g in
        try g.pause()
        let file = folder.appending(path: name + ".json")
        try? FileManager.default.removeItem(at: file)
        try FileManager.default.copyItem(at: g.save(.power).file, to: file)
      }
    }
  }

  // MARK: the web's art

  @Test func theArtIsWhatItsListNames() throws {
    let look = try #require(PowerLook.file)
    let folder = try #require(PowerLook.directory)
    var named: Set<String> = ["look.json"]
    for (id, icon) in look.icons {
      named.insert(icon.path)
      let data = try Data(contentsOf: folder.appending(path: icon.path))
      let sum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
      #expect(sum == icon.sha256, "\(id): scripts/vendor-power-art.sh sync writes these, nothing else does")
      #expect(PowerLook.icon(id) != nil)
    }
    #expect(Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)) == named)
    for name in ["ink", "paper", "gold", "row", "rowOff", "rowHeld", "rowWords", "rowSmall", "price", "priceOff",
                 "spendOpen", "tip", "tipWords", "cancel", "area", "pickOk", "pickBad"] {
      #expect(look.colors[name]?.count == 4, "\(name)")
    }
    #expect(look.shade.count == 3 && look.fire.count == 4)
    #expect(PowerLook.tune("pick") > 0 && PowerLook.tune("look") > 0)
  }

  @Test func everyMoveTheEngineSellsHasItsIcon() throws {
    try Self.temporary { defaults, dir in
      let g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .power, seed: 7))
      let ids = try #require(g.power?.moves.map(\.id))
      #expect(ids.count == 8)
      for id in ids { #expect(PowerLook.file?.icons[id] != nil, "\(id)") }
      // one this build does not know shows the bolt
      #expect(PowerLook.icon("something new") != nil)
    }
  }

  // MARK: the tray's order and words

  @Test func whatCanBeBoughtComesFirstThenCheapestFirst() throws {
    let moves = [try Self.move("heal", cost: 380, ok: false), try Self.move("bomb", cost: 220, ok: true),
                 try Self.move("lowg", cost: 60, ok: false), try Self.move("bonus", cost: 120, ok: true),
                 try Self.move("shield", cost: 120, ok: true)]
    #expect(PowerMoves.order(moves).map(\.id) == ["bonus", "shield", "bomb", "lowg", "heal"])
  }

  @Test func aRowSaysWhatIsLeftOrWhyNot() throws {
    #expect(PowerMoves.note(try Self.move("bomb", cost: 220, ok: true), have: 600, can: true) == "leaves 380")
    #expect(PowerMoves.note(try Self.move("bomb", cost: 220, ok: true), have: 600, can: false) == "On your own throw")
    #expect(PowerMoves.note(try Self.move("bomb", cost: 220, ok: false, why: "power"), have: 160, can: true) == "60 more")
    #expect(PowerMoves.note(try Self.move("bomb", cost: 220, ok: false, why: "armed"), have: 600, can: true) == "One move a throw")
    #expect(PowerMoves.note(try Self.move("bonus", cost: 120, ok: false, why: "used"), have: 600, can: true) == "Used up for this turn")
    #expect(PowerMoves.note(try Self.move("heal", cost: 380, ok: false, why: "used"), have: 600, can: true) == "Used up for this game")
    #expect(PowerMoves.why("king", id: "boulder") == "Too close to the king")
    #expect(PowerMoves.why("own", id: "boulder") == "Only in your own half")
    #expect(PowerMoves.why("blocked", id: "boulder") == "A kubb is in the way")
    #expect(PowerMoves.why("anything else", id: "boulder") == "Not right now")
  }

  @Test func theAimSaysWhatToTap() throws {
    #expect(PowerMoves.aim(try Self.move("boulder", cost: 150, ok: true)) == "Tap the pitch to set the boulder")
    #expect(PowerMoves.aim(try Self.move("shield", cost: 120, ok: true)) == "Tap one of your kubbs to shield it")
    #expect(PowerMoves.aim(try Self.move("heal", cost: 380, ok: true)) == "Tap where it should stand")
    #expect(PowerMoves.aim(try Self.move("new", cost: 1, ok: true, more: #","aim":"point""#)) == "Tap a spot on the pitch")
    #expect(PowerMoves.aim(try Self.move("new", cost: 1, ok: true, more: #","aim":"kubb""#)) == "Tap a kubb")
    #expect(PowerMoves.meter(mine: 120, theirs: 40, ready: true) == "Power: you have 120, they have 40. Spend it")
    #expect(PowerMoves.meter(mine: 0, theirs: 40, ready: false) == "Power: you have 0, they have 40.")
  }

  @Test(arguments: ["sv", "de", "es", "da", "fr", "nl"])
  func theTraysWordsAreInEveryLanguage(_ tag: String) throws {
    let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "Sources/KubbPitch/Screens/\(tag).lproj/Screens.strings")
    let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
    for key in ["leaves {0}", "{0} more", "{0}. Try again", "On your own throw", "Power moves", "Spend", "Close", "Cancel",
                "Tap the pitch to set the boulder", "Tap one of your kubbs to shield it", "Tap where it should stand",
                "Only in your own half", "Too close to the king", "A kubb is in the way", "Not there",
                "Power: you have {0}, they have {1}.{2}"] {
      #expect(table[key]?.isEmpty == false, "\(key) in \(tag)")
    }
  }

  // MARK: where a touch lands

  @Test func aKubbIsRingedWhereItIsDrawnAndTheNearestIsChosen() throws {
    let targets = #","aim":"kubb","targets":[{"kubb":"a1","x":-2,"y":0},{"kubb":"a2","x":-1,"y":0},{"kubb":"gone","x":1.5,"y":0}]"#
    let move = try Self.move("shield", cost: 120, ok: true, more: targets)
    let piece = try JSONDecoder().decode(Piece.self, from: Data(#"{"id":"a2","kind":"kubb","x":-0.8,"y":0.4,"z":0.15,"qw":1,"qx":0,"qy":0,"qz":0}"#.utf8))
    let spots = PowerSpots(move, frame: "A", shown: "A", items: [piece])
    #expect(spots.area == nil && !spots.turned)
    #expect(spots.kubbs == [.init(id: "a1", x: -2, y: 0), .init(id: "a2", x: -0.8, y: 0.4), .init(id: "gone", x: 1.5, y: 0)])
    // 100 pt a metre, straight down
    let project: (PowerSpots.Kubb) -> CGPoint? = { CGPoint(x: 300 + $0.x * 100, y: 700 - $0.y * 100) }
    #expect(spots.kubb(at: CGPoint(x: 110, y: 690), reach: 46, project: project)?.id == "a1")
    #expect(spots.kubb(at: CGPoint(x: 200, y: 680), reach: 46, project: project)?.id == "a2")
    #expect(spots.kubb(at: CGPoint(x: 300, y: 400), reach: 46, project: project) == nil)
    // seen from the other end, a place the engine gave is turned half round
    let turned = PowerSpots(move, frame: "B", shown: "A")
    #expect(turned.turned && turned.kubbs.first == .init(id: "a1", x: 2, y: 8))
    #expect(!PowerSpots(move, frame: "B", shown: "B").turned)
  }

  @Test func aSpotIsFreeInsideTheAreaAndClearOfWhatItKeeps() throws {
    let area = #","aim":"point","targets":{"x0":-2.25,"x1":2.25,"y0":0.25,"y1":4,"r":0.35,"keep":[{"x":0,"y":4,"r":1},{"x":1,"y":0.3,"r":0.055}]}"#
    let move = try Self.move("boulder", cost: 150, ok: true, more: area)
    let spots = PowerSpots(move, frame: "A", shown: "A")
    let a = try #require(spots.area)
    #expect(a.ok(0, 2) && a.ok(-2.2, 0.3))
    #expect(!a.ok(0, 3) && !a.ok(1.2, 0.5) && !a.ok(0, 4.2) && !a.ok(-2.4, 1))
    #expect(spots.sent(1.2345, 2.5049) == CGPoint(x: 1.23, y: 2.5))
    #expect(spots.steps().count < 15 && spots.steps().allSatisfy { a.ok($0.x, $0.y) })
    // Team B's half, as the whole pitch shows it from Team A's end
    let far = PowerSpots(move, frame: "B", shown: "A")
    let b = try #require(far.area)
    #expect(b.x0 == -2.25 && b.x1 == 2.25 && b.y0 == 4 && b.y1 == 7.75)
    #expect(b.keep.first == .init(x: 0, y: 4, r: 1.35))
    #expect(far.sent(1, 7) == CGPoint(x: -1, y: 1))
  }

  /// The web's pitch camera: the whole pitch, the far kubbs' tops and some sky are on the
  /// screen, clear of the score and the edges, and a touch on the ground goes back to where
  /// it was drawn.
  @Test(arguments: [CGSize(width: 393, height: 852), CGSize(width: 852, height: 393), CGSize(width: 1024, height: 1366),
                    CGSize(width: 1366, height: 1024), CGSize(width: 1920, height: 1080)])
  func theWholePitchFitsTheScreen(_ size: CGSize) throws {
    let safe = ScreenInsets(top: 59, left: 0, bottom: 34, right: 0)
    let scene = PitchScene(surface: .grass, set: "classic", items: [], look: "forge")
    let camera = try #require(WholePitch.camera(size: size, safe: safe, scene: scene))
    #expect(camera.kind == WholePitch.kind && camera.fitted)
    // level, behind the middle of the baseline
    #expect(camera.px == 0 && camera.fz == 0 && camera.py <= -WholePitch.backMin && camera.pz >= WholePitch.low)
    let projection = scene.projection(size, camera)
    let inside = CGRect(x: WholePitch.side - 0.5, y: safe.top - 0.5, width: size.width - 2 * WholePitch.side + 1,
                        height: size.height - safe.top - safe.bottom - WholePitch.bottom + 1)
    for corner in [V3(-2.8, -0.3, 0), V3(2.8, -0.3, 0), V3(-2.8, 8.3, 0.3), V3(2.8, 8.3, 0.3)] {
      #expect(inside.contains(try #require(projection.project(corner))), "\(corner) on \(size)")
    }
    let near = try #require(projection.project(V3(0, 0, 0))), far = try #require(projection.project(V3(0, 8, 0)))
    #expect(near.y > far.y && far.y > safe.top + min(WholePitch.top, size.height * 0.3) - 1)
    let drawn = try #require(projection.project(V3(1.2, 2.5, 0)))
    let back = try #require(projection.ground(drawn))
    #expect(abs(back.x - 1.2) < 1e-6 && abs(back.y - 2.5) < 1e-6)
    // the same screen gives the same camera
    #expect(WholePitch.camera(size: size, safe: safe, scene: scene)?.f == camera.f)
  }

  // MARK: the game under it

  @Test func noThrowStartsWhileAMoveIsAimedAndTheWholePitchShows() throws {
    try offered("shield") { g in
      let move = try #require(g.power?.moves.first { $0.id == "shield" })
      let pick = PowerPick()
      // the tray out: no throw starts, and back puts it away
      pick.show(g)
      #expect(pick.open && g.spotting && !g.canThrow && g.canSpend)
      #expect(pick.back(g) && !pick.open && g.canThrow && !pick.back(g))
      pick.show(g)
      pick.begin(move, in: g)
      #expect(pick.aiming && pick.id == "shield" && !pick.open && g.spotting && !g.canThrow && g.canSpend)
      let size = CGSize(width: 393, height: 852), safe = ScreenInsets(top: 59, bottom: 34)
      g.board.whole = WholePitch.camera(size: size, safe: safe, scene: g.board.scene)
      #expect(g.board.shownCamera.kind == WholePitch.kind && !g.board.wideOn)
      // each kubb that may be shielded is on the screen, and a touch on it names it
      let spots = PowerSpots(move, frame: try #require(g.power?.frame), shown: g.board.scene.frameSide ?? "A", items: g.board.scene.items)
      let projection = g.board.scene.projection(size, g.board.shownCamera)
      #expect(!spots.kubbs.isEmpty && spots.kubbs.allSatisfy { $0.y < 4 })
      for kubb in spots.kubbs {
        let p = try #require(projection.project(V3(kubb.x, kubb.y, 0.08)))
        #expect(CGRect(origin: .zero, size: size).contains(p))
        #expect(spots.kubb(at: p, reach: PowerLook.tune("pick")) { projection.project(V3($0.x, $0.y, 0.08)) } == kubb)
      }
      let before = try #require(g.power?.power["A"])
      try g.buy("shield", kubb: spots.kubbs[0].id)
      #expect(g.power?.power["A"] == before - move.cost)
      // Cancel, or back, while a move is aimed: the tray again
      pick.begin(move, in: g)
      #expect(pick.back(g) && pick.open && !pick.aiming && g.spotting)
      pick.close(g)
      pick.end(g)
      #expect(!pick.aiming && !g.spotting && g.board.whole == nil && g.board.shownCamera.kind == nil && g.canThrow)
    }
  }

  @Test func aBoulderGoesWhereThePitchWasTappedAndARefusalSaysWhy() throws {
    try offered("boulder") { g in
      let move = try #require(g.power?.moves.first { $0.id == "boulder" })
      let spots = PowerSpots(move, frame: try #require(g.power?.frame), shown: "A", items: g.board.scene.items)
      let area = try #require(spots.area)
      let before = try #require(g.power?.power["A"])
      // on the king: the engine refuses, and says why
      #expect(throws: (any Error).self) { try g.buy("boulder", at: spots.sent(0, 3.9)) }
      #expect(g.refusal == "king" && g.power?.power["A"] == before)
      #expect(throws: (any Error).self) { try g.buy("boulder", at: spots.sent(0, 6)) }
      #expect(g.refusal == "own")
      let free = try #require(spots.steps().first)
      #expect(area.ok(free.x, free.y))
      try g.buy("boulder", at: spots.sent(free.x, free.y))
      #expect(g.refusal == nil && g.power?.power["A"] == before - move.cost)
    }
  }
}
