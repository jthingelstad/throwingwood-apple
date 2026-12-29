import Foundation
import KubbPitch

// The pitch a big screen belongs to (docs/TVOS.md "Watch a pitch"; Jamie, 2026-12-27: "If a
// TV has ever watched a pitch, it should by default go to that pitch"). Apart from any
// screen, as the kiosk's clocks are (Kiosk.swift).

/// A pitch this screen watches.
public struct ScreenPitch: Codable, Equatable, Sendable {
  public let code: String
  public var name: String?
  public var tag: String?
  /// What the pitch asks for at its door: a TV that starts again is not asked by hand.
  public var pin: String?
  public init(code: String, name: String? = nil, tag: String? = nil, pin: String? = nil) {
    (self.code, self.name, self.tag, self.pin) = (code, name, tag, pin)
  }
  /// What it goes by, as everywhere else: its name, else its tag.
  public var title: String? { name ?? tag }
}

public struct ScreenHome: Codable, Equatable, Sendable {
  /// The api made the pitch for this screen, and makes it another when it has ended.
  public private(set) var own = false
  public private(set) var pitch: ScreenPitch?
  /// The last pitch the screen was on before this one: the way back from a mistaken pick.
  public private(set) var before: Place?
  /// `pitch` was picked and the screen has not been on it yet, so it is no way back from the
  /// next pick. Nil on a screen that kept its pitch before this was kept.
  private var untried: Bool?
  public init() {}

  /// A pitch the screen belonged to, and whose it was.
  public struct Place: Codable, Equatable, Sendable {
    public let own: Bool
    public let pitch: ScreenPitch
  }

  /// Neither yet: the screen asks.
  public var chosen: Bool { own || pitch != nil }
  /// A pitch of its own is wanted, and there is none.
  public var makes: Bool { own && pitch == nil }

  public mutating func watch(_ p: ScreenPitch) {
    if p.code == before?.pitch.code, let back = before { return go(to: back) }
    // picked again: nothing about it changes, its PIN least of all
    if p.code == pitch?.code { return }
    keepBefore()
    (own, pitch) = (false, p)
  }
  public mutating func makeOwn() {
    keepBefore()
    (own, pitch) = (true, nil)
  }
  public mutating func made(_ p: ScreenPitch) { if own { pitch = p } }
  /// The screen is on its pitch: `pin` when somebody typed it at the door.
  public mutating func reached(pin: String? = nil) {
    untried = nil
    if let pin { pitch?.pin = pin }
  }
  private mutating func go(to place: Place) {
    keepBefore()
    if before == place { before = nil }
    (own, pitch, untried) = (place.own, place.pitch, nil)
  }
  private mutating func keepBefore() {
    if let pitch, untried != true { before = Place(own: own, pitch: pitch) }
    untried = true
  }
  public mutating func named(_ name: String?, tag: String?, code: String) {
    guard pitch?.code == code else { return }
    if let name { pitch?.name = name }
    if let tag { pitch?.tag = tag }
  }

  /// How a try to be on the pitch ended.
  public enum End: Equatable, Sendable {
    /// Not reached, full, or busy: tried again later.
    case away
    /// The pitch is over, or will not have this screen.
    case gone
  }
  /// The pitch has gone from this screen. True when the screen must be asked again: a
  /// pitch somebody chose is kept through anything but its end, one of the screen's own is
  /// simply made again.
  public mutating func ended(_ how: End) -> Bool {
    if own { pitch = nil; return false }
    guard how == .gone else { return false }
    let back = before
    self = ScreenHome()
    before = back
    return true
  }

  public static let key = "tv.home"
  public static func load(_ defaults: UserDefaults) -> ScreenHome {
    guard let data = defaults.data(forKey: key), let home = try? JSONDecoder().decode(ScreenHome.self, from: data),
      home.pitch.map({ OpenGames.isCode($0.code) }) ?? true
    else { return ScreenHome() }
    return home
  }
  public func save(_ defaults: UserDefaults) {
    guard chosen || before != nil, let data = try? JSONEncoder().encode(self) else { return defaults.removeObject(forKey: Self.key) }
    defaults.set(data, forKey: Self.key)
  }
}

/// Whether the screen shows its pitch or stands at its start. Somebody who pressed Menu gets
/// the start's buttons, and the pitch comes back by itself when they are done with them.
public struct ScreenStep: Equatable, Sendable {
  public private(set) var aside = false
  public init() {}
  public mutating func stepAside() { aside = true }
  public mutating func back() { aside = false }
  /// True when the pitch should be shown now. `faded`: the start's buttons have gone.
  public mutating func shows(people: Int, faded: Bool) -> Bool {
    if people == 0 || faded { aside = false }
    return people > 0 && !aside
  }
}
