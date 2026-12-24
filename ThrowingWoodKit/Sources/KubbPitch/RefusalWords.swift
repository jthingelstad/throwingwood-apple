/// The pitch server's English for a start or a join it refuses (PROTOCOL.md section 4e), in
/// the player's language, by the refusal's code (the web's `startRefused` and a mode's
/// `closedText`). Nil for a code with no words of its own here.
public enum RefusalWords {
  /// A mode the server has paused.
  public static var paused: String { gameText("This mode is currently unavailable.") }

  public static func start(_ error: PitchError) -> String? {
    switch error.code {
    // the web says to reload; an app is updated
    case "options":
      gameText("Update the app to get the newest version, then start: this game has an option yours does not know.")
    // paused while its pitch waits
    case "variant": paused
    default: nil
    }
  }

  public static func join(_ error: PitchError) -> String? {
    guard error.code == "variant", error.why == "account" else { return nil }
    return paused
  }
}
