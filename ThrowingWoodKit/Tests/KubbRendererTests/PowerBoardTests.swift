import CoreGraphics
import Foundation
import Testing
@testable import KubbPitch
@testable import KubbRenderer

@MainActor struct PowerBoardTests {
  static let names = ["A": "Ada Birch", "B": "Beginner Bot"]
  static func power(best: String = "{}") throws -> PowerScore {
    try JSONDecoder().decode(PowerScore.self, from: Data(#"""
    {"moves":[{"id":"bomb","name":"Bomb Baton","words":"Blows up where it stops","kind":"baton","ok":true,"cost":200}],
     "power":{"A":240,"B":90},"cap":600,"frame":"A",
     "totals":{"A":{"earned":420,"spent":200,"by":{}},"B":{"earned":180,"spent":0,"by":{}},"best":\#(best)}}
    """#.utf8))
  }

  @Test func theBestMoveIsSaidOnlyWhenItTookMoreThanOne() throws {
    func words(_ best: String, me: String?) throws -> String? {
      PowerWords.best(try Self.power(best: best).totals?.best, me: me) { Self.names[$0] ?? "" }
    }
    #expect(try words("{}", me: "A") == nil)
    #expect(try words(#"{"move":"bomb","side":"A","felled":1}"#, me: "A") == nil)
    #expect(try words(#"{"move":"bomb","side":"A","felled":4}"#, me: "A") == "Your best move took 4 kubbs")
    #expect(try words(#"{"move":"bomb","side":"B","felled":3}"#, me: "A") == "Beginner Bot's best move took 3 kubbs")
    #expect(try words(#"{"move":"bomb","side":"A","felled":4}"#, me: nil) == "Ada Birch's best move took 4 kubbs")
  }

  @Test func howItEndedUsesTheShownNames() {
    let said = ["A": "You", "B": "Computer"]
    func how(_ line: String) -> String? { PowerWords.how(["Best move: x", line], said: said) { Self.names[$0] ?? "" } }
    #expect(how("Computer's bomb took the king too soon") == "Beginner Bot's bomb took the king too soon")
    #expect(how("You's bomb took the king") == "Ada Birch's bomb took the king")
    #expect(how("You resigned") == "Ada Birch resigned")
    #expect(how("Computer: 40 power, 0 moves") == nil)
  }

  @Test func theEngineSaysItsLinesAndTotalsWhenAGameEnds() throws {
    let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let defaults = try #require(UserDefaults(suiteName: dir.lastPathComponent))
    defaults.set(true, forKey: HandGame.learned)
    let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
    try game.begin(.init(mode: .power, seed: 7))
    #expect(game.board.need?.standing == ["A": 5, "B": 5])
    try game.board.resign()
    let need = try #require(game.board.need)
    #expect(PowerWords.how(need.lines, said: need.teams ?? [:]) { $0 } == "A resigned")
    #expect(game.power?.totals?["A"]?.earned == 0 && game.power?.totals?["B"]?.spent == 0)
  }

  static func baton(_ x: Double, _ y: Double) -> Piece {
    Piece(id: "baton1", kind: "baton", team: nil, x: x, y: y, z: 0.02, qw: 1, qx: 0, qy: 0, qz: 0)
  }

  @Test func aBombGoesOffOnceWhereTheBatonLies() {
    var blasts = PowerBlasts()
    blasts.watch(.init(t: 1.5, r: 0.8), ids: ["baton1"])
    blasts.observe([Self.baton(0.5, 6)], 1.4, turned: false)
    #expect(blasts.list.isEmpty)
    // Team B's view of the pitch: the mark stays where it is when the view turns
    blasts.observe([Self.baton(0.5, 6)], 1.5, turned: true)
    blasts.observe([Self.baton(0.5, 6)], 1.6, turned: true)
    #expect(blasts.list.count == 1)
    let mark = blasts.list[0]
    #expect(mark.x == -0.5 && mark.y == 2 && mark.r == 0.8)
    #expect(mark.place(turned: true).x == 0.5 && mark.place(turned: true).y == 6)
    // burning, burning, then only the scorch is left
    let burning = [1.0, 1, 1].map { blasts.tick($0) }
    #expect(burning == [true, true, false])
    #expect(blasts.list.count == 1)
    _ = blasts.tick(PowerBlast.scorch)
    #expect(blasts.list.isEmpty)
  }
  @Test func aThrowWithNoBombLeavesNothing() {
    var blasts = PowerBlasts()
    blasts.watch(nil, ids: ["baton1"])
    blasts.observe([Self.baton(0, 6)], 9, turned: false)
    #expect(blasts.list.isEmpty)
  }
}
