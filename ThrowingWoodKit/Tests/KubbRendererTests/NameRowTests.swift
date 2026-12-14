import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// The name row (NameRow.swift, the web's src/ui/name-row.js) and the device's name
/// (PlayerName.swift, the web's src/game/player-name.js).
@MainActor struct NameRowTests {
  func names() throws -> Names { Names(engine: try Engine(appVersion: "test")) }
  private func defaults(_ values: [String: String] = [:]) -> UserDefaults {
    let name = "names-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    for (k, v) in values { d.set(v, forKey: k) }
    return d
  }

  // MARK: the device's name

  /// The first run rolls a generated name and keeps it at once.
  @Test func aFirstRunRollsAName() throws {
    let n = try names(), d = defaults()
    let name = PlayerName.load(d, names: n)
    #expect(n.valid(.player, name).ok && d.string(forKey: PlayerName.key) == name)
    #expect(PlayerName.load(d, names: n) == name)  // kept
  }

  /// A typed name from before is never shown: replaced on load by a rolled one. The solo
  /// card's old name is dropped unread. A default is not the device's name either.
  @Test func aTypedNameFromBeforeIsReplaced() throws {
    let n = try names()
    for typed in ["Ada", "You", "Player 1", "mighty maple", ""] {
      let d = defaults([PlayerName.key: typed, "solo.name": "Ada"])
      let name = PlayerName.load(d, names: n)
      #expect(name != typed && n.valid(.player, name).ok, "\(typed)")
      #expect(d.string(forKey: PlayerName.key) == name && d.string(forKey: "solo.name") == nil)
    }
    let kept = defaults([PlayerName.key: "Mighty Maple"])
    #expect(PlayerName.load(kept, names: n) == "Mighty Maple")
  }

  /// Only a generated name is kept; anything else leaves the kept one.
  @Test func onlyAGeneratedNameIsKept() throws {
    let n = try names(), d = defaults([PlayerName.key: "Mighty Maple"])
    #expect(PlayerName.store("Lucky Larch", in: d, names: n) == "Lucky Larch")
    #expect(PlayerName.store("Ada", in: d, names: n) == "Lucky Larch")
    #expect(d.string(forKey: PlayerName.key) == "Lucky Larch")
  }

  // MARK: the row

  /// The words VoiceOver reads: the row and its CHANGE (2.1.2, the Names board).
  @Test func theRowSpeaksItsWords() throws {
    let row = NameRowModel(names: try names(), kind: .player, text: "Mighty Maple", label: "Your name")
    #expect(row.text == "Mighty Maple" && row.changeLabel == "Change your name")
    let shared = NameRowModel(names: try names(), kind: .player, text: "Mighty Maple", label: "Name on the replay")
    #expect(shared.changeLabel == "Change name on the replay")
    let team = NameRowModel(names: try names(), kind: .team, text: "The Lumberjacks", label: "Team A's name")
    #expect(team.changeLabel == "Change Team A's name")
    #expect(team.picker().prefix == "The" && team.picker().parts.words == ["Lumberjacks"])
  }

  /// No KEEP: the model has no locks, and the app's row draws none (the owner,
  /// 2026-11-21: "KEEP goes from the name row").
  @Test func theRowHasNoKeep() throws {
    let source = try String(
      contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "../../Sources/KubbRenderer/NameRow.swift").standardized, encoding: .utf8)
    for gone in ["locks", "toggleLock", "lockTitle", "KEPT"] { #expect(!source.contains(gone), "\(gone)") }
    let app = try String(
      contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "../../../ThrowingWood/Settings.swift").standardized, encoding: .utf8)
    for gone in ["KEEP", "KEPT", "Picker(", "Menu {"] { #expect(!app.contains(gone), "Settings.swift keeps \(gone)") }
  }

  /// CHANGE's picker starts on the row's name; SAVE takes the picked name, said and
  /// passed on; CANCEL (the picker dropped) changes nothing.
  @Test func changeSavesThePickedNameAndCancelKeepsIt() throws {
    let n = try names()
    let row = NameRowModel(names: n, kind: .player, text: "Mighty Maple", label: "Your name")
    var changes: [String] = []
    row.onChange = { changes.append($0) }
    let dropped = row.picker()
    dropped.pick(1, "Myrtle")
    #expect(dropped.text == "Mighty Myrtle" && row.text == "Mighty Maple" && changes.isEmpty)
    let picker = row.picker()
    #expect(picker.text == "Mighty Maple")
    let other = try #require(picker.offered.first)
    picker.take(other)
    row.save(picker.text)
    #expect(row.text == other.text && changes == [other.text] && row.announcement == "Your name: \(other.text)")
    row.save("Ada")  // not a name: ignored
    row.save(other.text)  // the same name: nothing to tell
    #expect(row.text == other.text && changes.count == 1)
  }

  /// A name set from elsewhere is shown without being passed on.
  @Test func aNameFromElsewhereIsShownNotPassedOn() throws {
    let row = NameRowModel(names: try names(), kind: .player, text: "Mighty Maple", label: "Your name")
    var changes = 0
    row.onChange = { _ in changes += 1 }
    row.set("Mighty Myrtle")
    #expect(row.text == "Mighty Myrtle" && row.picker().parts.words == ["Mighty", "Myrtle"] && changes == 0)
    row.set("Ada")  // not a name: ignored
    #expect(row.text == "Mighty Myrtle")
  }

  /// A row given a name that is not one starts from a rolled name.
  @Test func aRowNeverShowsATypedName() throws {
    let n = try names()
    let row = NameRowModel(names: n, kind: .player, text: "Ada", label: "Your name")
    #expect(row.text != "Ada" && n.valid(.player, row.text).ok)
  }
}
