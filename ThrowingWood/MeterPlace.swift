import KubbPitch
import KubbRenderer
import SwiftUI

/// The throw's meter on this device's screen. There is no choice any more: the timed
/// throw is the one throw, drawn on the linear meter's bar at the right wherever it has
/// its room, else on the clock (the owner, 2026-12-03 and 12-04; ThrowMeter.swift). The
/// old `pitch.meter` and `pitch.meterSide` defaults are no longer read.
struct MeterPlace {
  let side = MeterSide.right

  /// How to throw, on the How to throw card and for VoiceOver.
  static var howTo: String {
    gameText("Tap the pitch to aim, or drag anywhere to move the circle. Tap THROW and the ring drops on its own; tap in the stripes for POWER, then tap as the knob crosses the solid mark to RELEASE.")
  }

  /// The meter a screen of `bounds` with `safe` insets shows.
  func layout(bounds: CGRect, safe: UIEdgeInsets) -> MeterLayout {
    MeterLayout.make(
      side: side, bounds: bounds, safeTop: safe.top, safeBottom: safe.bottom, safeLeft: safe.left,
      safeRight: safe.right)
  }
}

/// The room the linear meter takes at the screen's edge, for the plan's buttons.
struct MeterRoom: Equatable {
  var edge: Edge.Set = .trailing
  var width: CGFloat = 0
}

private struct MeterRoomKey: EnvironmentKey {
  static let defaultValue = MeterRoom()
}

extension EnvironmentValues {
  var meterRoom: MeterRoom {
    get { self[MeterRoomKey.self] }
    set { self[MeterRoomKey.self] = newValue }
  }
}

/// The whole screen (safe area included) and its safe area: a phone on its side
/// lays the match out on `WideLayout`'s frames, which are in these coordinates.
struct ScreenGeometry: Equatable {
  var size = CGSize.zero
  var safe = ScreenInsets()
  var wide: Bool { WideLayout.isWide(size) }
  /// A phone on its side: a card's rows have little height to share.
  var short: Bool { wide && size.height < 600 }
  /// A window at least 1100 by 600 (the web's wide layouts, `WideColumns`): the home, Play
  /// a bot, the lobby and Settings from home spread into columns. Never a phone.
  var columns: Bool { WideColumns.on(size) }
}

private struct ScreenGeometryKey: EnvironmentKey {
  static let defaultValue = ScreenGeometry()
}

extension EnvironmentValues {
  var screenGeometry: ScreenGeometry {
    get { self[ScreenGeometryKey.self] }
    set { self[ScreenGeometryKey.self] = newValue }
  }
}
