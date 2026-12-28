import Foundation

/// Which lane somebody watching Kubb 99, or a King Race of more than two, sees large: a watcher, a room's display, or a player
/// who is out (the web's src/modes/speed/many-watch.js). It goes to where something happens:
/// a crack about to come, one that just came, a clear. While a person is still in, it is a
/// person's lane, never a computer's.
struct ManyWatch {
  /// Seconds: a lane is shown this long at the least, and at the most while another could be;
  /// one that went out is still seen a moment; and how long what just happened counts.
  static let least = 4.0, most = 12.0, gone = 3.0, fresh = 2.5

  private(set) var lane: String?
  private var since = -TimeInterval.infinity
  private var outAt: TimeInterval?
  private var was: RaceScore?
  private var hot: [String: (at: TimeInterval, worth: Int)] = [:]

  /// `lane`: the one on the screen as the watching begins (your own, as you go out).
  init(lane: String? = nil, at now: TimeInterval = 0) {
    self.lane = lane
    if lane != nil { since = now }
  }

  /// The lanes there are to show: people still in and here, else whoever is in and
  /// here (the computers), else whoever is in, else all.
  static func from(_ race: RaceScore, away: Set<String> = []) -> [String] {
    let all = race.lanes.keys.sorted(), still = all.filter { race.lanes[$0]?.done == false }
    let here = still.filter { !away.contains($0) }, people = here.filter { race.lanes[$0]?.cpu == false }
    return [people, here, still].first { !$0.isEmpty } ?? all
  }

  private mutating func note(_ race: RaceScore, _ now: TimeInterval) {
    defer { was = race }
    guard let was else { return }
    for (id, b) in race.lanes {
      guard let a = was.lanes[id] else { continue }
      let worth = b.out != nil && a.out == nil ? 5
        : (b.cracks ?? 0) > (a.cracks ?? 0) ? 4 : (b.clears ?? 0) > (a.clears ?? 0) ? 3 : race.many == nil && b.left < a.left ? 2 : 0
      if worth > 0 { hot[id] = (now, worth) }
    }
  }

  private func worth(_ race: RaceScore, _ id: String, _ ms: Int, _ now: TimeInterval) -> Int {
    let just = hot[id].map { now - $0.at < Self.fresh ? $0.worth : 0 } ?? 0
    return max(just, race.danger(id) * 2)
  }

  /// The lane to show large now. `ms`: since GO. `now`: seconds of any steady clock.
  mutating func at(_ race: RaceScore, ms: Int, now: TimeInterval, away: Set<String> = []) -> String {
    if race != was { note(race, now) }
    let lanes = Self.from(race, away: away), age = now - since
    guard let shown = lane, let mine = race.lanes[shown] else { return go(lanes.first ?? "A", now) }
    if race.phase == "over" { return shown }
    if mine.done {
      if outAt == nil { outAt = now }
      if now - outAt! < Self.gone { return shown }
    } else if lanes.contains(shown), age < Self.least { return shown }
    let others = lanes.filter { $0 != shown }.map { (id: $0, worth: worth(race, $0, ms, now)) }
    guard let best = others.min(by: { ($1.worth, $0.id) < ($0.worth, $1.id) }) else { return shown }
    if !lanes.contains(shown) || best.worth > worth(race, shown, ms, now) { return go(best.id, now) }
    // nothing anywhere: the next one round, so everybody is seen
    if age >= Self.most { return go((others.first { $0.id > shown } ?? others[0]).id, now) }
    return shown
  }

  private mutating func go(_ id: String, _ now: TimeInterval) -> String {
    (lane, since, outAt) = (id, now, nil)
    return id
  }
}
