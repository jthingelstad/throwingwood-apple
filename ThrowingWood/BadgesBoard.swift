import KubbEngine
import KubbPitch
import KubbRenderer
import ImageIO
import SwiftUI

// The Badges board (Throwing Wood 2.1.2; the design's Badges board), the web's
// src/ui/badges-board.js: every badge with its coin, its pips and the way to its next
// level. The profile's BADGES row shows the four newest coins and opens the Badges sheet;
// a coin opens that badge. The rules and counts are the engine's (`badges.list`) and the
// api's (`account/badges`); `BadgeBoard` (KubbPitch) arranges them.

/// Every badge: the site's served `/badges.json` once one is held (3.0; the web's
/// docs/VERSIONS.md "What the Apple apps mirror"), else the newest engine's `badges.list`,
/// read once. Neither shows anything when it fails.
@MainActor enum BadgeDefs {
  /// The served list, observed: a view that read `current` is drawn again when a fetch
  /// brings one (Codex on #239).
  @Observable final class Served {
    var list: BadgeList?
  }
  private static var read: BadgeList??
  private static let served = Served()
  static var current: BadgeList? { served.list ?? engine }
  static var engine: BadgeList? {
    if let read { return read }
    let list = (try? Engine(appVersion: GameModel.version)).flatMap { BadgeList.of($0) }
    read = .some(list)
    return list
  }
  /// A good served list, for every screen from now (BadgeCheck).
  static func hold(_ list: BadgeList) { if served.list != list { served.list = list } }
  /// The app's fetch of `/badges.json`, as the hollers' (HollerCheck).
  static let check = BadgeCheck(take: { BadgeDefs.hold($0) })
}

/// A served badge icon (`icon` of `/badges.json`, filled in), for a badge the app has no
/// art for: a plain GET of the site, 200 only, at most 1 MB, kept for the launch.
@MainActor enum ServedBadgeArt {
  private static var kept: [String: CGImage] = [:]
  static func image(_ path: String) async -> CGImage? {
    if let hit = kept[path] { return hit }
    guard let url = URL(string: path, relativeTo: PitchEndpoints.site),
      let data = try? await UpdateCheck.get(url, maxBytes: 1 << 20),
      let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }
    kept[path] = image
    return image
  }
}

/// A badge's coin at its level (the web's `coin`): its picture at the level reached, or
/// the Beginner's picture in grey inside a dashed ring while not yet.
struct BadgeCoin: View {
  let badge: String
  /// 0 not yet, then 1 for its first level.
  let level: Int
  let size: CGFloat
  /// Its levels (three, or `one`).
  var steps: [String] = Badges.levels
  /// Not yet as the Badges tab draws it (the web's `.lk-badge.not`): grey and faint, no ring.
  var faded = false
  var body: some View {
    let at = steps[max(0, min(steps.count, level) - 1)]
    ZStack {
      if level > 0 {
        BadgeIcon(badge: badge, level: at, size: size)
      } else if faded {
        BadgeIcon(badge: badge, level: at, size: size).grayscale(1).opacity(0.35)
      } else {
        BadgeIcon(badge: badge, level: at, size: size).grayscale(1).opacity(0.6)
        Circle().strokeBorder(Color.woodInk, style: StrokeStyle(lineWidth: 3, dash: [6, 4]))
          .frame(width: size + 8, height: size + 8)
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

/// A mark per level (three, or one), one inked per level (the web's `pips`).
struct BadgePips: View {
  let level: Int
  var size: CGFloat = 10
  var count = 3
  var body: some View {
    HStack(spacing: 3) {
      ForEach(0..<count, id: \.self) { i in
        RoundedRectangle(cornerRadius: 2)
          .fill(i < level ? Color.woodInk : Color.woodField)
          .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.woodInk, lineWidth: 2))
          .frame(width: size, height: size)
      }
    }
    .accessibilityHidden(true)
  }
}

/// The way from this level to the next (the web's `bar`).
struct BadgeBar: View {
  let pct: Int
  var big = false
  var body: some View {
    RoundedRectangle(cornerRadius: 6).fill(Color.woodField)
      .overlay(alignment: .leading) {
        GeometryReader { g in
          Rectangle().fill(Color.woodInk).frame(width: g.size.width * CGFloat(max(0, min(100, pct))) / 100)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.woodInk, lineWidth: 2))
      .frame(height: big ? 16 : 10)
      .accessibilityHidden(true)
  }
}

/// The Badges sheet (the web's `openBadges`): "Badges" with DONE, "8 of 63 levels · 7 of
/// 21 badges started", then each family's badges; a badge opens on its own, with BADGES
/// back. `start` opens on that badge.
struct BadgesSheet: View {
  let board: BadgeBoard
  let close: () -> Void
  @State var shown: String?

  init(board: BadgeBoard, start: String? = nil, close: @escaping () -> Void) {
    self.board = board
    self.close = close
    _shown = State(initialValue: start.flatMap { board.badge($0) == nil ? nil : $0 })
  }

  var body: some View {
    CardScreen(width: 480) {
      BadgesList(board: board, shown: $shown, close: close)
    } buttons: {
      EmptyView()
    }
    .presentationBackground(.clear)
  }
}

/// The board's list, or the badge shown: the sheet's, and the Badges tab's (3.1), which
/// has its title on the page and no DONE.
struct BadgesList: View {
  let board: BadgeBoard
  @Binding var shown: String?
  var close: (() -> Void)? = nil

  var body: some View {
    if let id = shown, let b = board.badge(id) {
      VStack(alignment: .leading, spacing: 12) {
        QuietButton(BadgeWords.back) { shown = nil }.accessibilityIdentifier("badges-back")
        BadgeDetail(badge: b)
      }
    } else {
      list
    }
  }

  private var list: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let close {
        HStack(alignment: .firstTextBaseline) {
          Text(BadgeWords.title).cardTitle()
          Spacer(minLength: 8)
          QuietButton(BadgeWords.done, action: close).accessibilityIdentifier("badges-done")
        }
      }
      Text(
        "\(BadgeWords.levels(board.levels, of: board.of)) · \(BadgeWords.started(board.started, of: board.badges.count))"
      )
      .font(bodyFont(15)).foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("badges-summary")
      ForEach(board.families) { f in
        Text(f.name).labelStyle().foregroundStyle(Color.woodInk).padding(.top, 10).padding(.bottom, 2)
          .accessibilityAddTraits(.isHeader)
        ForEach(f.badges) { b in row(b) }
      }
    }
  }

  private func row(_ b: BoardBadge) -> some View {
    let p = BadgeBoard.progress(b)
    return Button {
      shown = b.id
    } label: {
      HStack(spacing: 12) {
        BadgeCoin(badge: b.id, level: b.level, size: 52, steps: b.steps)
        VStack(alignment: .leading, spacing: 5) {
          HStack(spacing: 8) {
            Text(b.name).font(bodyFont(15, .bold)).frame(maxWidth: .infinity, alignment: .leading)
            BadgePips(level: b.level, count: b.steps.count)
          }
          if !b.oneLevel { BadgeBar(pct: p.pct) }
          Text(p.toNext ?? BadgeWords.done(b)).fixedSize(horizontal: false, vertical: true)
            .font(bodyFont(14)).foregroundStyle(Color.woodMuted)
        }
      }
      .foregroundStyle(Color.woodInk)
      .padding(.vertical, 8)
      .overlay(alignment: .bottom) { Rule() }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(b.name), \(BadgeWords.level(b))")
    .accessibilityValue(p.toNext ?? (b.oneLevel ? (b.words ?? "") : BadgeWords.allThree))
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("badges-item-\(b.id)")
  }
}

/// One badge (the web's `detail`): its coin at 148, name, words, pips, level, the way to
/// the next level with the counts, and each level with what it takes and when it came.
struct BadgeDetail: View {
  let badge: BoardBadge
  var body: some View {
    let b = badge
    let p = BadgeBoard.progress(b)
    VStack(spacing: 12) {
      BadgeCoin(badge: b.id, level: b.level, size: 148, steps: b.steps)
      Text(b.name).cardTitle().multilineTextAlignment(.center)
      if let words = b.words { Text(words).font(bodyFont(16)).multilineTextAlignment(.center) }
      BadgePips(level: b.level, size: 14, count: b.steps.count)
      Text(BadgeWords.level(b)).font(displayFont(24, relativeTo: .title2))
      if b.oneLevel {
        // had or not: the day it came, or Not yet
        Text(b.level > 0 ? BadgeWords.reachedOn(b.earned["one"]) : BadgeWords.notYet)
          .font(bodyFont(15)).foregroundStyle(b.level > 0 ? Color.woodInk : Color.woodMuted)
      } else {
        way(b, p)
      }
    }
    .frame(maxWidth: .infinity)
    .foregroundStyle(Color.woodInk)
    .accessibilityIdentifier("badge-detail-\(b.id)")
  }

  /// The way to the next level with the counts, and each level with what it takes and
  /// when it came.
  @ViewBuilder private func way(_ b: BoardBadge, _ p: BadgeProgress) -> some View {
      VStack(alignment: .leading, spacing: 6) {
        if b.level < b.steps.count { BadgeBar(pct: p.pct, big: true) }
        HStack {
          (Text("\(b.count)").bold() + Text(String(BadgeWords.count(b.id, b.count).drop { $0.isNumber })))
          Spacer(minLength: 8)
          Text(p.more ?? BadgeWords.allThree).foregroundStyle(Color.woodMuted)
        }
        .font(bodyFont(14))
      }
      .frame(maxWidth: .infinity)
      VStack(spacing: 0) {
        ForEach(Array(b.steps.enumerated()), id: \.offset) { i, name in
          let got = b.level > i
          HStack(spacing: 10) {
            (Text(Badges.levelNames[name] ?? name).bold()
              + Text((i < b.levels.count ? b.levels[i] : nil).map { " · \(BadgeWords.count(b.id, $0))" } ?? ""))
            Spacer(minLength: 8)
            Text(got ? BadgeWords.reachedOn(b.earned[name]) : BadgeWords.notYet)
          }
          .font(bodyFont(15))
          .foregroundStyle(got ? Color.woodInk : Color.woodMuted)
          .padding(.vertical, 10)
          .overlay(alignment: .bottom) { if i < b.steps.count - 1 { Rule() } }
        }
      }
      .padding(.top, 8)
  }
}

/// The profile's BADGES row (the web's `badgesRow`): "N of 63 levels", the four newest
/// coins (each opens its badge), then ALL BADGES. Signed in, while badges are on, once the
/// api's answer is in (`BadgesRow.load`, which the You and Badges tabs run too).
struct BadgesRow: View {
  let model: GameModel
  /// The api's `account/badges` answer, once in.
  let mine: MyBadges?
  @State private var open: Opened?

  struct Opened: Identifiable {
    let start: String?
    var id: String { start ?? "" }
  }

  var body: some View {
    if model.badgesShown, model.account.account != nil, let mine, let list = BadgeDefs.current {
      let board = BadgeBoard(list: list, known: mine.known, earned: mine.earned)
      content(board)
        .fullScreenCover(item: $open) { o in BadgesSheet(board: board, start: o.start) { open = nil } }
    }
  }

  /// What the row's load depends on: the account, and whether badges are on (the site's
  /// `/versions.json` can come in after the profile opens).
  struct Load: Equatable {
    let account: String?
    let on: Bool
    @MainActor init(_ model: GameModel) {
      account = model.account.account?.id
      on = model.badgesShown
    }
  }

  /// The api's badges for the row: nil signed out or while badges are off. A failure (the
  /// network, a bad answer) is asked again, three tries in all; one that still fails
  /// throws, and the caller keeps what it showed.
  /// The kept answer at once (KeptAnswers), asked again behind it when stale: `onFresh`
  /// hears that a newer one is kept (load again to have it). `wait`: the api's answer.
  @MainActor static func load(
    _ model: GameModel, wait: Bool = false, onFresh: (@MainActor () -> Void)? = nil
  ) async throws -> MyBadges? {
    guard model.badgesShown, model.account.account != nil else { return nil }
    #if targetEnvironment(simulator)
      if let review = BadgesReview.mine() { return review }
    #endif
    let api = model.account.api
    return try await BadgeCalls(send: wait ? api.sendCall : api.keptSend(onFresh: onFresh)).mine(tries: 3)
  }

  private func content(_ board: BadgeBoard) -> some View {
    let newest = board.newest(4)
    return VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline) {
        Text(BadgeWords.row).labelStyle().foregroundStyle(Color.woodInk)
        Spacer(minLength: 8)
        Text(BadgeWords.levels(board.levels, of: board.of)).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
          .accessibilityIdentifier("account-levels")
      }
      if newest.isEmpty {
        Text(BadgeWords.none).helperText()
      } else {
        HStack(alignment: .top, spacing: 8) {
          ForEach(newest) { b in
            Button {
              open = Opened(start: b.id)
            } label: {
              VStack(spacing: 4) {
                BadgeCoin(badge: b.id, level: b.level, size: 62, steps: b.steps)
                Text(b.name).font(bodyFont(14, .bold)).multilineTextAlignment(.center)
                  .fixedSize(horizontal: false, vertical: true)
                Text(BadgeWords.level(b)).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
              }
              .foregroundStyle(Color.woodInk)
              .frame(maxWidth: .infinity)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(b.name), \(BadgeWords.level(b))")
            .accessibilityAddTraits(.isButton)
          }
          ForEach(newest.count..<4, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
      }
      QuietButton(BadgeWords.all) { open = Opened(start: nil) }.accessibilityIdentifier("badges-all")
    }
    .padding(.vertical, 12)
  }
}

#if targetEnvironment(simulator)
  /// The review pictures' badges (simulator only, BADGES_REVIEW=1): the board's example
  /// player, 25 doubles at Club, 3 triples, 9 played, 4 wins and a run of 2.
  @MainActor enum BadgesReview {
    static var on: Bool { ProcessInfo.processInfo.environment["BADGES_REVIEW"] != nil }
    /// `BADGES_REVIEW=served` (or `served-detail`, Tester open): the site's list as it
    /// is served, the engine's badges with the over file's six after them (3.0), held as
    /// a fetched one would be.
    static var served: Bool { ProcessInfo.processInfo.environment["BADGES_REVIEW"]?.hasPrefix("served") == true }
    static func holdServed() {
      guard served, let engine = BadgeDefs.engine else { return }
      func over(_ id: String, _ family: String, _ name: String, _ words: String, _ kind: String, _ levels: [Int]) -> BadgeDef {
        BadgeDef(
          id: id, family: family, name: name, words: words, kind: kind,
          steps: levels.count == 1 ? ["one"] : Badges.levels, levels: levels,
          icon: "/art/badges/\(id)-{level}-{size}.png")
      }
      let extra = [
        over("pitchMaker", "together", "Pitch maker", "Make a pitch for your crew.", "count", [1, 5, 20]),
        over("pitchHopper", "rhythm", "Pitch hopper", "Play a match on lots of different pitches.", "count", [3, 10, 30]),
        over("usNationals", "special", "US Nationals 2027", "Play on the Tournament scene July 9 to 11, 2027, the days of the US National Kubb Championship.", "event", [1]),
        over("firstHundred", "special", "First 100", "One of the first 100 players with an account.", "first", [1]),
        over("firstMakers", "special", "First 25 makers", "One of the first 25 players to make a pitch.", "first", [1]),
        over("tester", "special", "Tester", "Play a match on a test build of the app. Thanks for the help!", "build", [1]),
      ]
      BadgeDefs.hold(
        BadgeList(
          badges: engine.badges + extra, families: engine.families + ["special"],
          familyNames: engine.familyNames.merging(["special": "Special"]) { $1 }))
    }
    static func mine() -> MyBadges? {
      guard on else { return nil }
      holdServed()
      return MyBadges(
        known: [
          "double": BadgeCount(25, 2), "triple": BadgeCount(3, 1), "played": BadgeCount(9, 1),
          "winner": BadgeCount(4, 1), "winStreak": BadgeCount(2, 0),
          "pitchMaker": BadgeCount(2, 1), "tester": BadgeCount(1, 1), "firstHundred": BadgeCount(1, 1),
        ],
        levels: 5, adornment: 0,
        earned: [
          "double": ["beginner": 1_763_683_200, "club": 1_765_000_000], "triple": ["beginner": 1_764_000_000],
          "played": ["beginner": 1_763_000_000], "winner": ["beginner": 1_764_500_000],
          "tester": ["one": 1_765_380_000], "firstHundred": ["one": 1_765_300_000],
          "pitchMaker": ["beginner": 1_765_200_000],
        ])
    }
  }
#endif
