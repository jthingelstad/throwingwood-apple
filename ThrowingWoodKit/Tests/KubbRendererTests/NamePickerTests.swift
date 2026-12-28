import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

/// The name picker (NamePicker.swift, the canvas's Names board, option A; the web's
/// src/ui/name-row.js `namePicker`): a button per word with what it is, a sheet of the
/// words a slot can take grouped by theme, four names to take that are never the one
/// shown, SHUFFLE THESE, and the words VoiceOver reads, the web's.
@MainActor struct NamePickerTests {
  func picker(_ text: String = "Mighty Maple", kind: NameKind = .player, label: String = "Your name") throws
    -> (NamePickerModel, Names)
  {
    let n = Names(engine: try Engine(appVersion: "test"))
    return (NamePickerModel(names: n, kind: kind, text: text, label: label), n)
  }

  @Test func theWordsSayWhatTheyAre() throws {
    let (p, _) = try picker()
    #expect(p.text == "Mighty Maple" && p.prefix == nil)
    #expect(p.slots.map(\.what) == ["Describing word", "Tree"] && p.slots.map(\.word) == ["Mighty", "Maple"])
    #expect(p.sheetTitle(0) == "Pick a word" && p.sheetTitle(1) == "Pick a word")
    #expect(NamePickerModel.chooseWord("Tree", "Maple") == "Tree: Maple. Choose another")
    #expect(p.shuffleLabel == "Shuffle the names to take for your name")
    let (team, _) = try picker("The Lumberjacks", kind: .team, label: "Team A's name")
    #expect(team.prefix == "The" && team.slots.map(\.what) == ["Team word"])
    #expect(team.shuffleLabel == "Shuffle the names to take for Team A's name")
  }

  /// A slot's sheet: the classic words first, then each theme's, every word making a
  /// name with the other as it is, the current word among them and no word twice.
  @Test func aSlotsWordsAreGroupedByTheme() throws {
    let (p, n) = try picker()
    let groups = p.groups(1)
    #expect(groups.first?.name == "Classic" && groups.count > 1)
    let themes = Set(n.themes().map(\.name))
    #expect(groups.dropFirst().allSatisfy { themes.contains($0.name) })
    let all = groups.flatMap(\.words)
    #expect(all.contains("Maple") && Set(all).count == all.count)
    for w in all {
      #expect(n.valid(.player, "Mighty \(w)").ok, "Mighty \(w)")
    }
    #expect(p.groups(7).isEmpty)
  }

  /// Choosing a word changes that word alone, said and passed on.
  @Test func aPickedWordLeavesTheOtherAlone() throws {
    let (p, n) = try picker()
    var changes: [String] = []
    p.onChange = { changes.append($0) }
    let w = try #require(p.groups(1).flatMap(\.words).first { $0 != "Maple" })
    p.pick(1, w)
    #expect(p.parts.words == ["Mighty", w] && n.valid(.player, p.text).ok)
    #expect(changes == [p.text] && p.announcement == "Your name: \(p.text)")
    p.pick(1, w)  // the same word: nothing to tell
    p.pick(9, w)  // no such slot
    #expect(changes.count == 1)
  }

  /// Four different names to take, never the one shown, each one the engine takes;
  /// SHUFFLE THESE changes those four and leaves the name.
  @Test func fourNamesToTakeAndShuffleThese() throws {
    let (p, n) = try picker()
    var changes = 0
    p.onChange = { _ in changes += 1 }
    var seen = Set<String>()
    for _ in 0..<10 {
      #expect(p.offered.count == NamePickerModel.suggestionCount)
      #expect(Set(p.offered.map(\.text)).count == p.offered.count)
      #expect(!p.offered.contains { $0.text == p.text })
      #expect(p.offered.allSatisfy { n.valid(.player, $0.text).ok })
      seen.formUnion(p.offered.map(\.text))
      p.reshuffle()
    }
    #expect(p.text == "Mighty Maple" && changes == 0 && seen.count > 4)
    let s = try #require(p.offered.first)
    p.take(s)
    #expect(p.text == s.text && p.parts == s.parts && changes == 1)
  }

  /// A name set from elsewhere is shown without being passed on; a typed name is never
  /// shown.
  @Test func aNameFromElsewhereAndNoTypedName() throws {
    let (p, n) = try picker()
    var changes = 0
    p.onChange = { _ in changes += 1 }
    p.set("Mighty Myrtle")
    #expect(p.text == "Mighty Myrtle" && p.slots.map(\.word) == ["Mighty", "Myrtle"] && changes == 0)
    p.set("Ada")
    #expect(p.text == "Mighty Myrtle")
    let (typed, _) = try picker("Ada")
    #expect(typed.text != "Ada" && n.valid(.player, typed.text).ok)
  }
}
