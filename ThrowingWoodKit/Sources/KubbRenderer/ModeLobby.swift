import KubbPitch
import SwiftUI

/// A mode's shared pitch between games, as the web's src/modes/lobby.js says it (and
/// src/modes/pitch.js `showMissing` for a race): who is on it, and what may be pressed.
struct ModeLobbyState: Equatable {
  struct Place: Equatable {
    var name: String
    var you = false
    var face = PitchFace.guest
  }
  /// Side A's and side B's, nil for nobody yet; in Kubb 99 its people, one a lane.
  var places: [Place?]
  /// Kubb 99's: the computers in the lanes nobody has, by name, and their level. Its host
  /// starts it, with one person or eight.
  var bots: [String]?
  var level = "beginner"
  var host = false
  var reconnecting = false
  /// A race's racer who has a place and is not here.
  var waitingFor: String?
  /// The game could not begin by itself.
  var stuck = false
  /// The mode is paused, so nothing starts here.
  var shut = false
  /// Baseball's; nil for a mode with nothing to pick.
  var innings: Int?
  var note: String?
  /// Not on the pitch yet: the welcome shows, with who plays or whose pitch it is.
  var visitor = false
  var quick = false
  var hostName: String?

  var many: Bool { bots != nil }
  var full: Bool { many ? places.count >= BaseballPitch.places : places.allSatisfy { $0 != nil } }
  var mine: Bool { places.contains { $0?.you == true } }

  var title: String {
    if shut { return RefusalWords.paused }
    if let waitingFor { return gameText("Waiting for \(waitingFor)") }
    if many {
      if host { return gameText("Start when everyone is here") }
      if mine { return hostName.map { gameText("Waiting for \($0) to start") } ?? gameText("Here we go") }
      return full ? gameText("All the places are taken") : gameText("You are watching")
    }
    return full ? gameText("Here we go") : mine ? gameText("Send the link to a friend") : gameText("You are watching")
  }
  var line: String? {
    if shut { return nil }
    if reconnecting { return gameText("Connecting again…") }
    if many {
      return host || mine ? gameText("Computers take the empty places.")
        : full ? gameText("You watch this one.") : gameText("The game shows here when it starts.")
    }
    if waitingFor != nil { return gameText("The race starts when you are both here.") }
    return full ? gameText("The game is about to start.")
      : mine ? quick ? gameText("The game starts when they open it. The link ends a day after everyone leaves.")
        : gameText("The game starts when they open it. Leave any time: it waits in Games.")
      : gameText("The game shows here when it starts.")
  }
  var shares: Bool { mine && (!full || waitingFor != nil) }
  var starts: Bool { (many ? mine : full && stuck) && host && !shut && waitingFor == nil }
  /// The mode's options are the host's to pick while they wait, and said to everybody else.
  var picks: Bool { host && (many || !full) }
  /// PLAY SOMETHING ELSE, where there is something.
  var offersOther: Bool { many || !full }

  /// `left`: the others went to a game this player cannot come along to.
  func told(left: Bool) -> Self {
    guard left else { return self }
    var state = self
    state.note = gameText("The others went to play something else")
    return state
  }
}

extension ModeLobbyState {
  /// Nil while a match is on it, or once the pitch has ended for this device.
  @MainActor init?(_ room: BaseballPitch) {
    let online = room.online, doc = room.document
    switch online.stage {
    case .lobby: break
    case .connecting, .reconnecting: guard doc != nil, doc?["started"]?.bool != true else { return nil }
    default: return nil
    }
    let place = { (m: PitchMember) in
      Place(name: room.many && !m.connected ? gameText("\(m.name) (away)") : m.name, you: m.you, face: m.card.map { .card(king: $0.king) } ?? .guest)
    }
    if room.many {
      let racers = room.racers
      places = racers.map(place)
      level = room.level
      // as the engine names them at START
      bots = Array(room.computers.prefix(max(0, BaseballPitch.places - racers.count)))
    } else {
      places = ["A", "B"].map { online.players($0).lazy.compactMap(\.member).first.map(place) }
    }
    host = online.isHost && !online.observing
    reconnecting = online.stage != .lobby
    waitingFor = room.waitingFor
    stuck = room.refused
    shut = room.refused && room.refusal == RefusalWords.paused
    innings = online.pitch.variant == "baseball" ? room.innings : nil
    visitor = room.welcoming
    quick = room.quick
    hostName = online.members.first { $0.host && !$0.you }?.name
    note = online.engineLine ?? (stuck && !shut ? room.refusal ?? gameText("Could not start the match.") : nil)
  }
}

/// A card in a shared pitch's place: it is still being made, or why it is not there (the
/// web's src/modes/pitch.js `makeRecord`, `stop` and `joinFailed`).
struct ModeNotice: Equatable {
  enum Way: String { case again, useHere, games, home }
  var title: String
  var text: String?
  /// The first is the one to press.
  var ways: [Way]

  static var making: Self { .init(title: gameText("Making a place to play…"), ways: [.home]) }
  static var opening: Self { .init(title: gameText("Connecting…"), ways: [.home]) }
  static var again: Self { .init(title: gameText("Connecting again…"), ways: [.games, .home]) }
  static var gone: Self {
    .init(title: gameText("There is no game here"), text: gameText("This link has no game behind it, or its game has faded."),
          ways: [.games, .home])
  }
  static var paused: Self { .init(title: RefusalWords.paused, ways: [.games, .home]) }
  static var noCard: Self {
    .init(title: gameText("We could not see who you are"), text: gameText("Check your connection, then try again."),
          ways: [.again, .games, .home])
  }
  static var version: Self {
    .init(title: gameText("This game needs a newer version of Throwing Wood."), ways: [.games, .home])
  }

  /// Why a pitch was not made (`making`) or would not open.
  static func failed(_ error: any Error, making: Bool) -> Self {
    let issue = error as? PitchError
    switch issue?.code {
    case "variant": return issue?.why == "account" ? .paused : .noCard
    case "no-card": return .noCard
    case "version", "update": return .version
    case "no-pitch" where !making, "faded" where !making: return .gone
    default: break
    }
    guard making else {
      return .init(title: gameText("Could not open this pitch"), text: AccountWords.of(error), ways: [.again, .games, .home])
    }
    return .init(title: gameText("That did not work"),
                 text: issue?.code == "slow-down" ? gameText("You have made a lot of games just now. Try again in a while.")
                   : gameText("The game could not be made. Try again in a moment."),
                 ways: [.again, .games, .home])
  }

  /// A pitch this device was on, and is not now.
  static func ended(_ stage: OnlinePitch.Stage, error: PitchError?) -> Self {
    switch stage {
    case .connecting, .reconnecting, .lobby, .match: return .again
    case .notFound, .noGame, .faded: return .gone
    case .update: return .version
    case .elsewhere: return .init(title: ActiveWords.title, text: ActiveWords.line, ways: [.useHere, .home])
    default: break
    }
    if error?.code == "variant" { return error?.why == "account" ? .paused : .noCard }
    return .init(title: gameText("Could not open this pitch"),
                 ways: (stage == .unreachable || stage == .replaced ? [.again] : []) + [.games, .home])
  }
}

#if os(iOS) || os(tvOS)
/// The web's `.card` over its `.scrim`: the mode's place behind it, dimmed.
struct ModeCard<Content: View>: View {
  var width: CGFloat = 460
  var spacing: CGFloat = 0
  /// A tap beside the card.
  var away: (() -> Void)?
  /// Given the size of a heading here (the web's clamp(32px, 7vw, 42px)).
  @ViewBuilder let content: (CGFloat) -> Content

  var body: some View {
    ZStack {
      Color.setupInk.opacity(0.45).ignoresSafeArea()
      GeometryReader { page in
        ScrollView {
          VStack(alignment: .leading, spacing: spacing * HandScale.of) { content(min(42, max(32, page.size.width * 0.07))) }
            .foregroundStyle(Color.setupInk)
            .environment(\.colorScheme, .light)
            .frame(maxWidth: .infinity, alignment: .leading)
            // the web's 18, 20 and 20, inside its line of 3
            .padding(.horizontal, 23 * HandScale.of).padding(.top, 21 * HandScale.of).padding(.bottom, 23 * HandScale.of)
            .background(Color.setupPaper, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.setupInk, lineWidth: 3))
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.setupInk).offset(x: 5, y: 5))
            .frame(maxWidth: width * HandScale.of)
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: page.size.height)
            .background {
              #if !os(tvOS)
              if let away { Color.clear.contentShape(Rectangle()).onTapGesture(perform: away).accessibilityHidden(true) }
              #endif
            }
        }
        .scrollBounceBehavior(.basedOnSize)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
  }
}

/// The web's `.row`: its buttons as wide as their words, onto the next line where the width
/// runs out.
struct ModeRow: Layout {
  /// The web's button: 48 under a finger, 44 under a pointer.
  #if targetEnvironment(macCatalyst)
  static let high: CGFloat = 44
  #else
  static let high: CGFloat = 48
  #endif
  var spacing = 10 * HandScale.of
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? .infinity, all = places(subviews, width: width)
    return CGSize(width: proposal.width ?? all.map(\.maxX).max() ?? 0, height: all.map(\.maxY).max() ?? 0)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (view, at) in zip(subviews, places(subviews, width: bounds.width)) {
      view.place(at: CGPoint(x: bounds.minX + at.minX, y: bounds.minY + at.minY), proposal: ProposedViewSize(at.size))
    }
  }
  private func places(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
    var x: CGFloat = 0, y: CGFloat = 0, high: CGFloat = 0
    return subviews.map { view in
      var size = view.sizeThatFits(.unspecified)
      if size.width > width { size = view.sizeThatFits(.init(width: width, height: nil)) }
      if x > 0, x + size.width > width { (x, y, high) = (0, y + high + spacing, 0) }
      defer { x += size.width + spacing; high = max(high, size.height) }
      return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
  }
}

private struct Kicker: View {
  let text: String
  var body: some View {
    Text(text.uppercased()).font(.setup(14, .heavy)).tracking(1.1).foregroundStyle(Color.setupMuted).padding(.bottom, 8)
  }
}
private struct Heading: View {
  let text: String
  let size: CGFloat
  var body: some View {
    Text(text).font(.setupDisplay(size)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 6)
      .accessibilityAddTraits(.isHeader)
  }
}
private struct Line: View {
  let text: String
  var weight = Font.Weight.regular
  var body: some View { Text(text).font(.setup(16, weight)).fixedSize(horizontal: false, vertical: true) }
}
private extension View {
  /// A quiet way out starts at the card's edge, as everything over it does.
  func quiet() -> some View {
    buttonStyle(SetupLink()).frame(minHeight: ModeRow.high * HandScale.of).padding(.leading, -8).padding(.trailing, 6)
  }
}

/// The page itself.
struct ModeLobbyCard: View {
  struct Share: Equatable { let title, message, link: String, share, close: String }
  let mode: HomeMode
  let state: ModeLobbyState
  let share: Share?
  /// The button's words.
  let shareTitle: String
  /// On a room's display: the pitch whose code it shows.
  var join: PitchLink?
  let pick: (Int) -> Void
  var pickLevel: (String) -> Void = { _ in }
  let start: () -> Void
  let games: (() -> Void)?
  let other: (() -> Void)?
  let home: () -> Void
  /// A guest's, once a start is late: whether the mode is paused.
  var late: () async -> Bool = { false }
  /// Counts the times a key or a controller asked to go back.
  var backs = 0
  @State private var sharing = false
  @State private var paused = false

  private var shown: ModeLobbyState {
    var state = state
    if paused { (state.shut, state.note) = (true, nil) }
    return state
  }

  /// What the empty places are filled with, by level (the web's hall-lobby.js).
  static func computers(_ level: String) -> String {
    switch level {
    case "club": gameText("Club computers")
    case "pro": gameText("Pro computers")
    default: gameText("Beginner computers")
    }
  }
  var body: some View {
    let state = shown
    ZStack {
      ModeCard(width: join == nil ? 460 : 860) { size in
       HStack(alignment: .top, spacing: 28 * HandScale.of) {
        VStack(alignment: .leading, spacing: 0) {
        Kicker(text: [mode.name, state.many ? "Kubb 99" : nil, mode.beta ? gameText("Preview") : nil]
          .compactMap { $0 }.joined(separator: " · "))
        if mode.beta { Line(text: gameText("Moves and balance may change.")).padding(.bottom, 8) }
        Heading(text: join != nil && !state.full ? gameText("Scan to join") : state.title, size: size).accessibilityIdentifier("hand.lobby.title")
        if let line = state.line { Line(text: line).padding(.bottom, 8).accessibilityIdentifier("hand.lobby.line") }
        if let bots = state.bots {
          // one column on a phone, two filled downwards where the window has room (the web's
          // .hall-places): the heading's full size is that room, 600 points
          let all = state.places.map { ($0, false) } + bots.map { (ModeLobbyState.Place(name: SeatWords.seatLabel($0), face: .bot(level: state.level)), true) }
          let rows = size >= 42 ? 4 : all.count
          HStack(alignment: .top, spacing: 16) {
            ForEach(Array(stride(from: 0, to: all.count, by: max(1, rows))), id: \.self) { from in
              VStack(alignment: .leading, spacing: 2 * HandScale.of) {
                ForEach(from..<min(all.count, from + rows), id: \.self) { at in
                  LobbyPlace(place: all[at].0, face: 28, quiet: all[at].1)
                    .accessibilityIdentifier(all[at].1 ? "hand.bot.\(at)" : "hand.place.\(at)")
                }
              }
              .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          .padding(.top, 4)
          Group {
            if state.host {
              ComputersRow(level: state.level, pick: pickLevel)
            } else { Line(text: Self.computers(state.level), weight: .bold) }
          }
          .padding(.top, 12)
        } else {
          VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(state.places.enumerated()), id: \.offset) { at, place in
              LobbyPlace(place: place).accessibilityIdentifier("hand.place.\(at)")
            }
          }
          .padding(.top, 4)
        }
        if let innings = state.innings {
          Group {
            if state.picks { InningsRow(innings: innings, pick: pick) }
            else { Line(text: ScreenWords.shared.label("\(innings) innings"), weight: .bold).accessibilityIdentifier("hand.innings.said") }
          }
          .padding(.top, 12)
        }
        if let note = state.note {
          Line(text: note, weight: .bold).padding(.top, 10).accessibilityIdentifier("hand.lobby.note")
            .accessibilityAddTraits(.updatesFrequently)
        }
        ModeRow {
          if state.shares, share != nil {
            Button(shareTitle) { sharing = true }.buttonStyle(SetupButton(go: !(state.many && state.host), high: ModeRow.high)).accessibilityIdentifier("hand.share")
          }
          if state.starts {
            Button(gameText("START THE GAME"), action: start).buttonStyle(SetupButton(go: true, high: ModeRow.high)).accessibilityIdentifier("hand.startGame")
          }
          if let games {
            Button(gameText("GAMES"), action: games).buttonStyle(SetupButton(high: ModeRow.high)).accessibilityIdentifier("hand.games")
          }
          if state.offersOther, let other {
            Button(gameText("PLAY SOMETHING ELSE"), action: other).quiet().accessibilityIdentifier("hand.other")
          }
          Button(join == nil ? gameText("HOME") : TVLobbyBoardWords.leave, action: home).quiet().accessibilityIdentifier("hand.exit")
        }
        .padding(.top, 14)
        .setupSection()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if let join { LobbyCode(link: join) }
       }
      }
      .environment(\.handCard, !sharing)
      .allowsHitTesting(!sharing)
      .accessibilityHidden(sharing)
      #if !os(tvOS)
      if sharing, let share { ModeShareCard(share: share) { sharing = false } }
      #endif
    }
    .onChange(of: backs) { _, _ in sharing = false }
    .onChange(of: state.shares) { _, shares in if !shares { sharing = false } }
    .task(id: state.full && state.mine && !state.host) {
      guard !state.many, state.full, state.mine, !state.host else { return }
      try? await Task.sleep(for: .seconds(5))
      guard !Task.isCancelled else { return }
      paused = await late()
    }
  }
}

/// The pitch's code beside its lobby, for the phones in the room.
private struct LobbyCode: View {
  let link: PitchLink
  var body: some View {
    let side = 270 * HandScale.of
    VStack(alignment: .leading, spacing: 6 * HandScale.of) {
      QRCode(text: link.observing(false).url.absoluteString).frame(width: side, height: side)
        .accessibilityElement().accessibilityLabel(gameText("Join code for pitch \(link.code)")).accessibilityIdentifier("hand.lobby.code")
      Text(PitchEndpoints.shownLink(link.code)).font(.setup(15, .bold)).lineLimit(1).minimumScaleFactor(0.6)
      Line(text: TVLobbyBoardWords.noAccount)
    }
    .frame(width: side)
  }
}

private struct LobbyPlace: View {
  let place: ModeLobbyState.Place?
  var face: CGFloat = 36
  /// A computer in a place nobody has.
  var quiet = false
  @Environment(\.displayScale) private var scale
  var body: some View {
    let size = face * HandScale.of
    HStack(spacing: 10 * HandScale.of) {
      if let place {
        if let image = Art.face(place.face, points: size, scale: scale) {
          Image(decorative: image, scale: 1).resizable().interpolation(.high).frame(width: size, height: size)
            .grayscale(place.face == .guest ? 1 : 0).opacity(place.face == .guest ? 0.55 : 1)
        }
        Text(place.you ? place.name + gameText(" (you)") : place.name).font(quiet ? .setup(16) : .setup(16, .bold))
          .foregroundStyle(quiet ? Color.setupMuted : Color.setupInk)
      } else {
        Circle().strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [5, 4])).frame(width: size, height: size)
          .foregroundStyle(Color.setupMuted).accessibilityHidden(true)
        Text(gameText("An open place")).font(.setup(16)).foregroundStyle(Color.setupMuted)
      }
    }
    .frame(minHeight: size)
    .accessibilityElement(children: .combine)
  }
}

#if !os(tvOS)
/// SHARE THE LINK: the message as it goes, and SHARE hands it to the system (the web's
/// src/ui/share-pitch.js, as Kubb's own SharePitchSheet).
private struct ModeShareCard: View {
  let share: ModeLobbyCard.Share
  let close: () -> Void
  var body: some View {
    ModeCard(width: 440, spacing: 14, away: close) { _ in
      HStack(alignment: .firstTextBaseline) {
        Text(share.title).font(.setupDisplay(24)).fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader).accessibilityIdentifier("hand.share.title")
        Spacer(minLength: 8)
        Button(share.close, action: close).buttonStyle(SetupLink()).padding(.trailing, -8).accessibilityIdentifier("hand.share.close")
      }
      VStack(alignment: .leading, spacing: 2) {
        Text(share.message)
        Text(share.link.replacingOccurrences(of: #"^https?://"#, with: "", options: .regularExpression)).underline()
          .textSelection(.enabled)
      }
      .font(.setup(16))
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(12)
      .background(.white, in: RoundedRectangle(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.setupInk, lineWidth: 3))
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("hand.share.message")
      send.buttonStyle(SetupButton(go: true, high: ModeRow.high)).accessibilityIdentifier("hand.share.send")
    }
    .environment(\.handCard, true)
  }
  @ViewBuilder private var send: some View {
    // (a development pitch may have only its code)
    if let url = URL(string: share.link), url.scheme != nil {
      ShareLink(item: url, subject: Text(share.title), message: Text(share.message)) { Text(share.share) }
    } else {
      ShareLink(item: share.link, subject: Text(share.title), message: Text(share.message)) { Text(share.share) }
    }
  }
}
#endif

/// `ModeNotice`, with the ways on it that there are.
struct ModeNoticeCard: View {
  let kicker: String
  let notice: ModeNotice
  /// Nil for a way there is not.
  let go: (ModeNotice.Way) -> (() -> Void)?

  var body: some View {
    ModeCard { size in
      Kicker(text: kicker)
      Heading(text: notice.title, size: size).accessibilityIdentifier("hand.notice")
      if let text = notice.text { Line(text: text).accessibilityIdentifier("hand.notice.line") }
      ModeRow {
        ForEach(notice.ways, id: \.self) { way in
          if let act = go(way) {
            switch way {
            case .home: Button(gameText("HOME"), action: act).buttonStyle(SetupLink()).padding(.horizontal, 11).accessibilityIdentifier("hand.exit")
            case .games:
              Button(gameText("GAMES"), action: act).buttonStyle(SetupButton(go: notice.ways.first == .games, high: ModeRow.high))
                .accessibilityIdentifier("hand.games")
            case .again:
              Button(gameText("TRY AGAIN"), action: act).buttonStyle(SetupButton(go: true, high: ModeRow.high)).accessibilityIdentifier("hand.again.open")
            case .useHere:
              Button(ActiveWords.useHere, action: act).buttonStyle(SetupButton(go: true, high: ModeRow.high)).accessibilityIdentifier("hand.useHere")
            }
          }
        }
      }
      .padding(.top, 14)
      .setupSection()
    }
    .environment(\.handCard, true)
  }
}

/// PLAY SOMETHING ELSE: the host picks another game, and everyone here comes along (the
/// web's src/modes/other.js).
/// The same card over the app's own Kubb pitch.
public struct GroupGamesCard: View {
  let games: [String], access: ModeAccess
  let staying: (String) async -> [String], move: (String) async -> String?, back: () -> Void
  public init(games: [String], access: ModeAccess, staying: @escaping (String) async -> [String],
              move: @escaping (String) async -> String?, back: @escaping () -> Void) {
    (self.games, self.access, self.staying, self.move, self.back) = (games, access, staying, move, back)
  }
  public var body: some View {
    ModeOtherCard(modes: games.map { HomeMode(id: $0, beta: access.isBeta($0)) }, staying: staying, move: move, back: back)
  }
}

extension ModeAccess {
  /// Everything a group can be taken to from `here` (`PitchGame.id`), in the web's order.
  /// Each of Speed's games is its own.
  public func games(from here: String = HomeMode.kubb) -> [String] {
    ([HomeMode.kubb] + Self.modes.flatMap { $0 == "speed" ? [$0, PitchGame.many] : [$0] }).filter {
      $0 != here && ($0 == HomeMode.kubb || offers(PitchGame($0)?.variant ?? $0))
    }
  }
}

struct ModeOtherCard: View {
  let modes: [HomeMode]
  /// The names of those who cannot go to a mode.
  let staying: (String) async -> [String]
  /// Takes everyone there; what went wrong, or nil.
  let move: (String) async -> String?
  let back: () -> Void
  @State private var note: String?
  @State private var picked: String?
  @State private var busy = false
  @Environment(\.displayScale) private var scale

  /// Each of Speed's games has a row of its own, by its name (the web's `gameRows`).
  static func words(_ mode: HomeMode) -> (name: String, line: String) {
    let game = ModeSetupCard.games("speed").first { $0.id == (mode.id == "speed" ? PitchGame.first : mode.id) }
    return (game?.name ?? mode.name, game?.line ?? mode.line)
  }

  var body: some View {
    ModeCard { size in
      Heading(text: gameText("Play something else"), size: size)
      if picked == nil { Line(text: gameText("Everyone here comes along.")) }
      VStack(spacing: 8) {
        ForEach(modes) { mode in
          let words = Self.words(mode)
          Button { pick(mode.id) } label: {
            HStack(spacing: 12) {
              if let image = HomeArt.mode(PitchGame(mode.id)?.variant ?? mode.id, pixels: Int(64 * HandScale.of * scale)) {
                Image(decorative: image, scale: scale).resizable().scaledToFit().frame(width: 64 * HandScale.of, height: 48 * HandScale.of)
              }
              VStack(alignment: .leading, spacing: 0) {
                Text(mode.beta ? words.name + " · " + gameText("Preview") : words.name).font(.setup(16, .bold))
                Text(words.line).font(.setup(16))
              }
              Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
          }
          .buttonStyle(SetupRow()).accessibilityIdentifier("hand.other." + mode.id)
        }
      }
      .padding(.top, 12)
      if let note { Line(text: note, weight: .bold).padding(.top, 12).accessibilityIdentifier("hand.other.note") }
      ModeRow {
        if let picked, !busy {
          Button(gameText("GO WITHOUT THEM")) { go(picked) }.buttonStyle(SetupButton(go: true, high: ModeRow.high)).accessibilityIdentifier("hand.other.without")
        }
        Button(gameText("BACK"), action: back).buttonStyle(SetupLink()).padding(.horizontal, 11).accessibilityIdentifier("hand.other.back")
      }
      .padding(.top, 14)
      .setupSection()
    }
    .environment(\.handCard, true)
    .disabled(busy)
  }

  private func pick(_ id: String) {
    busy = true
    note = nil
    picked = nil
    Task {
      let names = await staying(id), who = names.joined(separator: ", ")
      if names.isEmpty { return go(id) }
      busy = false
      picked = id
      note = gameText("Cannot come along: \(who). That takes the newest version of the game.")
    }
  }
  private func go(_ id: String) {
    busy = true
    note = gameText("Taking everyone there…")
    Task {
      if let issue = await move(id) { note = issue }
      busy = false
    }
  }
}
#endif
