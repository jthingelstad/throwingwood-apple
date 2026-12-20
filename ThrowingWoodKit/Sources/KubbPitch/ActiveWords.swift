/// One device in use (Jamie, 2026-12-19: "I just can't be actively using more than one at
/// a time"; API.md "The device in use"): the notice a player sees on a device that is not
/// the account's one in use, and the Shop's line. The web's contract/words.json `active`
/// (src/ui/active-words.js), checked by WordsContractTests.
public enum ActiveWords {
  public static let title = "Playing on another device"
  public static let line = "You are signed in here too. Use this device to play here; the other one stops."
  public static let useHere = "USE HERE"
  public static let home = "HOME"
  public static let failed = "That did not work. Try again in a moment."
  /// An emote purchase refused `active-elsewhere`.
  public static let shop = "Playing on another device"
}
