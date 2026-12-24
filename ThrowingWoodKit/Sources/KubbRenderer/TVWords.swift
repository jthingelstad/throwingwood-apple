import Foundation
import KubbPitch

/// The Apple TV's 2.1.2 words (the canvas's Devices board, "Apple TV · start, scene first,
/// watch what's on" and "the lobby, players join from phones"; the Pin board's frame 5;
/// docs/TVOS.md), shared with the iPad's pitch display (`PitchDisplay/`). Here, not in the
/// app, so the kit's tests hold them.
public enum TVHomeWords {
  public static let title = "Throwing Wood"
  public static var practice: String { gameText("PRACTICE") }
  public static var checkRemote: String { gameText("CHECK THE REMOTE") }
  /// The kiosk's two switches, behind a quiet link beside CHECK THE REMOTE (the board's
  /// home has no room for them).
  public static var settings: String { gameText("SETTINGS") }
  /// A pitch not on the list (its code read out, or the list switched off).
  /// The scene picker's go button from START A PITCH HERE and PRACTICE (PLAY A BOT's is
  /// SceneWords.play: "PLAY SNOW").
  public static func startOn(_ name: String) -> String { gameText("START ON \(name.uppercased())") }
  public static func practiceOn(_ name: String) -> String { gameText("PRACTICE ON \(name.uppercased())") }
  /// The picker's bot level row, from PLAY A BOT.
  public static var whoYouPlay: String { gameText("WHO YOU PLAY") }

  // Pick a pitch on the TV (3.0 polish, the TV board; PickWords has the rest)
  /// The one boxed button under the filters: a Quick Pitch hosted here, scene first.
  public static var newPitch: String { gameText("NEW PITCH") }
  /// A row's word: the TV watches any pitch and hosts its owner's own; it never joins.
  public static var watch: String { gameText("WATCH") }
  public static var hostOwn: String { gameText("HOST") }
  /// HOST on a pitch whose record could not be had (no network, or it faded meanwhile).
  public static var cannotHost: String { gameText("Can't open that pitch here right now. Try again in a moment.") }
  public static var play: String { gameText("PLAY") }
  /// Enter a code: twelve boxes and the TV's keyboard, then WATCH (no PIN step: the TV
  /// never asks for one).
  public static var codeLabel: String { gameText("CODE") }
  public static var codeLine: String { gameText("The twelve letters on a friend's pitch card. The TV keyboard comes up underneath.") }

}

/// The TV lobby's words (the Devices board's "Apple TV · the lobby"; its seats and pill
/// are the web's 3.1 lobby, `LobbyWords`).
public enum TVLobbyBoardWords {
  public static var start: String { gameText("START") }
  public static var openSeat: String { gameText("Open seat") }
  /// The host's open seat: SELECT adds a Club bot there.
  public static var addBot: String { gameText("Add a bot") }
  /// Under the bot that plays a side nobody has taken.
  public static var playsUnlessJoined: String { gameText("plays if nobody joins") }
  public static var scan: String { gameText("Scan to join with your phone") }
  public static var leave: String { gameText("LEAVE PITCH") }
  /// The bot that plays a side nobody has taken: "Club Bot" (the engine's empty-side
  /// computer, at the pitch's level), shown before the match as that side's player.
  public static func emptySideBot(_ level: String?) -> String { SeatWords.botName(level) }
}

/// The PIN under the TV's QR code (the Pin board's frame 5): the TV is in the room, so it
/// shows the PIN there; whoever holds the remote may hide it (SHOW PIN / HIDE PIN). The
/// TV never asks anyone for a PIN and has no sign-in. A TV that hosts sets one with ADD A
/// PIN: four numbers it picks (no keyboard), kept in memory only, as every host keeps its
/// own (OnlinePitch `shownPinDigits`).
public enum TVPinWords {
  /// "FROSTY LANTERN · JOIN ON YOUR PHONE", or the second half alone.
  public static func kicker(_ pitchName: String?) -> String {
    (pitchName.map { $0.uppercased() + " · " } ?? "") + gameText("JOIN ON YOUR PHONE")
  }
  /// "PIN 4827".
  public static func pin(_ digits: String) -> String { gameText("PIN \(digits)") }
  public static var hiddenPin: String { gameText("PIN · · · ·") }
  public static var line: String { gameText("Scan the code, then type the PIN.") }
  public static var hiddenLine: String { gameText("Scan the code, then ask for the PIN.") }
  /// A PIN this TV did not set (another device was host, or this TV joined again).
  public static var notKnown: String { gameText("This pitch has a PIN. Ask the host.") }
  public static var show: String { gameText("SHOW PIN") }
  public static var hide: String { gameText("HIDE PIN") }
  public static var add: String { gameText("ADD A PIN") }
  public static var fresh: String { gameText("NEW PIN") }
  public static var clear: String { gameText("CLEAR PIN") }
  public static var addLine: String { gameText("Anyone new needs the code and a PIN this TV picks. People already here stay.") }
  /// A pitch this TV watches that asks for a PIN: the TV never types one.
  public static var watchRefused: String { gameText("This pitch has a PIN. Watch it from a phone.") }
}

/// The join card's PIN block as the TV shows it: whether the remote has hidden it, and
/// what it reads for the pitch's state now.
public struct TVPinState: Equatable, Sendable {
  /// The remote's SHOW PIN / HIDE PIN; shown by default (the TV is in the room).
  public var shown = true
  public init(shown: Bool = true) { self.shown = shown }

  public enum Block: Equatable, Sendable {
    /// No PIN on this pitch: the card is the QR code and the code alone.
    case none
    /// The pitch has one: its big line ("PIN 4827", or hidden) and the line under it.
    case pin(big: String, line: String)
    /// The pitch has one this TV does not know.
    case unknown(String)
  }
  /// The block for a pitch whose PIN is `on`, with `digits` when this TV set them.
  public func block(on: Bool, digits: String?) -> Block {
    guard on else { return .none }
    guard let digits, PinWords.isPin(digits) else { return .unknown(TVPinWords.notKnown) }
    return shown ? .pin(big: TVPinWords.pin(digits), line: TVPinWords.line) : .pin(big: TVPinWords.hiddenPin, line: TVPinWords.hiddenLine)
  }
  /// SHOW PIN / HIDE PIN, for the host, only while there are digits to show.
  public func toggleTitle(on: Bool, digits: String?) -> String? {
    guard on, let digits, PinWords.isPin(digits) else { return nil }
    return shown ? TVPinWords.hide : TVPinWords.show
  }
  public mutating func toggle() { shown.toggle() }

  /// Four numbers for ADD A PIN and NEW PIN: never the one before, never four alike or a
  /// run (1234, 9876), which a room would guess.
  public static func fresh(not previous: String? = nil, using rng: inout some RandomNumberGenerator) -> String {
    while true {
      let digits = (0..<4).map { _ in String(Int.random(in: 0...9, using: &rng)) }.joined()
      if digits != previous, !guessable(digits) { return digits }
    }
  }
  public static func fresh(not previous: String? = nil) -> String {
    var rng = SystemRandomNumberGenerator()
    return fresh(not: previous, using: &rng)
  }
  static func guessable(_ digits: String) -> Bool {
    let d = digits.compactMap(\.wholeNumberValue)
    guard d.count == 4 else { return true }
    if Set(d).count == 1 { return true }
    let steps = zip(d, d.dropFirst()).map { $1 - $0 }
    return steps.allSatisfy { $0 == 1 } || steps.allSatisfy { $0 == -1 }
  }
}
