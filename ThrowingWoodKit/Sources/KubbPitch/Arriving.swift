import Foundation

/// Arriving at a pitch (2.1.2, the Arriving board; the web's src/ui/welcome.js, #342): the
/// welcome a device that has never played sees before the lobby, the pitch first, in the
/// web's `WELCOME_WORDS`.
public enum WelcomeWords {
  public static var back: String { gameText("BACK") }
  public static var title: String { gameText("Jump in as a guest?") }
  public static var titleSignedIn: String { gameText("Jump in?") }
  public static var picked: String { gameText("A name we picked for you.") }
  public static var yours: String { gameText("Your profile's name.") }
  public static var join: String { gameText("PLAY AS GUEST") }
  public static var joinSignedIn: String { gameText("PLAY") }
  public static var signIn: String { gameText("SIGN IN") }
  public static func why(_ pitch: String?) -> String {
    pitch.map { gameText("Sign in to keep this game, earn badges and follow \($0).") }
      ?? gameText("Sign in to keep this game and earn badges.")
  }
  public static let pin = "PIN"
  public static func playing(_ names: [String]) -> String {
    names.count > 2 ? gameText("\(names[0]) and \(names.count - 1) more playing") : gameText("\(names.joined(separator: gameText(" and "))) playing")
  }
  public static func hosting(_ host: String) -> String { gameText("\(host)'s pitch") }
  public static var watch: String { gameText("JUST WATCH") }
  public static var howto: String { gameText("HOW TO THROW") }
  /// "Beach · PIN · Sam playing" (the web's `arrivingLine`): the scene, PIN when it has
  /// one, then who is on a side, else whose pitch it is.
  public static func line(scene: String?, pin: Bool, people: [String], host: String?) -> String {
    let names = people.filter { !$0.isEmpty }
    return [
      scene, pin ? Self.pin : nil,
      names.isEmpty ? host.map(hosting) : playing(names),
    ].compactMap { $0 }.joined(separator: " · ")
  }
}

/// Join with a code (the Arriving board's third phone; the web's `JOIN_WORDS`).
public enum JoinWords {
  public static var title: String { gameText("Join with a code") }
  public static var lead: String { gameText("The code at the end of the host's link, or paste the whole link.") }
  public static var label: String { gameText("Pitch code or link") }
  public static var join: String { gameText("JOIN") }
  public static var cancel: String { gameText("CANCEL") }
  public static var wrong: String { gameText("No pitch with that code. Check the letters, or paste the whole link.") }
  public static func found(_ code: String) -> String { gameText("Pitch \(code.uppercased())") }
  /// The home's door to it, and the not-found card's.
  public static var open: String { gameText("JOIN WITH A CODE") }
  public static var another: String { gameText("JOIN ANOTHER") }
}

/// The pitch code in what was typed or pasted (the web's `readCode`): a code as the host
/// read it out (spaces, dashes and capitals left out) or a pitch's link (`/p/<code>`, with
/// or without the rest of its address and whatever text comes with it), else nil.
public enum JoinCode {
  public static func read(_ text: String) -> String? {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !t.isEmpty else { return nil }
    var raw = Substring(t)
    if let p = t.range(of: "/p/", options: .caseInsensitive) {
      let rest = t[p.upperBound...]
      raw = rest.prefix { !"/?#".contains($0) && !$0.isWhitespace }
    }
    let code = String(raw.filter { !$0.isWhitespace && $0 != "-" }).lowercased()
    guard (8...24).contains(code.count), code.allSatisfy({ alphabet.contains($0) }) else { return nil }
    return code
  }
  private static let alphabet = Set("abcdefghjkmnpqrstuvwxyz23456789")
}
