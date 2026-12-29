import Foundation
import KubbPitch
import Observation

// The big moments of Baseball Kubb (the web's modes/baseball/moments.js and words.js): what a
// throw did, said once over the pitch in a word, and the card between halves. The game waits
// for each, so they are short: the pitch has already shown the throw.

extension BaseballScore {
  /// One thing the last throw or choice caused, in the engine's order (`view.events`).
  struct Event: Decodable, Equatable {
    let kind: String
    var side, to, why, result, how, winner: String?
    var runs, count, n, round: Int?
    var rebound: Bool?
    var kubbs: [String]?
  }
  /// An empty Lua table can arrive as an object: no events, never a score that fails to read.
  struct Events: Decodable, Equatable {
    var list: [Event] = []
    init(_ list: [Event]) { self.list = list }
    init(from decoder: Decoder) throws { list = (try? decoder.singleValueContainer().decode([Event].self)) ?? [] }
  }
  func event(_ kind: String) -> Event? { events?.list.first { $0.kind == kind } }
}

/// A word over the pitch, and the line under it.
struct BaseballFlash: Equatable {
  enum Tone { case good, bad, note }
  let word: String
  var sub: String?
  let tone: Tone
  let ms: Int
  /// The crowd jumps.
  var cheer = false
}

/// The card's words when a half is over and the game goes on.
struct BaseballHalf: Equatable {
  enum Tone { case run, wood, next, note }
  struct Row: Equatable { let mark: String, tone: Tone, text: String }
  var eyebrow: String?
  let title: String
  let rows: [Row]
  let go: String
  /// A half with nothing to read is over sooner.
  let long: Bool
  var ms: Int { long ? 6500 : 3800 }
}

extension BaseballWords {
  /// How far a big word stands from the screen's middle, to be over the king. A close view, as
  /// on a TV, can have the king far to a side or out of the picture: the word would go with
  /// it, so there it stays in the middle.
  static func aside(king x: CGFloat, in size: CGSize) -> CGFloat {
    let off = x - size.width / 2
    return size.width > size.height && abs(off) <= size.width / 4 ? off : 0
  }

  /// An inning's number, "3rd", as the web's languages number it; `half`: after the word for
  /// a half ("Bottom 3rd"), where some languages need a word between.
  static func inning(_ n: Int, half: Bool = false) -> String {
    switch ScreenWords.shared.language {
    case .da: (half ? "af " : "") + "\(n)."
    case .fr: (half ? "de la " : "") + "\(n)" + (n > 1 ? "e" : "re")
    case .nl: "\(n)" + (half ? "e inning" : "e")
    default: ordinal(n)
    }
  }
  private static func many(_ n: Int, _ one: String, _ more: String) -> String { count(n) + " " + (n == 1 ? one : more) }
  private static func runs(_ n: Int) -> String { many(n, gameText("run"), gameText("runs")) }
  /// Bottom or Top.
  private var side: String { score.half == "bottom" ? gameText("Bottom") : gameText("Top") }

  private func why(_ reason: String?) -> String? {
    switch reason {
    case "king": gameText("Missed the king")
    case "illegal": gameText("Not a legal throw")
    case "base": gameText("Clear the field kubbs first. The base stands again")
    default: nil
    }
  }

  /// One event of a throw as it is said big, or nil for one that is not.
  func flash(_ event: BaseballScore.Event) -> BaseballFlash? {
    let half = score.event("half")
    switch event.kind {
    case "run":
      let n = event.count ?? 1, side = event.side ?? score.batting
      let inning = half?.runs ?? score.latestRuns(side)
      let language = ScreenWords.shared.language
      return .init(
        word: n == 1 && language == .en ? gameText("Run!") : gameText("\(HandWords(languages: [language.rawValue]).runs(n))!"),
        sub: inning > n ? gameText("+\(n) · \(inning) this inning") : "\(name(side)) +\(n)",
        tone: .good, ms: n > 1 ? 1500 : 1200, cheer: true)
    case "king":
      let rebound = event.rebound == true
      return .init(word: gameText("King!"),
                   sub: rebound ? gameText("On the rebound · +1 run · +1 king") : gameText("+1 run · +1 king"),
                   tone: .good, ms: rebound ? 2000 : 1700, cheer: true)
    // the king down before its time: the run and the king go to the other side
    case "early":
      return .init(word: gameText("Early king"),
                   sub: gameText("\(name(event.to ?? Self.other(event.side ?? "A"))) gets a run and a king"), tone: .bad, ms: 2400)
    case "strike":
      let n = event.n ?? 1, reason = why(event.why)
      let sub: String? = reason ?? (n >= 3 ? gameText("Side retired")
        : half != nil ? nil  // the last baton of it: the half's own card says so
        : n == 2 ? gameText("One more ends the half") : gameText("Two left"))
      return .init(word: gameText("Strike \(n)"), sub: sub, tone: .bad, ms: reason == nil ? 1100 : 1900)
    case "returned":
      if event.why == "order" {
        return .init(word: gameText("No run"), sub: gameText("The baton hit the base before the last field kubb. It stands again"),
                     tone: .note, ms: 2400)
      }
      // with a strike, the strike says it
      if score.event("strike") != nil { return nil }
      return .init(word: gameText("Too soon"), sub: why("base"), tone: .note, ms: 1900)
    case "refill":
      return .init(word: gameText("Six more"), sub: gameText("The last inning never runs dry"), tone: .note, ms: 1300)
    case "half":
      guard event.why == "walkoff" else { return nil }
      return .init(word: gameText("Walk-off!"), sub: gameText("\(name(event.side ?? score.home)) wins it in the last inning"),
                   tone: .good, ms: 2200, cheer: true)
    case "throwoff":
      if let result = event.result {
        let hit = result == "hit"
        return .init(word: hit ? gameText("Hit!") : gameText("Miss"), sub: throwoffSays(event, hit: hit),
                     tone: hit ? .good : .bad, ms: 1600, cheer: hit)
      }
      guard let round = event.round, round > 1 else { return nil }
      return .init(word: gameText("Round \(round)"), sub: gameText("All square. One baton each again"), tone: .note, ms: 1500)
    default: return nil
    }
  }

  private func throwoffSays(_ event: BaseballScore.Event, hit: Bool) -> String {
    if event.side == score.away {
      return hit ? gameText("\(name(score.home)) needs one to stay in it") : gameText("\(name(score.home)) can win it with a hit")
    }
    return score.event("final") != nil ? gameText("That settles it") : gameText("Still tied")
  }

  /// "Play ball!", once the lag's winner has chosen.
  func opening(chooser: String) -> BaseballFlash {
    .init(word: gameText("Play ball!"), sub: lag(wonBy: chooser), tone: .good, ms: 2600)
  }

  /// The view is already the next half's. Nil when the game is over with it.
  func halfCard(_ event: BaseballScore.Event, need: MatchNeed?) -> BaseballHalf? {
    guard score.event("final") == nil else { return nil }
    let tied = score.event("throwoff") != nil, early = score.event("early")
    let left = score.phase == "place" ? score.place?.left ?? 0 : 0
    let side = event.side ?? "A", bottom = side != score.away
    // the half just played: the bottom of an inning is over when the next one's top is on
    let inning = bottom && !tied ? score.inning - 1 : score.inning
    let who = within(side), nextUp = name(score.batting), scored = event.runs ?? 0
    let setup = need?.setup, inkast = setup?.projectile == "kubb" ? setup?.of ?? 0 : 0
    var rows = [BaseballHalf.Row(
      mark: String(scored), tone: scored > 0 ? .run : .wood,
      text: scored > 0 ? gameText("\(Self.cap(Self.runs(scored))) for \(who) this half.") : gameText("No runs for \(who) this half."))]
    if let early {
      let to = within(early.to ?? Self.other(early.side ?? "A"))
      rows.append(.init(mark: "K", tone: .run,
                        text: gameText("The king fell before its time: \(to) gets a run and a king, and the pitch stands again.")))
    }
    if tied {
      rows.append(.init(mark: "1", tone: .next, text: gameText("Runs and kings are level. One baton each at the other baseline, \(within(score.away)) first. A hit beats a miss.")))
      return .init(eyebrow: gameText("Tied after \(Self.count(score.innings))"), title: gameText("Throw-off"), rows: rows,
                   go: gameText("Throw-off"), long: true)
    }
    if left > 0 {
      rows.append(.init(mark: String(left), tone: .next, text: left == 1
        ? gameText("One field kubb was left standing. \(nextUp) places it on the baseline, then bats.")
        : gameText("\(Self.cap(Self.count(left))) field kubbs were left standing. \(nextUp) places them on the baseline, then bats.")))
    } else {
      rows.append(.init(mark: String(inkast), tone: .next, text: inkast > 0
        ? gameText("\(nextUp) inkasts \(Self.many(inkast, gameText("kubb"), gameText("kubbs"))), then bats.")
        : gameText("Nothing to inkast. \(nextUp) bats right away.")))
    }
    if score.unlimited == true, score.inning == score.innings, bottom == (score.half != "bottom") {
      rows.append(.init(mark: String(score.innings), tone: .note, text: score.half == "top"
        ? gameText("The last inning never runs dry: batons keep coming until three strikes.") : homeNeeds))
    }
    return .init(
      eyebrow: early != nil ? gameText("Early king") : over(event.why), title: gameText("\(bottom ? gameText("End") : gameText("Middle")) of the \(Self.inning(inning))"), rows: rows,
      go: gameText("\(self.side) of the \(Self.inning(score.inning))"),
      long: scored > 0 || left > 0 || early != nil || score.inning == score.innings)
  }

  /// What ended a half.
  private func over(_ why: String?) -> String? {
    switch why {
    case "strikes": gameText("Three strikes")
    case "batons": gameText("Six batons thrown")
    case "king": gameText("The king fell too soon")
    default: nil
    }
  }

  /// What home needs in the bottom of the last inning.
  private var homeNeeds: String {
    let who = name(score.home)
    let behind = (score.line[score.away]?.R ?? 0) - (score.line[score.home]?.R ?? 0)
    return behind > 0
      ? gameText("\(who) needs \(Self.count(behind)) to tie and \(Self.count(behind + 1)) to win. No limit on batons.")
      : gameText("Tied. The next run wins it for \(within(score.home)). No limit on batons.")
  }
}

extension BaseballScore {
  /// The runs in the latest inning a side has a number for.
  fileprivate func latestRuns(_ side: String) -> Int { (line[side]?.innings ?? []).last { $0 != nil }.flatMap { $0 } ?? 0 }
}

/// What stands over the pitch now, and what waits behind it. `holding`: the game stands still.
/// It is fed every score and says only a new action's, never the one a game was opened on.
@MainActor @Observable final class BaseballMoments {
  enum Step: Equatable { case word(BaseballScore.Event), half(BaseballScore.Event) }
  struct Shown: Equatable {
    let id: Int
    let step: Step
    let score: BaseballScore
    let ms: Int
  }
  private(set) var shown: Shown?
  /// "Play ball!" stands over the first aim and nothing waits for it.
  private(set) var opening: Shown?
  /// The box score is open.
  private(set) var reading = false
  /// It has been: the card stays until its button is pressed, and no longer goes by itself.
  private(set) var kept = false
  /// Counts the times the crowd has jumped.
  private(set) var cheers = 0
  /// Seconds since the last of them.
  @ObservationIgnored private(set) var cheerAge: Double?
  @ObservationIgnored private var waiting: [Shown] = []
  @ObservationIgnored private var seen: BaseballScore?
  @ObservationIgnored private var age = 0.0
  @ObservationIgnored private var openingAge = 0.0
  @ObservationIgnored private var made = 0

  var holding: Bool { shown != nil }
  /// The card between halves is up.
  var half: Bool { if case .half = shown?.step { true } else { false } }
  /// The card between halves is up.
  var card: Bool { if case .half = shown?.step { true } else { false } }

  func reset() {
    if shown != nil { shown = nil }
    if opening != nil { opening = nil }
    if reading { reading = false }
    if kept { kept = false }
    waiting = []
    seen = nil
    cheerAge = nil
  }

  func see(_ given: BaseballScore?, need: MatchNeed?) {
    guard var score = given else { return }
    // the same moment seen from the other end is nothing new to say
    if let seen, let place = score.place, let before = seen.place, place.kubb == before.kubb, place.left == before.left {
      (score.place, score.first, score.frame) = (seen.place, seen.first, seen.frame)
    }
    guard score != seen else { return }
    let was = seen
    seen = score
    // a game opened part way does not play its last moment again
    guard let was else { return }
    let words = BaseballWords(score: score) { $0 }
    if was.phase == "choose", score.phase == "play" {
      opening = make(.word(.init(kind: "opening", side: was.chooser)), score, words.opening(chooser: was.chooser ?? "A").ms)
      openingAge = 0
    }
    var next: [Shown] = []
    for event in score.events?.list ?? [] {
      if let flash = words.flash(event) { next.append(make(.word(event), score, flash.ms)) }
      if event.kind == "half", let half = words.halfCard(event, need: need) { next.append(make(.half(event), score, half.ms)) }
    }
    // a newer action's moments take over
    guard !next.isEmpty else { return }
    waiting = next
    advance()
  }

  private func make(_ step: Step, _ score: BaseballScore, _ ms: Int) -> Shown {
    made += 1
    return Shown(id: made, step: step, score: score, ms: ms)
  }

  private func advance() {
    age = 0
    reading = false
    kept = false
    shown = waiting.isEmpty ? nil : waiting.removeFirst()
    guard let shown else { return }
    // one word at a time
    opening = nil
    if case .word(let event) = shown.step, BaseballWords(score: shown.score, name: { $0 }).flash(event)?.cheer == true {
      cheers += 1
      cheerAge = 0
    }
  }

  func tick(_ dt: Double) {
    let dt = min(max(dt, 0), 0.1)
    if let cheerAge { self.cheerAge = cheerAge < 10 ? cheerAge + dt : nil }
    if let opening {
      openingAge += dt
      if openingAge * 1000 >= Double(opening.ms) { self.opening = nil }
    }
    guard let shown, !kept else { return }
    age += dt
    if age * 1000 >= Double(shown.ms) { advance() }
  }

  /// Ends what shows now, for a player who is ready. False when nothing waits on one.
  @discardableResult func skip() -> Bool {
    guard shown != nil else { return false }
    advance()
    return true
  }
  func read(_ on: Bool) {
    reading = on && card
    if reading { kept = true }
  }
}
