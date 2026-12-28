import KubbEngine
import KubbPitch
import KubbRenderer

// The iPhone and iPad app's anonymous counts (docs/ANALYTICS.md, the one list): the screen
// as it changes, and the fixed actions where they happen. Only names from the kit's lists
// go (AppCounter); nothing at all from a Kid match (since 2.1 only a 2.0 host's Kid pitch on
// engine 1.13), not even its start or finish
// (Jamie, 2026-12-09: "No feedback in kid mode. No counting. Kid mode is just playing.").

extension GameModel {
  /// A Kid match is the one on the pitch: the engine's `need.kid`, on every need of a Kid
  /// match (a raise and the end included), never the drawn line, which a restore does not
  /// bring back until the next throw.
  var kidMatchShown: Bool { pitch?.need?.kid == true }

  /// One action, unless a Kid match is on the screen.
  func count(_ action: CountedAction?) {
    guard let action, !kidMatchShown else { return }
    AppCounter.shared.count(.action(action))
  }

  /// The screen now shown, counted when it is another than the last one counted (a menu,
  /// a sheet or a card over a match and back is the same screen).
  func countScreen() {
    let shown: CountedScreen? =
      switch screen {
      case .home: .home
      case .practice: .practice
      case .match: replay != nil ? .replay : bots != nil ? .watch : sealed != nil ? .replay : online != nil ? .onlineMatch : .solo
      case .pitch: .onlineLobby
      case .settings: .settings
      default: nil
      }
    guard let shown, shown != countedScreen else { return }
    countedScreen = shown
    guard !kidMatchShown else { return }
    AppCounter.shared.count(.screen(shown))
  }

  /// A match starting on this device: solo from `start`, online when the pitch's match
  /// begins (once a match number, a reconnect is not a start).
  func countMatchStarted() {
    guard let pitch else { return }
    if let online {
      guard !online.observing, let n = online.controller.matchNumber else { return }
      let key = MatchKey(pitch: ObjectIdentifier(online), n: n)
      guard countedStart != key else { return }
      countedStart = key
      keepOnlineGame()
    } else {
      countedSoloOpen = true
    }
    if kidMatchShown || online?.kidPitch == true { return }
    count(online == nil ? .matchStartedSolo : .matchStartedOnline)
    count(.scene(pitch.scene.look ?? "day"))
    if online == nil { count(.opponent(selections["computer"])) }
  }

  /// The winner card shown: once for each match this device played.
  func countMatchFinished() {
    guard sealed == nil, pitch != nil else { return }
    if let online {
      guard !online.observing, let n = online.controller.matchNumber else { return }
      let key = MatchKey(pitch: ObjectIdentifier(online), n: n)
      guard countedFinish != key else { return }
      countedFinish = key
    } else {
      guard countedSoloOpen else { return }
      countedSoloOpen = false
    }
    if kidMatchShown || online?.kidPitch == true { return }
    modes.finished()
    if Engine.playsModes(pitch?.engine.minor) { HandMilestones.shared.finished() }
    count(online == nil ? .matchFinishedSolo : .matchFinishedOnline)
  }
}

/// A match on a pitch, kept in memory only so a reconnect is not counted again.
struct MatchKey: Equatable {
  let pitch: ObjectIdentifier
  let n: Int
}
