import Foundation
import KubbPitch

/// The Apple TV's words (docs/TVOS.md), shared with the iPad's pitch display
/// (`PitchDisplay/`). Here, not in the app, so the kit's tests hold them.
public enum TVHomeWords {
  public static let title = "Throwing Wood"
  public static var practice: String { gameText("PRACTICE") }
  public static var checkRemote: String { gameText("CHECK THE REMOTE") }
  public static var settings: String { gameText("SETTINGS") }
  /// The scene picker's go button, for this display's pitch and for practice.
  public static func startOn(_ name: String) -> String { gameText("START ON \(name.uppercased())") }
  public static func practiceOn(_ name: String) -> String { gameText("PRACTICE ON \(name.uppercased())") }
  /// The picker's bot level row, from PLAY A BOT.
  public static var whoYouPlay: String { gameText("WHO YOU PLAY") }

}

/// The TV lobby's words (the Devices board's "Apple TV · the lobby"; its seats and pill
/// are the web's 3.1 lobby, `LobbyWords`).
public enum TVLobbyBoardWords {
  public static var openSeat: String { gameText("Open seat") }
  /// Under the bot that plays a side nobody has taken.
  public static var playsUnlessJoined: String { gameText("plays if nobody joins") }
  public static var scan: String { gameText("Scan to join with your phone") }
  public static var noAccount: String { gameText("No app or account needed.") }
  public static var leave: String { gameText("LEAVE PITCH") }
  /// The bot that plays a side nobody has taken: "Club Bot" (the engine's empty-side
  /// computer, at the pitch's level), shown before the match as that side's player.
  public static func emptySideBot(_ level: String?) -> String { SeatWords.botName(level) }
}

/// The group moved to a pitch with a PIN: a display never types one.
public enum TVPinWords {
  public static var watchRefused: String { gameText("This pitch has a PIN. Watch it from a phone.") }
}
