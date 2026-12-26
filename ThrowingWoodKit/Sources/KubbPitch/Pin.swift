import Foundation

/// The PIN (Throwing Wood 2.1.2, the design's Pin board; the web's src/ui/pin.js and
/// backend/pitch-server/PROTOCOL.md section 4c): an optional lock on a pitch, like a
/// meeting passcode. The long link still finds the pitch; with a PIN on, someone new needs
/// the link and the PIN to play or watch. A member already on the pitch is never asked.
///
/// The digits live in memory only, on the device that set or typed them, for the life of
/// the pitch there: never in the Keychain, the defaults or a log (PROTOCOL.md 4c "Who
/// shows the digits").

/// A join the pitch refused for its PIN (`error`, `code: "pin"`, before `joined`): no
/// member was made, and the screen asks for the PIN (the web's `pin-ask`).
public struct PinAsk: Equatable, Sendable {
  public enum Why: String, Sendable { case needed, wrong, wait }
  public let why: Why
  /// `wait`: the ms left before this place may try again; nil otherwise.
  public let retry: Int?
  /// What the welcome shows before the PIN (the refusal's `pitch`): the pitch's name when
  /// it is one the game makes, its scene, the host's generated name. Any may be nil.
  public let name: String?
  public let scene: String?
  public let host: String?
  public init(why: Why, retry: Int? = nil, name: String? = nil, scene: String? = nil, host: String? = nil) {
    self.why = why
    self.retry = retry
    self.name = name
    self.scene = scene
    self.host = host
  }
  /// The refusal as the pitch sent it (`why` other than the three reads as `needed`).
  static func of(_ msg: JSONNode) -> PinAsk {
    let pitch = msg["pitch"].flatMap { $0.kind == .object ? $0 : nil }
    let text = { (v: JSONNode?) -> String? in v?.string.flatMap { $0.isEmpty ? nil : $0 } }
    return PinAsk(
      why: msg["why"]?.string.flatMap(Why.init(rawValue:)) ?? .needed,
      retry: msg["retry"]?.int.flatMap { $0 >= 0 ? $0 : nil },
      name: text(pitch?["name"]), scene: text(pitch?["scene"]), host: text(pitch?["host"]))
  }
}

/// The PIN's words, the web's `PIN_WORDS`, word for word.
public enum PinWords {
  public static var back: String { gameText("BACK") }
  public static let label = "PIN"
  public static var title: String { gameText("A pitch with a PIN") }
  /// The pitch's line under its name (the Join board): "Beach · PIN · Sam playing".
  public static func line(_ scene: String?, host: String?) -> String {
    [scene, "PIN", host.map { gameText("\($0) playing") }].compactMap { $0 }.joined(separator: " · ")
  }
  public static func has(_ host: String?) -> String {
    host.map { gameText("Ask \($0) for it.") } ?? gameText("Ask the host for it.")
  }
  /// A wrong PIN (the boxes shake): the same words whoever's pitch it is.
  public static func wrong(_ host: String? = nil) -> String { gameText("That is not it.") }
  public static func wait(_ minutes: Int) -> String {
    minutes == 1 ? gameText("Too many tries. Try again in 1 minute.") : gameText("Too many tries. Try again in \(minutes) minutes.")
  }
  /// `wait`'s minutes from the retry's ms (ten minutes when the pitch named none).
  public static func waitMinutes(_ retry: Int?) -> Int { max(1, Int((Double(retry ?? 600_000) / 60_000).rounded(.up))) }
  public static var join: String { gameText("JOIN") }
  public static var watch: String { gameText("JUST WATCH") }
  public static var cancel: String { gameText("CANCEL") }
  /// The four boxes, to VoiceOver.
  public static var boxes: String { gameText("PIN, four numbers") }
  /// How many of the four are typed, to VoiceOver (never the numbers).
  public static func typed(_ count: Int) -> String {
    count == 0 ? gameText("Empty") : count == 1 ? gameText("1 number typed") : gameText("\(count) numbers typed")
  }
  public static var delete: String { gameText("Delete") }
  /// The pad's delete key, as drawn.
  public static var deleteKey: String { gameText("DELETE") }
  public static var rowTitle: String { gameText("PIN to get in") }
  public static var optional: String { gameText("(optional)") }
  public static var none: String { gameText("None") }
  /// The lobby's row with no PIN, and the empty field's prompt: plain words, not the
  /// PIN's figures (the web's #409, `noPin`; QA 2026-12-10: "None" looked switched off)
  public static var noPin: String { gameText("No PIN") }
  public static var save: String { gameText("SAVE") }
  public static var clear: String { gameText("CLEAR") }
  public static var rowNoteOff: String {
    gameText("Leave it empty and anyone with the link gets in. With four numbers here, anyone new needs the link and the PIN. People already here stay.")
  }
  public static var rowNoteOn: String { gameText("Anyone new needs the link and this PIN. People already here stay.") }
  public static var rowHas: String { gameText("This pitch has a PIN. Ask the host.") }
  public static var rowHasHost: String { gameText("This pitch has a PIN. Type four numbers to change it, or CLEAR.") }
  /// Playing now's mark after a pitch with a PIN, after its lock.
  public static let playingNow = "PIN"

  /// Exactly four digits.
  public static func isPin(_ text: String) -> Bool {
    text.utf8.count == 4 && text.utf8.allSatisfy { (0x30...0x39).contains($0) }
  }
  /// The lobby row's note, as the web's `pinRow.update()` picks it; nil when the row is
  /// not shown (not the host, and the pitch has no PIN). `mine`: the digits this device
  /// set, shown only once the pitch says it has a PIN.
  /// 3.0, a pitch whose PIN is its record's (the web's pin.js read-only row, since the
  /// PIN is set when the pitch is made): None or ••••, SHOW and HIDE only on the device
  /// that made it, and these notes.
  public static var show: String { gameText("SHOW") }
  public static var hide: String { gameText("HIDE") }
  public static let hidden = "••••"
  public static var fixedNoteNone: String { gameText("Anyone with the link gets in.") }
  public static var fixedNoteOn: String { gameText("Anyone new needs the link and this PIN.") }
  public static var fixedHasHost: String { gameText("This pitch has a PIN. Only the device that set it can show it.") }
  public static func fixedRowNote(host: Bool, on: Bool, mine: String?) -> String {
    !on ? fixedNoteNone : mine != nil ? fixedNoteOn : host ? fixedHasHost : rowHas
  }
  public static func rowNote(host: Bool, on: Bool, mine: String?) -> String? {
    if !host { return on ? rowHas : nil }
    if mine != nil { return rowNoteOn }
    return on ? rowHasHost : rowNoteOff
  }
}
