import Foundation
import Testing

@testable import KubbRenderer

/// The words for a pitch or a match on an engine this build does not carry
/// (VersionWords.swift): the web's, plain, never naming a version.
struct VersionWordsTests {
  let names = ["me": "Ada", "bo": "Bo", "cy": "Cy", "di": "Di"]
  func line(missing: [String], players: [String], newer: Set<String> = [], host: Bool = false) -> String {
    VersionWords.lobby(
      missing: missing, you: "me", players: players, host: host, isNewer: { newer.contains($0) },
      name: { names[$0] ?? "Someone" })
  }

  /// Kindly (the web's src/net/update-words.js, its docs/VERSIONS.md "What a pitch says"):
  /// the host hears who needs to update, by the lobby's names; everyone else that a player
  /// does; the player whose app is behind is told to update, with UPDATE.
  @Test func eachSideIsToldKindlyWhoUpdates() {
    #expect(
      line(missing: ["bo"], players: ["bo"], host: true)
        == "Bo needs to update Throwing Wood before this pitch can start.")
    #expect(
      line(missing: ["bo", "cy"], players: ["bo", "cy", "di"], host: true)
        == "Bo and Cy need to update Throwing Wood before this pitch can start.")
    #expect(
      line(missing: ["bo"], players: ["bo"])
        == "A player here needs to update Throwing Wood before this pitch can start.")
    #expect(
      line(missing: ["bo", "cy"], players: ["bo", "cy", "di"])
        == "Some players here need to update Throwing Wood before this pitch can start.")
    // this device is the odd one out among newer players: it updates
    #expect(line(missing: ["me"], players: ["bo"], newer: ["bo"]) == VersionWords.needsNewest)
    #expect(
      VersionWords.needsNewest
        == "This pitch needs the newest version of Throwing Wood. Update Throwing Wood to keep playing with friends.")
    #expect(VersionWords.asksToUpdate(VersionWords.needsNewest))
    // the host on an older engine leaves this device out: a player needs to update
    #expect(
      line(missing: ["me"], players: ["bo"])
        == "A player here needs to update Throwing Wood before this pitch can start.")
    #expect(!VersionWords.asksToUpdate(line(missing: ["me"], players: ["bo"])))
    // a newer player while this device has the room's engine: update, or they watch
    #expect(
      line(missing: ["bo"], players: ["bo"], newer: ["bo"])
        == "Bo has a newer version of Throwing Wood than this app. Update Throwing Wood to keep playing with friends. Until then, Bo can watch.")
    #expect(VersionWords.asksToUpdate(line(missing: ["bo"], players: ["bo"], newer: ["bo"])))
    #expect(VersionWords.another(["Bo"]) == "Bo needs to update Throwing Wood before this pitch can start.")
    #expect(VersionWords.names(["Ada", "Bo", "Cy"]) == "Ada, Bo and Cy")
    #expect(!VersionWords.asksToUpdate(nil))
  }

  @Test func noLineNamesAVersionOrAFault() {
    let all = [
      VersionWords.oldMatch, VersionWords.oldSave, VersionWords.needsNewest, VersionWords.older(["Bo"], host: true),
      VersionWords.older(["Bo"], host: false), VersionWords.newer(["Bo"]), VersionWords.another(["Bo"]),
      VersionWords.cardText(newer: true), VersionWords.cardText(newer: false),
      UpdateWords.available, UpdateWords.onlineTitle, UpdateWords.onlineText, UpdateWords.keepTitle,
      UpdateWords.keepText,
    ]
    for text in all {
      #expect(text.firstMatch(of: /\d+\.\d+/) == nil, "\(text)")
      #expect(!text.contains("reload"), "\(text)")
      for word in ["deprecated", "unsupported", "engine", "must", "fault", "build"] {
        #expect(!text.lowercased().contains(word), "\(text)")
      }
    }
    #expect(
      VersionWords.oldMatch
        == "This match was made on an older version of the game and can no longer be replayed.")
    #expect(
      VersionWords.oldSave
        == "This match was made on an older version of the game and can no longer be continued.")
    #expect(
      VersionWords.cardText(newer: false)
        == "This match is on an older version of Throwing Wood, which this app no longer plays. You can watch it, and play the next one once everyone has updated.")
  }

  /// The three states' words (UpdateCards.swift), each a sentence or two, with UPDATE.
  @Test func theUpdateWords() {
    #expect(UpdateWords.available == "A new version is out.")
    #expect(UpdateWords.onlineTitle == "Update to play online")
    #expect(
      UpdateWords.onlineText
        == "This version of Throwing Wood can no longer play online. Update Throwing Wood to keep playing with friends. You can still play a bot and practice.")
    #expect(UpdateWords.keepTitle == "Update to keep playing")
    #expect(UpdateWords.keepText == "This version of Throwing Wood is too old to play. Update to keep playing.")
    #expect(UpdateWords.button == "UPDATE")
  }

  /// The card over a pitch match on an engine this app lacks is the web's contract word
  /// `update.olderMatch` for an app that can watch it (contract/words.json, vendored in
  /// KubbPitchTests/Fixtures by scripts/vendor-words.sh).
  @Test func theOlderMatchCardIsTheContracts() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appending(path: "../KubbPitchTests/Fixtures/words.json").standardized
    let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let update = try #require(object["update"] as? [String: Any])
    let olderMatch = try #require(update["olderMatch"] as? [String: Any])
    let cases = try #require(olderMatch["cases"] as? [[String: Any]])
    let app = try #require(
      cases.first {
        let args = $0["args"] as? [Any] ?? []
        return args.first as? String == "app" && args.last as? Bool == true
      })
    #expect(app["text"] as? String == VersionWords.cardText(newer: false))
  }
}
