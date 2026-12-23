import KubbPitch
import Foundation

/// The pitch display's lobby line under START MATCH (docs/TVOS.md "Computer players"; the
/// iPad's pitch display, docs/ONLINE.md "An iPad as the pitch display"): what pressing it
/// will do, in plain words, from the lobby as the engine has it. Here, not in the apps, so
/// the kit's tests hold it.
public enum TVLobbyWords {
  public static var waiting: String { gameText("Waiting for players. Join a team on your phone, or add a bot.") }

  /// One side of the lobby: how many people and how many computer seats it holds.
  public struct Side: Equatable, Sendable {
    public var people = 0, seats = 0
    public init(people: Int = 0, seats: Int = 0) { (self.people, self.seats) = (people, seats) }
    public var empty: Bool { people == 0 && seats == 0 }
  }

  /// - `refusal`: the engine's sentence for a lineup START would refuse (`lineupRefusal`).
  /// - `emptyLevel`: the Computer setting's label (Beginner, Club, Pro; Kid on a 1.13 pitch from a 2.0 host), for the
  ///   computer that plays an empty side.
  /// - `kid`: a Kid match, where every computer plays as Kid.
  /// - `screen`: what the display is called, "TV" or "iPad".
  public static func startLine(
    a: Side, b: Side, refusal: String?, emptyLevel: String?, kid: Bool, screen: String = "TV"
  ) -> String {
    if a.empty && b.empty { return waiting }
    if let refusal { return refusal + gameText(" Join a team on your phone.") }
    let seats = a.seats + b.seats
    var line: String
    if a.empty || b.empty {
      let side = a.empty ? "A" : "B"
      if kid {
        line = gameText("A Kid bot plays Team \(side).")
      } else if let level = emptyLevel, !level.isEmpty {
        line = gameText("A bot plays Team \(side) at \(level).")
      } else {
        line = gameText("A bot plays Team \(side).")
      }
      if seats > 0 { line += gameText(" The \(screen) throws for every bot.") }
    } else if seats > 0 {
      line = gameText("The \(screen) throws for the bots. Everyone else throws from their phone.")
      if kid { line += " " + SeatWords.kidNote }
    } else {
      line = gameText("Everyone throws from their phone.")
    }
    return line
  }

  /// A computer seat's card (the remote's SELECT, or a tap on the iPad): what SELECT on a computer seat offers.
  public static func levelChoice(_ level: String, current: Bool) -> String {
    gameText("Play at \(SeatWords.level(level))") + (current ? gameText(" (now)") : "")
  }
  public static func moveTo(_ side: String) -> String { gameText("Move to Team \(side)") }
  public static var remove: String { gameText("Remove") }
  public static var cancel: String { gameText("Cancel") }
}
