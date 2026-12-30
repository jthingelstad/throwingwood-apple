import Foundation
import KubbPitch
import SwiftUI

/// The words and numbers of Speed Kubb's two races (the web's modes/speed/words.js,
/// pages.js and many-view.js). The race is the engine's: nothing here decides it.
enum RaceWords {
  /// Out of a race by leaving it.
  static var left: String { ScreenWords.shared.language == .en ? "Left" : gameText("race.Left") }
  static let kubbs = 5

  /// 42.3, 1:07.9: cut, never rounded up.
  static func clock(_ ms: Int?, digits: Int = 1) -> String {
    guard let ms else { return "–" }
    let whole = max(0, ms), seconds = whole / 1000, minutes = seconds / 60
    let left = minutes > 0 ? String(format: "%d:%02d", minutes, seconds % 60) : String(seconds)
    guard digits > 0 else { return left }
    return left + ScreenWords.shared.decimal("." + String(format: "%03d", whole % 1000).prefix(digits))
  }
  static func finish(_ ms: Int) -> String { clock(ms, digits: 2) }
  /// Two times side by side: hundredths, or thousandths for both where those read the same.
  static func finishes(_ a: Int?, _ b: Int?) -> (String, String) {
    let same = a != nil && b != nil && clock(a, digits: 2) == clock(b, digits: 2)
    return (clock(a, digits: same ? 3 : 2), clock(b, digits: same ? 3 : 2))
  }

  struct Standing: Equatable { let lead: Int, words: String }
  /// Who is ahead, from `me`: more down, or level on kubbs the one who got there sooner.
  static func standing(_ me: RaceScore.Lane, _ them: RaceScore.Lane) -> Standing {
    let a = me.progress, b = them.progress
    if a != b {
      let n = abs(a - b), what = n == 1 ? gameText("1 kubb") : gameText("\(n) kubbs")
      return a > b ? .init(lead: 1, words: gameText("\(what) ahead")) : .init(lead: -1, words: gameText("\(what) behind"))
    }
    let gap = a > 0 && me.times.count >= a && them.times.count >= a ? me.times[a - 1] - them.times[a - 1] : 0
    guard abs(gap) >= 100 else { return .init(lead: 0, words: ScreenWords.shared.language == .en ? "level" : gameText("race.level")) }
    let said = ScreenWords.shared.decimal(String(format: "%.1f", Double(abs(gap)) / 1000))
    return gap < 0 ? .init(lead: 1, words: gameText("\(said) s ahead")) : .init(lead: -1, words: gameText("\(said) s behind"))
  }

  /// A King Race lane in words, for VoiceOver.
  static func lane(_ name: String, _ lane: RaceScore.Lane) -> String {
    let king = lane.time != nil ? gameText(", king down") : lane.out != nil ? ", " + gameText("Out").lowercased()
      : lane.kingOpen ? gameText(", king open") : ""
    let down = min(kubbs, lane.progress)
    return lane.batons == 1 ? gameText("\(name): \(down) of 5 kubbs down, \(lane.batons) baton\(king)")
      : gameText("\(name): \(down) of 5 kubbs down, \(lane.batons) batons\(king)")
  }
  /// A Kubb 99 lane in words, for VoiceOver.
  static func manyLane(_ name: String, _ lane: RaceScore.Lane, cracksOut: Int) -> String {
    if lane.out != nil { return name + ": " + gameText("Out").lowercased() }
    let field = lane.field?.items.count ?? 0, coming = lane.incoming ?? 0
    var parts = [gameText("\(name): \(lane.downNow) of 5 kubbs down")]
    if field > 0 { parts.append(gameText("\(field) in the field")) }
    parts.append(gameText("\(lane.cracks ?? 0) of \(cracksOut) cracks"))
    if coming > 0 { parts.append(gameText("\(coming) coming")) }
    return parts.joined(separator: ", ")
  }

  static func place(_ n: Int) -> String { BaseballWords.ordinal(n) }
  /// German says "auf Platz 3", with no ordinal.
  static func finishPlace(_ n: Int) -> String { ScreenWords.shared.language == .de ? String(n) : place(n) }
}

extension RaceScore {
  /// The race in a few words, from your own lane (the web's speed/index.js `brief`).
  var brief: String? {
    guard let me = lanes[lane ?? "A"] else { return nil }
    if let many {
      let still = lanes.values.filter { $0.out == nil }.count
      if me.out != nil { return gameText("Out, \(still) of \(lanes.count) in") }
      return gameText("\(me.cracks ?? 0) of \(many.cracksOut) cracks, \(still) of \(lanes.count) in")
    }
    if let time = me.time { return gameText("King down in \(RaceWords.finish(time))") }
    if me.out != nil { return gameText("Out") }
    return gameText("\(min(kubbs, me.progress)) of \(kubbs) down")
  }
}

extension RaceScore.Lane {
  var times: [Int] { splits?.items ?? [] }
  /// One for each baseline kubb down, one more for the king.
  var progress: Int { max(times.count, RaceWords.kubbs - left) }
  /// The kubbs down on the pitch it plays now: a clear in Kubb 99 sets up a fresh one.
  var downNow: Int { min(RaceWords.kubbs, max(0, RaceWords.kubbs - left)) }
}

extension RaceScore {
  /// King Race with more than two in it.
  var crowd: Bool { many == nil && lanes.count > 2 }
  /// A race somebody can watch from lane to lane: Kubb 99, or King Race with a crowd.
  var led: Bool { many != nil || crowd }
  /// King Race's other lane: of more than two, the rival in front.
  func other(_ side: String) -> String {
    crowd ? inFront.first { $0 != side } ?? "A" : side == "B" ? "A" : "B"
  }
  /// King Race's lanes from the front: the engine's own order once it is over, else those who
  /// finished by their time, then the most kubbs down and the sooner, then those out, the
  /// latest first (the web's speed/words.ts `raceOrder`).
  var inFront: [String] {
    if let order, order.count == lanes.count { return order }
    func key(_ id: String) -> (Int, Int, Int) {
      guard let lane = lanes[id] else { return (3, 0, 0) }
      if let time = lane.time { return (0, time, 0) }
      if lane.out != nil { return (2, -(lane.outAt ?? 0), 0) }
      let n = lane.progress
      return (1, -n, n > 0 && lane.times.count >= n ? lane.times[n - 1] : 0)
    }
    return lanes.keys.sorted { a, b in
      let (x, y) = (key(a), key(b))
      return x == y ? a < b : x < y
    }
  }
  /// Whose pitch stands `n` places from `side` in King Race (1 to the right, -1 to the left).
  /// Everybody keeps the same neighbours: a race of two has one, to the right.
  func neighbour(_ n: Int, of side: String) -> String? {
    guard n != 0, many == nil else { return nil }
    guard crowd else { return n == 1 ? other(side) : nil }
    let all = lanes.keys.sorted(), nth = abs(n) * 2 - (n > 0 ? 1 : 0)
    guard nth < all.count, let at = all.firstIndex(of: side) else { return nil }
    return all[((at + n) % all.count + all.count) % all.count]
  }

  /// "Bot 4" as its tile says it, a person's own name, or "You".
  func manyName(_ id: String, me: String?) -> String {
    guard id != me, let lane = lanes[id] else { return gameText("You") }
    return lane.cpu ? gameText("Bot \(tag(id))") : lane.name
  }
  /// The people of a race of more than two with one name, told apart in the order of their lanes, as its lobby
  /// does: "Lucky Larch" and "Lucky Larch II" (the web's many-view.js `tellApart`).
  func toldApart() -> RaceScore {
    guard led else { return self }
    var race = self
    let people = lanes.filter { !$0.value.cpu && !$0.value.name.isEmpty }.map { (id: $0.key, name: $0.value.name) }.sorted { $0.id < $1.id }
    for (id, name) in Names.apart(people) { race.lanes[id]?.name = name }
    return race
  }
  /// A rival in a letter or two: a computer's number, a person's initials, or "L2" for the
  /// second with a name.
  func tag(_ id: String) -> String {
    guard let lane = lanes[id] else { return id }
    if lane.cpu {
      let digits = String(lane.name.reversed().prefix { $0.isNumber }.reversed())
      return digits.isEmpty ? "1" : digits
    }
    let words = lane.name.split(separator: " ")
    if words.count > 1, let first = words[0].first, let nth = ["II", "III", "IV", "V", "VI", "VII", "VIII"].firstIndex(of: String(words.last!)) {
      return String(first).uppercased() + String(nth + 2)
    }
    let letters = words.compactMap(\.first).prefix(2)
    return letters.isEmpty ? id : String(letters).uppercased()
  }

  /// The lanes in order, people first.
  var inOrder: [String] {
    lanes.keys.sorted { a, b in
      let x = lanes[a]?.cpu == true, y = lanes[b]?.cpu == true
      return x == y ? a < b : y
    }
  }

  /// The rivals, the one in most trouble first; those out last, the latest first.
  func byTrouble(_ me: String) -> [String] {
    func load(_ lane: Lane) -> Int { (lane.field?.items.count ?? 0) + (lane.incoming ?? 0) }
    return lanes.keys.filter { $0 != me }.sorted { x, y in
      guard let a = lanes[x], let b = lanes[y] else { return x < y }
      if a.done != b.done { return b.done }
      if a.done { return (a.outAt ?? 0, y) > (b.outAt ?? 0, x) }
      if a.cracks != b.cracks { return (a.cracks ?? 0) > (b.cracks ?? 0) }
      return load(a) == load(b) ? x < y : load(a) > load(b)
    }
  }

  struct Next: Equatable { var lands = 0, crack = false }
  /// What lands on a lane next if it knocks none down: those that will stand before one
  /// cracks the field, and whether the very next does.
  func next(_ id: String) -> Next {
    guard let lane = lanes[id], !lane.done, let many else { return Next() }
    let next = lane.next?.items ?? [], over = next.firstIndex { $0.cracks == true }
    let room = max(0, (many.fieldMax ?? 5) - (lane.field?.items.count ?? 0))
    return Next(lands: min(over ?? next.count, room), crack: over == 0)
  }
  /// That in words, beside the field, at `t` ms since GO: the line, and a small one for the rest.
  func coming(_ id: String, at t: Int) -> (line: String, more: String) {
    guard let lane = lanes[id] else { return ("", "") }
    if lane.out != nil { return (gameText("Out"), "") }
    guard !lane.done, let k = lane.next?.items.first else { return ("", "") }
    let s = max(0, Int((Double(k.at - t) / 1000).rounded(.up))), rest = (lane.incoming ?? 1) - 1
    return (k.cracks == true ? gameText("Crack in \(s)") : gameText("Kubb in \(s)"), rest > 0 ? gameText("\(rest) more") : "")
  }
  /// 2 when what lands next would put the lane out, 1 with one crack left, else 0.
  func danger(_ id: String) -> Int {
    guard let lane = lanes[id], !lane.done, let many, many.cracksOut - (lane.cracks ?? 0) <= 1 else { return 0 }
    return next(id).crack ? 2 : 1
  }

  /// (a race of eight is over when one is left, or its time is up)
  private var whyMany: String { how == "time" ? gameText("Ahead when time ran out") : gameText("The last one in") }
  /// The end card's first words: who won, and how. `me` is nil for somebody watching.
  func headline(winner: String?, me: String?) -> (title: String, detail: String?) {
    if let said = deadHeat(winner: winner) {
      guard many != nil, let me, let place = place(me) else { return said }
      return (said.title, gameText("You came \(RaceWords.finishPlace(place)) of \(lanes.count)"))
    }
    let winner = winner ?? ""
    let title = winner == me ? gameText("You win") : gameText("\(many == nil ? name(winner, me: me) : manyName(winner, me: me)) wins")
    if many != nil {
      if winner == me { return (title, whyMany) }
      return (title, me.flatMap(place).map { gameText("You came \(RaceWords.finishPlace($0)) of \(lanes.count)") } ?? (me == nil ? whyMany : nil))
    }
    if crowd, how != "time" { return crowdHeadline(title, won: winner == me, me: me) }
    if how == "time" { return (title, gameText("Most kubbs down at \(RaceWords.clock(limit, digits: 0))")) }
    let side = me ?? winner, mine = lanes[side]?.out, theirs = lanes[other(side)]?.out
    if winner == side {
      if theirs == "early" { return (title, gameText("\(name(other(side), me: me)) toppled the king early")) }
      if theirs == "left" { return (title, gameText("\(name(other(side), me: me)) left the race")) }
    } else {
      if mine == "early" { return (gameText("Early king"), gameText("The king fell before your \(kubbs) kubbs")) }
      if mine == "left" { return (title, gameText("You left the race")) }
    }
    return (title, nil)
  }
  /// Of more than two: the last one in, or how far down you came.
  private func crowdHeadline(_ title: String, won: Bool, me: String?) -> (title: String, detail: String?) {
    if let me, !won {
      if lanes[me]?.out == "early" { return (gameText("Early king"), gameText("The king fell before your \(kubbs) kubbs")) }
      return (title, gameText("You came \(RaceWords.finishPlace((inFront.firstIndex(of: me) ?? 0) + 1)) of \(lanes.count)"))
    }
    return (title, how == "last" || how == "out" ? gameText("The last one in") : nil)
  }
  /// The head of the end shown as you go out, before the race is over: your place is final.
  func outHeadline(me: String) -> (title: String, detail: String?) {
    let place = place(me) ?? lanes.values.filter { !$0.done }.count + 1
    return (gameText("You're out"), gameText("You came \(RaceWords.finishPlace(place)) of \(lanes.count)"))
  }

  /// The lanes from the first place to the last; while the race runs, those still in lead.
  var standings: [String] {
    if let order, Set(order) == Set(lanes.keys) { return order }
    func rank(_ id: String) -> (Int, Int) {
      guard let lane = lanes[id] else { return (.max, 0) }
      return lane.done ? (lane.place ?? lanes.count, -(lane.outAt ?? 0)) : (0, lane.cracks ?? 0)
    }
    return lanes.keys.sorted().sorted { rank($0) < rank($1) }
  }

  func name(_ id: String, me: String?) -> String {
    id == me ? gameText("You") : lanes[id]?.shownName ?? gameText("Lane \(id)")
  }
  func place(_ id: String) -> Int? {
    lanes[id]?.place ?? order?.firstIndex(of: id).map { $0 + 1 }
  }

  /// The big time on King Race's end card, and the line under it: none where nobody has a time
  /// (you won because the other left, or a race level at the limit), as on the web.
  func bigTime(me: String?) -> (time: String?, under: String?) {
    let side = me ?? winner ?? "A", other = other(side)
    guard let mine = lanes[side] else { return (nil, nil) }
    let theirs = lanes[other]?.time
    if mine.time != nil { return (RaceWords.finishes(mine.time, theirs).0, nil) }
    if mine.out != nil { return (gameText("Out"), nil) }
    if how == "time" { return (RaceWords.clock(limit, digits: 0), nil) }
    if theirs == nil { return (nil, nil) }
    guard me != nil else { return (RaceWords.finishes(theirs, nil).0, nil) }
    let got = mine.progress >= kubbs ? gameText("Your king was open") : gameText("You had \(mine.progress) of \(kubbs) kubbs down")
    return (RaceWords.finishes(theirs, nil).0, gameText("\(name(other, me: me))'s time. \(got)."))
  }
}

/// This device's best King Race: a finished time, never a race lost to an early king.
enum RaceBest {
  static let key = "tw.speed.best.kingrace"
  /// Keeps `ms` where it is the best, and says so.
  static func keep(_ ms: Int?, in defaults: UserDefaults) -> String? {
    let before = (defaults.object(forKey: key) as? Int).flatMap { $0 > 0 ? $0 : nil }
    if let ms, ms > 0, before == nil || ms < before! {
      defaults.set(ms, forKey: key)
      return before.map { gameText("New best, \(RaceWords.finish($0 - ms)) faster") } ?? gameText("Your first King Race time")
    }
    return before.map { gameText("Your best \(RaceWords.finish($0))") }
  }
}

// MARK: - The parts

private func hex(_ n: Int) -> Color {
  Color(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
}
private let raceInk = hex(0x16130f), racePaper = hex(0xfbf6ea), raceMe = hex(0xffd23f), raceThem = hex(0x3b82f6)
/// A count's numbers and its GO, before a race and before a throw to go (TogoCountView).
let countNumbers = hex(0xf25c54), countGo = hex(0x4fe08f)
let raceBehind = hex(0xff6f61)
private let raceAhead = countGo, raceSlate = hex(0x232a35)
/// A race's colours, for its end page (ModeEnd.swift).
enum RaceLook { static let ink = raceInk, paper = racePaper, me = raceMe }

private func raceFace(_ size: CGFloat) -> Font { .custom("LondrinaSolid-Black", fixedSize: size) }

private extension ManyCall {
  var color: Color {
    switch kind {
    case .good: raceAhead
    case .bad: raceBehind
    case .mine: raceMe
    case .out: racePaper
    }
  }
}

/// Words over the pitch with an ink edge and no plate.
struct InkWord: View {
  let text: String
  let size: CGFloat
  var color = racePaper
  var edge: CGFloat = 2.5
  /// A long line takes two, in the middle, rather than the screen's edges.
  var wraps = false
  var body: some View {
    let face = Text(text).font(raceFace(size)).monospacedDigit().lineLimit(wraps ? nil : 1).multilineTextAlignment(.center)
    ZStack {
      ForEach(0..<12, id: \.self) { i in
        let a = Double(i) * .pi / 6
        face.foregroundStyle(raceInk).offset(x: cos(a) * edge, y: sin(a) * edge)
      }
      .accessibilityHidden(true)  // the edge is the word again, twelve times
      face.foregroundStyle(color)
    }
    .padding(edge)
    .fixedSize(horizontal: !wraps, vertical: true)
  }
}

private struct KubbPip: View {
  let height: CGFloat
  var down = false
  var color = raceMe
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: height * 0.07)
    shape.fill(down ? color : racePaper.opacity(0.42))
      .overlay(alignment: .top) { Rectangle().fill(down ? raceInk : racePaper.opacity(0.42)).frame(height: height * 0.24) }
      .clipShape(shape)
      .overlay { shape.strokeBorder(raceInk, lineWidth: max(1.2, height * 0.09)) }
      .frame(width: height * 0.54, height: height)
  }
}

private struct KingShape: Shape {
  func path(in rect: CGRect) -> Path {
    var p = Path()
    let points: [(CGFloat, CGFloat)] = [(5, 28), (5, 11), (2.5, 11), (4, 2.5), (8.2, 7.1), (11, 1.6), (13.8, 7.1), (18, 2.5),
                                        (19.5, 11), (17, 11), (17, 28)]
    p.addLines(points.map { CGPoint(x: rect.minX + $0.0 / 22 * rect.width, y: rect.minY + $0.1 / 30 * rect.height) })
    p.closeSubpath()
    return p
  }
}

private struct KingPip: View {
  let height: CGFloat
  let color: Color
  let strong: Bool
  var body: some View {
    KingShape().fill(color).overlay { KingShape().stroke(raceInk, style: .init(lineWidth: max(1.2, height * 0.08), lineJoin: .round)) }
      .opacity(strong ? 1 : 0.6).frame(width: height * 0.73, height: height)
  }
}

private struct BatonPip: View {
  let height: CGFloat
  var body: some View {
    Capsule().fill(hex(0xecd09a)).overlay { Capsule().strokeBorder(raceInk, lineWidth: max(1, height * 0.08)) }
      .frame(width: height * 0.4, height: height)
  }
}

struct Pips: View {
  let lane: RaceScore.Lane, down: Int, height: CGFloat, color: Color
  var body: some View {
    HStack(spacing: 3) {
      ForEach(0..<RaceWords.kubbs, id: \.self) { KubbPip(height: height, down: $0 < down, color: color) }
      KingPip(height: height * 1.08,
              color: lane.out != nil ? raceBehind : lane.time != nil || lane.kingOpen ? color : racePaper.opacity(0.42),
              strong: lane.kingOpen || lane.time != nil || lane.out != nil).padding(.leading, 4)
    }
  }
}

struct Cracks: View {
  let n: Int, of: Int, size: CGFloat
  var color = raceBehind
  var body: some View {
    HStack(spacing: size * 0.45) {
      ForEach(0..<max(0, of), id: \.self) { i in
        Circle().fill(i < n ? color : .clear).strokeBorder(i < n ? color : racePaper, lineWidth: max(1.2, size * 0.16))
          .frame(width: size, height: size)
      }
    }
  }
}

// MARK: - The header

/// A race over the pitch (the web's speed/hud.js and many-hud.js): King Race's clock with
/// both lanes under it, or Kubb 99's place, rivals and field.
struct RaceHeader: View {
  /// The web's sizes (speed/style.css) by the page: a phone's, from 900 x 560 a computer's,
  /// and Kubb 99's largest from 1280 x 780. King Race's on a phone are this app's own, a little smaller.
  struct Sizes: Equatable {
    var clock = 54.0, gap = 19.0, mine = 16.0, theirs = 14.0, minePip = 24.0, theirPip = 18.0
    var place = 42.0, of = 18.0, time = 22.0, press = 17.0, next = 17.0, warn = 16.0
    var tile = 33.0, tag = 15.0, tagLine = 17.0, tileCrack = 6.0
    /// Kubb 99's own plate; nil is as wide as what it says.
    var plate: Double? = 249
    var pip = 24.0, crack = 15.0, slot = CGSize(width: 17, height: 19), slotTag = 13.0, slotGap = 2.0
    var coming = 16.0, more = 12.0, line = 30.0, across = 8.0, down = 4.0, rows = 4.0
    /// The callout and its line, and a tip's words and width.
    var call = 19.0, callLine = 26.0, tip = 14.0, tipWidth = 300.0
    /// Over the middle of the pitch, not at the left edge.
    var middle = false

    /// A phone on its side (the web's `max-height: 500px` and landscape).
    static func low(_ page: CGSize) -> Bool { page.width > page.height && page.height > 0 && page.height <= 500 }
    /// The room King Race's clock and the menu's button take there, before the lanes.
    static let lowClock: CGFloat = 116, lowMenu: CGFloat = 64

    /// Nine players or more: their tiles share the row eight fill, with smaller tags.
    func with(rivals: Int) -> Sizes {
      guard rivals > 8 else { return self }
      var s = self
      s.tile = min(tile, (max(plate ?? 500, 330) - 3 * Double(rivals - 1)) / Double(rivals))
      (s.tag, s.tagLine, s.tileCrack) = (min(tag, 15), min(tagLine, 17), min(tileCrack, 6))
      return s
    }

    static func of(_ page: CGSize) -> Sizes {
      var s = Sizes()
      guard page.width >= 900, page.height >= 560 else {
        if page.width > 0 { s.clock = min(78, max(50, page.width * 0.15)) }
        // upright, Kubb 99's board is as wide as the map beside it leaves room for, and its
        // words are larger (the web's `orientation: portrait`)
        if page.width > 0, page.height > page.width {
          let plate = min(330, page.width - 104)
          s.plate = plate
          (s.place, s.tile, s.tag, s.tagLine, s.tileCrack) = (44, (plate - 18) / 7, 19, 22, 7)
          (s.pip, s.crack, s.slot, s.slotTag, s.slotGap) = (27, 17, CGSize(width: 23, height: 25), 19, 3)
          (s.coming, s.across, s.down, s.rows, s.call) = (18, 9, 6, 6, 24)
        }
        return s
      }
      (s.clock, s.gap, s.mine, s.minePip, s.theirPip) = (84, 20, 20, 33, 25)
      (s.place, s.of, s.time, s.press, s.warn) = (64, 26, 32, 22, 21)
      (s.tile, s.tag, s.tagLine, s.tileCrack) = (44, 19, 22, 8)
      (s.plate, s.crack, s.slot, s.coming) = (nil, 11, CGSize(width: 15, height: 17), 17)
      (s.call, s.callLine, s.tip, s.tipWidth) = (26, 28, 16, 420)
      s.middle = true
      guard page.width >= 1280, page.height >= 780 else { return s }
      (s.place, s.of, s.time, s.press, s.next) = (72, 30, 38, 24, 24)
      (s.tile, s.tag, s.tagLine, s.tileCrack) = (60, 26, 29, 10)
      (s.plate, s.pip, s.crack, s.slot, s.slotTag) = (456, 34, 22, CGSize(width: 32, height: 34), 25)
      (s.slotGap, s.coming, s.more, s.line, s.across, s.down, s.rows) = (4, 24, 16, 40, 12, 8, 8)
      (s.call, s.callLine) = (32, 34)
      return s
    }
  }
  let race: RaceScore
  /// Your lane; a watcher is shown the first without owning it.
  let me: String?
  var note: String?
  var short = false
  /// How wide it may stand, beside the menu.
  var room = CGFloat.infinity
  /// Kubb 99's callouts and tips, and whose pitch somebody watching is shown.
  var play: ManyPlay?
  /// The lanes of people whose connection is gone.
  var away: Set<String> = []
  /// Already laid out over the whole screen (a room's display): nothing to make up for.
  var whole = false
  /// ms since GO, read as the clock is drawn.
  let clock: @MainActor () -> Int

  var body: some View {
    Sized(race: race, me: me, note: note, short: short, room: room, play: play, away: away, whole: whole, clock: clock)
      .dynamicTypeSize(.xSmall ... .accessibility1)
  }

  private struct Sized: View {
    let race: RaceScore, me: String?, note: String?, short: Bool, room: CGFloat, play: ManyPlay?, away: Set<String>, whole: Bool
    let clock: @MainActor () -> Int
    @Environment(\.racePage) private var page
    @State private var mid: CGFloat?
    /// King Race is over the page's middle and, on a computer's, Kubb 99 over the pitch's,
    /// beside the rail; the menu's button leaves the header's own room off to one side.
    private var shift: CGFloat {
      guard centred, !whole, let mid else { return 0 }
      return over / 2 - mid
    }
    /// How much of the page is the pitch's: all of it, but for Kubb 99's rail on a computer's.
    private var over: CGFloat {
      race.many == nil || !WideLayout.isWide(page) ? page.width : MatchLook.fitRoom(size: page, safe: ScreenInsets(), side: .right).upperBound
    }
    private var s: Sizes { Sizes.of(page).with(rivals: race.many == nil ? 0 : race.lanes.count - (own == nil ? 0 : 1)) }
    @ScaledMetric(relativeTo: .body) private var scaled: CGFloat = 1
    private var scale: CGFloat {
      let wanted = min(scaled, 1.3) * (short && !beside ? 0.82 : 1)
      // before the first layout there is no width to go by
      return race.many == nil || room <= 0 ? wanted : min(wanted, room / (s.plate ?? 249))
    }
    /// King Race on a phone on its side: the clock and the lanes either side of the menu.
    private var beside: Bool { race.many == nil && Sizes.low(page) }
    private var centred: Bool { !beside && (race.many == nil || s.middle) }
    /// A race of more than two shown to somebody with no throw left in it: a watcher, or a player who is out.
    private var watching: Bool { race.led && play?.watch != nil }
    private var side: String { watching ? play?.side ?? "A" : me ?? race.lane ?? "A" }
    /// Whose race it is told to: nobody's, for a watcher.
    private var own: String? { me ?? (watching ? nil : side) }

    var body: some View {
      TimelineView(.periodic(from: .now, by: 0.1)) { _ in
        let now = max(0, clock())
        VStack(alignment: centred ? .center : .leading, spacing: 4) {
          if beside { kingBeside(now) } else if race.many == nil { king(now) } else { many(now) }
          if let note {
            Text(note).font(raceFace(15 * scale)).foregroundStyle(racePaper).lineLimit(2).minimumScaleFactor(0.8)
              .padding(.horizontal, 12).padding(.vertical, 4).background(raceInk, in: RoundedRectangle(cornerRadius: 14))
          }
        }
        .frame(maxWidth: .infinity, alignment: centred ? .center : .leading)
        .offset(x: shift)
      }
      .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { mid = $0 }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(spoken)
      .accessibilityAddTraits(.isStaticText)
    }

    private var spoken: String {
      let ids = race.crowd ? [side] + race.inFront.filter { $0 != side } : race.many == nil ? [side, race.other(side)] : [side] + (watching ? race.inOrder.filter { $0 != side } : race.byTrouble(side))
      let lanes = ids.compactMap { id -> String? in
        guard let lane = race.lanes[id] else { return nil }
        return race.many.map { RaceWords.manyLane(race.manyName(id, me: own), lane, cracksOut: $0.cracksOut) }
          ?? RaceWords.lane(race.name(id, me: me), lane)
      }
      return ([race.game == "many" ? "Kubb 99" : "King Race", note].compactMap { $0 } + lanes).joined(separator: ". ")
    }

    // King Race

    @ViewBuilder private func king(_ now: Int) -> some View {
      if let mine = race.lanes[side], let theirs = race.lanes[race.other(side)] {
        InkWord(text: RaceWords.clock(mine.time ?? now), size: s.clock * scale, color: mine.time == nil ? racePaper : raceMe, edge: 4)
          // the web's line is as tall as its digits (`line-height: 1`)
          .padding(.top, -s.clock * scale * 0.13).padding(.bottom, -s.clock * scale * 0.24)
        standing(mine, theirs, size: s.gap)
        lanes(mine, theirs)
        if race.crowd { racers(width: 33, room: 220) }
      }
    }

    @ViewBuilder private func kingBeside(_ now: Int) -> some View {
      if let mine = race.lanes[side], let theirs = race.lanes[race.other(side)] {
        HStack(alignment: .top, spacing: 0) {
          InkWord(text: RaceWords.clock(mine.time ?? now), size: 50, color: mine.time == nil ? racePaper : raceMe, edge: 3.5)
            .frame(width: Sizes.lowClock, alignment: .trailing).fixedSize()
          Color.clear.frame(width: Sizes.lowMenu, height: 1)
          VStack(alignment: .leading, spacing: 2) {
            lanes(mine, theirs)
            standing(mine, theirs, size: 15, edge: 2)
            if race.crowd { racers(width: 24, room: 160) }
          }
        }
      }
    }

    private func standing(_ mine: RaceScore.Lane, _ theirs: RaceScore.Lane, size: Double, edge: CGFloat = 2.5) -> some View {
      let photo = race.phase == "photo", gap = RaceWords.standing(mine, theirs)
      let out = race.crowd && own.flatMap { race.lanes[$0]?.out } != nil
      let place = race.crowd ? RaceWords.place((race.inFront.firstIndex(of: side) ?? 0) + 1) + " " + gameText("of \(race.lanes.count)") + " · " : ""
      // its line is kept free before there is one, so nothing under it moves
      return InkWord(text: photo ? gameText("Photo finish") : out ? gameText("You're out") : place + gap.words, size: size * scale,
                     color: photo ? raceMe : out ? racePaper : gap.lead > 0 ? raceAhead : gap.lead < 0 ? raceBehind : racePaper, edge: edge)
        .opacity(photo || out && race.phase == "race" || race.phase == "race" && mine.progress + theirs.progress > 0 ? 1 : 0)
    }

    private func lanes(_ mine: RaceScore.Lane, _ theirs: RaceScore.Lane) -> some View {
      Grid(alignment: .leading, horizontalSpacing: 7, verticalSpacing: 3) {
        row(side, mine, color: race.crowd ? color(side) : raceMe, big: true)
        row(race.other(side), theirs, color: race.crowd ? color(race.other(side)) : raceThem, big: false)
      }
      .padding(.horizontal, 10).padding(.vertical, 5)
      .background(raceInk.opacity(0.8), in: RoundedRectangle(cornerRadius: 12))
    }

    /// Everybody else in a King Race of more than two: whose, and how far they are.
    private func racers(width: CGFloat, room: CGFloat) -> some View {
      let ids = race.lanes.keys.sorted().filter { $0 != side }
      let fit = max(1, Int((room + 3) / (width + 3)))
      return VStack(alignment: beside ? .leading : .center, spacing: 3) {
        ForEach(Array(stride(from: 0, to: ids.count, by: fit)), id: \.self) { from in
          HStack(spacing: 3) {
            ForEach(ids[from..<min(ids.count, from + fit)], id: \.self) { id in
              if let lane = race.lanes[id] { racer(id, lane, width: width) }
            }
          }
        }
      }
      .accessibilityIdentifier("race-racers")
    }
    private func racer(_ id: String, _ lane: RaceScore.Lane, width: CGFloat) -> some View {
      VStack(spacing: 0) {
        Text(race.tag(id)).font(raceFace(15 * scale)).foregroundStyle(.white).shadow(color: raceInk, radius: 1)
          .frame(maxWidth: .infinity).frame(height: 17 * scale).background(lane.out == nil ? color(id) : hex(0x6b7280))
        Text(lane.time != nil ? "♛" : lane.out != nil ? "–" : "\(min(race.kubbs, lane.progress))/\(race.kubbs)")
          .font(.plate(13 * scale, .bold)).monospacedDigit().foregroundStyle(.white)
          .lineLimit(1).minimumScaleFactor(0.6).frame(height: 17 * scale)
      }
      .frame(width: width * scale).background(raceSlate).clipShape(RoundedRectangle(cornerRadius: 4))
      .opacity(lane.out == nil ? 1 : 0.5)
    }

    private func row(_ id: String, _ lane: RaceScore.Lane, color: Color, big: Bool) -> some View {
      GridRow {
        Text(race.name(id, me: me)).font(raceFace((big ? s.mine : s.theirs) * scale))
          .foregroundStyle(lane.out == nil ? racePaper : raceBehind)
          .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 7 * s.mine * scale, alignment: .trailing)
          .fixedSize(horizontal: true, vertical: false).gridColumnAlignment(.trailing)
        Pips(lane: lane, down: lane.progress, height: (big ? s.minePip : s.theirPip) * scale, color: color)
        HStack(spacing: 3) {
          BatonPip(height: (big ? 19 : 15) * scale)
          Text(String(lane.batons)).font(raceFace((big ? s.mine : s.theirs) * scale)).monospacedDigit()
            .foregroundStyle(lane.out == nil ? racePaper : raceBehind)
        }.fixedSize()
      }
    }

    // Kubb 99

    @ViewBuilder private func many(_ now: Int) -> some View {
      if let mine = race.lanes[side], let rules = race.many {
        let danger = race.danger(side)
        HStack(spacing: 8) {
          HStack(alignment: .lastTextBaseline, spacing: 2) {
            // (a player who is out has their own place there, whoever they watch)
            if let own, let place = race.place(own) {
              InkWord(text: RaceWords.place(place), size: s.place * scale, color: danger > 0 ? raceBehind : raceMe, edge: 3.5)
            }
            if own != nil { InkWord(text: gameText("of \(race.lanes.count)"), size: s.of * scale) }
          }
          VStack(alignment: .leading, spacing: 0) {
            InkWord(text: RaceWords.clock(now), size: s.time * scale)
            if danger > 0 {
              Text(danger == 2 ? gameText("Last crack coming") : gameText("One crack left")).font(raceFace(s.warn * scale))
                .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 7).padding(.vertical, 3)
                .background(hex(0xc62f22), in: RoundedRectangle(cornerRadius: 4))
            } else {
              HStack(spacing: 2) {
                InkWord(text: "x\(rules.pressure)", size: s.press * scale,
                        color: rules.pressure > 2 ? raceBehind : rules.pressure == 2 ? raceMe : racePaper)
                if let next = rules.pressureNext, next > now, next - now <= 10_000 {
                  InkWord(text: gameText("x\(rules.pressure + 1) in \((next - now + 999) / 1000) s"), size: s.next * scale, edge: 2)
                }
              }
            }
          }
        }
        HStack(alignment: .top, spacing: 3) {
          // a watcher's stand in the lanes' order, people first: a list to find somebody in
          ForEach(own.map(race.byTrouble) ?? race.inOrder, id: \.self) { tile($0, now) }
        }
        // twelve named tiles are wider than a small window: they share what the pitch has
        .frame(maxWidth: watching && own == nil && centred && !whole && page.width > 0 ? over - 8 : nil)
        if watching {
          InkWord(text: race.manyName(side, me: own), size: (s.middle ? 26 : 20) * scale, edge: 2)
            .accessibilityIdentifier("many-watched")
        }
        plate(mine, rules, now)
        said
      }
    }

    /// One callout, else a tip; its line is kept, so nothing moves when it comes.
    @ViewBuilder private var said: some View {
      ZStack(alignment: centred ? .top : .topLeading) {
        Color.clear.frame(width: 1, height: s.callLine * scale)
        if let call = play?.call {
          InkWord(text: call.text, size: s.call * scale, color: call.color)
            .transition(.opacity).id(call.text)
        } else if let tip = play?.tip {
          Text(tip).font(.plate(s.tip * scale, .semibold)).foregroundStyle(racePaper)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(raceInk.opacity(0.88), in: RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: s.tipWidth * scale, alignment: centred ? .center : .leading)
        }
      }
    }

    private func color(_ id: String) -> Color {
      hex(race.tone(id, me: own))
    }

    private func tile(_ id: String, _ now: Int) -> some View {
      let lane = race.lanes[id], out = lane?.done != false
      let attacks = race.many?.attacks?.items ?? []
      let atMe = !out && attacks.contains { $0.from == id && $0.to == side && $0.at > now }
      let hit = !out && attacks.last { $0.from == side }?.to == id
      let named = watching && own == nil && s.middle, gone = !out && away.contains(id)
      let words = whole ? (name: 15.0, more: 17.0, width: 112.0) : (name: 12.0, more: 15.0, width: 88.0)
      return VStack(spacing: 0) {
        Text(race.tag(id)).font(raceFace(s.tag * scale)).foregroundStyle(.white).shadow(color: raceInk, radius: 1)
          .opacity(gone ? 0.55 : 1)
          .frame(maxWidth: .infinity).frame(height: s.tagLine * scale).background(out ? hex(0x6b7280) : color(id))
        if named {
          Text(race.manyName(id, me: nil)).font(.plate(words.name * scale, .bold)).foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 3).padding(.top, 2)
        }
        Cracks(n: lane?.cracks ?? 0, of: race.many?.cracksOut ?? 3, size: s.tileCrack * scale, color: atMe ? raceInk : raceBehind).padding(.vertical, 3)
        if gone || watching, !(Sizes.low(page) && !gone) {
          let most = race.many?.fieldMax ?? 5
          Text(gone ? gameText("away") : !out ? "\(min(most, lane?.field?.items.count ?? 0))/\(most)"
            : race.place(id).map(RaceWords.place) ?? "")
            .font(.plate((named ? words.more : 11) * scale, .bold)).monospacedDigit().foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 2).padding(.bottom, 2)
        }
      }
      .frame(minWidth: named ? 0 : s.tile * scale, idealWidth: (named ? words.width : s.tile) * scale, maxWidth: (named ? words.width : s.tile) * scale)
      .background(atMe ? raceBehind : raceSlate)
      .overlay {
        if out { Rectangle().fill(.white).frame(height: 2).rotationEffect(.degrees(-40)) }
      }
      .clipShape(RoundedRectangle(cornerRadius: 4))
      .overlay {
        if watching, id == side { RoundedRectangle(cornerRadius: 4).stroke(raceMe, lineWidth: 3) }
        else if hit { RoundedRectangle(cornerRadius: 4).stroke(racePaper, lineWidth: 2) }
      }
      .opacity(out ? 0.5 : 1)
    }

    private func plate(_ mine: RaceScore.Lane, _ rules: RaceScore.Many, _ now: Int) -> some View {
      let next = race.next(side), said = race.coming(side, at: now)
      let field = mine.field?.items.map(\.from) ?? []
      let landing = (mine.next?.items ?? []).map(\.from).prefix(next.lands)
      let slots = field.map { ($0, true) } + landing.map { ($0, false) }
      let most = rules.fieldMax ?? 5
      let warn = next.crack || field.count >= most
      return VStack(alignment: .leading, spacing: s.rows) {
        HStack {
          Pips(lane: mine, down: mine.downNow, height: s.pip * scale, color: color(side))
          Spacer(minLength: 8)
          Cracks(n: mine.cracks ?? 0, of: rules.cracksOut, size: s.crack * scale)
        }
        HStack(spacing: 7) {
          HStack(spacing: s.slotGap) {
            ForEach(0..<most, id: \.self) { i in
              let slot = slots.indices.contains(i) ? slots[i] : nil
              let paint = slot.flatMap(\.0).map(color) ?? racePaper.opacity(0.14)
              RoundedRectangle(cornerRadius: 2).fill(slot?.1 == false ? .clear : paint)
                .strokeBorder(slot?.1 == false ? paint : .clear, lineWidth: 2)
                .overlay {
                  if let from = slot?.0 { Text(race.tag(from)).font(raceFace(s.slotTag * scale)).foregroundStyle(.white).minimumScaleFactor(0.6) }
                }
                .frame(width: s.slot.width * scale, height: s.slot.height * scale)
            }
          }
          Spacer(minLength: 2)
          VStack(alignment: .trailing, spacing: 0) {
            Text(said.line).font(raceFace(s.coming * scale)).foregroundStyle(warn ? raceBehind : next.lands > 0 ? raceMe : racePaper)
            if !said.more.isEmpty { Text(said.more).font(raceFace(s.more * scale)).foregroundStyle(racePaper) }
          }.lineLimit(1).minimumScaleFactor(0.6)
        }.frame(height: s.line * scale)
      }
      .padding(.horizontal, s.across).padding(.vertical, s.down)
      .frame(width: s.plate.map { $0 * scale })
      .fixedSize(horizontal: s.plate == nil, vertical: false)
      .background(raceSlate)
      .overlay(alignment: .bottom) { Rectangle().fill(warn ? raceBehind : color(side)).frame(height: 3) }
      .clipShape(RoundedRectangle(cornerRadius: 4))
      .opacity(mine.out == nil ? 1 : 0.6)
    }
  }
}

extension EnvironmentValues {
  /// The page a race is shown on, which its header's sizes go by; zero is a phone's.
  @Entry public var racePage = CGSize.zero
  /// The middle of the pitch's foot on a wide screen, in a mode's words' own room (nil: a phone).
  @Entry public var pitchFoot: CGPoint?
}

/// The count to GO, big over the pitch: 3, 2, 1, then GO for a moment. VoiceOver hears it
/// from HandSpeech.
struct RaceCount: View {
  let race: RaceScore
  /// A phone on its side.
  var low = false
  let clock: @MainActor () -> Int
  /// ms since GO at which GO is gone.
  static let stays = 900
  static func word(_ ms: Int, countdown: Int) -> String? {
    if ms >= stays { return nil }
    return ms >= 0 ? gameText("GO") : String(min(3, max(1, (-ms * 3 + countdown - 1) / max(1, countdown))))
  }
  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.05)) { _ in
      let ms = clock()
      if race.phase == "ready" || race.phase == "countdown" && ms == 0 {
        // the clock has not begun: 0 is not GO yet
        InkWord(text: gameText("On your marks"), size: 30, edge: 3)
      } else if race.phase != "over", race.phase != "photo", let word = Self.word(ms, countdown: race.countdown) {
        InkWord(text: word, size: low ? 84 : 120, color: ms >= 0 ? countGo : countNumbers, edge: 6)
      }
    }
    .accessibilityHidden(true).allowsHitTesting(false)
  }
}

// MARK: - The end

/// A finished race on the end card: King Race's time and splits, Kubb 99's standings.
struct RaceFinal: View {
  let race: RaceScore
  let me: String?
  /// Your best, or that this was it.
  var best: String?
  /// While a close finish is looked at, and when it stays too close, no place is said.
  var placed = true
  /// The race runs on without you: those still in have no place yet.
  var early = false
  /// `best` is new.
  var fresh = false
  /// All of it, or on a phone on its side what stands in each column.
  enum Part { case all, words, table }
  var part = Part.all
  /// The page is wide: a name of two words stands on one line.
  var wide = false
  private var names: CGFloat { (wide ? 120 : 62) * k }
  /// On a room display's paper card, not over the dark pitch, and to be read from a couch.
  var card = false
  private var k: CGFloat { card ? 1.4 : 1 }
  private var ink: Color { card ? raceInk : racePaper }

  var body: some View {
    if race.many != nil { if part != .words { many } } else {
      if part != .table { king }
      if part != .words { table }
    }
  }

  private var side: String { me ?? race.winner ?? race.lane ?? "A" }

  @ViewBuilder private var king: some View {
    let big = race.bigTime(me: me)
    VStack(spacing: 4) {
      // a word in place of a time can be long: "Ausgeschieden"
      if let time = big.time {
        ViewThatFits(in: .horizontal) {
          ForEach(part == .all ? [88, 64, 50, 38, 28] : [56, 44, 34, 28], id: \.self) { InkWord(text: time, size: $0, edge: 5) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(time).accessibilityIdentifier("hand.raceTime")
      }
      if let under = big.under { Text(under).font(.setup(16, .semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
      if let best { Text(best).font(.setup(15, fresh ? .bold : .semibold)).foregroundStyle(fresh ? raceMe : ink) }
    }.frame(maxWidth: part == .all ? .infinity : nil)
  }

  @ViewBuilder private var table: some View {
    // two: yours first; more: as they finished
    let rows = race.crowd ? race.inFront : [side, race.other(side)]
    if rows.allSatisfy({ race.lanes[$0] != nil }) {
      VStack(spacing: 6) {
        HStack(spacing: 3) {
          Color.clear.frame(width: names, height: 1)
          ForEach(0..<6, id: \.self) { i in
            Group {
              if i < 5 { KubbPip(height: 18 * k, down: true, color: ink) } else { KingPip(height: 20 * k, color: ink, strong: true) }
            }.frame(maxWidth: .infinity, alignment: .trailing)
          }
          BatonPip(height: 18 * k).frame(width: 18 * k, alignment: .trailing)
        }
        ForEach(rows, id: \.self) { id in
          if id != rows.first { Rectangle().fill(ink.opacity(0.25)).frame(height: 1) }
          if let lane = race.lanes[id] { splits(id, lane, rows.filter { $0 != id }.compactMap { race.lanes[$0] }) }
        }
      }
      .dynamicTypeSize(...DynamicTypeSize.large)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(rows.map(spoken).joined(separator: ". "))
      .accessibilityIdentifier("hand.splits")
    }
  }

  private func at(_ lane: RaceScore.Lane, _ i: Int) -> Int? { i == 5 ? lane.time : lane.times.indices.contains(i) ? lane.times[i] : nil }

  private func splits(_ id: String, _ lane: RaceScore.Lane, _ rivals: [RaceScore.Lane]) -> some View {
    HStack(spacing: 3) {
      Text(race.name(id, me: me)).font(.plate(13 * k, .bold)).lineLimit(2).minimumScaleFactor(0.7)
        .frame(width: names, alignment: .leading)
      ForEach(0..<6, id: \.self) { i in
        let t = at(lane, i), others = rivals.compactMap { at($0, i) }, faster = t.map { t in others.allSatisfy { t < $0 } } ?? false
        // (in thousandths beside another that reads the same)
        let o = t.flatMap { t in others.first { RaceWords.finish($0) == RaceWords.finish(t) } }
        Text(RaceWords.finishes(t, o).0).font(.plate(12 * k, faster ? .bold : .medium)).monospacedDigit()
          .foregroundStyle(faster && !card ? raceAhead : ink).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .trailing)
      }
      Text(String(lane.batons)).font(.plate(12 * k, .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(width: 18 * k, alignment: .trailing)
    }
  }

  private func spoken(_ id: String) -> String {
    guard let lane = race.lanes[id] else { return "" }
    let times = (0..<6).compactMap { i in
      at(lane, i).map { (i < 5 ? gameText("Kubb \(i + 1)") : gameText("King")) + " " + RaceWords.finish($0) }
    }
    return ([race.name(id, me: me)] + times + [gameText("Batons") + " \(lane.batons)"]).joined(separator: ", ")
  }

  private var many: some View {
    VStack(spacing: 8) {
      if !early { Text(gameText("Final standings")).font(.setup(13 * k)) }
      Grid(alignment: .trailing, horizontalSpacing: 6, verticalSpacing: 6) {
        GridRow {
          Text("").gridCellColumns(2)
          ForEach([gameText("Cracks"), gameText("Sent"), gameText("Put out"), gameText("Out at")], id: \.self) {
            Text($0).lineLimit(2).multilineTextAlignment(.trailing).minimumScaleFactor(0.6)
          }
        }.font(.plate(11 * k, .semibold))
        ForEach(Array(race.standings.enumerated()), id: \.element) { i, id in
          if let lane = race.lanes[id] {
            if i > 0 { Rectangle().fill(ink.opacity(0.25)).frame(height: 1).gridCellUnsizedAxes(.horizontal) }
            GridRow {
              Text(early && !lane.done ? "" : placed || i > 1 ? String(lane.place ?? i + 1) : "–").monospacedDigit()
              Text(race.manyName(id, me: me)).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .leading)
              Text(lane.out == "early" ? gameText("Early king") : lane.out == "left" ? RaceWords.left : "\(lane.cracks ?? 0)/\(race.many?.cracksOut ?? 3)")
                .lineLimit(1).minimumScaleFactor(0.6)
              Text(String(lane.sent ?? 0)).monospacedDigit()
              Text(String(lane.ko ?? 0)).monospacedDigit()
              Text(lane.outAt.map { RaceWords.clock($0) } ?? "").monospacedDigit().lineLimit(1)
            }
            .font(.plate(14 * k, id == me ? .bold : .regular))
            .padding(.vertical, 1)
            .accessibilityElement(children: .combine)
          }
        }
      }
      .dynamicTypeSize(...DynamicTypeSize.large)
    }
    .accessibilityElement(children: .contain).accessibilityIdentifier("hand.standings")
  }
}
