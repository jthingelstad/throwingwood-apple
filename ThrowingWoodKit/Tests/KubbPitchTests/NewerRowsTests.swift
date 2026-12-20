import Foundation
import Testing

@testable import KubbPitch

/// A setting the newest engine has and the next game's engine lacks (the web's
/// tests/ui/lobby-newer.test.mjs; docs/ENGINES.md): shown as not on this pitch with the
/// reason, and said to be off for this game while the document holds it on.
struct NewerRowsTests {
  static func rows(_ text: String) throws -> [[JSONNode]] { try JSONNode.parse(text).items.map(\.items) }

  static let newest = """
    [["scene","Scene",[["day","Day"]]],["opening","First turns",[["2-4-6","2-4-6"]]],
     ["stacking","Kubb Stacking",[["off","Off"],["on","On"]]],["set","Kubbs",[["classic","Classic"]]]]
    """
  static let room = """
    [["scene","Scene",[["day","Day"]]],["opening","First turns",[["2-4-6","2-4-6"]]]]
    """

  @Test func anOlderPitchShowsTheNewestsExtraRowOnWhileTheDocumentHoldsItOn() throws {
    let on = PitchController.newerRows(
      newest: try Self.rows(Self.newest), room: try Self.rows(Self.room), held: ["stacking": "on"],
      defaults: ["stacking": "off"], hidden: ["set", "games"])
    #expect(on == [.init(id: "stacking", label: "Kubb Stacking", on: true)])
    let off = PitchController.newerRows(
      newest: try Self.rows(Self.newest), room: try Self.rows(Self.room), held: ["stacking": "off"],
      defaults: ["stacking": "off"], hidden: ["set", "games"])
    #expect(off == [.init(id: "stacking", label: "Kubb Stacking", on: false)])
    let unheld = PitchController.newerRows(
      newest: try Self.rows(Self.newest), room: try Self.rows(Self.room), held: [:],
      defaults: ["stacking": "off"], hidden: ["set", "games"])
    #expect(unheld.map(\.on) == [false])
  }

  @Test func aPitchOnTheNewestHasNoSettingItLacks() throws {
    #expect(
      PitchController.newerRows(
        newest: try Self.rows(Self.newest), room: try Self.rows(Self.newest), held: ["stacking": "on"],
        defaults: ["stacking": "off"], hidden: ["set", "games"]
      ).isEmpty)
  }

  @Test func theWordsAreTheWebs() {
    #expect(LobbyWords.newerValue == "Not on this pitch")
    #expect(LobbyWords.newerNote("3.3") == "Needs every player on version 3.3.")
    #expect(
      LobbyWords.newerOff(["Kubb Stacking"])
        == "Kubb Stacking is off for this game: not every player has the newest Throwing Wood.")
    #expect(
      LobbyWords.newerOff(["Kubb Stacking", "Wind"])
        == "Kubb Stacking and Wind are off for this game: not every player has the newest Throwing Wood.")
  }
}
