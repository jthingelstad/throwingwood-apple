import Foundation
import KubbPitch
import SwiftUI

/// King Race's words that flash over the pitch and are gone (the web's
/// src/modes/speed/moments.js). None of them holds the race: the next aim opens under it.
/// Kubb 99 says the rest under its header, so there only your own early king is called.
struct RaceCalls: Equatable {
  struct Call: Equatable, Identifiable {
    enum Kind { case open, finish, early }
    let id: Int
    let kind: Kind
    let words: [String]
    /// Yours is large over the pitch, theirs small under the lanes.
    let mine: Bool
    let ms: Int
  }
  private struct Seen: Equatable { var open, done: Bool }
  private var seen: [String: Seen] = [:]
  private var count = 0
  /// Of a crowd, only the first king open is news.
  private var opened = false

  /// The calls new in `race` at `ms` since GO. What was already so when a race is first
  /// seen is not news, and a lane's wood does its work before it is told (`known`).
  mutating func hear(_ race: RaceScore, me: String?, at ms: Int) -> [Call] {
    var calls: [Call] = []
    for id in race.lanes.keys.sorted() {
      guard let lane = race.lanes[id] else { continue }
      guard var was = seen[id] else {
        seen[id] = Seen(open: lane.kingOpen, done: lane.done)
        continue
      }
      if race.phase != "over", lane.known > ms { continue }
      let mine = id == me
      func call(_ kind: Call.Kind, _ words: [String], _ ms: Int) {
        guard race.many == nil || mine && kind == .early else { return }
        count += 1
        calls.append(Call(id: count, kind: kind, words: words, mine: mine, ms: ms))
      }
      let who = lane.shownName
      if !was.done, let time = lane.time {
        call(.finish, mine ? [gameText("Finish"), RaceWords.finish(time)] : ["\(who) \(RaceWords.finish(time))"], mine ? 1600 : 1800)
      } else if !was.done, lane.out == "early" {
        call(.early, [mine ? gameText("Early king") : gameText("\(who) toppled the king early")], mine ? 1600 : 2000)
      } else if !was.open, lane.kingOpen, !lane.done {
        if mine || !race.crowd || !opened { call(.open, [mine ? gameText("King's open") : gameText("\(who)'s king is open")], mine ? 1000 : 1800) }
        opened = true
      }
      was.open = lane.kingOpen
      was.done = lane.done
      seen[id] = was
    }
    return calls
  }
}

struct RaceCallWords: View {
  let call: RaceCalls.Call
  let reduced: Bool
  /// A phone on its side.
  var low = false
  /// Its middle: under the two lanes on a wide screen (the web's --sp-big-top and .sp-small).
  static func middle(mine: Bool, low: Bool, page: CGSize, room: CGFloat) -> CGFloat {
    if page.width >= 900, page.height >= 560, !low { return mine ? max(room * 0.21, 232) + 29 : 218 }
    return mine ? room * 0.27 + (low ? 10 : 0) : low ? 90 : 178
  }
  @State private var shown = false
  private var color: Color {
    // the web's --sp-them, --sp-behind and --sp-me
    !call.mine ? Color(red: 0.231, green: 0.510, blue: 0.965)
      : call.kind == .early ? Color(red: 1, green: 0.435, blue: 0.380) : Color(red: 1, green: 0.824, blue: 0.247)
  }
  var body: some View {
    VStack(spacing: 4) {
      ForEach(Array(call.words.enumerated()), id: \.offset) { i, word in
        InkWord(text: word, size: call.mine ? (i == 0 ? 58 : 41) * (low ? 0.76 : 1) : 18, color: color, edge: call.mine ? 4.5 : 2.5)
      }
    }
    .scaleEffect(shown || reduced || !call.mine ? 1 : 0.5)
    .opacity(shown || reduced ? 1 : 0)
    .onAppear { withAnimation(call.mine ? .spring(duration: 0.24, bounce: 0.35) : .easeOut(duration: 0.2)) { shown = true } }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("hand.call")
  }
}
