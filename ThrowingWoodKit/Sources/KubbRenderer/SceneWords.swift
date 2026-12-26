import KubbPitch
import Foundation

/// Scene first (Throwing Wood 2.1.2, the canvas's Scenes board; Jamie, 2026-12-09; the
/// web's src/ui/scene-tiles.js `SCENE_INFO`, `SCENE_GROUPS`, `SCENE_TEXT`): the picker's
/// three labelled rows, Everyday, Demanding and Unreal (the engine's own `group`), each
/// scene's feeling in a few words and in one line, and the words around the picker and
/// the plate. The web's words, so tested.
public enum SceneWords {
  public struct Info: Equatable, Sendable {
    /// A few words: "changes as you play".
    public let short: String
    /// One line: "A pitch that is different at the end of the match from the start."
    public let feel: String
  }

  /// The rows, from easy to hard: the engine's group and the row's word.
  public static var groups: [(id: String, word: String)] {
    [
      ("everyday", gameText("Everyday")),
      ("demanding", gameText("Demanding")),
      ("unreal", gameText("Unreal")),
    ]
  }

  /// Each scene's feeling (the Scenes board's words).
  public static var info: [String: Info] {
    [
      "day": Info(short: gameText("forgiving"), feel: gameText("Forgiving and relaxed: a weekend pitch in the corner of the park.")),
      "beach": Info(
        short: gameText("casual"),
        feel: gameText("Casual. Kubbs are easy to place, and a kubb that has settled into the sand is hard to topple.")),
      "night": Info(short: gameText("magical"), feel: gameText("Magical, and the trickiest of the everyday three.")),
      "tournament": Info(short: gameText("fair"), feel: gameText("Fair. The pitch gives the least help and the least trouble.")),
      "court": Info(short: gameText("hard but readable"), feel: gameText("The hardest real ground in the game, and the easiest to read.")),
      "snow": Info(short: gameText("changes as you play"), feel: gameText("A pitch that is different at the end of the match from the start.")),
      "bw": Info(short: gameText("the gentlest"), feel: gameText("Simple, even, friendly. The gentlest scene.")),
      "neon": Info(short: gameText("wild"), feel: gameText("Wild and unfamiliar: nothing learned on grass carries over.")),
      "mars": Info(short: gameText("the hardest"), feel: gameText("The strangest place to throw, and the last one to master.")),
    ]
  }

  public static var pick: String { gameText("Pick a scene") }
  public static var change: String { gameText("CHANGE") }
  public static var cancel: String { gameText("CANCEL") }
  public static var done: String { gameText("DONE") }
  /// The picker's go button from PLAY A BOT: "PLAY SNOW".
  public static func play(_ name: String) -> String { gameText("PLAY \(name.uppercased())") }
  /// The plate's CHANGE for VoiceOver: "Change the scene, Snow".
  public static func changeScene(_ name: String) -> String { gameText("Change the scene, \(name)") }

  /// The row's word for a scene ("Demanding"), nil for a scene not listed.
  public static func groupWord(_ id: String) -> String? {
    guard info[id] != nil else { return nil }
    let g = SceneID.catalogue.first { $0.id == id }?.group
    return groups.first { $0.id == g }?.word
  }
  /// The plate's second line: "Demanding · changes as you play", nil for a scene not listed.
  public static func plateLine(_ id: String) -> String? {
    guard let g = groupWord(id), let i = info[id] else { return nil }
    return "\(g) · \(i.short)"
  }
  /// "Snow · Demanding · changes as you play", or the name alone.
  public static func short(_ id: String, _ name: String) -> String {
    plateLine(id).map { "\(name) · \($0)" } ?? name
  }
  /// The picker's line: "Snow, Demanding. A pitch that is different at the end of the
  /// match from the start.", or the name alone.
  public static func line(_ id: String, _ name: String) -> String {
    guard let g = groupWord(id), let i = info[id] else { return name }
    return "\(name), \(g). \(i.feel)"
  }
  /// The flat grid's line (Make a pitch and the scene picker, the web's `sceneLineFlat`):
  /// "Park · Everyday. Forgiving and relaxed: a weekend pitch in the corner of the park.",
  /// or the name alone.
  public static func lineFlat(_ id: String, _ name: String) -> String {
    guard let g = groupWord(id), let i = info[id] else { return name }
    return "\(name) · \(g). \(i.feel)"
  }
}
