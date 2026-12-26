import KubbPitch
import Foundation

/// A person's throw (engine 1.3, kubb-engine docs/notes/throw.md "The person's meter"):
/// Easy, Standard or Hard (since 3.1 Easy swings slower on Standard's bars and Hard has
/// smaller ones), never a hidden miss (the owner,
/// 2026-11-26: what you do shows). The device's choice (`pitch.throw`) can be overridden
/// for a single Backyard match. Standard goes on no player entry.
/// Online the choice travels as the member's `me.throw`.
public enum ThrowChoice {
  public static let key = "pitch.throw"
  /// The row's label, the web's.
  public static var label: String { gameText("Throw", sense: "heading") }
  public static let standard = "standard"
  /// The engine's ids (`THROW_LEVELS`) and their words.
  public static var choices: [(id: String, name: String)] {
    [
      ("easy", gameText("Easy")), ("standard", gameText("Standard")), ("hard", gameText("Hard")),
    ]
  }

  /// The kept choice, Easy for a player who has picked none (the web's `loadHand`, 4.0).
  public static func load(_ defaults: UserDefaults) -> String {
    let v = defaults.string(forKey: key)
    return choices.first { $0.id == v }?.id ?? "easy"
  }
  public static func keep(_ v: String, in defaults: UserDefaults) {
    guard choices.contains(where: { $0.id == v }) else { return }
    defaults.set(v, forKey: key)
    // the modes' own, which a hand's setup used to ask for: Settings is where both are picked
    defaults.set(v, forKey: HandGame.levelKey)
  }
  /// What a player entry or a practice carries: nil for Standard (the engine's absent).
  public static func sent(_ v: String?) -> String? {
    guard let v, v != standard, choices.contains(where: { $0.id == v }) else { return nil }
    return v
  }
  /// Use the person whose bars are on the dial, including a restored match or a throw
  /// to go. An absent throw on their entry means Standard even on an Easy device.
  /// Practice and demonstrations without a human thrower use the device preference.
  public static func timed(for need: MatchNeed?, device: String) -> String {
    guard let need, need.aims, need.cpu != true, let player = need.setup?.thrower, player.cpu != true
    else { return device }
    return player.throw ?? standard
  }
  /// The aim's arc on a timed hand's throw (the web's `hideArc`, src/game/game.js): Easy
  /// always shows it, Standard until the swing starts, Hard never.
  static func showsArc(level: String, swinging: Bool) -> Bool {
    level == "easy" || level != "hard" && !swinging
  }
  /// "Easy", "Standard", "Hard": a value the engine does not know reads as Standard.
  public static func name(_ v: String?) -> String {
    choices.first { $0.id == v }?.name ?? gameText("Standard")
  }
}
