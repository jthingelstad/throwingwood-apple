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
  public init() {}

  /// Neither yet: the screen asks.
  public var chosen: Bool { own || pitch != nil }
  /// A pitch of its own is wanted, and there is none.
  public var makes: Bool { own && pitch == nil }

  public mutating func watch(_ p: ScreenPitch) { (own, pitch) = (false, p) }
  public mutating func makeOwn() { (own, pitch) = (true, nil) }
  public mutating func made(_ p: ScreenPitch) { if own { pitch = p } }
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
    self = ScreenHome()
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
    guard chosen, let data = try? JSONEncoder().encode(self) else { return defaults.removeObject(forKey: Self.key) }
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
