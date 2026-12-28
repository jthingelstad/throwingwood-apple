/// The line under the match's header when the member whose turn it is has gone: the
/// web's AWAY_WORDS (src/net/away-words.js), its contract/words.json `away` table
/// (WordTablesContractTests). Names come in as shown, in capitals.
public enum AwayWords {
  static func act(_ kind: String) -> String {
    switch kind {
    case "throw": gameText("THROW")
    case "raise": gameText("RAISE")
    case "punish": gameText("PLACE")
    default: gameText("PLAY")
    }
  }
  public static func away(_ name: String) -> String { gameText("\(name) IS AWAY.") }
  public static var waiting: String { gameText("WAITING FOR THEM TO COME BACK.") }
  public static func you(_ kind: String) -> String { gameText("YOU \(act(kind)) FOR THEM.") }
  /// The same line once a side has resigned (the web's RESIGN_WORDS).
  public static var resigned: String { gameText("YOU RESIGNED. THE GAME ENDS ON YOUR TURN.") }
  public static func resigned(_ team: String) -> String { gameText("\(team) RESIGNED. THE GAME ENDS ON THEIR TURN.") }
  public static func other(_ name: String, _ kind: String) -> String { gameText("\(name) \(act(kind))S FOR THEM.") }
}
