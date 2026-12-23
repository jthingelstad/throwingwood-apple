import KubbPitch

/// The words of a match that cannot go on here (engine 1.5.0; docs/ONLINE.md "A match you
/// do not have to trust") and of the pitch protocol's revision 2: the web's own
/// (src/ui/out-of-step.js and its pitch words), kept here in one place.
public enum TrustWords {
  // the web's src/ui/out-of-step.js, in the app's casing (titles in sentence case, buttons
  // and the status line in capitals)
  public static var title: String { gameText("Out of step") }
  public static var outOfStep: String { gameText("This match is out of step.") }
  /// A player's card, and the host's.
  public static var player: String { gameText("This match is out of step. Wait for the host, or leave the pitch.") }
  public static var host: String { gameText("This match is out of step. You can take a player off this pitch, start a new match, or leave.") }
  public static var wait: String { gameText("WAIT") }
  public static var leave: String { gameText("LEAVE THE PITCH") }
  public static var newMatch: String { gameText("NEW MATCH") }
  public static func takeOff(_ name: String) -> String { gameText("TAKE OFF \(name.uppercased())") }
  /// The status line over the match while a player waits.
  public static var status: String { gameText("THIS MATCH IS OUT OF STEP.") }
  /// The host's lobby control on a member's row, and its question.
  public static var takeOffButton: String { gameText("TAKE OFF") }
  public static func takeOffLabel(_ name: String) -> String { gameText("Take \(name) off this pitch") }
  public static var takeOffQuestion: String { gameText("Take off this pitch?") }
  public static func takeOffDetail(_ name: String) -> String {
    gameText("\(name) leaves this pitch and cannot join it again. Anyone else can still join with the link.")
  }
  public static var cancel: String { gameText("CANCEL") }
  /// The host took this member off the pitch (the pitch protocol's revision 2, `kick`).
  public static var kickedTitle: String { gameText("Taken off this pitch") }
  public static var kicked: String { gameText("The host took you off this pitch.") }
  /// The States board's refused joins (the 2.1.2 design; the web's words, UPDATE for its
  /// RELOAD).
  public static var noPitchTitle: String { gameText("No such pitch") }
  public static var noPitch: String { gameText("No pitch with that code. It may have closed: a pitch closes 30 days after its last game.") }
  public static var fullTitle: String { gameText("This pitch is full") }
  public static var full: String { gameText("This pitch is full. Watch it: a watcher can take a seat when one opens.") }
  public static var updateTitle: String { gameText("Update needed") }
  public static var update: String { gameText("This pitch plays on a newer Throwing Wood.") }
  /// A lobby change while a match runs is the host's (revision 2's `not-host` on a `set`).
  public static var hostOnlyDuringMatch: String { gameText("Only the host changes the pitch during a match.") }

  /// The card's line: the host's or a player's. What was refused (`OutOfStep`: its kind,
  /// the engine's `why`, the action's `seq`) is kept for the diagnostics, not shown, as on
  /// the web.
  public static func line(host isHost: Bool) -> String { isHost ? host : player }
}
