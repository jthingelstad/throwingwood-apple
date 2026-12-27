import Foundation
import KubbPitch
import Observation

/// The name picker (Throwing Wood 2.1.2, the canvas's Names board, option A; Jamie,
/// 2026-12-09; the web's src/ui/name-row.js `namePicker`, its docs/SYSTEM.md and
/// docs/CLIENT.md "Names"). Nobody types a name: a name is words from the engine's lists,
/// and those lists are the safety policy. What changes is how a player chooses them:
///
/// - the name as it reads, then a button per word showing the word, with what it is over
///   it ("Describing word", "Tree", "Team word"). Tapping one opens a sheet of every word
///   that slot can take with the other words as they are, grouped by theme (Classic
///   first, then each theme): the engine's `names.choices` with `whole`, and
///   `names.themes` for the headings. Choosing one word leaves the others alone.
/// - under the words, "Or take one of these": four different whole names from the
///   engine's own draw, with SHUFFLE THESE under them, which changes only those four.
///
/// SPIN, SURPRISE ME, HOLD, HELD, "Words from" and the steppers are gone. Pairs on the
/// engine's never list are never offered (`names.choices` leaves out any word that makes
/// no name with the others). A team's "The" is text, not a word button. On an engine
/// before 2.1.0 (a 1.13 pitch's team names) the words are the classic lists alone and the
/// draw is `names.roll`. The words VoiceOver reads are here, so they are tested.
@MainActor @Observable public final class NamePickerModel: Identifiable {
  public let kind: NameKind
  /// The picker's name for VoiceOver and its sheet: "Your name", "Team A's name".
  public let label: String
  public private(set) var text: String
  public private(set) var parts: NameParts
  /// The four whole names to take (`suggestions`), never the one shown.
  public private(set) var offered: [Suggestion] = []
  /// What VoiceOver announces after a change: "Your name: Mighty Maple".
  public private(set) var announcement: String?
  /// Called with the new name after a word or a suggestion is taken (never after `set`).
  public var onChange: ((String) -> Void)?
  @ObservationIgnored private let names: Names

  public struct Suggestion: Equatable, Sendable, Identifiable {
    public let text: String
    public let parts: NameParts
    public var id: String { text }
  }
  /// A heading's words in a slot's sheet: "Classic", then each theme's name.
  public struct WordGroup: Equatable, Sendable, Identifiable {
    public let name: String
    public let words: [String]
    public var id: String { name }
  }
  /// A word button: its slot, what it is ("Tree") and the word.
  public struct Slot: Equatable, Sendable, Identifiable {
    public let slot: Int
    public let what: String
    public let word: String
    public var id: Int { slot }
  }

  public init(names: Names, kind: NameKind, text: String, label: String) {
    self.names = names
    self.kind = kind
    self.label = label
    let drawn = names.valid(kind, text).parts.map { (text, $0) } ?? Self.draw(names, kind).map { ($0.text, $0.parts) }
    parts = drawn?.1 ?? NameParts(shape: "adj", words: [])
    self.text = drawn.flatMap { (try? names.make(kind, $0.1)) ?? $0.0 } ?? text
    reshuffle()
  }

  // MARK: - Words (the web's NAME_TEXT)

  public static var tapWord: String { gameText("Tap a word to choose another.") }
  public static var orTake: String { gameText("Or take one of these") }
  public static var shuffleWord: String { gameText("SHUFFLE THESE") }
  public static var changeWord: String { gameText("CHANGE") }
  public static var cancelWord: String { gameText("CANCEL") }
  public static var saveWord: String { gameText("SAVE") }
  public static var doneWord: String { gameText("DONE") }
  public static var classic: String { gameText("Classic") }
  /// How many whole names to offer under the words.
  public static let suggestionCount = 4
  /// What a slot's list is, by the engine's list names.
  public static func what(_ list: String?, slot: Int) -> String {
    switch list {
    case "adjectives": gameText("Describing word")
    case "woods": gameText("Tree")
    case "teams": gameText("Team word")
    default: gameText("Word \(slot + 1)")
    }
  }
  /// The sheet's title: "Choose a tree".
  public static func choose(_ list: String?, slot: Int) -> String {
    switch list {
    case "adjectives": gameText("Choose a describing word")
    case "woods": gameText("Choose a tree")
    case "teams": gameText("Choose a team word")
    default: gameText("Choose word \(slot + 1)")
    }
  }
  /// "Your name: Mighty Maple".
  public static func yourName(_ label: String, _ text: String) -> String { "\(label): \(text)" }
  /// A word button: "Tree: Maple. Choose another".
  public static func chooseWord(_ what: String, _ word: String) -> String { gameText("\(what): \(word). Choose another") }
  /// "your name", but "Team A's name" as it is.
  static func lower(_ label: String) -> String {
    label.hasPrefix("Team ") ? label : label.prefix(1).lowercased() + label.dropFirst()
  }
  /// SHUFFLE THESE: "Shuffle the names to take for your name".
  public var shuffleLabel: String { gameText("Shuffle the names to take for \(Self.lower(label))") }

  // MARK: - What it shows

  /// The literal first word of the shape ("The"), shown as text before the word buttons.
  public var prefix: String? { names.prefix(kind, shape: parts.shape) }

  /// A button per word, with what it is.
  public var slots: [Slot] {
    let lists = names.slotLists(kind, shape: parts.shape)
    return parts.words.enumerated().map { i, w in
      Slot(slot: i, what: Self.what(i < lists.count ? lists[i] : nil, slot: i), word: w)
    }
  }

  /// A slot's sheet title: "Choose a tree".
  public func sheetTitle(_ slot: Int) -> String {
    let lists = names.slotLists(kind, shape: parts.shape)
    return Self.choose(slot < lists.count ? lists[slot] : nil, slot: slot)
  }

  /// Every word `slot` can take with the other words as they are, grouped: the classic
  /// words first, then each theme's, by the engine's own lists (the web's `wordGroups`).
  public func groups(_ slot: Int) -> [WordGroup] {
    guard parts.words.indices.contains(slot) else { return [] }
    let lists = names.slotLists(kind, shape: parts.shape)
    let list = slot < lists.count ? lists[slot] : nil
    let words =
      (try? names.choices(kind, parts, slot: slot, whole: true))
      ?? (try? names.choices(kind, parts, slot: slot)) ?? []
    let themes = names.themes()
    var classic: [String] = []
    var byTheme = themes.map { t in (name: t.name, set: Set(list.flatMap { t.lists[$0] } ?? []), words: [String]()) }
    for w in words {
      if let i = byTheme.firstIndex(where: { $0.set.contains(w) }) {
        byTheme[i].words.append(w)
      } else {
        classic.append(w)
      }
    }
    return ([WordGroup(name: Self.classic, words: classic)] + byTheme.map { WordGroup(name: $0.name, words: $0.words) })
      .filter { !$0.words.isEmpty }
  }

  // MARK: - Changes

  /// A word chosen in a slot's sheet: the others stay as they are.
  public func pick(_ slot: Int, _ word: String) {
    guard parts.words.indices.contains(slot), parts.words[slot] != word else { return }
    var p = parts
    p.words[slot] = word
    take(p)
  }

  /// One of the offered names taken.
  public func take(_ s: Suggestion) { take(s.parts) }

  /// SHUFFLE THESE: four other whole names, none of them the one shown.
  public func reshuffle() {
    var out: [Suggestion] = []
    var tries = 0
    while out.count < Self.suggestionCount, tries < Self.suggestionCount * 6 {
      tries += 1
      guard let r = Self.draw(names, kind), r.text != text, !out.contains(where: { $0.text == r.text }) else { continue }
      out.append(Suggestion(text: r.text, parts: r.parts))
    }
    offered = out
  }

  /// Another name shown (a change made elsewhere). Not announced, and `onChange` is not
  /// called.
  public func set(_ t: String) {
    guard t != text, let p = names.valid(kind, t).parts else { return }
    parts = p
    text = t
  }

  private func take(_ p: NameParts) {
    guard let t = try? names.make(kind, p) else { return }
    parts = p
    text = t
    announcement = Self.yourName(label, t)
    onChange?(t)
  }

  /// One whole name from the engine's draw: `names.spin` (2.1.0 on, the themes' words
  /// too), else `names.roll` (an engine before it, the classic words).
  private static func draw(_ names: Names, _ kind: NameKind) -> (text: String, parts: NameParts)? {
    if let r = names.spin(kind, surprise: true) { return (r.text, r.parts) }
    return try? names.roll(kind)
  }
}
