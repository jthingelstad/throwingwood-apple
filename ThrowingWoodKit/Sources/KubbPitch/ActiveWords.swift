/// One device in use (Jamie, 2026-12-19: "I just can't be actively using more than one at
/// a time"; API.md "The device in use"): the notice a player sees on a device that is not
/// the account's one in use, and the Shop's line. The web's contract/words.json `active`
/// (src/ui/active-words.js), checked by WordsContractTests.
public enum ActiveWords {
  public static var title: String { gameText("Playing on another device") }
  public static var line: String { gameText("You are signed in here too. Use this device to play here; the other one stops.") }
  public static var useHere: String { gameText("USE HERE") }
  public static var home: String { gameText("HOME") }
  public static var failed: String { gameText("That did not work. Try again in a moment.") }
  /// An emote purchase refused `active-elsewhere`.
  public static var shop: String { gameText("Playing on another device") }
}
