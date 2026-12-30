#if os(iOS) || os(tvOS)
import GameController
import KubbPitch
import SwiftUI
import UIKit

#if DEBUG
public typealias DevelopmentGameView = ModeGameView
#endif

/// The app supplies its own picker and art overlay. Both phone and TV
/// receive pitch emotes. The display does not supply a send button.
@MainActor public struct ModeEmoteDisplay {
  let enabled: @MainActor () -> Bool
  let configure: @MainActor (PitchEmotes) -> Void
  /// The pitch's emotes, whether a hand swings, and where the button stands.
  let layer: @MainActor (PitchEmotes, Bool, CGRect) -> AnyView

  public init(enabled: @escaping @MainActor () -> Bool, configure: @escaping @MainActor (PitchEmotes) -> Void,
              layer: @escaping @MainActor (PitchEmotes, Bool, CGRect) -> AnyView) {
    self.enabled = enabled
    self.configure = configure
    self.layer = layer
  }

  /// A layer with places of its own, as on the TV.
  public init(enabled: @escaping @MainActor () -> Bool, configure: @escaping @MainActor (PitchEmotes) -> Void,
              layer: @escaping @MainActor (PitchEmotes, Bool) -> AnyView) {
    self.init(enabled: enabled, configure: configure) { emotes, swinging, _ in layer(emotes, swinging) }
  }

  func prepare(_ emotes: PitchEmotes) {
    configure(emotes)
    emotes.turn(enabled())
  }
}

private struct ModeDeparture: Equatable {
  let id = UUID()
  let move: PitchMove?
}

/// The integrated mode board and first-launch hand lesson. Only a debug
/// launch without a route can request a separate local test identity.
/// What the app's menu needs of a mode's game (the web's menu.js on a mode).
@MainActor public struct ModeMenu {
  public let board: PitchSession, variant: String
  /// This device raises kubbs here, and whether a race or a shared pitch holds the throw.
  public let raises: Bool, throwLocked: Bool
  /// RESIGN, nil where there is none; it asks first (`asking`), and waits for its turn.
  public let resign: (() -> Void)?, resigning: Bool, asking: Bool
  /// END THE GAME, with somebody away; and Feedback.
  public let end: (() -> Void)?, report: (() -> Void)?
  public let back: () -> Void, sure: () -> Void, home: () -> Void
}

/// What the app's welcome needs of a mode's pitch (`ModeLaunch.welcomes`; the web's
/// `welcomePitch`): a device that has never thrown sees who plays before it joins.
@MainActor public struct ModeWelcome {
  public let board: PitchSession, mode: HomeMode
  /// "The Forge · Sam playing"
  public let line: String
  public let join: () -> Void, watch: () -> Void, signIn: () -> Void, home: () -> Void
}

public enum ModeControls {
  /// The bot's turn: how fast it is watched, and SKIP.
  case bot(Binding<Int>, skip: () -> Void)
  /// Any other throw while it plays, but not in a race: it would open one racer's next aim
  /// sooner than the other's.
  case skip(() -> Void)
  /// Raising or placing: one row along the foot on a phone on its side.
  case placing(MatchNeed, bar: Bool, run: (() throws -> Void) -> Void)
  /// A kubb the game asks this player to put down, one of `left`.
  case placingOne(team: String, left: Int, bar: Bool, place: () -> Void)
}

public struct ModeGameView: View {
  private let launch: ModeLaunch?
  private let emotes: ModeEmoteDisplay?
  private let move: (@MainActor (PitchMove) -> Void)?
  /// The app's feedback card over this mode, and what closes it. Nil (a TV): no button.
  public typealias Feedback = @MainActor (PitchReport, @escaping @MainActor () -> Void) -> AnyView
  private let feedback: Feedback?
  /// Kubb's own score strip, for a mode scored as Kubb is. Nil (a TV): the words.
  public typealias Strip = @MainActor (ModeStrip) -> AnyView
  private let strip: Strip?
  /// Joins a board to the app's Sound and Haptics, as Kubb's own is. Every board a mode
  /// plays on goes through it: a game here, a shared pitch and a replay.
  public typealias Feel = @MainActor (PitchSession) -> Void
  private let feel: Feel?
  /// Kubb's own ARC and TILT on a mode's board. Nil (a TV): the arrows.
  public typealias Tray = @MainActor (PitchSession, TrayFrames, @escaping @MainActor (() throws -> Void) -> Void) -> AnyView
  private let tray: Tray?
  /// What Kubb says over its pitch, on a mode's board: the last throw's verdict, or the turn's
  /// card. `bare`: the verdict's words alone, where the mode says what fell. Nil (a TV): the
  /// verdict's own plate.
  public typealias Said = @MainActor (PitchSession, _ own: Bool, _ bare: Bool) -> AnyView
  private let said: Said?
  /// The game's menu, as Kubb's own. Nil (a TV): the plain card.
  public typealias Menu = @MainActor (ModeMenu) -> AnyView
  private let menu: Menu?
  /// The app's replay bar: the replay, how its buttons run, and the way back. Nil (a TV):
  /// the plain one.
  public typealias Replay = @MainActor (SoloReplay, @escaping (() throws -> Void) -> Void, @escaping () -> Void) -> AnyView
  private let replay: Replay?
  /// What a finished game paid, on its end page: the chips, the badge levels, a guest's strip
  /// (whose SIGN IN it runs). Nil (a TV): the words.
  public typealias Paid = @MainActor (ModePaid, @escaping () -> Void) -> AnyView
  private let paid: Paid?
  /// Kubb's own buttons for the bot's turn, and its panel for raising a kubb or putting a
  /// punishment kubb down. Nil (a TV): plain buttons at the foot.
  public typealias Controls = @MainActor (PitchSession, ModeControls) -> AnyView
  private let controls: Controls?
  /// The welcome, as Kubb's own. Nil (a TV): nobody is welcomed.
  public typealias Welcome = @MainActor (ModeWelcome) -> AnyView
  private let welcome: Welcome?
  /// Who watches a shared pitch, as Kubb's own row of faces. Nil (a TV): not shown.
  public typealias Watchers = @MainActor ([PitchWatcher]) -> AnyView
  private let watchers: Watchers?
  /// The foot of that row, 0 with none: Power's meters stand under it.
  @State private var watchersFoot: CGFloat = 0
  /// NEW GAME was pressed over a kept game: the setup shows, and Play takes its place.
  @State private var fresh = false
  /// RESIGN was pressed, and the question stands in the menu's place.
  @State private var resigning = false
  /// The foot of what stands at the top left, in the screen's points.
  @State private var foot: CGFloat = 0
  @State private var report: PitchReport?
  @State private var other = false
  @State private var stayed = false
  /// The pitch whose others went to a game this player cannot come along to.
  @State private var left: String?
  @State private var entered = false
  @State private var shop = false
  @State private var history = false
  @State private var buyID: String?
  /// Power's tray of moves, and the move being put on the pitch (PowerTray, PowerAim).
  @State private var pick = PowerPick()
  @State private var waiting: PitchController.Recovery?
  @State private var shell: HandShell
  /// Which of Speed's games a friend is asked to play.
  @State private var inviting = false
  @State private var shared = false
  @State private var digits = ""
  @State private var invite = ""
  @State private var mode = HandGame.Mode.kubb
  @State private var bot = "beginner"
  @State private var innings = ModeSetupCard.innings()
  @State private var level: String
  /// The mode whose kept game would not open.
  @State private var unread: HandGame.Mode?
  @Environment(\.scenePhase) private var phase
  @Environment(\.displayScale) private var scale
  @Environment(\.dynamicTypeSize) private var type
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.accessibilityVoiceOverEnabled) private var spoken
  /// Power's moves as a card of buttons, not the tray and a tap on the pitch: where there
  /// is no touch or pointer (the remote steps through the card), and for VoiceOver.
  private var listed: Bool {
    #if os(tvOS)
    true
    #else
    spoken
    #endif
  }

  #if DEBUG
  public init(lag: TimeInterval = 0) {
    launch = nil
    emotes = nil
    move = nil
    feedback = nil
    strip = nil
    feel = nil
    tray = nil
    said = nil
    menu = nil
    replay = nil
    paid = nil
    controls = nil
    welcome = nil
    watchers = nil
    let model = HandShell(lag: lag)
    _shell = State(initialValue: model)
    _level = State(initialValue: model.game?.level ?? "easy")
  }

  #endif

  public init(launch: ModeLaunch, emotes: ModeEmoteDisplay? = nil, move: (@MainActor (PitchMove) -> Void)? = nil,
              feedback: Feedback? = nil, strip: Strip? = nil, feel: Feel? = nil, tray: Tray? = nil, said: Said? = nil, menu: Menu? = nil, replay: Replay? = nil, paid: Paid? = nil,
              controls: Controls? = nil, welcome: Welcome? = nil, watchers: Watchers? = nil) {
    self.launch = launch
    self.emotes = emotes
    self.move = move
    self.feedback = feedback
    self.strip = strip
    self.feel = feel
    self.tray = tray
    self.said = said
    self.menu = menu
    self.replay = replay
    self.paid = paid
    self.controls = controls
    self.welcome = welcome
    self.watchers = watchers
    let model = HandShell(lag: launch.lag, launch: launch)
    model.says = said != nil
    _shell = State(initialValue: model)
    _mode = State(initialValue: launch.variant == "speed" ? .kingrace : HandGame.Mode(rawValue: launch.variant) ?? .practice)
    _level = State(initialValue: model.game?.level ?? "easy")
    _bot = State(initialValue: HomeModes.level(launch.variant))
  }

  public var body: some View {
    ZStack {
      if let game = shell.game {
        HandPitch(shell: shell, game: game, selection: mode, reporting: report != nil).id(ObjectIdentifier(game))
          .ignoresSafeArea()
          .allowsHitTesting(shell.live && !shell.paused)
        if shell.live {
          if let report, let feedback { feedback(report) { self.report = nil } }
          else if let replay = game.replay { playback(replay) }
          else if other, let room = shell.room, shell.info.canMove { changeGame(room) }
          else if let room = shell.room, room.online.stage != .match {
            // the app's own lobby opens in this screen's place, or the next match begins
            if room.adopted { MatchLoading() } else { lobby(room) }
          } else if shell.room?.online.arriving == true {
            MatchLoading()
          } else if let room = shell.room, let prompt = shell.info.prompt, waiting != prompt {
            recovery(room, prompt: prompt)
          } else if shop { shopCard(game) }
          else if shell.paused, !screened, let menu { menu(menuOf(game)) }
          else if shell.paused, resigning, offersResign(game) { resign(game) }
          else if shell.paused { pause(game) }
          else if screened { broadcast(game) }
          else { play(game) }
        } else if let door = shell.door {
          notice(door.notice) { openPitch(door.role, code: door.link) }
        } else if launch?.again != nil {
          Color.clear // the game asked for is on its way
        } else if history, let ledger = shell.ledger {
          ModeHistory(ledger: ledger, close: { history = false }, replay: replayOnline, join: { code in
            history = false
            #if os(tvOS)
            enter(.watch, link: PitchLink(code))
            #else
            enter(.join, link: PitchLink(code))
            #endif
          })
        } else if inviting, let launch {
          ModeSetupCard(mode: shown, friend: true, innings: $innings, start: { picked, _ in
            mode = picked
            inviting = false
            enter(.host)
          }, home: { launch.exit(false, false) })
        } else if shared, let local = shell.local {
          sharedSetup(local, game: game)
        } else if let launch, !launch.lesson, startsFresh(game) {
          newGame(game, launch)
        } else if let launch, !launch.lesson {
          keptGame(game, launch)
        } else {
          setup(game)
        }
      } else {
        Text(gameText("This game needs a newer version of Throwing Wood."))
      }
    }
    .environment(\.handFocus, shell.focus)
    .environment(\.sideFaces, shell.info.faces)
    .onChange(of: shell.backs) { _, _ in back() }
    .onChange(of: shell.moves) { _, _ in moves() }
    // The presenting Home screen can still be using Park. Match the
    // system status bar to this full-screen venue, including the lesson.
    .preferredColorScheme(shell.game?.venue(selected: mode).darkVenue == true ? .dark : .light)
    .onAppear {
      guard !entered, let launch else { return }
      entered = true
      // of Speed's two games, the one that is waiting
      if mode == .kingrace, let game = shell.game, game.kept(.kingrace) == .none, game.kept(.many) != .none { mode = .many }
      if let pitch = launch.adopted {
        shell.run {
          let room = try BaseballPitch(online: pitch, accountID: launch.player?.id, lag: shell.lag, defaults: .standard, adopted: true)
          room.hand.followPitch()
          if let plays = room.hand.current?.mode { mode = plays }
          shell.room = room
        }
      } else if launch.lesson {
        shell.run { try shell.solo?.begin(.init(mode: .practice, level: level), guide: true) }
      } else if let link = launch.link {
        #if os(tvOS)
        enter(.watch, link: link)
        #else
        enter(link.observe ? .watch : .join, link: link)
        #endif
      } else if launch.friend, shell.local != nil {
        playFriend()
      } else if let kept = launch.kept {
        mode = kept
        // any other stays on the card that says why it cannot go on
        if shell.game?.kept(kept) == .resumable {
          shell.run { do { try shell.game?.resume(kept) } catch { unread = kept; throw error } }
        }
      } else if let done = launch.replayed {
        mode = done
        shell.run { try shell.replay(done) }
      } else if let again = launch.again {
        replayOnline(again.code, again.n)
      }
      #if DEBUG
      if BoardBench.wanted == "many" {
        mode = .many
        shell.run { try shell.solo?.begin(.init(mode: .many, seed: 7), replacing: true) }
      }
      #endif
      #if DEBUG && targetEnvironment(macCatalyst)
      // the store's pictures (tools/store-mac.py): straight into the kept game
      if let kept = ProcessInfo.processInfo.environment["TW_MAC_STORE_MODE"].flatMap(HandGame.Mode.init) {
        mode = kept
        shell.run { try shell.solo?.resume(kept) }
      }
      #endif
    }
    .onChange(of: shell.info.lesson) { was, now in
      guard was, !now, shell.live else { return }
      if launch?.lesson == true {
        shell.leave()
        launch?.exit(true, false)
      }
    }
    // paused since? Asked again before a game and before the next one
    .task(id: shell.info.over) { if launch?.lesson == false { await launch?.access.refresh() } }
    .onDisappear { shell.leave() }
    .onChange(of: shell.info.canMove) { _, allowed in if !allowed { other = false } }
    .onChange(of: shell.busy ? nil : shell.departure) { _, change in
      guard let change else { return }
      shell.departure = nil
      guard let destination = change.move, let room = shell.room, let launch,
            let api = launch.client, let move,
            destination.variant.map({ launch.access.offers($0) }) != false
      else {
        if let room = shell.room, room.online.stage == .lobby { left = room.online.link.code } else { stayed = true }
        return
      }
      shell.request {
        try await destination.verify(api: api)
        guard !Task.isCancelled, still(room) else { return }
        await room.online.leave()
        guard !Task.isCancelled, still(room) else { return }
        move(destination)
      }
    }
    .alert(gameText("The others went to play something else"), isPresented: $stayed) { Button("OK") {} }
    .onChange(of: launch?.player?.id) { _, current in
      guard current != shell.ledger?.owner else { return }
      // a sign-in that ran out takes nobody off a pitch, as on the web: they play on as a guest
      if current == nil, launch?.store?.wasSignedOut == true, shell.room != nil { return }
      shell.leave()
      launch?.exit(false, false)
    }
    .onOpenURL { url in
      guard launch == nil, shell.local != nil, !shell.live, !shell.busy,
        let link = PitchLink(url.absoluteString) else { return }
      mode = .baseball
      invite = link.observe ? url.absoluteString : link.code
      shared = true
    }
    .onChange(of: launch?.language?.effective ?? (shared || shell.room != nil ? shell.local?.player?.language : nil) ?? shell.language.effective,
              initial: true) { _, chosen in
      ScreenWords.shared.use(chosen)
      shell.words = HandWords(languages: [chosen.rawValue])
      shell.refresh()
    }
    .onChange(of: phase, initial: true) { _, phase in
      if phase == .active {
        shell.language.systemChanged()
        shell.foreground()
      } else if phase == .background, let room = shell.room {
        shell.suspended = true
        room.background()
      } else if shell.live && shell.room == nil { shell.pause() }
    }
    // a playback and a pitch entered again bring boards of their own
    .onChange(of: shell.game.map(ObjectIdentifier.init), initial: true) { _, _ in
      guard let board = shell.game?.board else { return }
      board.reduceMotion = reduced
      feel?(board)
    }
    .onChange(of: shell.paused) { _, paused in if !paused { resigning = false } }
    .onChange(of: reduced, initial: true) { _, value in shell.game?.board.reduceMotion = value }
    .disabled(shell.busy && shell.door == nil)
    .overlay {
      if shell.busy && shell.door == nil {
        ProgressView().padding(16).background(.regularMaterial, in: Capsule())
          #if os(tvOS)
          // The remote's Menu goes to what has the focus, and everything else is disabled.
          .focusable()
          #endif
      }
    }
    .alert(ActiveWords.title, isPresented: $shell.elsewhere) {
      Button(ActiveWords.useHere) {
        shell.request {
          try await shell.local?.api?.useHere()
          if let again = shell.retry { shell.retry = nil; try await again() }
        }
      }.accessibilityIdentifier("hand.useHere")
      Button(gameText("Back"), role: .cancel) {
        shell.retry = nil
        if shell.door != nil { home() }
      }
    } message: { Text(ActiveWords.line) }
    .alert(shell.refusal?.title ?? "", isPresented: Binding(get: { shell.refusal != nil }, set: { if !$0 { shell.refusal = nil } })) {
      Button("OK") { shell.refusal = nil; if launch?.again != nil || launch?.replayed != nil { launch?.exit(false, false) } }
    } message: { Text(shell.refusal?.text ?? "") }
    .alert(gameText("Error"), isPresented: $shell.failed) {
      Button("OK") { if launch?.again != nil || launch?.replayed != nil, !shell.live { launch?.exit(false, false) } }
    } message: { Text(shell.issue ?? gameText("The game couldn't be opened or saved. Try again.")) }
    #if os(tvOS)
    .onExitCommand { back() }
    .onPlayPauseCommand {
      if screened { shell.wide.toggle(); return }
      guard shell.info.lesson && shell.info.canThrow && !shell.paused else { return }
      shell.run { try shell.game?.finishLesson() }
    }
    #endif
  }

  /// X on a controller: Power's moves out, or away; one being aimed goes back among them.
  private func moves() {
    guard !shell.busy, report == nil, !other, !resigning, !history, let game = shell.game, game.replay == nil,
      game.power != nil else { return }
    if shop { back() }
    else if pick.back(game) { shell.refresh() }
    else if !shell.paused, game.canSpend { openMoves(game) }
  }
  private func openMoves(_ game: HandGame) {
    if listed { shell.pause(); shop = true } else { pick.show(game) }
  }

  /// Menu on the remote, Esc on a keyboard, B or Menu on a controller.
  private func back() {
    if shell.door != nil { return home() }
    if shell.busy {
      switch BusyBack.of(room: shell.room != nil, link: launch?.link != nil || launch?.again != nil) {
      case .wait: break
      case .cancel: shell.cancel()
      case .close: shell.cancel(); launch?.exit(false, false)
      }
      return
    }
    guard report == nil else { return }
    if other { other = false }
    else if resigning { resigning = false }
    else if shop { shop = false; buyID = nil; shell.resume() }
    else if shell.game?.replay != nil { shell.leave() }
    else if let game = shell.game, pick.back(game) { shell.refresh() }
    else if history { history = false }
    else if let room = shell.room, room.online.stage != .match {
      #if os(tvOS)
      shell.leave()
      #else
      // One stray key must not close a pitch friends are joining: its HOME button does.
      _ = room
      #endif
    }
    else if finished { shell.once { shell.leave(); launch?.exit(false, false) } }
    else if shell.live { shell.paused ? shell.resume() : shell.pause() }
    else if shared { shared = false }
    else if fresh { fresh = false }
    else { launch?.exit(false, false) }
  }

  /// The end card is up: Back goes home from it, as from Kubb's. The TV's keeps its menu.
  private var finished: Bool {
    #if os(tvOS)
    false
    #else
    shell.game != nil && shell.info.ended && !shell.paused
    #endif
  }

  private var title: String {
    switch mode {
    case .kubb: "Kubb"
    case .baseball: "Baseball Kubb"
    case .power: ModeLaunch.title("power")
    case .many: "Kubb 99"
    case .kingrace: "King Race"
    case .practice: gameText("Practice")
    }
  }

  /// Nothing is kept that has to be asked about first, or NEW GAME was pressed.
  private func startsFresh(_ game: HandGame) -> Bool {
    launch?.canStart == true && (fresh || game.kept(mode) == .none && unread != mode)
  }

  private func newGame(_ game: HandGame, _ launch: ModeLaunch) -> some View {
    let shown = HomeMode(id: launch.variant, beta: launch.beta)
    return ModeSetupCard(mode: shown, innings: $innings, start: { picked, computer in
      // the other of Speed's games has one kept too: that is asked about first
      if picked != mode, game.kept(picked) != .none {
        mode = picked
        fresh = false
        return
      }
      mode = picked
      shell.run { try begin(game, computer: computer, replacing: fresh) }
    }, home: { launch.exit(false, false) })
  }

  /// The mode opens on a kept game, one that cannot go on, or no game while it is closed.
  private func keptGame(_ game: HandGame, _ launch: ModeLaunch) -> some View {
    let found = game.kept(mode), kept = found == .resumable && unread == mode ? .unread : found
    let waiting = kept == .resumable && !fresh, stopped = (kept == .changed || kept == .unread) && !fresh
    // begun under Baseball's older rules (the web's modes/baseball/index.js)
    let older = stopped && kept == .changed && game.beganBeforePlacing(mode)
    let text: String = if waiting { game.brief(mode) ?? "" }
      else if older {
        gameText("A field kubb left standing is now placed on the baseline by hand, by the side that defended. The game you had going began under the old rules, so it can't go on. A new one is a tap away.")
      } else if stopped, kept == .changed {
        gameText("\(title) has changed since you started it. Start a new one to play by the rules as they are now.")
      } else if stopped { gameText("The game you had going couldn't be read on this device. Start a new one.") }
      else { "" }
    return ModeKeptCard(
      mode: HomeMode(id: launch.variant, beta: launch.beta),
      title: waiting ? gameText("Your game is waiting") : older ? gameText("New rules, new game")
        : stopped ? gameText("This game can't go on") : RefusalWords.paused,
      text: text,
      resume: !waiting ? nil : {
        shell.run {
          do { try game.resume(mode) } catch {
            unread = mode
            throw error
          }
        }
      },
      fresh: launch.canStart && (waiting || stopped) ? { fresh = true } : nil,
      home: { launch.exit(false, false) })
  }

  /// A new game in `mode`; `replacing` one that is kept.
  private func begin(_ game: HandGame, computer: String, replacing: Bool) throws {
    guard launch?.canStart != false else { throw PitchError.paused }
    if launch == nil, !mode.racing { game.defaults.set(level, forKey: HandGame.levelKey) }
    if mode == .baseball { game.defaults.set(innings, forKey: ModeSetupCard.inningsKey) }
    let name: String = try launch?.playerName ?? game.board.names.roll(NameKind.player)?.text ?? Names.playerDefault(1)
    try game.begin(.init(mode: mode, name: name, level: mode.racing ? ThrowChoice.standard : launch == nil ? level : game.level,
                         computer: computer, innings: innings), replacing: replacing)
    unread = nil
    fresh = false
  }

  private func setup(_ game: HandGame) -> some View {
    let found = game.kept(mode), kept = found == .resumable && unread == mode ? .unread : found
    let saved = kept == .resumable && !fresh
    let choices: [HandGame.Mode] = launch == nil ? [.kubb, .baseball, .practice] : mode.racing ? [.kingrace, .many] : []
    return HandCard {
      // Side by side only where the name keeps to whole words.
      let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
      row {
        Text(launch?.title ?? "Throwing Wood").font(.custom("LondrinaSolid-Black", size: 36, relativeTo: .title))
          .accessibilityAddTraits(.isHeader)
        if !type.isAccessibilitySize { Spacer() }
        Text(game.board.versionLabel.text).font(.setup(13)).foregroundStyle(.secondary)
      }
      HStack {
        ForEach(choices, id: \.self) { choice in
          Button {
            mode = choice
            fresh = false
          } label: {
            Text(choice == .practice ? gameText("Practice") : choice == .baseball ? "Baseball Kubb" : choice == .kingrace ? "King Race" : choice == .many ? "Kubb 99" : "Kubb")
          }
          .buttonStyle(HandButton(active: mode == choice))
          .accessibilityIdentifier("hand.mode." + choice.rawValue)
          .accessibilityAddTraits(mode == choice ? .isSelected : [])
        }
      }
      if saved {
        Text(gameText("Your game is waiting")).font(.setupDisplay(26)).accessibilityAddTraits(.isHeader)
        if let brief = game.brief(mode) { Text(brief).accessibilityIdentifier("hand.brief") }
      } else {
      if mode == .kingrace { Text(gameText("A race to the king.")) }
      if mode == .many { Text(gameText("Face seven bots. Clear kubbs to send them to rivals. Three cracks knock you out.")) }
      if mode == .power {
        Text(gameText("Moves and balance may change."))
        Text(gameText("Earn power. Spend it on moves."))
      }
      if mode == .baseball {
        Text(gameText("Each baseline kubb scores a run. Field kubbs score no runs."))
          .font(.setup(15))
      }
      }
      if kept == .changed || kept == .unread {
        Text(gameText("This game can't go on")).font(.setup(17, .bold))
        Text(kept == .changed ? gameText("\(title) has changed since you started it. Start a new one to play by the rules as they are now.")
          : gameText("The game you had going couldn't be read on this device. Start a new one."))
      }
      if !saved && launch?.canStart == false {
        Text(RefusalWords.paused)
      } else {
      if !saved, launch == nil {
        if mode == .baseball {
          option(gameText("Innings"), id: "innings", values: Array(6...9), selected: $innings) { String($0) }
        }
        if mode != .practice {
          option(gameText("Bot level"), id: "bot", values: game.board.options.levels, selected: $bot) {
            switch $0 {
            case "beginner": gameText("Beginner")
            case "pro": gameText("Pro")
            default: gameText("Club")
            }
          }
        }
        if !mode.racing {
          option(gameText("Throw", sense: "heading"), id: "throw", values: ThrowChoice.choices.map(\.id), selected: $level) { id in
            ThrowChoice.choices.first { $0.id == id }?.name ?? id
          }
        }
      }
      if saved || launch == nil {
      Button(saved ? gameText("Resume") + " · " + title : gameText("Play") + " · " + title) {
        shell.run {
          if saved {
            do { try game.resume(mode) } catch {
              unread = mode
              throw error
            }
          }
          else {
            try begin(game, computer: bot, replacing: kept == .unread || fresh)
          }
        }
      }
      .buttonStyle(HandButton(active: true, main: true))
      .accessibilityIdentifier(saved ? "hand.resume" : "hand.start")
      }
      if saved || launch != nil, launch?.canStart != false {
        Button(gameText("NEW GAME")) { fresh = true }
          .buttonStyle(HandButton()).accessibilityIdentifier("hand.fresh")
      }
      }
      if mode.variant == shell.local?.variant && shell.local != nil {
        #if os(tvOS)
        Button(gameText("Watch a pitch")) { shared = true }
          .buttonStyle(HandButton()).accessibilityIdentifier("hand.shared")
        #else
        if launch?.canStart != false {
          Button(gameText("Play a friend")) { playFriend() }
            .buttonStyle(HandButton()).accessibilityIdentifier("hand.shared")
        } else if let recent = shell.local?.recent {
          // a paused mode's pitch goes on
          Button(gameText("Resume") + " · " + recent.code.uppercased()) { enter(.join, link: recent) }
            .buttonStyle(HandButton()).accessibilityIdentifier("hand.shared.resume")
        }
        #endif
      }
      Button(gameText("How to throw")) {
        shell.run { try game.begin(.init(mode: .practice, level: level), guide: true) }
      }
      .buttonStyle(HandButton())
      .accessibilityIdentifier("hand.lesson")
      if mode != .practice, let launch, !launch.lesson, game.save(mode).finishedMatch()?.complete == true {
        Button(gameText("REPLAY")) { shell.run { try shell.replay(mode) } }
          .buttonStyle(HandButton()).accessibilityIdentifier("hand.replay")
      }
      if shell.ledger?.signed == true {
        Button(GamesWords.title) { history = true }.buttonStyle(HandButton())
          .accessibilityIdentifier("hand.history")
      }
      if let launch {
        Button(gameText("Back")) { launch.exit(false, false) }
          .buttonStyle(HandButton()).accessibilityIdentifier("hand.exit")
      } else {
      Button(shell.words.languageTitle + " · " + shell.words.languageName(shell.language.selection)) {
        let choices = GameLanguage.choices
        let old = choices.firstIndex(of: shell.language.selection) ?? 0
        shell.language.select(choices[(old + 1) % choices.count])
      }
      .buttonStyle(HandButton())
      }
    }
  }

  private func option<T: Hashable>(
    _ label: String, id: String, values: [T], selected: Binding<T>, title: @escaping (T) -> String
  ) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(label).font(.setup(15, .bold))
      let buttons = ForEach(values, id: \.self) { value in
        Button(title(value)) { selected.wrappedValue = value }
          .buttonStyle(HandButton(active: selected.wrappedValue == value))
          .accessibilityIdentifier("hand." + id + "." + String(describing: value))
          .accessibilityAddTraits(selected.wrappedValue == value ? .isSelected : [])
      }
      // Keep each level on one line. Larger type can use the full card width.
      ViewThatFits(in: .horizontal) {
        HStack { buttons }.lineLimit(1)
        VStack { buttons }
      }
    }
  }

  private func home() {
    shell.leave()
    launch?.exit(false, false)
  }

  private func playFriend() {
    #if !os(tvOS)
    if let invites = launch?.invites { shell.leave(); return invites() }
    // which of Speed's games it is comes first
    if let launch, !ModeSetupCard.games(launch.variant).isEmpty { inviting = true; return }
    if launch != nil { return enter(.host) }
    #endif
    shared = true
  }

  /// This mode as its cards name it.
  private var shown: HomeMode { HomeMode(id: launch?.variant ?? "baseball", beta: launch?.beta == true) }

  /// This pitch is open yet, for the same player (or the same guest).
  private func still(_ room: BaseballPitch) -> Bool {
    let now: String? = launch?.player?.id
    return shell.room === room && now == room.accountID
  }

  /// A guest's end card: to sign in, and back to the pitch they were on.
  private func signIn() {
    launch?.room.back = shell.room?.online.link
    shell.leave()
    launch?.exit(false, true)
  }

  private func notice(_ notice: ModeNotice, useHere: (() -> Void)? = nil, again: @escaping () -> Void) -> some View {
    ModeNoticeCard(kicker: shown.name, notice: notice) { way in
      switch way {
      case .again: again
      case .useHere: useHere
      case .games: launch?.games.map { games in { shell.leave(); games() } }
      case .home: home
      }
    }
  }

  /// The pitch by its code: the development entry's, and the TV's, which watches.
  private func sharedSetup(_ local: BaseballPlayer, game: HandGame) -> some View {
    HandCard {
      Text(title).font(.setupDisplay(32)).accessibilityAddTraits(.isHeader)
      if !local.testing || local.player != nil {
        if let name = local.player?.card?.name { Text(name).font(.setup(17, .bold)) }
        #if !os(tvOS)
        if let previous = local.recent {
          Button(gameText("Resume") + " · " + previous.code.uppercased()) {
            enter(.join, link: previous)
          }.accessibilityIdentifier("hand.shared.resume")
        }
        option(gameText("Innings"), id: "innings", values: Array(6...9), selected: $innings) { String($0) }
        option(gameText("Throw", sense: "heading"), id: "throw", values: ThrowChoice.choices.map(\.id), selected: $level) { id in
          ThrowChoice.choices.first { $0.id == id }?.name ?? id
        }
        Button(gameText("New pitch")) { enter(.host) }
          .buttonStyle(HandButton(active: true, main: true)).accessibilityIdentifier("hand.host")
        #endif
        TextField(JoinWords.label, text: $invite)
          .autocorrectionDisabled()
          .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 6))
          .accessibilityIdentifier("hand.code")
        HStack {
          #if !os(tvOS)
          if PitchLink(invite)?.observe != true {
            Button(gameText("Join")) { enter(.join) }.accessibilityIdentifier("hand.join")
          }
          #endif
          Button(gameText("Watch")) { enter(.watch) }.accessibilityIdentifier("hand.watch")
        }
      } else {
        Text(local.sent ? gameText("Enter the six digits we sent to \(local.email).") : local.email)
        if local.sent {
          TextField(gameText("CODE"), text: $digits)
            .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 6))
            .accessibilityIdentifier("hand.digits")
          Button(gameText("Sign in")) {
            shell.request {
              let name: String = try game.board.names.roll(NameKind.player)?.text ?? Names.playerDefault(1)
              try await local.verify(digits, name: name)
              digits = ""
            }
          }.disabled(!AccountInput.validCode(digits)).accessibilityIdentifier("hand.verify")
        }
        Button(local.sent ? gameText("Send a new code") : gameText("Send code")) {
          shell.request { try await local.send() }
        }.accessibilityIdentifier("hand.send")
      }
      Button(gameText("Back")) { shared = false }.accessibilityIdentifier("hand.back")
    }
    .buttonStyle(HandButton())
    .task { shell.request { try await local.refresh() } }
  }

  private func enter(_ role: BaseballPitch.Role, link: PitchLink? = nil) {
    guard shell.local != nil else { return }
    let code = role == .host ? nil : link ?? JoinCode.read(invite).flatMap(PitchLink.init)
    openPitch(role, code: code)
  }

  private func openPitch(_ role: BaseballPitch.Role, code: PitchLink?) {
    guard let local = shell.local, !shell.busy else { return }
    // the code's own page says what is wrong with a code
    let door = !shared
    if door { shell.door = .init(role: role, link: code, notice: role == .host ? .making : .opening) }
    shell.request {
      do {
        guard role == .host || code != nil else { throw PitchError("no-pitch") }
        guard role != .host || launch?.canStart != false else { throw PitchError.paused }
        let room = try await open(local, role: role, link: code)
        guard !Task.isCancelled else { room.close(); return }
        if let launch {
          guard launch.player?.id == room.accountID else { room.close(); throw PitchError("account-changed") }
          room.online.board.handCounts = .shared
        }
        shell.door = nil
        shell.room = room
        if mode.racing, let plays = room.hand.current?.mode { mode = plays }
        invite = room.online.link.code
        shared = false
      } catch {
        guard !Task.isCancelled else { return }
        // asked over the card, which waits for the answer
        if !door || (error as? PitchError)?.code == "active-elsewhere" { throw error }
        shell.door?.notice = .failed(error, making: role == .host)
      }
    }
  }

  /// The same pitch entered again, as Kubb does after USE HERE: a new room with a new card.
  private func reopen(_ room: BaseballPitch, useHere: Bool = false) {
    guard let local = shell.local else { return }
    let link = room.online.link
    shell.request {
      if useHere { try await local.api?.useHere() }
      guard shell.room === room else { return }
      room.close()
      let next = try await open(local, role: link.observe ? .watch : .join, link: link)
      guard !Task.isCancelled, shell.room === room else { next.close(); return }
      if let launch {
        guard launch.player?.id == next.accountID else { next.close(); throw PitchError("account-changed") }
        next.online.board.handCounts = .shared
      }
      shell.room = next
    }
  }

  /// JUST WATCH on the welcome: the visitor leaves first, so nobody is left there as away.
  private func justWatch(_ room: BaseballPitch) {
    guard let local = shell.local else { return }
    shell.request {
      await room.online.leave()
      guard shell.room === room else { return }
      let next = try await open(local, role: .watch, link: room.online.link.observing(true))
      guard !Task.isCancelled, shell.room === room, launch?.player?.id == next.accountID else { next.close(); return }
      shell.room = next
    }
  }

  private func open(_ local: BaseballPlayer, role: BaseballPitch.Role, link: PitchLink?) async throws -> BaseballPitch {
    // A watcher moved to a new pitch can arrive before its first player.
    // Retry an empty room briefly, keeping the observer role on every join.
    for attempt in 1...12 {
      do {
        let supportsMoves = move != nil
        // a new pitch is for the one of Speed's games picked here
        let plays = role == .host && mode == .many ? PitchGame.many : nil
        let late = launch?.late == true && role == .join && link?.code == launch?.link?.code
        return try await local.open(role, link: link, plays: plays, welcomes: welcome != nil && launch?.welcomes == true, late: late, innings: innings, level: level, lag: shell.lag) { [weak shell] pitch in
          emotes?.prepare(pitch.emotes)
          if launch?.screen == true { pitch.isScreen() }
          if supportsMoves {
            pitch.onMove = { [weak shell] target in shell?.departure = ModeDeparture(move: target) }
          }
        }
      } catch let error as PitchError where role == .watch && launch?.followingHost == true && attempt < 12 && ["empty", "no-pitch", "join"].contains(error.code) {
        try await Task.sleep(for: .seconds(3))
      }
    }
    throw PitchError("no-pitch")
  }

  private var destinations: [String] {
    guard let launch, !launch.screen, move != nil, shell.info.canMove else { return [] }
    let here = shell.room?.online.pitch.plays.id ?? launch.variant
    return launch.access.games(from: here)
  }

  @ViewBuilder private var switchButton: some View {
    if !destinations.isEmpty {
      Button(gameText("Play something else")) { other = true }
        .accessibilityIdentifier("hand.other").buttonStyle(HandButton())
    }
  }

  private func changeGame(_ room: BaseballPitch) -> some View {
    ModeOtherCard(modes: destinations.map { HomeMode(id: $0, beta: launch?.access.isBeta($0) == true) }, staying: { id in
      await room.online.stayers(to: id == HomeMode.kubb ? nil : id)
    }, move: { id in
      do {
        if room.adopted {
          guard destinations.contains(id), let plays = PitchGame(id) else { throw PitchError("variant") }
          try await room.online.playNext(plays)
          return nil
        }
        guard destinations.contains(id), let launch, let api = launch.client,
              let move, still(room) else { throw PitchError("variant") }
        let target = try await room.online.move(to: id == HomeMode.kubb ? nil : id, api: api)
        guard still(room) else { return nil }
        await room.online.leave()
        guard still(room) else { return nil }
        move(target)
        return nil
      } catch let issue as PitchError where issue.code == "slow-down" {
        return gameText("You have made a lot of games just now. Try again in a while.")
      } catch { return gameText("That didn't work. Try again.") }
    }, back: { other = false })
  }

  /// A shared pitch with no match on it: its page (ModeLobby.swift), or why it is not there.
  @ViewBuilder private func lobby(_ room: BaseballPitch) -> some View {
    if let state = shell.info.lobby ?? ModeLobbyState(room), state.visitor, let welcome {
      welcome(.init(
        board: room.online.board, mode: shown,
        line: WelcomeWords.line(scene: shown.place, pin: false, people: state.places.compactMap { $0?.name }, host: state.hostName),
        join: { Task { try? await room.welcomed() } }, watch: { justWatch(room) }, signIn: signIn, home: home))
    } else if let state = shell.info.lobby ?? ModeLobbyState(room) {
      ModeLobbyCard(
        mode: shown, state: state.told(left: left == room.online.link.code), share: invitation(room), shareTitle: shell.words.message("sharePitch.modeShare"),
        join: launch?.screen == true ? room.online.link : nil,
        pick: { count in
          innings = count
          room.hand.defaults.set(count, forKey: ModeSetupCard.inningsKey)
          Task { try? await room.chooseInnings(count) }
        },
        pickLevel: { level in Task { try? await room.chooseLevel(level) } },
        start: { Task { try? await room.start(); shell.refresh() } },
        games: launch?.games.map { games in { shell.leave(); games() } },
        other: destinations.isEmpty ? nil : { other = true }, home: home,
        late: {
          guard let launch else { return false }
          await launch.access.refresh()
          return launch.access.paused(launch.variant)
        }, backs: shell.backs)
    } else {
      notice(.ended(room.online.stage, error: room.online.pitch.finalError), useHere: { reopen(room, useHere: true) }) { reopen(room) }
    }
  }

  /// The link names the mode, so whoever opens it comes in by the mode's own door.
  private func invitation(_ room: BaseballPitch) -> ModeLobbyCard.Share? {
    #if os(tvOS)
    nil
    #else
    shell.local.map { local in
      .init(title: shell.words.message("sharePitch.modeTitle"),
            message: String.localizedStringWithFormat(shell.words.message("sharePitch.modeMessage"), shown.name),
            link: local.invitation(room.online.link), share: shell.words.share, close: shell.words.close)
    }
    #endif
  }

  private func replayOnline(_ code: String, _ n: Int) {
    shell.replay(code: code, n: n)
  }

  @ViewBuilder private func playback(_ replay: SoloReplay) -> some View {
    if let bar = self.replay {
      // beside the map on a wide screen, where the match has it
      let wide = shell.info.drawn ? shell.foot?.wide : nil
      HandHeader(info: shell.info, short: shell.size.height < 640, room: shell.size.width - 24, clock: { shell.game?.raceMs ?? 0 }, strip: strip)
        .environment(\.racePage, shell.size)
        .allowsHitTesting(false)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
          shell.header = $0
          shell.place()
          shell.game?.board.underBoard = shell.info.score == nil ? nil : Double($0.maxY)
        }
        #if !os(tvOS)
        .frame(width: shell.info.plate == nil ? nil : wide?.header.width)
        #endif
        .padding(.leading, wide.map { max(0, $0.header.minX - 12 - shell.safe.left) } ?? 0)
        .padding(.top, wide.map { $0.stacked ? $0.minimap.height + 8 : 0 } ?? 0)
        .padding(.horizontal, 12).padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      bar(replay, { shell.run($0) }, shell.leave)
    } else { plainPlayback(replay) }
  }

  private func plainPlayback(_ replay: SoloReplay) -> some View {
    VStack {
      HStack {
        Text(replay.info.differs ? SoloReplay.differs : replay.info.count)
          .font(.setup(17, .bold)).padding(10).foregroundStyle(.white).background(.black.opacity(0.8))
        Spacer()
        Button(gameText("Back")) { shell.leave() }.frame(maxWidth: 140 * HandScale.of)
      }
      Spacer()
      HStack {
        Button { shell.run { try replay.back() } } label: { Image(systemName: "backward.end.fill") }
          .accessibilityLabel(gameText("Back"))
        Button {
          if replay.ended { shell.run { try replay.load() } }
          else { replay.setPlaying(!replay.playing) }
        } label: {
          Image(systemName: replay.ended ? "arrow.counterclockwise" : replay.playing ? "pause.fill" : "play.fill")
        }.accessibilityLabel(replay.ended ? gameText("REPLAY") : replay.playing ? gameText("Pause") : gameText("PLAY"))
        Button { shell.run { try replay.nextThrow() } } label: { Image(systemName: "forward.end.fill") }
          .accessibilityLabel(gameText("NEXT THROW"))
        Button { replay.nextSpeed() } label: { Text("\(String(Int(replay.speed)))\(TimesSign.text)") }
      }.frame(maxWidth: 490 * HandScale.of)
    }.padding(12).buttonStyle(HandButton())
  }

  private func recovery(_ room: BaseballPitch, prompt: PitchController.Recovery) -> some View {
    HandCard {
      switch prompt {
      case .overdue(_, _, let side):
        let name = room.online.sideName(side)
        Text(gameText("\(name) hasn't thrown for a week")).font(.setupDisplay(32)).accessibilityAddTraits(.isHeader)
        Text(gameText("You can keep waiting, or end the game now. It counts as a win for you, as if \(name) had resigned."))
        Button(gameText("WAIT")) { waiting = prompt }.buttonStyle(HandButton())
        Button(gameText("END THE GAME")) { shell.run { try room.recover(prompt) } }
          .buttonStyle(HandButton(active: true)).accessibilityIdentifier("hand.claim")
      }
    }
  }

  private func pause(_ game: HandGame) -> some View {
    HandCard {
      Text(screened ? gameText("Leave this pitch?") : title).font(.setupDisplay(32)).accessibilityAddTraits(.isHeader)
      if screened { Text(gameText("The match keeps going on the phones.")).fixedSize(horizontal: false, vertical: true) }
      Button(screened ? gameText("STAY") : gameText("Continue")) { shell.resume() }.buttonStyle(HandButton(active: true, main: true))
      if shell.info.prompt != nil {
        Button(gameText("END THE GAME")) { waiting = nil; shell.resume() }.buttonStyle(HandButton())
      }
      if game.power != nil && game.canThrow {
        Button(gameText("Power")) { if listed { shop = true } else { shell.resume(); pick.show(game) } }.buttonStyle(HandButton())
      }
      if feedback != nil && !shell.info.lesson && game.board.need != nil {
        Button(gameText("Send feedback")) {
          shell.run { report = try game.captureReport(size: shell.size, scale: scale) }
        }.buttonStyle(HandButton()).accessibilityIdentifier("hand.feedback")
      }
      #if os(tvOS)
      if game.lesson == .repeatField {
        Button(shell.words.message("timedHand.again")) {
          shell.run { try game.guideAgain(); shell.resume() }
        }.buttonStyle(HandButton())
      }
      #endif
      Button(screened ? TVLobbyBoardWords.leave : gameText("Close")) {
        shell.leave()
        launch?.exit(false, false)
      }.buttonStyle(HandButton()).accessibilityIdentifier("hand.close")
      if offersResign(game) {
        Button(gameText("RESIGN")) { resigning = true }
          .buttonStyle(HandButton()).disabled(!shell.info.resign).accessibilityIdentifier("hand.resign")
      }
    }
  }

  private func menuOf(_ game: HandGame) -> ModeMenu {
    let room = shell.room
    return ModeMenu(
      board: game.board, variant: launch?.variant ?? mode.rawValue,
      raises: game.race == nil && game.board.need?.kind != "over" && !shell.info.lesson && room?.online.observing != true,
      throwLocked: game.race != nil || room != nil,
      resign: offersResign(game) && !shell.info.lesson ? { resigning = true } : nil,
      resigning: !shell.info.resign, asking: resigning && offersResign(game),
      end: shell.info.prompt == nil ? nil : { waiting = nil; shell.resume() },
      report: feedback == nil || shell.info.lesson || game.board.need == nil ? nil : {
        shell.run { report = try game.captureReport(size: shell.size, scale: scale) }
      },
      back: { shell.resume() }, sure: { giveUp(game) },
      home: { shell.leave(); launch?.exit(false, false) })
  }

  private func giveUp(_ game: HandGame) {
    shell.run {
      if let room = shell.room { try room.resign() }
      else if game.race != nil { try game.clock.resign(game: game, side: "A") }
      else { try game.board.resign() }
      shell.resume()
    }
  }

  private func offersResign(_ game: HandGame) -> Bool {
    game.board.need != nil && game.board.need?.kind != "over" && shell.room?.offersResign != false
  }

  /// RESIGN asks first, in the menu's own place (the web's src/ui/menu.js `askResign`), so a
  /// race against the computer stays held and a shared pitch's game goes on behind it.
  private func resign(_ game: HandGame) -> some View {
    HandCard {
      Text(gameText("Resign this game?")).font(.setupDisplay(32)).accessibilityAddTraits(.isHeader)
      Text(gameText("This can't be undone."))
      Button(gameText("KEEP PLAYING")) { shell.resume() }
        .buttonStyle(HandButton(active: true, main: true)).accessibilityIdentifier("hand.resign.no")
      Button(gameText("RESIGN")) { giveUp(game) }.buttonStyle(HandButton()).disabled(!shell.info.resign).accessibilityIdentifier("hand.resign.yes")
    }
  }

  private func shopCard(_ game: HandGame) -> some View {
    let side = shell.room?.side ?? "A"
    return HandCard {
      Text(gameText("Power") + "  ⚡ \(game.power?.power[side] ?? 0)").font(.setupDisplay(32)).accessibilityAddTraits(.isHeader)
      ForEach(game.power?.moves ?? []) { move in
        let label = ScreenWords.shared.label(move.name)
        Button {
          if move.targets != nil { buyID = buyID == move.id ? nil : move.id }
          else { purchase(game, move.id) }
        } label: {
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              Text(label).font(.setup(17, .bold))
              Spacer()
              Text("⚡ \(move.cost)").monospacedDigit()
            }
            Text(ScreenWords.shared.label(move.words)).font(.setup(13))
            if !move.ok {
              Text(PowerMoves.note(move, have: game.power?.power[side] ?? 0, can: true)).font(.setup(15, .bold))
                .accessibilityIdentifier("hand.why." + move.id)
            }
          }
          .textCase(nil)
        }
        .accessibilityIdentifier("hand.buy." + move.id)
        .buttonStyle(HandButton(active: buyID == move.id))
        .disabled(!move.ok)
        if move.id == buyID {
          switch move.targets {
          case .pieces(let pieces):
            ForEach(pieces.sorted { $0.x < $1.x }, id: \.kubb) { piece in
              Button(label + " · " + piece.kubb + "  " + coordinate(piece.x, piece.y)) {
                purchase(game, move.id, kubb: piece.kubb)
              }.buttonStyle(HandButton())
            }
          case .area(let area):
            Text(gameText("Choose a spot in your half.")).font(.setup(17, .bold))
            ForEach(0..<3, id: \.self) { row in
              HStack {
                ForEach(0..<5, id: \.self) { col in
                  let point = area.spot(column: col, row: row)
                  Button {
                    if let point { purchase(game, move.id, at: point) }
                  } label: { point == nil ? TimesSign.text : Text(verbatim: "●") }
                  .accessibilityLabel(label + " " + (point.map { coordinate($0.x, $0.y) } ?? "×"))
                    .buttonStyle(HandButton()).disabled(point == nil)
                }
              }
            }
          case nil: EmptyView()
          }
        }
      }
      Button(gameText("Back")) { shop = false; buyID = nil; shell.resume() }.buttonStyle(HandButton())
    }
  }

  private func coordinate(_ x: Double, _ y: Double) -> String {
    ScreenWords.shared.decimal(String(format: "%.1f m · %.1f m", x, y))
  }

  /// The buttons beside THROW: VoiceOver hears where the aim went.
  private func stepAim(_ game: HandGame, _ delta: Int) {
    shell.run { try game.step(delta, size: shell.size) }
    if let aim = game.spokenAim { HandSpeech.post(.init(text: aim, now: false)) }
  }

  private func purchase(_ game: HandGame, _ id: String, kubb: String? = nil, at point: CGPoint? = nil) {
    shop = false
    buyID = nil
    shell.run { try game.buy(id, kubb: kubb, at: point); shell.resume() }
  }

  #if !os(tvOS)
  /// Both sides' power at the left, over the buttons. A tap slides the tray of moves out
  /// beside it on your throw, over the pitch (PowerTray.swift); a move that goes on the
  /// pitch is then aimed there (PowerAim.swift). VoiceOver keeps the card.
  @ViewBuilder private func meters(_ game: HandGame, _ power: PowerScore) -> some View {
    let mark: PowerMark = { main, press in AnyView(HandMarker(main: main, trigger: press)) }
    // the map is over them on a wide screen
    let under = max(foot, shell.foot?.wide?.minimap.maxY ?? 0, watchersFoot)
    if pick.aiming {
      PowerAim(game: game, pick: pick, top: foot, done: { shell.refresh() }, mark: mark).environment(\.handCard, true)
    } else {
      PowerLayer(
        power: power, me: shell.room?.side ?? "A", can: game.canSpend, pick: pick, foot: under, game: game,
        panelled: controls != nil && (shell.info.raising || shell.info.punish),
        open: { openMoves(game) },
        bought: { id in purchase(game, id) }, mark: mark
      ).environment(\.handCard, pick.open)
    }
    // what a throw earned on its way to the meter, and a purchase called out (PowerMoments.swift)
    PowerCalls(
      power: power, me: shell.room?.side ?? "A", game: game, foot: under, names: shell.info.spoken,
      still: !game.board.playing && !pick.aiming && !shell.info.over, pick: pick)
  }
  #endif

  /// Under the header and short of the minimap; on a wide screen beside the header where that
  /// leaves it room (the web's layout.js verdictBox).
  private func saidRoom(_ size: CGSize, safe: EdgeInsets) -> CGRect {
    let head = foot > 0 ? shell.header : .zero, left = safe.leading + 12, right = size.width - safe.trailing
    #if !os(tvOS)
    if let wide = shell.foot?.wide {
      let room = wide.verdict(size: size)
      return room.foot ? room.box : CGRect(origin: room.box.origin, size: CGSize(width: room.box.width, height: 172))
    }
    #endif
    if size.width > size.height, right - 80 - (head.maxX + 8) >= 300 {
      return CGRect(x: head.maxX + 8, y: head.minY, width: right - 80 - (head.maxX + 8), height: 172)
    }
    return CGRect(x: left, y: head.maxY + 8, width: right - left - min(78, size.width * 0.16) - 22, height: 172)
  }

  #if !os(tvOS)
  /// The bot's speed and SKIP over the foot at the right, or in the pitch's corner beside a
  /// wide screen's rail; the raising panel at the foot (the places of MatchCards.swift).
  @ViewBuilder private func footControls(_ game: HandGame, _ info: HandInfo, _ controls: @escaping Controls) -> some View {
    let board = game.board, run: (() throws -> Void) -> Void = { act in shell.run(act); shell.refresh() }
    if info.raising || info.punish, let need = board.need {
      let bar = WideLayout.isShort(shell.size)
      let wanted: ModeControls = if let place = info.place {
        .placingOne(team: info.names[place.side] ?? "", left: place.left, bar: bar) { run { try game.place() } }
      } else { .placing(need, bar: bar, run: run) }
      controls(board, wanted)
        .onGeometryChange(for: CGFloat.self) { [safe = shell.safe.bottom] in bar ? safe + WideLayout.barLift + $0.size.height : 0 } action: {
          board.stillFloor = $0 > 0 ? Double($0) : nil
        }
        .onDisappear { board.stillFloor = nil }
        .frame(maxWidth: bar ? WideLayout.barMaxWidth : 520)
        .padding(.horizontal, 12).padding(.bottom, bar ? WideLayout.barLift : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .environment(\.handCard, true)
    } else if info.bot || info.skip, let foot = shell.foot {
      let speed = Binding { board.cpuSpeed } set: {
        board.cpuSpeed = $0
        CpuSpeed.keep($0, in: game.defaults)
        shell.refresh()
      }
      let wanted: ModeControls = info.bot ? .bot(speed) { run { try board.skipComputer() } }
        : .skip { run { if let room = shell.room { try room.online.skip() } else { try board.skipPlayback() } } }
      let row = controls(board, wanted).fixedSize()
      let edge = MatchLook.tune.plateEdge
      if let wide = foot.wide {
        row.padding(.trailing, shell.size.width - wide.pitchX1 + edge).padding(.top, wide.skip(safe: shell.safe, width: 140).top)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).ignoresSafeArea()
      } else {
        row.padding(.trailing, edge).padding(.bottom, shell.size.height - foot.emote.minY + edge)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).ignoresSafeArea()
      }
    }
  }

  /// The page a finished game ends on, its mode's own (ModeEnd.swift).
  private func ending(_ game: HandGame, _ info: HandInfo) -> some View {
    let mine = info.lane ?? (shell.room == nil ? "A" : shell.room?.side), need = game.board.need
    let room = shell.room, offered = launch?.canStart != false
    var ways = ModeEndWays(
      home: .init(id: "hand.home", off: shell.waiting) { shell.once { shell.leave(); launch?.exit(false, false) } })
    if let room, room.many, !room.online.isHost {
      // its host goes back to the lobby with everybody
    } else if let room, !room.online.observing, offered {
      ways.again = .init(id: "hand.rematch", off: !info.rematch) { shell.request { try await room.rematch() } }
    } else if room == nil, game.replay == nil, offered {
      ways.again = .init(id: "hand.again", off: shell.waiting) { shell.once { shell.playAgain() } }
    }
    if !destinations.isEmpty { ways.other = { other = true } }
    ways.games = launch?.games.map { games in { shell.once { shell.leave(); games() } } }
    return ModeEnd(
      look: info.race != nil ? .race : info.score != nil ? .baseball : .power,
      eyebrow: info.score.map {
        $0.innings == 6 ? gameText("Final · Baseball Kubb") : gameText("Final · Baseball Kubb · \($0.innings) innings")
      } ?? "",
      title: info.title, detail: info.detail,
      won: mine != nil && !info.early && shell.placed && need?.winner?.winner == mine,
      size: shell.size, ways: ways,
      beside: info.race.flatMap { race in
        guard RaceHeader.Sizes.low(shell.size) else { return nil }
        return AnyView(RaceFinal(race: race, me: info.lane, best: nil, placed: shell.placed, early: info.early, part: .table))
      }
    ) {
      if let score = info.score { BaseballFinal(score: score, names: info.names, winner: need?.winner?.winner) }
      if let power = game.power, power.totals != nil {
        PowerFinal(power: power, me: room == nil ? "A" : room?.side, names: info.names, said: info.spoken)
      }
      if let race = info.race {
        RaceFinal(race: race, me: info.lane, best: shell.best, placed: shell.placed, early: info.early, fresh: shell.freshBest,
                  part: RaceHeader.Sizes.low(shell.size) ? .words : .all, wide: shell.size.width >= 600)
        if info.early {
          Text(shell.waiting ? gameText("Finishing the race…") : gameText("The others finish the race."))
            .font(.setup(15, .semibold)).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("hand.finishing")
        }
        if room?.many == true, room?.online.isHost == false, let host = room?.online.hostName {
          Text(gameText("\(host) can start the next one"))
            .font(.setup(15, .semibold)).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("hand.hostAgain")
        }
      }
    } paid: {
      let strip = shell.guest.map { ModePaid(words: $0, guest: true) } ?? shell.payment
      if let strip, let paid { paid(strip, signIn) }
      else if let strip { Text(strip.said).font(.setup(15, .bold)) }
    }
  }
  #endif

  /// A room's display watches this pitch (`ModeLaunch.screen`).
  private var screened: Bool { launch?.screen == true }

  /// The match on a room's display: the mode's score over the pitch, and nothing to press
  /// but the way out.
  private func broadcast(_ game: HandGame) -> some View {
    let info = shell.info, board = game.board
    return ZStack {
      if let race = info.race ?? game.race, let room = shell.room {
        #if os(tvOS)
        RaceWall(race: race, note: info.note ?? info.away, away: room.awayLanes, link: room.online.link, clock: { game.raceMs })
        #else
        // no remote here: the way out stands over the clock, and each lane's name in the status bar's place
        RaceWall(race: race, note: info.note ?? info.away, away: room.awayLanes, link: room.online.link,
                 menu: info.ended ? 0 : shell.safe.top + 14 + 52, clock: { game.raceMs })
          .statusBarHidden()
        if !info.ended {
          MenuCircle { shell.pause() }.accessibilityIdentifier("hand.menu").padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        #endif
      } else if !info.ended, let room = shell.room {
        ModeBroadcast(
          strip: info.strip, power: game.power, names: info.names, still: !board.playing, throwing: board.need?.side,
          baseball: info.score.map {
            BaseballHeader(score: $0, status: info.title, note: info.detail, first: info.first, names: info.names, tab: info.tab)
          },
          race: info.race, note: info.note ?? info.away,
          play: game.clock.many, away: room.awayLanes,
          // the ballpark says its own, and a race never stops for a word
          flag: info.score == nil && info.race == nil && !board.inFlight ? board.result?.headline : nil,
          link: room.online.link, clock: { game.clock.ms })
        #if !os(tvOS)
        MenuCircle { shell.pause() }.accessibilityIdentifier("hand.menu").padding(14)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        #endif
      }
      if info.score != nil {
        BaseballOverlay(moments: game.moments, need: board.need, names: info.names, said: info.spoken, board: board, watched: true)
      }
      if info.ended {
        final(game, info)
        // between two games is when somebody new joins
        if let room = shell.room, game.race == nil { ModeBroadcast(left: false, link: room.online.link, clock: { game.clock.ms }) }
      }
      emoteLayer(game, info)
    }
  }

  private func final(_ game: HandGame, _ info: HandInfo) -> some View {
    HandCard {
      if let score = info.score {
        Text(score.innings == 6 ? gameText("Final · Baseball Kubb") : gameText("Final · Baseball Kubb · \(score.innings) innings"))
          .font(.setup(14, .bold))
      }
      Text(info.title).font(.setupDisplay(32)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("hand.endTitle")
      if let detail = info.detail { Text(detail).fixedSize(horizontal: false, vertical: true) }
      if let score = info.score {
        BaseballFinal(score: score, names: info.names, winner: game.board.need?.winner?.winner)
      }
      if let power = game.power, power.totals != nil {
        PowerFinal(power: power, me: shell.room == nil ? "A" : shell.room?.side, names: info.names, said: info.spoken)
      }
      if let race = game.race {
        RaceFinal(race: race, me: race.lane, part: race.many == nil ? .table : .all, wide: true, card: true)
      }
      if let payment = shell.payment { Text(payment.said).font(.setup(15, .bold)) }
      if let guest = shell.guest {
        Text(guest).font(.setup(15, .bold))
        Button(gameText("SIGN IN"), action: signIn)
          .buttonStyle(HandButton()).accessibilityIdentifier("hand.guestSignIn")
      }
      if let room = shell.room, room.side != nil, launch?.canStart != false {
        Button(gameText("Play again")) { shell.request { try await room.rematch() } }
          .disabled(!info.rematch).buttonStyle(HandButton(active: true, main: true)).accessibilityIdentifier("hand.rematch")
      }
      let again = shell.room == nil && game.replay == nil && launch?.canStart != false
      if again {
        Button(gameText("Play again")) { shell.once { shell.playAgain() } }
          .disabled(shell.waiting)
          .buttonStyle(HandButton(active: true, main: true)).accessibilityIdentifier("hand.again")
      }
      switchButton
      Button(screened ? TVLobbyBoardWords.leave : gameText("Home")) { shell.once { shell.leave(); launch?.exit(false, false) } }
        .disabled(shell.waiting)
        .buttonStyle(HandButton(active: shell.room == nil && !again, main: shell.room == nil && !again))
    }
  }

  @ViewBuilder private func emoteLayer(_ game: HandGame, _ info: HandInfo) -> some View {
    if let emotes, !info.lesson, launch != nil {
      let current = shell.room?.online.emotes ?? shell.soloEmotes
      Group {
        // (not over a card at the foot: the lag's choice, the card between halves, the end's buttons)
        if current.on, !info.choose, !info.ended, !(game.moments.half && info.score != nil), let foot = shell.foot {
          emotes.layer(current, info.swinging, controls != nil && (info.raising || info.punish)
            ? foot.raisedEmote(under: shell.header, safe: shell.safe) : foot.emote)
        }
        else { Color.clear.allowsHitTesting(false) }
      }
      .onAppear {
        if current === shell.soloEmotes {
          current.local = .near
          emotes.prepare(current)
        }
      }
      .onChange(of: emotes.enabled()) { _, enabled in current.turn(enabled) }
      .onDisappear {
        current.clear()
        if current === shell.soloEmotes { current.local = nil }
      }
    }
  }

  private func play(_ game: HandGame) -> some View {
    let info = shell.info
    return ZStack {
      #if !os(tvOS)
      if let race = info.race, !info.ended, !info.lesson {
        GeometryReader { area in
          let low = RaceHeader.Sizes.low(shell.size)
          RaceCount(race: race, low: low, clock: { game.clock.ms }).position(x: area.size.width / 2, y: area.size.height * (low ? 0.40 : 0.36))
        }.allowsHitTesting(false)
      }
      #endif
      if !info.ended, !info.lesson, !shell.calls.isEmpty {
        GeometryReader { area in
          ForEach(shell.calls) { call in
            let low = info.race != nil && RaceHeader.Sizes.low(shell.size)
            RaceCallWords(call: call, reduced: reduced, low: low)
              .position(x: area.size.width / 2, y: RaceCallWords.middle(mine: call.mine, low: low, page: shell.size, room: area.size.height))
          }
        }.allowsHitTesting(false)
      }
      #if !os(tvOS)
      // under the header and the pause button, which it would keep a finger from
      if let tray, let foot = shell.foot, info.mayAim, !info.swinging, !info.lesson, game.board.canAim {
        tray(game.board, foot.plates) { act in shell.run { try act() }; shell.refresh() }
          .ignoresSafeArea()
      }
      if let said, info.said != 0, !info.ended, !info.card {
        GeometryReader { all in
          let room = saidRoom(all.size, safe: all.safeAreaInsets)
          said(game.board, info.turnOwn, info.score != nil).environment(\.racePage, shell.size)
            .environment(\.pitchFoot, shell.foot?.wide.map {
              CGPoint(x: ($0.pitchX0 + $0.pitchX1) / 2 - room.minX,
                y: all.size.height - all.safeAreaInsets.bottom - 26 - room.minY)
            })
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { shell.saidBox = $0 }
            .frame(width: room.width, alignment: .top)
            .offset(x: room.minX, y: room.minY)
        }
        .ignoresSafeArea().allowsHitTesting(false)
      }
      if info.watcher, !info.ended, !info.card { WatcherControls(shell: shell, game: game) }
      if let watchers, let list = shell.room?.online.matchWatchers, !list.isEmpty, !info.ended, !info.card {
        WatchersPlace(shell: shell, info: info, foot: $watchersFoot) { watchers(list) }
      }
      #endif
      VStack(spacing: 4) {
        HStack(alignment: .top, spacing: 8) {
          #if !os(tvOS)
          let beside = info.race?.many == nil && RaceHeader.Sizes.low(shell.size)
          if info.race != nil, !info.lesson, shell.foot?.wide != nil, !beside {
            MenuCircle { shell.pause() }.accessibilityIdentifier("hand.menu").viewMark(shell.size.width >= 1100 && !info.asks && info.said == 0)
          }
          #endif
          HandHeader(info: info, short: shell.size.height < 640, room: shell.size.width - 96, clock: { game.clock.ms }, play: game.clock.many, awayLanes: shell.room?.awayLanes ?? [], strip: strip)
            .environment(\.racePage, shell.size)
            .accessibilityIdentifier("hand.status")
            .allowsHitTesting(false)
            // away under a card that says it all, as on the web
            // (Kubb's strip stays, under the shade)
            .opacity(info.drawn && info.ended && info.strip == nil ? 0 : 1)
            .accessibilityHidden(info.drawn && info.ended)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
              shell.header = $0
              foot = $0.maxY
              shell.place()
              game.board.underBoard = info.score == nil ? nil : Double($0.maxY)
            }
            #if !os(tvOS)
            .frame(width: info.plate == nil ? nil : shell.foot?.wide?.header.width)
            // beside the score's own plate, as Kubb's is
            .overlay(alignment: .topLeading) {
              if beside, info.race != nil, !info.lesson, shell.foot?.wide != nil {
                MenuCircle { shell.pause() }.accessibilityIdentifier("hand.menu").viewMark(shell.size.width >= 1100 && !info.asks && info.said == 0).offset(x: RaceHeader.Sizes.lowClock + 6)
              }
              if let plate = info.plate {
                GeometryReader { area in
                  MenuCircle { shell.pause() }.accessibilityIdentifier("hand.menu").viewMark(shell.size.width >= 1100 && !info.asks && info.said == 0)
                    .offset(x: min(plate, area.size.width - 54) + 6, y: info.strip == nil ? 0 : 8)
                }
              }
            }
            #endif
          Spacer(minLength: 0)
          #if os(tvOS)
          Button { shell.pause() } label: { Image(systemName: "chevron.backward.circle") }
            .buttonStyle(HandButton())
            .frame(width: 56)
            .accessibilityLabel(gameText("Menu"))
            .accessibilityIdentifier("hand.menu").viewMark(shell.size.width >= 1100 && !info.asks && info.said == 0)
            // A disabled button keeps the focus, and the board cannot take it from there:
            // Select would throw nothing. One that goes away gives it up, so this is another
            // button once a throw is ready, and once a card or other buttons ask something:
            // those lie out of the arrows' reach from here. The remote's own Menu still pauses.
            .disabled(info.asks)
            .id(info.canThrow || info.asks)
          #else
          if info.plate == nil, info.race == nil || info.lesson || shell.foot?.wide == nil {
            MenuCircle { shell.pause() }.accessibilityIdentifier("hand.menu").viewMark(shell.size.width >= 1100 && !info.asks && info.said == 0)
          }
          #endif
        }
        #if !os(tvOS)
        .padding(.leading, info.drawn ? shell.foot?.wide.map { max(0, $0.header.minX - 10 - shell.safe.left) } ?? 0 : 0)
        .padding(.top, info.drawn ? shell.foot?.wide.map { $0.stacked ? $0.minimap.height + 8 : 0 } ?? 0 : 0)
        #endif
        Spacer()
        #if os(tvOS)
        let stands = !info.swinging
        #else
        // the lesson can be left at any time, a swing under way too (the web's .hand-lesson)
        let stands = !info.swinging || info.lesson
        #endif
        if stands {
          HStack(spacing: 6) {
            if info.lesson && info.canThrow {
              #if os(tvOS)
              Label(shell.words.message("timedHand.skip"), systemImage: "playpause.fill")
                .padding(8).background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(.white)
              #else
              // clear of THROW, one over the other upright (the web's .hand-lesson)
              let beside = shell.size.width > shell.size.height
              (beside ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))) {
                Button(shell.words.message("timedHand.skip")) { shell.run { try game.finishLesson() } }
                  .accessibilityIdentifier("hand.skipLesson")
                if game.fumbles >= 2 && game.lesson == .repeatField {
                  Button(shell.words.message("timedHand.again")) { shell.run { try game.guideAgain() } }
                }
              }
              .buttonStyle(LessonPill())
              #endif
            } else if info.bot, controls == nil {
              Button(CpuSpeed.label(game.board.cpuSpeed)) {
                game.board.cpuSpeed = CpuSpeed.next(after: game.board.cpuSpeed)
                CpuSpeed.keep(game.board.cpuSpeed, in: game.defaults)
                shell.refresh()
              }
              Button(gameText("SKIP")) { shell.run { try game.board.skipComputer() } }
                .accessibilityIdentifier("hand.skipBot")
            } else if info.raising, controls == nil {
              Button(gameText("AUTO ALL")) { game.board.raiseRest() }
                #if !os(tvOS)
                .accessibilityActions {
                  ForEach(game.board.raiseEndNames().filter(\.ok), id: \.index) { end in
                    Button(gameText("Stand it on \(end.name)")) { shell.run { try game.board.raise(end: end.which) } }
                  }
                  ForEach(game.board.otherLyingNames(), id: \.id) { kubb in
                    Button(gameText("Pick \(kubb.name)")) { shell.run { try game.board.pickLying(id: kubb.id) } }
                  }
                }
                #endif
            } else if let place = info.place, controls == nil {
              PlaceCard(team: info.names[place.side] ?? "", left: place.left) { shell.run { try game.place() } }
            } else if info.punish, controls == nil {
              Button(gameText("PLACE")) { shell.run { try game.place() } }
            } else if info.canThrow {
              // a finger aims on the pitch, and THROW stands where these would
              #if os(tvOS)
              Button { stepAim(game, -1) } label: {
                Image(systemName: "chevron.left")
              }.accessibilityLabel(gameText("Aim left"))
              Button { stepAim(game, 1) } label: {
                Image(systemName: "chevron.right")
              }.accessibilityLabel(gameText("Aim right"))
              #endif
            }
            #if os(tvOS)
            Spacer(minLength: info.canThrow ? HandScale.button.width + 6 : 0)
            #else
            // clear of the emote button's corner
            Spacer(minLength: 66)
            #endif
          }
          .buttonStyle(HandButton())
          .frame(maxWidth: 520 * HandScale.of)
          .frame(maxWidth: .infinity, alignment: info.place == nil ? .leading : .center)
        }
      }
      .padding(10)
      #if os(tvOS)
      // While throwing, Select belongs to the board. Menu opens the pause
      // card, and Play/Pause skips either stage of the lesson.
      .disabled(info.canThrow)
      #endif
      #if !os(tvOS)
      if let controls, !info.ended, !info.card { footControls(game, info, controls) }
      #endif
      if let thrown = info.thrown {
        Color.clear.frame(width: 2, height: 2).accessibilityElement()
          .accessibilityLabel(String(thrown)).accessibilityIdentifier("hand.thrown").allowsHitTesting(false)
      }
      #if !os(tvOS)
      if info.canThrow, let hint = shell.foot?.hint {
        Color.clear.frame(width: hint.width, height: hint.height)
          .accessibilityElement()
          .accessibilityLabel(shell.words.button(info.step))
          .accessibilityHint(info.hint)
          .accessibilityIdentifier("hand.board")
          .accessibilityAddTraits(.isButton)
          .accessibilityAction {
            shell.run { try game.down(.enter, at: CACurrentMediaTime()); game.up(.enter) }
          }
          // the pitch takes a finger to aim, which VoiceOver has not got
          .accessibilityAction(named: gameText("Aim left")) { stepAim(game, -1) }
          .accessibilityAction(named: gameText("Aim right")) { stepAim(game, 1) }
          .allowsHitTesting(false)
          .offset(x: hint.minX, y: hint.minY)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .ignoresSafeArea()
      }
      #else
      if info.canThrow {
        let button = HandScale.button
        Color.clear.frame(width: button.width, height: button.height)
          .accessibilityElement()
          .accessibilityLabel(shell.words.button(info.step))
          .accessibilityHint(info.hint)
          .accessibilityIdentifier("hand.board")
          .accessibilityAddTraits(.isButton)
          .accessibilityAction {
            shell.run { try game.down(.enter, at: CACurrentMediaTime()); game.up(.enter) }
          }
          .allowsHitTesting(false)
          .padding(.trailing, button.edge)
          .padding(.bottom, button.foot)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
      }
      if let race = game.race, race.phase == "countdown" {
        Text(String(max(1, (-game.clock.ms + 999) / 1000))).font(.system(size: 82, weight: .black))
          .monospacedDigit().foregroundStyle(.white).shadow(radius: 6)
          .accessibilityIdentifier("hand.countdown")
      }
      #endif
      if info.choose {
        BaseballChoice { first in shell.run { try game.bat(first: first) } }
      } else if info.score != nil, !info.lesson {
        BaseballOverlay(moments: game.moments, need: game.board.need, names: info.names, said: info.spoken, board: game.board)
      }
      #if os(tvOS)
      if info.ended { final(game, info) }
      #else
      if info.ended { ending(game, info) }
      #endif
      emoteLayer(game, info)
      #if !os(tvOS)
      // over the rest while it is open: the tray's shade takes the pitch's touches, an aimed
      // move the screen's. Closed, the meters stand under ARC opened large, as on the web.
      // They are away while the hand moves, clear of its white mark (the web's look-swing).
      if let power = game.power, !info.lesson, !info.swinging {
        meters(game, power).zIndex(pick.open || pick.aiming ? 0 : -1)
          .allowsHitTesting(!info.over).accessibilityHidden(info.over)
      }
      #endif
    }
  }
}

private struct ModeHistory: View {
  let ledger: ModeLedger
  let close: () -> Void
  let replay: (String, Int) -> Void
  let join: (String) -> Void
  @State private var rows: [ModeEntry] = []
  @State private var next: String?
  @State private var allowance: String?
  @State private var waiting = true
  @State private var failed = false
  var body: some View {
    HandCard {
      Text(ledger.launch.title + " · " + GamesWords.title).font(.setupDisplay(32)).accessibilityAddTraits(.isHeader)
      if let allowance { Text(allowance) }
      Button(gameText("Back"), action: close).buttonStyle(HandButton())
      ForEach(rows) { item in
        VStack(alignment: .leading, spacing: 5) {
          Text(item.pitch ?? (item.game == "many" ? "Kubb 99" : ledger.launch.title)).font(.setup(17, .bold))
          Text(([item.result] + item.people).joined(separator: " · "))
          Text(item.at, style: .date).font(.setup(13))
          if let line = item.payment { Text(line).font(.setup(15, .bold)) }
          if let time = item.time { Text(RaceClock.shown(time)).monospacedDigit() }
          if let code = item.code {
            if item.over {
              if let n = item.n, n > 0 {
                Button(gameText("REPLAY")) { replay(code, n) }.buttonStyle(HandButton()).accessibilityIdentifier("history-replay")
              }
            } else {
              Button(gameText("Resume")) { join(code) }.buttonStyle(HandButton())
            }
          }
        }
        Divider()
      }
      if waiting { ProgressView() }
      else if failed { Button(gameText("Try again")) { Task { await load() } }.buttonStyle(HandButton()) }
      else if next != nil { Button(GamesWords.more) { Task { await load() } }.buttonStyle(HandButton()) }
      else if rows.isEmpty { Text(GamesWords.empty) }
    }.task { await load() }
  }
  private func load() async {
    waiting = true
    defer { waiting = false }
    do {
      let page = try await ledger.page(next)
      guard !Task.isCancelled else { return }
      let existing = Set(rows.map(\.id))
      rows.append(contentsOf: page.0.filter { !existing.contains($0.id) })
      next = page.1
      failed = false
      if allowance == nil { allowance = await ledger.allowance() }
    } catch { failed = true }
  }
}

private struct HandCard<Content: View>: View {
  @ViewBuilder let content: Content
  var body: some View {
    ZStack {
      Color.black.opacity(0.20).ignoresSafeArea()
      ScrollView {
        VStack(alignment: .leading, spacing: 13) { content }
          .environment(\.handCard, true)
          .font(.setup(16))
          .foregroundStyle(Color.setupInk)
          .environment(\.colorScheme, .light)
          .padding(18)
          .background(Color.setupPaper, in: RoundedRectangle(cornerRadius: 10))
          .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.setupInk, lineWidth: 3))
          .background(RoundedRectangle(cornerRadius: 10).fill(Color.setupInk).offset(x: 5, y: 5))
          .frame(maxWidth: 610 * HandScale.of)
          .padding(14)
          .frame(maxWidth: .infinity)
      }
      .defaultScrollAnchor(.center, for: .alignment)
    }
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
  }
}

/// The kubb Baseball asks for, put down by hand (the web's placePanel): how many are left, and
/// how it is moved.
private struct PlaceCard: View {
  let team: String, left: Int
  let place: () -> Void
  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .center, spacing: 16) { words.frame(minWidth: 380 * HandScale.of, alignment: .leading); button }
      VStack(alignment: .trailing, spacing: 10) { words.frame(maxWidth: .infinity, alignment: .leading); button }
    }
    .foregroundStyle(Color.setupInk)
    .environment(\.colorScheme, .light)
    .padding(14)
    .background(Color.setupPaper, in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.setupInk, lineWidth: 3))
    .background(RoundedRectangle(cornerRadius: 10).fill(Color.setupInk).offset(x: 5, y: 5))
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("hand.placing")
  }
  private var words: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(left > 1 ? gameText("\(team.uppercased())  \(left) KUBBS TO PLACE") : gameText("\(team.uppercased())  ONE KUBB TO PLACE"))
        .font(.setup(13 * HandScale.of).weight(.heavy)).foregroundStyle(Color.rulesMuted)
      Text(gameText("Drag or tap along your baseline. It can’t touch another kubb."))
        .font(.setup(16 * HandScale.of).weight(.bold))
    }
    .fixedSize(horizontal: false, vertical: true)
  }
  private var button: some View {
    Button(gameText("PLACE IT"), action: place).buttonStyle(HandButton(active: true, main: true)).fixedSize()
      .accessibilityIdentifier("hand.place")
  }
}

#if os(tvOS)
/// The system moves the TV's focus.
struct HandButton: ButtonStyle {
  var active = false, main = false
  func makeBody(configuration: Configuration) -> some View { HandLook(active: active).makeBody(configuration: configuration) }
}
#else
/// `main`: what Return, Space or a controller's A does before another button is chosen.
struct HandButton: PrimitiveButtonStyle {
  var active = false, main = false
  func makeBody(configuration: Configuration) -> some View {
    Button(configuration).buttonStyle(HandLook(active: active))
      .overlay(HandMarker(main: main, trigger: configuration.trigger).allowsHitTesting(false).accessibilityHidden(true))
  }
}

struct HandMarker: UIViewRepresentable {
  let main: Bool
  let trigger: () -> Void
  @Environment(\.isEnabled) private var enabled
  @Environment(\.handFocus) private var focus
  @Environment(\.handCard) private var card
  func makeUIView(context: Context) -> HandTarget {
    let view = HandTarget()
    view.isUserInteractionEnabled = false
    focus?.buttons.add(view)
    DispatchQueue.main.async { [weak focus] in focus?.settle() }
    return view
  }
  func updateUIView(_ view: HandTarget, context: Context) {
    view.trigger = enabled ? trigger : nil
    view.main = main
    view.card = card
  }
  static func dismantleUIView(_ view: HandTarget, coordinator: ()) { view.trigger = nil }
}

final class HandTarget: UIView {
  var trigger: (() -> Void)?
  var main = false, card = false
  private let ring = ButtonRing()
  var chosen = false { didSet { if chosen != oldValue { ring.show(chosen, in: self) } } }
  override func layoutSubviews() {
    super.layoutSubviews()
    ring.place(in: self)
  }
  var rect: CGRect { convert(bounds, to: nil) }
}
#endif

#if !os(tvOS)
/// The app's own buttons over a mode's game, reached by the arrow keys and a controller as
/// the game's are.
private struct HandReach: ViewModifier {
  let trigger: () -> Void
  @Environment(\.handFocus) private var focus
  @Environment(\.handMain) private var main
  func body(content: Content) -> some View {
    content.overlay {
      if focus != nil { HandMarker(main: main, trigger: trigger).allowsHitTesting(false).accessibilityHidden(true) }
    }
  }
}
extension View {
  public func handReach(_ trigger: @escaping () -> Void) -> some View { modifier(HandReach(trigger: trigger)) }
  /// A card: the buttons behind it wait.
  public func handCard() -> some View { environment(\.handCard, true) }
  /// What Return, Space or a controller's A does before another button is chosen.
  public func handMain() -> some View { environment(\.handMain, true) }
}
extension EnvironmentValues { @Entry var handMain = false }
#endif

/// The buttons on screen, for a keyboard or a controller. A card's come first: while one
/// is up, the ones behind it cannot be reached.
@MainActor final class HandFocus {
  #if !os(tvOS)
  let buttons = NSHashTable<HandTarget>.weakObjects()
  private weak var chosen: HandTarget?
  private var ready: [HandTarget] { buttons.allObjects.filter { $0.window != nil && $0.trigger != nil } }
  var card: Bool { buttons.allObjects.contains { $0.window != nil && $0.card } }
  private var targets: [HandTarget] { card ? ready.filter(\.card) : ready }

  func move(dx: Int, dy: Int) {
    let targets = targets
    let current = chosen.flatMap { targets.contains($0) ? $0 : nil }
    // the first press on a card shows its own first button, as the web's does
    if current == nil, card, InputMarks.shared.kind != nil { return settle() }
    guard let i = FocusStep.next(from: current?.rect, in: targets.map(\.rect), dx: dx, dy: dy) else { return }
    choose(targets[i])
  }

  /// A card is up while a keyboard or a controller is in use: its own first button has the
  /// focus (the web's `takeFocus`).
  func settle() {
    guard InputMarks.shared.kind != nil, card, !holds else { return }
    let targets = targets
    if let first = targets.first(where: \.main) ?? targets.min(by: { FocusStep.before($0.rect, $1.rect) }) { choose(first) }
  }
  /// Tab: the next one down the screen, round the end.
  func step(_ by: Int) {
    let all = targets.sorted { FocusStep.before($0.rect, $1.rect) }
    guard !all.isEmpty else { return }
    let at = chosen.flatMap { all.firstIndex(of: $0) }
    choose(all[at.map { ($0 + by + all.count) % all.count } ?? (all.firstIndex(where: \.main) ?? (by > 0 ? 0 : all.count - 1))])
  }
  /// One chosen with Tab: Space and Return are that one's.
  var holds: Bool { chosen.map { targets.contains($0) } ?? false }

  func press() {
    let targets = targets
    if let chosen, targets.contains(chosen) { chosen.trigger?() }
    else if let main = targets.first(where: \.main) { main.trigger?() }
    else { move(dx: 0, dy: 1) }
  }

  func clear() {
    chosen?.chosen = false
    chosen = nil
  }

  private func choose(_ target: HandTarget) {
    clear()
    chosen = target
    target.chosen = true
    var parent = target.superview
    while let view = parent {
      if let scroll = view as? UIScrollView {
        scroll.scrollRectToVisible(target.convert(target.bounds, to: scroll), animated: !UIAccessibility.isReduceMotionEnabled)
      }
      parent = view.superview
    }
  }
  #endif
}

struct HandFocusKey: EnvironmentKey { static let defaultValue: HandFocus? = nil }
struct HandCardKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
  var handFocus: HandFocus? {
    get { self[HandFocusKey.self] }
    set { self[HandFocusKey.self] = newValue }
  }
  var handCard: Bool {
    get { self[HandCardKey.self] }
    set { self[HandCardKey.self] = newValue }
  }
}

/// The × of a hand button. Londrina's own is an x in a box, which reads as a missing
/// character, so this one is Inter's, at the size `HandLook` gives the rest.
@MainActor private enum TimesSign {
  static var text: Text {
    Text(verbatim: "×").font(.custom("Inter", size: 21 * HandScale.of, relativeTo: .headline).weight(.black))
  }
}

private struct HandLook: ButtonStyle {
  var active = false
  func makeBody(configuration: Configuration) -> some View {
    HandFace(label: configuration.label, pressed: configuration.isPressed, active: active)
  }
}

/// A view of its own, inside the button: Apple TV tells it which button has the focus, and
/// would not tell a style that another style calls. Elsewhere HandMarker draws the mark.
private struct HandFace: View {
  let label: ButtonStyleConfiguration.Label
  let pressed, active: Bool
  @Environment(\.isEnabled) private var enabled
  @Environment(\.handCard) private var card
  #if os(tvOS)
  @Environment(\.isFocused) private var focused
  #else
  private let focused = false
  #endif
  var body: some View {
    label
      .font(.custom("LondrinaSolid-Black", size: 20 * HandScale.of, relativeTo: .headline)).kerning(0.4)
      .textCase(.uppercase)
      .multilineTextAlignment(.center)
      .minimumScaleFactor(0.78)
      .foregroundStyle(Color.setupInk)
      .padding(.horizontal, 6)
      .frame(maxWidth: .infinity, minHeight: 48 * HandScale.of)
      .background(active ? Color.setupGo : Color.setupPaper, in: RoundedRectangle(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.setupInk, lineWidth: 3))
      .background(RoundedRectangle(cornerRadius: 6).fill(Color.setupInk).offset(x: pressed ? 0 : 3, y: pressed ? 0 : 3))
      .offset(x: pressed ? 3 : 0, y: pressed ? 3 : 0)
      // the web's .btn:disabled. The pitch's own buttons, off for a throw at a time, keep
      // their look
      .compositingGroup() // in one piece, or its shadow shows through
      .opacity(card && !enabled ? 0.55 : 1)
      // round the button, not over it: a row with two lines of words fills it to the edge
      .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.black, lineWidth: focused ? 5 : 0).padding(-4))
      .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white, lineWidth: focused ? 3 : 0).padding(-7))
      // after the outline, so that it grows with the button
      .scaleEffect(focused ? 1.02 : 1)
      .contentShape(Rectangle())
  }
}

#if !os(tvOS)
/// Where the faces of who watches stand in a mode, as on the web: under the header at its
/// left, below a watcher's view button. A game in lanes has its tiles there, so they go
/// under the map, and upright under the callouts' line below it too (its watchersUnder).
private struct WatchersPlace<Row: View>: View {
  let shell: HandShell, info: HandInfo
  @Binding var foot: CGFloat
  @ViewBuilder let row: Row
  @State private var width: CGFloat = 0
  private var at: CGPoint {
    if info.race?.many != nil, let map = shell.foot?.minimap {
      let line: CGFloat = shell.size.width < 600 && shell.size.height > shell.size.width ? 28 : 0
      return CGPoint(x: min(map.minX, shell.size.width - shell.safe.right - 12 - width), y: map.maxY + line + 8)
    }
    let view = info.watcher && (info.wide || !shell.watchWide)
    return CGPoint(x: shell.header.minX, y: shell.header.maxY + (view ? 66 : 8))
  }
  var body: some View {
    row.fixedSize()
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { width = $0.width; foot = $0.maxY }
      .onDisappear { foot = 0 }
      .offset(x: at.x, y: at.y)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .ignoresSafeArea()
  }
}

/// For somebody watching a mode, what a Kubb pitch gives them (the web's watch-view.js):
/// THROWER'S VIEW or WIDE VIEW under the score, or at the foot of a game in lanes, whose
/// tiles have that place; how to look round, until they do; and RESET VIEW once they have.
private struct WatcherControls: View {
  let shell: HandShell, game: HandGame
  @State private var told = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  private var hint: String {
    #if targetEnvironment(macCatalyst)
    gameText("Drag to look around. Scroll to zoom.")
    #else
    gameText("Drag to look around. Pinch to zoom.")
    #endif
  }
  var body: some View {
    let info = shell.info, lanes = info.race?.many != nil
    ZStack {
      if !lanes {
        turn(info).padding(.top, shell.header.maxY + 10)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      VStack(alignment: .leading, spacing: 8) {
        if lanes, let line = info.away {
          Text(line).font(.setup(14, .bold)).foregroundStyle(Color.setupInk).multilineTextAlignment(.leading)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.setupPaper, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.setupInk, lineWidth: 2))
            .allowsHitTesting(false)
        }
        if info.looked {
          Button(gameText("RESET VIEW")) { game.board.resetView(reduced: reduced); shell.refresh() }
            .buttonStyle(HandButton()).fixedSize()
            .accessibilityHint(gameText("Back to the view of the whole pitch"))
        } else if info.wide, !told, !game.board.freeCamera.touched {
          Text(hint).font(.setup(14, .bold)).foregroundStyle(Color.setupInk)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.setupPaper, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.setupInk, lineWidth: 2))
            .allowsHitTesting(false)
        }
        if lanes { turn(info) }
      }
      .padding(.bottom, shell.safe.bottom + 12)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
    .padding(.leading, shell.safe.left + 12).padding(.trailing, shell.safe.right + 12)
    .ignoresSafeArea()
    .task {
      do { try await Task.sleep(for: .seconds(FreeCam.hintTime)) } catch { return }
      told = true
    }
  }
  /// None where the screen has no room for the wide view.
  @ViewBuilder private func turn(_ info: HandInfo) -> some View {
    if info.wide || !shell.watchWide {
      Button(info.wide ? gameText("THROWER'S VIEW") : gameText("WIDE VIEW")) {
        shell.watchWide.toggle()
        shell.refresh()
      }
      .buttonStyle(HandButton()).fixedSize().accessibilityIdentifier("hand.view")
    }
  }
}
#endif

/// What stands at the top of the pitch: a mode's own score, else the words.
#if !os(tvOS)
/// The lesson's Skip (the web's .hand-lesson button).
private struct LessonPill: PrimitiveButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    Button(configuration).buttonStyle(Look()).handReach(configuration.trigger)
  }
  private struct Look: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .font(.custom("Inter", size: 15, relativeTo: .subheadline).weight(.bold))
        .foregroundStyle(Color.setupInk).lineLimit(1).fixedSize()
        .padding(.horizontal, 14).frame(minHeight: 44)
        .background(Color.setupPaper, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.setupInk, lineWidth: 2))
        .opacity(configuration.isPressed ? 0.7 : 1)
        .contentShape(Capsule())
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
  }
}

/// The round MENU of a game (the web's): three bars on paper.
public struct MenuCircle: View {
  let press: () -> Void
  public init(_ press: @escaping () -> Void) { self.press = press }
  public var body: some View {
    Button(action: press) {
      VStack(spacing: 3) {
        ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: 2).fill(Color.setupInk).frame(width: 18, height: 3) }
      }
      .frame(width: 48, height: 48)
      .background(Circle().fill(Color.setupPaper))
      .overlay(Circle().strokeBorder(Color.setupInk, lineWidth: 3))
      .background(Circle().fill(Color.setupInk).offset(x: 3, y: 3))
      .frame(width: 48, height: 48)
      .contentShape(Circle())
      .menuMark()
    }
    .buttonStyle(.plain)
    .handReach(press)
    .accessibilityLabel(HeaderWords.menuLabel)
  }
}
#endif

private struct HandHeader: View {
  let info: HandInfo
  let short: Bool
  let room: CGFloat
  let clock: @MainActor () -> Int
  var play: ManyPlay?
  var awayLanes: Set<String> = []
  var strip: ModeGameView.Strip?
  var body: some View {
    #if !os(tvOS)
    if let board = info.strip, let strip {
      VStack(alignment: .leading, spacing: 6) {
        strip(board)
        if let note = info.note {
          Text(note).font(.custom("LondrinaSolid-Black", size: 15, relativeTo: .subheadline)).foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 14))
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
      }
    } else
    if let score = info.score, !info.lesson {
      BaseballHeader(score: score, status: info.title, note: info.detail, first: info.first, names: info.names, short: short, tab: info.tab)
    } else if let race = info.race, !info.lesson {
      RaceHeader(race: race, me: info.lane, note: info.linesLow ? nil : info.away, short: short, room: room, play: play, away: awayLanes, clock: clock)
    } else { plain }
    #else
    plain
    #endif
  }
  private var plain: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(info.title).font(.setup(17, .bold))
      if let detail = info.detail { Text(detail).font(.setup(15)) }
    }
    // It lies over the pitch: any larger and it covers the kubbs to aim at.
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .foregroundStyle(.white)
    .padding(10)
    .background(.black.opacity(0.74), in: RoundedRectangle(cornerRadius: 8))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(HandSpeech.plain(info.title) + (info.detail.map { " " + HandSpeech.plain($0) } ?? ""))
    .accessibilityAddTraits(.isStaticText)
  }
}

private struct HandInfo: Equatable {
  var title = "", detail: String?
  /// Baseball's score, and its sides' names.
  var score: BaseballScore?
  /// "Hit the red kubb first", and the kubb this player is to put down.
  var first: String?
  var place: ModePlace?
  var names: [String: String] = [:]
  /// The same in a sentence: "Your side wins", where the header has "Us" (the web's sideLook).
  var spoken: [String: String] = [:]
  var faces: [String: PitchFace] = [:]
  /// Power's score in Kubb's own strip, and a line under it: the move bought, who is away.
  var strip: ModeStrip?
  var note: String?
  /// WATCH or SLOW MOTION, beside the pill.
  var tab: TurnTab?
  /// How wide the score's own plate is, the menu standing beside it; nil: the menu at the end.
  var plate: CGFloat? { strip != nil ? 312 : score != nil && !lesson ? BaseballHeader.width : nil }
  /// The board's revision while this player aims: ARC and TILT say their value again.
  var plan = 0
  /// The board's revision while a verdict or a turn's card is up, and whose turn it is.
  var said = 0, turnOwn = false
  /// A race as the screen may tell it, this device's lane, and who is away.
  var race: RaceScore?
  var lane: String?
  var away: String?
  /// Somebody with no place in the game: they see the whole pitch, from wherever they like.
  var watcher = false, wide = false, looked = false
  /// Kubb 99's line stands at the foot for them: under the tiles it would cover the far kubbs.
  var linesLow: Bool { watcher && race?.many != nil }
  /// A mode's own header stands over the pitch.
  var drawn: Bool {
    #if os(tvOS)
    false
    #else
    strip != nil || !lesson && (score != nil || race != nil)
    #endif
  }
  /// You are out of a Kubb 99 the computers play on in: its end shows at once, as on the
  /// web, and the rest is run out behind it.
  var early = false
  var ended: Bool { over || early }
  /// Something other than a throw is to be pressed: a card, or the buttons at the foot.
  var asks: Bool { !canThrow && (choose || ended || raising || punish || bot || card) }
  var step: HandThrow.Step = .throw
  var prompt: PitchController.Recovery?
  var hint = ""
  var live = false, canThrow = false, mayAim = false, swinging = false, lesson = false
  var bot = false, skip = false, raising = false, punish = false, choose = false, over = false
  /// The board as the raising panel shows it: its count and its words change a kubb at a time.
  var settling: Int?
  /// Baseball's card between halves is up, or one of its words.
  var card = false, held = false
  var speed = 1, misses = 0, rematch = false, canMove = false
  /// Under a UI test: the batons thrown from here (HandGame.thrown).
  var thrown: Int?
  var resign = false
  /// A shared pitch between games.
  var lobby: ModeLobbyState?
}

@MainActor @Observable private final class HandShell {
  /// The shared pitch being opened, and its card until it is.
  struct Door {
    let role: BaseballPitch.Role
    let link: PitchLink?
    var notice: ModeNotice
  }
  var door: Door?
  let launch: ModeLaunch?
  let solo: HandGame?
  let local: BaseballPlayer?
  let lag: TimeInterval
  let soloEmotes = PitchEmotes()
  /// Where the header stands on the screen; the board draws its map under it.
  /// Where the captions under the header stand (`said`): the hint goes under them.
  @ObservationIgnored var saidBox = CGRect.zero
  @ObservationIgnored var header = CGRect.zero
  /// The app draws the verdict and the turn's card over the board (ModeGameView.Said).
  @ObservationIgnored var says = false
  /// Baseball's opening throw picks who chooses when to bat, not who throws first.
  var lagPlayed: Bool { info.score?.phase == "play" && game?.board.result?.togo == true }
  var departure: ModeDeparture?
  private(set) var waiting = false
  private var afterwards: (() -> Void)?
  private var recorded: String?
  private var finished = false
  private var verdict = RaceVerdict.stands { didSet { if verdict != oldValue { keepBest() } } }
  /// This device's best King Race, said on the end card once the race is known to stand.
  private(set) var best: String?
  /// The end card may say who came first and second.
  var placed: Bool { verdict == .stands }
  private func keepBest() {
    guard finished, verdict == .stands, info.over, let game, game.replay == nil, let race = info.race, race.many == nil,
      let lane = info.lane, best == nil else { return }
    let before = game.defaults.integer(forKey: RaceBest.key)
    best = RaceBest.keep(race.lanes[lane]?.time, in: game.defaults)
    freshBest = game.defaults.integer(forKey: RaceBest.key) != before
  }
  /// Whether a kubb to stand up or place by hand has its card here: for who does it, the others
  /// are told whose it is. A TV has no card.
  private func hasCard(_ board: PitchSession, _ need: MatchNeed) -> Bool {
    #if os(tvOS)
    false
    #else
    board.engineRaising == nil && HeaderWords.handRaise(need) != nil && board.acceptsInput
      && (need.kind != "raise" || board.raiseIsOurs)
    #endif
  }
  /// Kubb's strip for a mode's match: yours at the left, else Team A, and in the pill whose
  /// throw it is and where the turn stands (the words Kubb's own header says).
  private func strip(_ game: HandGame, names: [String: String]) -> ModeStrip? {
    guard let need = game.board.need else { return nil }
    let board = game.board
    let people = (room?.online.endSides() ?? (game.replay?.kept == nil ? nil : EndSides.watched(teams: names)))?.people
    func side(_ x: String) -> ModeStrip.Side {
      let mine = launch?.player?.card.map { PitchFace.card(king: $0.king) } ?? .guest
      let face = people?[x]?.first?.face ?? (x == "A" ? mine : .bot(level: game.current?.computer ?? "beginner"))
      return .init(name: names[x] ?? "", face: face, team: x, pips: need.standing?[x])
    }
    let me = room == nil ? "A" : room?.side ?? "A"
    let us = side(me), them = side(me == "A" ? "B" : "A")
    var strip = ModeStrip(us: us, them: them)
    strip.counts = need.standing.map {
      HeaderWords.counts(a: $0["A"] ?? 0, b: $0["B"] ?? 0, teamA: names["A"], teamB: names["B"])
    }
    // a kubb stood up or placed by hand has its card, which names the side and the count:
    // no pill says it again (the web's hud.ts)
    let carded = hasCard(board, need)
    let at: String? = switch need.kind {
    case "over", "togo": nil
    default: carded ? nil : need.side
    }
    let who = at.map { $0 == me ? us : them }
    strip.pillName = who?.name ?? ""
    strip.pillFace = room == nil ? nil : who?.face
    let line = if need.kind == "over" || carded { "" }
      else if need.kind == "togo" { (board.togoToThrow ? TogoWords.yours : TogoWords.header) + HeaderWords.level(need.togoLevel) }
      else if let r = board.engineRaising { HeaderWords.engineRaise(turn: need.turn ?? 1, k: r.k, of: r.of, placed: r.placed) }
      else if let raise = HeaderWords.handRaise(need) { raise.line }
      else {
        HeaderWords.line(turn: need.turn ?? 1, n: need.setup?.n, of: need.setup?.of, projectile: need.setup?.projectile, rethrow: need.setup?.rethrow, at: need.kind == "throw" ? board.railAt : nil,
                         thrower: need.kind == "throw" ? need.setup?.thrower : nil)
      }
    strip.pillLine = line.uppercased()
    return strip
  }
  /// King Race's words over the pitch now.
  private(set) var calls: [RaceCalls.Call] = []
  @ObservationIgnored private var hears = RaceCalls()
  private func call(_ race: RaceScore, lane: String?, on game: HandGame) {
    let still = game.board.reduceMotion // nothing moves, so the words stay longer
    for call in hears.hear(race, me: lane, at: game.clock.ms) {
      // (one line of theirs at a time, of more than two)
      if race.crowd, !call.mine { calls.removeAll { !$0.mine } }
      calls.append(call)
      HandSpeech.post(.init(text: call.words.joined(separator: " "), now: false))
      if call.mine, call.kind == .open { game.board.onFeedback?(PitchFeedback(haptic: .kingOpen)) }
      Task { [weak self] in
        try? await Task.sleep(for: .milliseconds(call.ms + (still ? 400 : 0)))
        self?.calls.removeAll { $0.id == call.id }
      }
    }
  }
  /// The race as it may be told: what your own baton did waits for its wood to do it.
  @ObservationIgnored private var told: RaceScore?
  private func telling(_ race: RaceScore?, lane: String?, at ms: Int) -> RaceScore? {
    if let race, let lane, let old = told, old.game == race.game, race.phase != "over",
      let mine = race.lanes[lane], let was = old.lanes[lane], mine.out == nil, mine.batons > was.batons, mine.known > ms {
      return old
    }
    told = race
    return race
  }
  private var holding: Task<Void, Never>?
  var room: BaseballPitch?
  let ledger: ModeLedger?
  private var replaying: HandGame?
  var game: HandGame? { replaying ?? room?.hand ?? solo }
  var payment: ModePaid?
  /// `best` is a new one.
  private(set) var freshBest = false
  /// A guest's end card: what signing in keeps (ModeLedger.guest).
  var guest: String?
  private var receipt: UUID?
  private var activeReceipt: Task<Void, Never>?

  func replay(_ mode: HandGame.Mode) throws {
    guard let solo, !solo.active, let match = solo.save(mode).finishedMatch() else { return }
    let player: SoloReplay
    do { player = try SoloReplay(match: match, appVersion: version, catalog: .bundled) }
    catch is OldMatch { refusal = .old; return }
    replaying = try HandGame(appVersion: version, defaults: solo.defaults, directory: solo.directory, replay: player)
  }

  /// A game played with other people, from what the api keeps of it.
  func replay(code: String, n: Int) {
    guard let solo, !solo.active, let launch else { return }
    guard let api = launch.client else { refusal = .unanswered(n); return }
    let owner = launch.player?.id
    request { [weak self] in
      guard let self else { return }
      do {
        let player = try await OnlineReplay.open(pitch: code, n: n, mode: launch.variant, api: api, appVersion: version)
        guard !Task.isCancelled, launch.player?.id == owner else { return }
        replaying = try HandGame(appVersion: version, defaults: solo.defaults, directory: solo.directory, replay: player)
      } catch let refused as ReplayRefusal { refusal = refused }
    }
  }
  /// Why a game does not play again.
  var refusal: ReplayRefusal?

  private let version: String
  var issue: String?
  var elsewhere = false
  @ObservationIgnored private var work: Task<Void, Never>?
  @ObservationIgnored var retry: (@MainActor () async throws -> Void)?
  var busy = false
  var suspended = false
  let language: LanguageSettings
  var words: HandWords
  var info = HandInfo()
  var failed = false
  var paused = false
  /// A room's display shows the whole pitch from the side. A race opens so, with both lanes in
  /// it, as the web's does for a watcher; a turn opens behind the thrower, as Kubb's.
  @ObservationIgnored lazy var wide = launch?.variant == "speed"
  /// The view somebody watching has, Kubb's own setting (the web's "watchView" pref).
  var watchWide: Bool {
    get { UserDefaults.standard.string(forKey: "watchView") != "thrower" }
    set { UserDefaults.standard.set(newValue ? "wide" : "thrower", forKey: "watchView") }
  }
  /// The words the remote's own overlay says, in a line or two; everywhere else the mode's
  /// own header says them.
  private var brief: Bool {
    #if os(tvOS)
    launch?.screen != true
    #else
    false
    #endif
  }
  var live: Bool { info.live }
  @ObservationIgnored var size = CGSize.zero
  @ObservationIgnored var safe = ScreenInsets()
  /// Where ARC, TILT, THROW and the emote button stand on this screen.
  private(set) var foot: ModeFoot?
  func place() {
    guard size.width > 0 else { return }
    let next = ModeFoot(size: size, safe: safe, header: header.height > 0 ? header.maxY : nil,
                        strip: header.height > 0 ? header.height : nil,
                        // Kubb 99's block is short of the map, which is right under the menu
                        corner: header.height > 0 && info.race?.many != nil && !info.lesson ? header.minY + 48 : nil)
    if foot != next { foot = next }
  }
  @ObservationIgnored let focus = HandFocus()
  /// Counts the times a key or a controller asked to go back.
  var backs = 0
  /// And for Power's moves.
  var moves = 0
  @ObservationIgnored private var speech = HandSpeech()

  init(lag: TimeInterval, launch: ModeLaunch? = nil) {
    self.launch = launch
    ledger = launch.map { ModeLedger($0) }
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    self.version = version
    let api = AccountAPI(base: URL(string: "http://127.0.0.1")!, appVersion: version, session: MemoryAccountSession())
    #if DEBUG
    let test = launch != nil ? nil : ProcessInfo.processInfo.environment["TW4_TEST_GAME"].flatMap(UUID.init(uuidString:))?.uuidString
    #else
    let test: String? = nil
    #endif
    let defaults = test.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    language = launch?.language ?? LanguageSettings(api: api, defaults: defaults)
    words = language.words
    #if os(tvOS)
    let root = URL.cachesDirectory
    #else
    let root = URL.applicationSupportDirectory
    #endif
    self.lag = lag
    if let launch {
      local = launch.sharesPitches ? BaseballPlayer(
        socket: launch.socket, account: launch.player, name: launch.playerName, api: launch.client, version: version,
        variant: launch.variant, defaults: defaults) : nil
    } else {
      #if DEBUG
      local = BaseballPlayer(environment: ProcessInfo.processInfo.environment, version: version, defaults: defaults)
      #else
      local = nil
      #endif
    }
    solo = try? HandGame(appVersion: version, defaults: defaults,
      directory: launch == nil ? root.appending(path: test ?? "development-solo") : ModeLaunch.directory(player: launch?.player), lag: lag)
    if launch != nil { solo?.board.handCounts = .shared }
  }

  func request(_ operation: @escaping @MainActor () async throws -> Void) {
    guard !busy else { return }
    busy = true
    work = Task {
      defer { busy = false; work = nil; refresh() }
      do { try await operation() }
      catch {
        guard !Task.isCancelled else { return }
        if let refusal = (error as? PitchError).flatMap(RefusalWords.join) {
          issue = refusal
          failed = true
          return
        }
        switch (error as? PitchError)?.code {
        case "active-elsewhere":
          retry = operation
          elsewhere = true
          return
        case "slow-down": issue = gameText("You have made a lot of games just now. Try again in a while.")
        case "no-pitch": issue = JoinWords.wrong
        case "variant": issue = gameText("This one isn't open yet")
        case "version": issue = gameText("This game needs a newer version of Throwing Wood.")
        case "start-refused": issue = room?.refusal ?? gameText("Couldn't start the match.")
        case "join", "options": issue = gameText("Couldn't open this pitch")
        default: issue = AccountWords.of(error)
        }
        failed = true
      }
    }
  }

  func foreground() {
    suspended = false
    room?.foreground()
  }

  /// Gives up what is being opened, and nothing else.
  func cancel() {
    work?.cancel()
    departure = nil
    retry = nil
  }

  func leave() {
    (waiting, afterwards) = (false, nil)
    work?.cancel()
    departure = nil
    retry = nil
    door = nil
    activeReceipt?.cancel()
    payment = nil
    receipt = nil
    if let replaying {
      try? replaying.close()
      self.replaying = nil
      refresh()
      if launch?.replayed != nil || launch?.again != nil { launch?.exit(false, false) } // back to Games
    } else if let room {
      room.close()
      self.room = nil
      suspended = false
      refresh()
    } else { run { try game?.close() } }
  }

  /// A way out of the end card. Asked for while the rest of a race runs on, it is taken when
  /// the race is over, so the finished game is kept before the next begins.
  func once(_ go: @escaping () -> Void) {
    guard info.early else { return go() }
    afterwards = go
    waiting = true
  }

  /// The same game against the computer once more, from its end card.
  func playAgain() {
    guard room == nil, let game, game.replay == nil, let setup = game.current?.again else { return }
    leave()
    run { try game.begin(setup) }
  }

  func pause() {
    if let replay = game?.replay { replay.setPlaying(false); return }
    paused = true
    run { try game?.pause() }
  }

  func resume() { paused = false; refresh() }

  func run(_ operation: () throws -> Void) {
    do { try operation() }
    catch {
      issue = nil
      try? game?.interrupt()
      failed = true
      paused = game?.active == true
    }
    refresh()
  }

  func refresh() {
    guard let game else { return }
    let board = game.board
    if !game.active { paused = false }
    var state = HandInfo()
    state.live = game.active
    if board.canAim { state.plan = board.revision }
    // a race has no turns, and the ballpark says its own
    if board.result != nil || board.kingWarning || board.advantageLine != nil
      || board.cueShows && game.race == nil && game.score == nil && game.lesson == nil {
      state.said = board.revision
      state.turnOwn = room == nil ? board.need?.cpu != true : board.acceptsInput
    }
    room?.checkWaiting()
    launch?.room.code = room?.online.link.code
    launch?.room.online = room?.online
    state.prompt = room?.recovery
    state.resign = room?.mayResign ?? true
    state.canMove = room?.online.mayMove == true
    state.lobby = room.flatMap { ModeLobbyState($0) }
    state.swinging = game.swinging
    state.canThrow = game.canThrow
    state.mayAim = game.mayAim
    if HandGame.tested { state.thrown = game.thrown }
    state.step = game.hand?.step ?? .throw
    state.hint = game.cue(at: CACurrentMediaTime(), words: words) ?? words.message("timedHand.aim")
    state.lesson = game.lesson != nil
    // the last word is said before the end card
    state.held = board.saying
    state.card = game.moments.card
    state.over = !board.playing && !state.held && board.need?.kind == "over"
    #if !os(tvOS)
    state.early = !state.over && room == nil && game.replay == nil && game.race?.many != nil
      && game.race?.computersOnly == true && (info.early || !board.playing)
    #endif
    // The final action can appear before its acknowledgement. PitchController
    // does not publish its pending queue to SwiftUI, so sample readiness here.
    state.rematch = state.over && room?.ready == true && room?.online.controller.lanes?.ended != false
    if launch != nil, let room, let n = room.online.controller.matchNumber, let side = room.side {
      let key = room.online.link.code + String(n)
      if recorded != key {
        recorded = key
        finished = false
        OnlineGames.started(code: room.online.link.code, n: n, side: side,
                            names: room.many || game.race?.crowd == true ? game.race?.lanes.filter { !$0.value.cpu }.mapValues(\.name) ?? [:]
                              : ["A": room.online.sideName("A"), "B": room.online.sideName("B")],
                            variant: launch?.variant, guest: room.guest)
      }
      if state.rematch && !finished {
        OnlineGames.ended(code: room.online.link.code, n: n, winner: board.need?.winner?.winner)
      }
    }
    if !state.live || !state.over {
      finished = false
      if payment != nil { payment = nil }
      receipt = nil
      if guest != nil { guest = nil }
      verdict = .stands
      holding?.cancel()
    }
    if game.replay == nil, (room == nil ? state.over : state.rematch && room?.side != nil), let launch, !finished {
      finished = true
      launch.access.finished()
      HandMilestones.shared.finished()
      guest = ledger?.guest(game)
      if let ledger, ledger.signed, room?.guest != true, game.current?.mode.variant != nil {
        let pending = room == nil ? ledger.reserve(game) : nil
        let key = UUID(), code = room?.online.link.code, number = room?.online.controller.matchNumber
        receipt = key
        // said at once to somebody who played, on a pitch too (the web's paidLine)
        let counted = room?.online.carded != false
        payment = counted ? ModePaid(words: gameText("Counting your chips…")) : nil
        if room != nil, let race = game.race, RaceVerdict.mayBeClose(race) {
          verdict = .held
          holding = Task { [weak self] in
            try? await Task.sleep(for: RaceVerdict.hold)
            guard !Task.isCancelled, let self, self.verdict == .held else { return }
            self.verdict = .stands
            self.refresh()
          }
        }
        activeReceipt = Task { [weak self] in
          let line = await ledger.receipt(solo: pending, code: code, n: number, showing: { [weak self] in
            self?.receipt == key
          }, found: { [weak self] row in
            self?.verdict = row.tooClose ? .close(paid: (row.chips ?? 0) > 0) : .stands
            self?.refresh()
          })
          guard ledger.signed, self?.receipt == key else { return }
          // nothing to say of a game that went on no account
          if counted || line?.chips != nil { self?.payment = line }
        }
      }
    }
    // other people's game played again: its sides go by their names
    let watched = game.replay?.kept != nil
    state.choose = game.choosing
    state.bot = board.computerTurn && !state.held
    state.skip = board.playing && board.result == nil && !state.bot && game.race == nil && game.replay == nil
    state.speed = board.cpuSpeed
    state.misses = game.fumbles
    state.raising = game.raising
    state.punish = game.placing
    state.place = game.placing ? board.placeAsked : nil
    if state.raising || state.punish { state.settling = board.revision }
    if let race = game.race {
      state.lane = watched ? nil : room == nil ? race.lane ?? "A" : room?.side
      let race = game.clock.told(race) // the other lanes as their pitches show them
      state.race = telling(race, lane: state.lane, at: game.clock.ms)
      if game.replay == nil { call(race, lane: state.lane, on: game) }
    } else {
      told = nil
      if !calls.isEmpty { calls = [] }
      hears = RaceCalls()
    }
    game.keepBrief()
    state.score = game.score
    if game.score != nil || game.power != nil {
      for side in ["A", "B"] {
        state.names[side] = room?.online.sideWord(side) ?? room?.online.shownName(side)
          ?? (side == "A" ? board.need?.teams?["A"] ?? gameText("You")
              // the bot in the player's language, by the match's name or the engine's own
              : SeatWords.seatLabel(SeatWords.shown(board.need?.teams?["B"] ?? "Computer", level: game.current?.computer)))
        state.spoken[side] = room?.online.sideSaid(side) ?? state.names[side]
        state.faces[side] = room.map { $0.online.sideFace(side) ?? .guest }
          ?? (side == "A" ? launch?.player?.card.map { .card(king: $0.king) } ?? .guest
                          : .bot(level: game.current?.computer ?? "beginner"))
      }
    }
    let baseball = state.score.map { score in
      BaseballWords(score: score, batter: room?.online.batter(score.batting, need: board.need)) { [said = state.spoken] in said[$0] ?? "" }
    }
    if state.lesson {
      state.title = words.message(game.lesson == .guided ? "timedHand.guided" : "timedHand.field")
      state.detail = game.lesson == .guided ? words.message("timedHand.field") : nil
      // you alone, as in Practice (the web's header in the lesson)
      let mine = launch?.player?.card.map { PitchFace.card(king: $0.king) } ?? .guest, name = gameText("Practice")
      state.strip = ModeStrip(us: .init(name: name, face: mine, team: "A", pips: nil), them: nil)
      state.strip?.pillName = name
      state.strip?.pillLine = state.title.uppercased()
      state.strip?.counts = [name, state.title, state.detail].compactMap { $0 }.joined(separator: ". ")
    } else if state.over {
      if let room, let winner = board.need?.winner?.winner {
        state.title = gameText("\(room.online.shownName(winner)) wins")
      } else if watched, let winner = board.need?.winner { state.title = EndWords.wins(winner.winnerName)
      } else { state.title = board.need?.winner?.winner == "A" ? gameText("You won") : gameText("You lost") }
      if let baseball, let winner = board.need?.winner?.winner {
        (state.title, state.detail) = baseball.finish(winner: winner, me: watched ? nil : room == nil ? "A" : room?.side)
      }
      if let race = game.race {
        (state.title, state.detail) = race.headline(winner: board.need?.winner?.winner, me: state.lane)
      }
      if let said = verdict.words(game.race, me: state.lane) { (state.title, state.detail) = (said.title, said.detail) }
    } else if state.early, let race = game.race {
      (state.title, state.detail) = race.outHeadline(me: race.lane ?? "A")
    } else if let race = game.race {
      let mine = race.lane ?? "A"
      let me = race.lanes[mine]
      let elapsed = RaceClock.shown(max(0, game.clock.ms))
      state.title = (race.game == "many" ? "Kubb 99" : "King Race") + " · " + elapsed
      if let many = race.many {
        let left = race.lanes.values.filter { !$0.done }.count
        state.detail = gameText("Cracks") + " \(me?.cracks ?? 0)/\(many.cracksOut) · \(left)/\(race.lanes.count)"
      } else {
        state.detail = ["A", "B"].compactMap { id -> String? in
          guard let value = race.lanes[id] else { return nil }
          let count = value.kingOpen ? "♔" : "\(race.kubbs - value.left)/\(race.kubbs)"
          return value.shownName + " " + count
        }.joined(separator: " · ")
      }
      if race.phase == "countdown" { state.title = gameText("Countdown") + " \(max(1, (-game.clock.ms + 999) / 1000))" }
      if race.phase == "photo" || race.computersOnly == true { state.title = gameText("Finishing the race…") }
    } else if board.need?.kind == "togo" {
      if let room, !state.canThrow {
        // (the lag is the lag while a baton is waited for and while they fly, as on the web)
        state.title = baseball?.status(board.need)
          ?? (launch?.screen == true ? TogoWords.header
            : room.online.observing ? gameText("Watching") : gameText("Waiting for the others"))
      } else { state.title = baseball?.status(board.need) ?? (watched ? TogoWords.header : gameText("Your throw to go: at the king")) }
      if brief, let score = game.score {
        state.detail = "Baseball Kubb · " + ScreenWords.shared.label("\(score.innings) innings") + " · 0–0"
      } else if baseball == nil { state.detail = "Kubb" }
    } else if let baseball, let score = state.score {
      if brief {
        let a = score.line["A"]?.R ?? 0, b = score.line["B"]?.R ?? 0
        let half = score.half == "top" ? gameText("Top") : gameText("Bottom")
        let left = room?.online.shownName("A") ?? gameText("You")
        let right = room?.online.shownName("B") ?? gameText("Bot")
        state.title = "\(half) \(score.inning)/\(score.innings)  ·  \(left) \(a) – \(b) \(right)"
        let unit = gameText(score.unlimited != true && score.batonsLeft == 1 ? "baton" : "batons")
        state.detail = TurnWords.of(room: room?.online.turnLabel ?? (watched ? board.need?.setup?.thrower?.name ?? board.need?.team : nil), bot: state.bot) + " · "
          + (score.unlimited == true ? "∞" : String(score.batonsLeft)) + " " + unit
          + " · " + gameText("Strikes") + " \(score.strikes)/3"
        if score.phase == "place" { state.detail = baseball.status(board.need) }
        if let first = baseball.firstLine(board.need) { state.detail! += "\n" + first }
        if score.unlimited == true { state.detail! += "\n" + gameText("The last inning never runs dry: batons keep coming until three strikes.") }
      } else {
        state.title = baseball.status(board.need)
        state.first = baseball.firstLine(board.need)
        if score.phase == "choose", !game.choosing {
          state.detail = gameText("\(state.spoken[score.chooser ?? "A"] ?? "") is choosing to bat first or last.")
        }
      }
    } else if board.need == nil {
      state.title = gameText("Practice")
    } else {
      state.title = TurnWords.of(room: room?.online.turnLabel ?? (watched ? board.need?.setup?.thrower?.name ?? board.need?.team : nil), bot: state.bot)
      if board.need?.setup?.kingShot == true { state.detail = gameText("The king shot") }
      else if board.projectile == "kubb" { state.detail = gameText("Throw the kubb into their half") }
      else { state.detail = HeaderWords.aimsAt(board.railAt) }
    }
    if !state.over, let power = game.power {
      let meter = "⚡ \(power.power["A"] ?? 0) – \(power.power["B"] ?? 0)"
      state.title = meter + " · " + state.title
      if let move = power.moves.first(where: { $0.id == power.armed }) {
        state.detail = ScreenWords.shared.label(move.name)
      }
    }
    // who is gone, or for its first seconds here that this device watches
    let away = room?.awayLine ?? room.flatMap { room in
      guard launch?.screen != true, !room.many || room.online.observing else { return nil }
      let line = room.online.watchLine()
      return line.isEmpty ? nil : line
    }
    if game.power != nil, !state.lesson {
      if state.over {
        let winner = board.need?.winner?.winner
        state.title = winner == nil ? gameText("Game over") : winner == (watched ? nil : room == nil ? "A" : room?.side)
          ? gameText("You win") : gameText("\(state.spoken[winner ?? ""] ?? "") wins")
        state.detail = PowerWords.how(board.need?.lines, said: board.need?.teams ?? [:]) { [said = state.spoken] in said[$0] ?? "" }
          // a king hit too soon: "You hit the king too soon on turn 1."
          ?? (board.need?.how?.hasSuffix(" hit the king too soon") == true
            ? EndWords.sentence(
              winner: winner, turns: board.need?.winner?.turns, how: board.need?.how, standing: nil,
              names: state.spoken, me: watched ? nil : room == nil ? "A" : room?.side)
            : nil)
      }
      state.strip = strip(game, names: state.names)
      // (the move a baton carries is on the baton, PowerCalls)
      state.note = state.over ? nil : away
    }
    state.watcher = room != nil && room?.side == nil && room?.online.stage == .match && launch?.screen != true
    state.wide = board.wideOn
    state.looked = board.wideOn && board.freeCamera.moved
    if !state.over, let away {
      state.detail = [state.detail, away].compactMap { $0 }.joined(separator: "\n")
      state.away = away
    } else if !state.over, state.race?.computersOnly == true { state.away = gameText("Finishing the race…")
    } else if !state.over, let room, room.many, room.side == nil, !room.online.observing, launch?.screen != true {
      state.away = gameText("THE RACE IS ON: YOU ARE WATCHING. YOU ARE IN THE NEXT ONE.")
    }
    // (the lesson has its SLOW MOTION too, as on the web)
    if !state.ended, game.race == nil, game.replay == nil {
      state.tab = state.choose ? TurnTab(gameText("YOUR CHOICE")) : room.map { $0.online.turnTab } ?? board.statusTab
    }
    state.strip?.tab = state.tab
    if state != info {
      let many = state.race?.many != nil && !state.lesson, before = info.race?.many != nil && !info.lesson
      info = state
      if many != before { place() }
    }
    if state.over { keepBest() } else if best != nil { best = nil }
    if game.replay == nil, state.live, !paused, !state.lesson {
      if let line = speech.hear(game.moment(title: state.title, detail: state.ended ? state.detail : baseball?.spoken ?? state.detail)) { HandSpeech.post(line) }
    } else { speech = HandSpeech() }
    if waiting, !state.early {
      let go = afterwards
      (waiting, afterwards) = (false, nil)
      if state.over { go?() }
    }
  }
}

private struct HandPitch: UIViewRepresentable {
  let shell: HandShell
  let game: HandGame
  let selection: HandGame.Mode
  let reporting: Bool
  func makeUIView(context: Context) -> HandBoard { HandBoard(shell: shell, game: game) }
  func updateUIView(_ view: HandBoard, context: Context) {
    let running = shell.live && !shell.suspended && (!shell.paused || shell.room != nil)
    #if os(tvOS)
    let listening = running
    #else
    // Keys and the controller stay with the mode through its cards. The app's own feedback
    // card has them while it is up.
    let listening = !reporting && !shell.suspended
    #endif
    view.update(selection: selection, running: running, listening: listening)
  }
  static func dismantleUIView(_ view: HandBoard, coordinator: ()) { view.stop() }
}

extension Notification.Name {
  /// The hand's board has let go of the game controller: it takes the buttons' handlers while
  /// it runs, so whoever had them before must set theirs again.
  public static let handLeftController = Notification.Name("pitch.handLeftController")
}

/// The picture samples the hand without moving it. Only original touch,
/// pointer, key and gamepad events can make an engine input.
@MainActor private final class HandBoard: UIView {
  let shell: HandShell
  let game: HandGame
  private var display: CADisplayLink?
  private var last: TimeInterval?, pressed: TimeInterval = 0
  private var selection = HandGame.Mode.kubb
  private let input = HandInputCycle()
  private var running = false
  private var listening: Bool { input.running }
  private var aiming: UITouch?
  /// Two fingers on the pitch walk the stance, as on a Kubb pitch (BoardView.swift).
  private var walking: [(touch: UITouch, at: CGPoint)] = []
  /// When the lens over a dragged aim has faded.
  private var lensUntil = 0.0
  private var press = PitchPress.aim
  private var pressedAt = CGPoint.zero, dragged = false
  /// A direction held while a punishment kubb is placed, and the last one a card had.
  /// The sticks as they are held on this player's throw, and the slider the D-pad turns.
  private var padAim = CGVector.zero, padStand = CGVector.zero
  private var steer = CGVector.zero, crossing: [Bool: CGVector] = [:]
  private var throwing: UITouch?
  /// The fingers on the free camera, and where each was last.
  private var looking: [(touch: UITouch, at: CGPoint)] = []
  private var looks: Bool { shell.info.watcher && !shell.info.over && board.freeOn && running && !shell.paused }
  private var scrollAt = CGPoint.zero
  private var pad: GCController?
  private var voiceCue: String?
  /// Toppling the king (KingMoment): the picture shakes, KING! over it.
  private var king = KingMoment.Clock()
  private let kingWord = KingWordView(), togoCount = TogoCountView()
  private var growth = HandGrowth()
  private var safe: ScreenInsets {
    ScreenInsets(top: safeAreaInsets.top, left: safeAreaInsets.left, bottom: safeAreaInsets.bottom, right: safeAreaInsets.right)
  }
  private var button: CGRect {
    #if os(tvOS)
    ThrowHud.throwButton(size: bounds.size, safe: safe, button: HandScale.button)
    #else
    (shell.foot ?? ModeFoot(size: bounds.size, safe: safe)).hint
    #endif
  }
  private var board: PitchSession { game.board }
  private var screened: Bool { shell.launch?.screen == true }

  init(shell: HandShell, game: HandGame) {
    self.shell = shell
    self.game = game
    super.init(frame: .zero)
    #if !os(tvOS)
    isMultipleTouchEnabled = true
    // a watcher's wheel, and a trackpad's pinch, go closer or farther
    let wheel = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:)))
    wheel.allowedScrollTypesMask = .all
    wheel.allowedTouchTypes = []
    let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
    pinch.allowedTouchTypes = []
    [wheel, pinch].forEach(addGestureRecognizer)
    #endif
    backgroundColor = .black
    isAccessibilityElement = false
    addSubview(kingWord)
    addSubview(togoCount)
    PitchLayer.host(self) { [weak self] in self?.paint($0) }
    NotificationCenter.default.addObserver(self, selector: #selector(padsChanged), name: .GCControllerDidConnect, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(padsChanged), name: .GCControllerDidDisconnect, object: nil)
  }

  required init?(coder: NSCoder) { nil }
  override var canBecomeFirstResponder: Bool { listening }
  #if os(tvOS)
  /// A display's board has nothing to throw, and holds the focus so that Menu reaches it.
  override var canBecomeFocused: Bool {
    running && (screened ? !shell.info.ended && !shell.paused : game.canThrow)
  }

  /// UIKit leaves the focus where it is when `canBecomeFocused` turns false: it moves only
  /// when an update is asked for, and from a board as large as the screen no arrow leads to
  /// a button on it. So when something else is to be pressed the board asks. Through a
  /// baton's flight it keeps the focus, or a spare press of Select would open Menu.
  private func letGo() {
    guard isFocused, !canBecomeFocused, screened || shell.info.asks || shell.paused || !shell.live else { return }
    let owner = sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UIViewController }.first
    guard let owner else { return }
    UIFocusSystem.focusSystem(for: self)?.requestFocusUpdate(to: owner)
  }
  #endif

  func update(selection: HandGame.Mode, running: Bool, listening: Bool) {
    self.selection = selection
    setNeedsDisplay()
    #if os(tvOS)
    if canBecomeFocused && !isFocused { setNeedsFocusUpdate() }
    // after the card or the buttons that take it are there
    DispatchQueue.main.async { [weak self] in self?.letGo() }
    #endif
    if listening != self.listening {
      setListening(listening)
      if listening {
        padsChanged()
        // a card's text field can still have the keyboard while it fades out
        reclaim()
      } else { release() }
    } else if listening && !isFirstResponder {
      DispatchQueue.main.async { [weak self] in self?.claim() }
    }
    guard running != self.running else { return }
    last = nil
    self.running = running
    if running {
      let link = CADisplayLink(target: self, selector: #selector(drawTick(_:)))
      display = link
      link.add(to: .main, forMode: .common)
    } else {
      halt()
    }
  }
  private func setListening(_ value: Bool) {
    input.setRunning(value) { [weak self] active in
      guard let self else { return }
      if active {
        claim()
      } else if isFirstResponder {
        resignFirstResponder()
      }
    }
  }
  /// A card can take a moment to go, longer on a slow device, and nothing says when it has.
  private func reclaim(_ tries: Int = 20) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
      guard let self, listening, !isFirstResponder else { return }
      claim()
      if !isFirstResponder, tries > 1 { reclaim(tries - 1) }
    }
  }
  /// Takes the keyboard back after a text field or a card had it, but never from a field
  /// that is still being typed in, or from an alert or share sheet.
  private func claim() {
    guard listening, let window, !isFirstResponder else { return }
    #if !os(tvOS)
    guard !presenting, !(Self.typing(in: window) is any UITextInput) else { return }
    #endif
    becomeFirstResponder()
  }
  #if !os(tvOS)
  private var presenting: Bool {
    // Only the board's own controller: a mode is a cover itself, so the chain goes on to
    // the Home screen that presents it.
    var next: UIResponder? = self
    while let responder = next {
      if let controller = responder as? UIViewController { return controller.presentedViewController != nil }
      next = responder.next
    }
    return false
  }
  private static func typing(in view: UIView) -> UIResponder? {
    if view.isFirstResponder { return view }
    for child in view.subviews { if let found = typing(in: child) { return found } }
    return nil
  }
  #endif
  func stop() {
    setListening(false)
    running = false
    halt()
    release()
  }
  private func halt() {
    display?.invalidate()
    display = nil
    throwing = nil
    aiming = nil
    walking = []
    game.aimTouch = nil
    steer = .zero
    showKing()
  }
  private func release() {
    clearPad()
    steer = .zero
    (padAim, padStand) = (.zero, .zero)
    crossing = [:]
    #if !os(tvOS)
    shell.focus.clear()
    #endif
    NotificationCenter.default.post(name: .handLeftController, object: nil)
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    shell.size = bounds.size
    board.wholePitch(size: bounds.size, safe: safe, rail: true)
    shell.safe = safe
    shell.place()
    setNeedsDisplay()
  }
  @objc private func drawTick(_ link: CADisplayLink) {
    #if DEBUG
      BoardBench.woke()
      if BoardBench.phone, contentScaleFactor != 3 { contentScaleFactor = 3 }
    #endif
    let now = link.timestamp
    let delta = now - (last ?? now - 1.0 / 60)
    last = now
    guard running && (!shell.paused || shell.room != nil) else { return }
    // the other side's throws are seen from your own end, as Kubb's are (the web's modes/solo.js
    // sets `localSide` too)
    if walled != nil {
      // every lane is drawn from its own end (RaceWall), whatever the board's camera does
      if board.wideOn, !board.playing { try? board.endWide() }
    } else if screened, shell.wide {
      if !board.playing { _ = try? board.watchWide(size: bounds.size, safe: ScreenInsets(top: 60, left: 80, bottom: 60, right: 80)) }
    } else {
      var whole = false
      #if !os(tvOS)
      if shell.info.watcher, shell.watchWide {
        whole = board.wideOn
        if !board.playing { whole = (try? board.watchWide(size: bounds.size, safe: safe)) == true }
      }
      #endif
      if !whole, board.wideOn, !board.playing { try? board.endWide() }
      board.sideView(size: bounds.size, safe: safe)
    }
    shell.run {
      #if !os(tvOS)
      if game.mayAim, !game.swinging {
        if padAim != .zero { try game.nudge(CGVector(dx: padAim.dx * 120 * delta, dy: padAim.dy * 120 * delta)) }
        if padStand != .zero { try game.stand(dx: padStand.dx * 2.5 * delta, dy: -padStand.dy * 2.5 * delta) }
      }
      #endif
      if steer != .zero, game.placing {
        try board.nudgePunishment(by: CGVector(dx: steer.dx * 120 * delta, dy: steer.dy * 120 * delta))
      }
      try game.tick(dt: delta, at: now)
      if let every = HandGame.plays, now > pressed + every, game.canThrow {
        pressed = now
        try game.down(.primaryClick, at: now)
        game.up(.primaryClick)
      }
    }
    showKing()
    #if os(tvOS)
    letGo()
    #endif
    // nothing is seen under the loading card: the frame is for making the match
    let calm = game.still(selected: selection) ? 0.2 : 1.0 / 35
    if shell.room?.online.arriving != true, now - drawnAt > calm || busy(now) {
      drawnAt = now
      setNeedsDisplay()
    }
  }
  /// When the last picture was asked for, and what stood on the pitches in it.
  private var drawnAt = 0.0, stood: [Piece] = [], beside: [Int: [Piece]] = [:], wall: [String: [Piece]] = [:]
  private var eye: Camera?, stirred = false
  /// Something of the players' moves: drawn at the screen's full rate. Otherwise only the
  /// scenery does, and it is drawn 30 times a second, as on a Kubb pitch (BoardView's calm).
  private func busy(_ now: TimeInterval) -> Bool {
    board.playing || board.wantsFrames || stirred || game.swinging || game.raising || game.placing
      || now < lensUntil || !board.bursts.isEmpty || king.live(now: CACurrentMediaTime())
      || aiming != nil || throwing != nil || !walking.isEmpty || !looking.isEmpty
      || steer != .zero || padAim != .zero || padStand != .zero
      || game.flown.map { now - $0.at < 1.5 } == true || growth.growing
  }

  /// The race a room's display shows, every player's pitch at once.
  private var walled: RaceScore? {
    let race = screened && shell.room?.online.stage == .match ? game.race : nil
    game.clock.everyLane = race != nil
    return race
  }

  private func showKing() {
    let now = CACurrentMediaTime(), open = running && !shell.paused
    king.sync(count: board.kingMoments, now: now, visible: open && window != nil)
    togoCount.show(open ? board.togo.shown : nil, in: bounds.size, safeTop: safe.top, calm: board.reduceMotion, skin: SceneSkin.of(board.scene.look))
    // (the ballpark says it itself: BaseballMoments)
    kingWord.show(open && game.score == nil ? king.word(now: now, reduced: board.reduceMotion) : nil, in: bounds.size, skin: SceneSkin.of(board.scene.look))
  }

  override func draw(_ rect: CGRect) {
    guard let c = UIGraphicsGetCurrentContext() else { return }
    #if DEBUG
      let began = CACurrentMediaTime()
      defer {
        let s = contentScaleFactor
        BoardBench.drew(CACurrentMediaTime() - began, pixels: bounds.width * bounds.height * s * s)
      }
    #endif
    paint(c)
  }
  override class var layerClass: AnyClass { PitchLayer.kind }

  private func paint(_ c: PitchCanvas) {
    let now = CACurrentMediaTime()
    let scene = game.picture(selected: selection, aiming: running && !shell.paused)
    stirred = scene.items != stood || (scene.sidePitches ?? [:]) != beside || board.shownCamera != eye
    if let race = walled {
      stirred = game.clock.wall != wall
      wall = game.clock.wall
      PitchRenderer.draw(in: c, lanes: game.lanes(race, scene, in: bounds.size), reduced: board.reduceMotion)
      return
    }
    stood = scene.items
    eye = board.shownCamera
    beside = scene.sidePitches ?? [:]
    king.shaken(c, size: bounds.size, now: now, reduced: board.reduceMotion) {
      PitchRenderer.draw(in: c, size: bounds.size, camera: board.shownCamera, scene: scene,
                         effects: board.effects, time: board.lookTime, reduced: board.reduceMotion, scenery: true)
      for burst in board.bursts {
        burst.draw(in: c, size: bounds.size, camera: board.shownCamera, skin: SceneSkin.of(board.scene.look))
      }
    }
    if running && !shell.paused && game.raising { drawEnds(in: c) }
    if running, !shell.paused, game.mayAim, !game.swinging, !board.wideOn, now < lensUntil, let lens = game.aimTouch?.lens {
      lens.draw(in: c, scene: scene, alpha: min(1, (lensUntil - now) / 0.18))
    }
    let picture = game.hand?.frame(at: now)
    let pose = running && !shell.paused ? HandPose(picture, stop: game.flown?.stop, at: game.flown?.at ?? 0, now: now) : nil
    let grown = growth.scale(shown: pose != nil, at: now, reduceMotion: board.reduceMotion)
    if let pose {
      let place = HandOverlay.place(size: bounds.size, safe: safe, over: button, lesson: game.lesson != nil, scale: HandScale.of)
      HandOverlay.draw(in: c, at: place.grown(grown), pose: pose, piece: board.projectile == "kubb" ? .kubb : .baton,
                       words: shell.words, mono: SceneSkin.of(board.scene.look).mono)
    }
    guard running && !shell.paused else { return }
    // (the lesson keeps its map while the baton flies, as the web does)
    let seen = game.canThrow || game.lesson != nil || board.need?.aims == true && !board.raiseShowing && !game.choosing && board.handoff == nil
    guard seen else { return }
    // Keep a full-pitch reference next to the zoomed aim. The hand still
    // covers only the lower third, away from the selected baseline.
    #if os(tvOS)
    let mapped = game.lesson == nil
    #else
    let mapped = true
    #endif
    if screened {
      let w = 82 * ModeBroadcast.scale(bounds.size)
      #if os(tvOS)
      let y = safe.top + 4, right = safe.right
      #else
      let y = safe.top + 74, right = safe.right + 14 // under the menu
      #endif
      if !board.wideOn { scene.drawMap(in: c, rect: CGRect(x: bounds.width - right - w, y: y, width: w, height: w * 1.6)) }
    } else if mapped, !board.wideOn {
      let w = min(78, bounds.width * 0.16, bounds.height * 0.145)
      let x = bounds.width - safe.right - w - 14
      // under the menu, and under the score where that reaches over to it
      let header = convert(shell.header, from: nil)
      let y = max(safe.top + 85, header.maxX + 8 > x ? header.maxY + 10 : 0)
      let rect = CGRect(x: x, y: y, width: w, height: w * 1.6)
      #if os(tvOS)
      let own: CGRect? = nil
      #else
      let own = shell.foot?.minimap
      #endif
      if let own { scene.drawMap(in: c, rect: own) }
      else if rect.maxY < bounds.height - safe.bottom - 98 { scene.drawMap(in: c, rect: rect) }
    }
    #if !os(tvOS)
    // somebody else's throw: the button says WATCH, and is no button (a room's display has none)
    if !screened, !game.canThrow, board.watchesThrow, !board.wideOn, shell.info.race == nil, game.replay == nil {
      LookHint.draw(in: c, button, words: ThrowHud.watchWords, gold: false, wide: WideLayout.isWide(bounds.size),
                    skin: SceneSkin.of(board.scene.look), keyed: false)
    }
    #endif
    guard game.mayAim else { return }
    let words = shell.words
    let label = words.button(game.hand?.step ?? .throw)
    let hint = game.cue(at: now, words: words)
    if hint != voiceCue, let hint { HandSpeech.post(cue: hint, swinging: picture != nil) }
    voiceCue = hint
    // the lag's own words are "Play ball!" and the line under it
    let tip = picture == nil && !shell.lagPlayed && !shell.says ? board.result?.headline ?? hint : hint
    if let tip {
      #if os(tvOS)
      let beside = picture != nil && button.minX - safe.left > 160
      let widest = 440 * HandScale.of
      let maxWidth = beside ? min(widest, button.minX - safe.left - 20) : min(bounds.width - safe.left - safe.right - 26, widest)
      let font = UIFont.systemFont(ofSize: 16 * HandScale.of, weight: .semibold)
      let paragraph = NSMutableParagraphStyle()
      paragraph.alignment = .center
      let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white, .paragraphStyle: paragraph]
      let size = (tip as NSString).boundingRect(with: CGSize(width: maxWidth - 22, height: 80 * HandScale.of),
        options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil).integral.size
      let width = min(maxWidth, size.width + 22)
      let x = beside ? button.minX - width - 10 : (bounds.width - width) / 2
      let y = beside ? button.midY - size.height / 2 - 7 : button.minY - size.height - 24
      let area = CGRect(x: x, y: y, width: width, height: size.height + 14)
      c.fill(UIBezierPath(roundedRect: area, cornerRadius: 8), UIColor.black.withAlphaComponent(0.9))
      c.words(tip, in: area.insetBy(dx: 9, dy: 6), attrs)
      #else
      // where Kubb's own stand: under the score, clear of the buttons and Power's meters
      let paragraph = NSMutableParagraphStyle()
      paragraph.alignment = .center
      let attrs: [NSAttributedString.Key: Any] = [
        .font: UIFont.systemFont(ofSize: CuePlace.font(bounds.size), weight: .bold), .paragraphStyle: paragraph,
        .foregroundColor: UIColor(red: 246 / 255, green: 239 / 255, blue: 224 / 255, alpha: 1),
      ]
      let size = (tip as NSString).boundingRect(
        with: CGSize(width: CuePlace.most(bounds.size) - 28, height: 200),
        options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil).integral.size
      let area = CuePlace.frame(CGSize(width: size.width + 28, height: size.height + 16), size: bounds.size, safe: safe,
                                under: [shell.header, shell.info.said != 0 ? shell.saidBox : .zero].map { convert($0, from: nil) })
      c.fill(UIBezierPath(roundedRect: area, cornerRadius: 16), UIColor(red: 22 / 255, green: 19 / 255, blue: 15 / 255, alpha: 1))
      c.words(tip, in: area.insetBy(dx: 14, dy: 8), attrs)
      #endif
    }
    // while a race counts to GO only the aim may be set: THROW is dimmed (the web's .look-hint.wait)
    c.saveGState()
    defer { c.restoreGState() }
    if picture == nil, !game.canThrow { c.setAlpha(0.45) }
    #if !os(tvOS)
    LookHint.draw(in: c, button, words: label, gold: picture != nil, wide: WideLayout.isWide(bounds.size),
                  skin: SceneSkin.of(board.scene.look), baton: picture == nil, stripes: picture?.step == .power)
    #else
    let shape = UIBezierPath(roundedRect: button, cornerRadius: 7)
    c.fill(shape, UIColor(red: 1, green: 0.79, blue: 0.12, alpha: 1))
    c.stroke(shape, .black, 3)
    let font = UIFont(name: "LondrinaSolid-Black", size: 24 * HandScale.of) ?? .boldSystemFont(ofSize: 22 * HandScale.of)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
    let s = (label as NSString).size(withAttributes: attrs)
    c.words(label, at: CGPoint(x: button.midX - s.width / 2, y: button.midY - s.height / 2), attrs)
    #endif
  }

  /// The two ends the kubb can stand on, and a dashed line round the others still lying.
  private func drawEnds(in c: PitchCanvas) {
    for kubb in board.lyingShapes(in: bounds.size) where kubb.shape.outline.count > 2 {
      let path = UIBezierPath()
      path.move(to: kubb.shape.outline[0])
      kubb.shape.outline.dropFirst().forEach { path.addLine(to: $0) }
      path.close()
      c.saveGState()
      c.setLineJoin(.round)
      c.setLineDash(phase: 0, lengths: [6, 4])
      for (color, width) in [(UIColor.white, 5.0), (UIColor.black, 2.5)] { c.stroke(path, color, width) }
      c.restoreGState()
    }
    for end in board.raiseEnds(in: bounds.size) {
      let r = RaiseTouch.numberR
      let disk = UIBezierPath(ovalIn: CGRect(x: end.label.x - r, y: end.label.y - r, width: 2 * r, height: 2 * r))
      c.fill(disk, !end.ok ? UIColor.lightGray : end.lit ? UIColor(red: 1, green: 0.79, blue: 0.12, alpha: 1)
        : UIColor(red: 0.99, green: 0.97, blue: 0.91, alpha: 1))
      c.stroke(disk, .black, 3)
      let font = UIFont(name: "LondrinaSolid-Black", size: 22) ?? .boldSystemFont(ofSize: 20)
      let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
      let number = String(end.index + 1), s = (number as NSString).size(withAttributes: attrs)
      c.words(number, at: CGPoint(x: end.label.x - s.width / 2, y: end.label.y - s.height / 2), attrs)
    }
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    #if !os(tvOS)
    claim()
    shell.focus.clear()
    if looks {
      for touch in touches where looking.count < 2 { looking.append((touch, touch.location(in: self))) }
      return
    }
    // a second finger beside the one that aims: that press is let go of, and the two walk
    let pair = [aiming].compactMap { $0 } + touches.filter { $0 !== aiming }
    if running, !shell.paused, throwing == nil, walking.isEmpty, pair.count == 2, game.canWalk, aiming == nil || press.aims,
      !pair.contains(where: { button.insetBy(dx: -5, dy: -5).contains($0.location(in: self)) }) {
      aiming = nil
      game.aimTouch = nil
      walking = pair.map { ($0, $0.location(in: self)) }
      return
    }
    guard running, !shell.paused, touches.count == 1, throwing == nil, aiming == nil, walking.isEmpty,
      let touch = touches.first else { cancel(); return }
    let p = touch.location(in: self)
    if game.swinging || button.insetBy(dx: -5, dy: -5).contains(p) {
      throwing = touch
      shell.run { try game.down(touch.type == .indirectPointer ? .primaryClick : .touch, at: touch.timestamp, onButton: true) }
    } else if board.openPlate != nil {
      // a tap outside the open plate closes it, and does nothing else
      shell.run { try board.tapPlate(nil) }
    } else {
      aiming = touch
      press = .aim
      pressedAt = p
      dragged = false
      shell.run { press = try game.press(p, size: bounds.size, at: touch.timestamp) }
    }
    #endif
  }

  #if !os(tvOS)
  /// One finger turns round the pitch and raises or lowers the eye; two pinch, twist and
  /// slide, as on a Kubb pitch (BoardView.swift).
  private func look(_ touches: Set<UITouch>) {
    guard looks else { looking = []; return }
    for i in looking.indices where touches.contains(looking[i].touch) {
      let from = looking[i].at, to = looking[i].touch.location(in: self)
      if looking.count == 1 {
        board.moveFree { $0.oneFinger(dx: Double(to.x - from.x), dy: Double(to.y - from.y)) }
      } else {
        let other = looking[1 - i].at
        board.moveFree { $0.twoFingers(from: from, to: to, other: other) }
      }
      looking[i].at = to
    }
  }
  @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
    guard pinch.state == .changed, looks, pinch.scale > 0 else { return }
    let factor = 1 / Double(pinch.scale)
    board.moveFree { $0.zoomBy(factor) }
    pinch.scale = 1
  }
  @objc private func scrolled(_ wheel: UIPanGestureRecognizer) {
    guard wheel.state == .began || wheel.state == .changed else { return }
    if wheel.state == .began { scrollAt = .zero }
    let to = wheel.translation(in: self)
    var dx = to.x - scrollAt.x, dy = to.y - scrollAt.y
    scrollAt = to
    if looks {
      if dy != 0 { board.moveFree { $0.zoomBy(FreeCam.wheel(dy)) } }
      return
    }
    // sideways walks the stance along the line, as on a Kubb pitch (BoardView.swift)
    if wheel.modifierFlags.contains(.shift), abs(dy) > abs(dx) { (dx, dy) = (dy, 0) }
    guard aiming == nil, !choosing, !shell.paused, !blocked, game.mayAim, !game.swinging,
      let step = StandPad.scrollStep(dx: dx, dy: dy, width: bounds.width, span: board.standSpan)
    else { return }
    shell.run { try game.stand(dx: step, dy: 0) }
  }
  #endif

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    #if !os(tvOS)
    if !looking.isEmpty { look(touches); return }
    #endif
    for i in walking.indices where touches.contains(walking[i].touch) {
      let from = walking[i].at, to = walking[i].touch.location(in: self)
      walking[i].at = to
      shell.run { try game.walk(by: CGVector(dx: to.x - from.x, dy: to.y - from.y), size: bounds.size) }
    }
    if let aiming, touches.contains(aiming) {
      let p = aiming.location(in: self)
      if hypot(p.x - pressedAt.x, p.y - pressedAt.y) > 6 { dragged = true }
      shell.run { try game.drag(press, to: p, size: bounds.size, far: dragged, at: aiming.timestamp) }
      if game.aimTouch?.lens != nil, let marker = board.marker(in: bounds.size) {
        let area = CGRect(x: 0, y: 0, width: bounds.width, height: button.minY)
        game.aimTouch?.lens?.place(size: bounds.size, marker: marker, finger: p, pitch: area)
        lensUntil = .infinity
      }
    }
  }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    looking.removeAll { touches.contains($0.touch) }
    // either finger lifted ends the walk
    if walking.contains(where: { touches.contains($0.touch) }) { walking = [] }
    if let throwing, touches.contains(throwing) {
      game.up(throwing.type == .indirectPointer ? .primaryClick : .touch)
      self.throwing = nil
    }
    if let aiming, touches.contains(aiming) {
      self.aiming = nil
      shell.run { try game.lift(press, at: aiming.location(in: self), size: bounds.size, far: dragged) }
      lensUntil = CACurrentMediaTime() + 0.35
    }
  }
  private func cancel() {
    looking = []
    walking = []
    throwing = nil
    aiming = nil
    steer = .zero
    #if !os(tvOS)
    heldKeys.removeAll()
    #endif
    board.raiseCancel()
    shell.run { try game.interrupt() }
  }
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { cancel() }
  override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) { cancel() }

  private func key(_ press: UIPress) -> HandThrow.Button? {
    switch press.key?.keyCode {
    case .keyboardSpacebar: return .space
    case .keyboardReturnOrEnter: return .enter
    case .keyboardLeftArrow, .keyboardRightArrow, .keyboardUpArrow, .keyboardDownArrow: return .remoteDirection
    default: break
    }
    if press.type == .select { return .remoteSelect }
    if press.type == .leftArrow || press.type == .rightArrow || press.type == .upArrow || press.type == .downArrow {
      return .remoteDirection
    }
    return nil
  }

  #if !os(tvOS)
  /// A card, or a finished game's playback: its buttons take the keys, not the pitch.
  private var choosing: Bool { shell.focus.card || game.replay != nil || !shell.live }

  /// Space, Return or A where it is not a throw.
  private func proceed() {
    if choosing { shell.focus.press() } else { shell.run { try game.proceed() } }
  }
  /// Kubb's keys for ARC (R, F) and TILT (E, Q).
  private func plan(_ code: UIKeyboardHIDUsage) -> (arc: Bool, step: Int)? {
    switch code {
    case .keyboardR: (true, 1)
    case .keyboardF: (true, -1)
    case .keyboardE: (false, 1)
    case .keyboardQ: (false, -1)
    default: nil
    }
  }
  private var heldKeys = Set<UIKeyboardHIDUsage>()
  /// Page Up and Page Down: the kubb before and the one after.
  private func page(_ code: UIKeyboardHIDUsage) -> Int? {
    code == .keyboardPageUp ? -1 : code == .keyboardPageDown ? 1 : nil
  }
  private func stand(_ code: UIKeyboardHIDUsage) -> CGVector? {
    switch code {
    case .keyboardA: CGVector(dx: -1, dy: 0)
    case .keyboardD: CGVector(dx: 1, dy: 0)
    case .keyboardW: CGVector(dx: 0, dy: 1)
    case .keyboardS: CGVector(dx: 0, dy: -1)
    default: nil
    }
  }
  /// V and a controller's top button: a watcher's camera, or this player's own.
  private func view() {
    if shell.info.watcher { shell.watchWide.toggle() } else { board.flipWhole() }
  }
  private func arrow(_ press: UIPress) -> CGVector? {
    switch press.key?.keyCode {
    case .keyboardLeftArrow: CGVector(dx: -1, dy: 0)
    case .keyboardRightArrow: CGVector(dx: 1, dy: 0)
    case .keyboardUpArrow: CGVector(dx: 0, dy: -1)
    case .keyboardDownArrow: CGVector(dx: 0, dy: 1)
    default: nil
    }
  }
  /// A direction anywhere but on a throw. False leaves it to the throw.
  private func steer(_ way: CGVector) -> Bool {
    steer = .zero
    if way == .zero { game.up(.remoteDirection) }
    // a kubb to place takes the directions, while its panel's button keeps the focus
    if choosing, shell.paused || !game.placing {
      if way != .zero { shell.focus.move(dx: Int(way.dx), dy: Int(way.dy)) }
      return true
    }
    guard !shell.paused, game.placing else { return false }
    shell.focus.settle()
    if way != .zero { shell.run { try board.nudgePunishment(by: CGVector(dx: way.dx * 5, dy: way.dy * 5)) } }
    steer = way
    return true
  }
  private var blocked: Bool { shell.busy || presenting }
  private var hearsBack: Bool {
    #if os(tvOS)
    BusyBack.heard(busy: shell.busy, presenting: presenting, over: shell.info.ended)
    #else
    // Back goes home from the end card (`finished`).
    BusyBack.heard(busy: shell.busy, presenting: presenting, over: false)
    #endif
  }

  #if targetEnvironment(macCatalyst)
  /// Tab is a command that comes first, or the system moves its own focus with it.
  override var keyCommands: [UIKeyCommand]? { listening && !presenting ? KeyTab.commands(#selector(tabbed(_:))) : nil }
  @objc private func tabbed(_ key: UIKeyCommand) {
    InputMarks.shared.use(.keys)
    if !blocked, !game.swinging { shell.focus.step(key.modifierFlags.contains(.shift) ? -1 : 1) }
  }
  #endif

  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    guard listening, !presenting else { super.pressesBegan(presses, with: event); return }
    #if targetEnvironment(macCatalyst)
    if presses.contains(where: { $0.key != nil }) { InputMarks.shared.use(.keys) }
    #endif
    for press in presses {
      guard let key = press.key, key.modifierFlags.intersection([.command, .control, .alternate]).isEmpty else {
        super.pressesBegan([press], with: event)
        continue
      }
      // held down, a key repeats: Back and the camera answer the first press only
      if [.keyboardEscape, .keyboardV].contains(key.keyCode), !heldKeys.insert(key.keyCode).inserted { continue }
      if key.keyCode == .keyboardEscape {
        if hearsBack, !shell.paused, game.moments.reading { game.moments.read(false) }
        else if hearsBack, !shell.paused, game.moments.skip() { continue }
        else if hearsBack { shell.backs += 1 }
      } else if blocked {
        super.pressesBegan([press], with: event)
      } else if let way = arrow(press) {
        if !steer(way) {
          shell.focus.clear()
          shell.run { try game.nudge(CGVector(dx: way.dx * 5, dy: way.dy * 5)) }
        }
      } else if key.keyCode == .keyboardV, !choosing, !shell.paused {
        view()
      } else if let step = page(key.keyCode), !choosing, !shell.paused {
        shell.run { try game.step(step, size: bounds.size) }
      } else if let way = stand(key.keyCode), !choosing, !shell.paused {
        shell.run { try game.stand(dx: way.dx * StandPad.keyStep, dy: way.dy * StandPad.keyStep) }
      } else if let (arc, step) = plan(key.keyCode), game.mayAim, !game.swinging, game.lesson == nil, !choosing {
        shell.run { try board.adjustPlan(arc: arc, step: step) }
      } else if let button = self.key(press) {
        if choosing || !game.canThrow { proceed() }
        else if !game.swinging, shell.focus.holds { shell.focus.press() }
        else if !shell.paused { shell.run { try game.down(button, at: press.timestamp) } }
      } else {
        super.pressesBegan([press], with: event)
      }
    }
  }
  #else
  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    guard running else { super.pressesBegan(presses, with: event); return }
    for press in presses {
      if press.key?.keyCode == .keyboardEscape || press.type == .menu { shell.pause(); continue }
      if !shell.paused, !game.moments.card, press.type == .select, game.moments.skip() { continue }
      guard !shell.paused, let button = key(press), game.canThrow else {
        super.pressesBegan([press], with: event)
        continue
      }
      shell.run {
        if button == .remoteDirection {
          let previous = press.type == .leftArrow || press.type == .upArrow
            || press.key?.keyCode == .keyboardLeftArrow || press.key?.keyCode == .keyboardUpArrow
          try game.direction(previous ? -1 : 1, at: press.timestamp, size: bounds.size)
        } else {
          try game.down(button, at: press.timestamp)
        }
      }
    }
  }

  #endif

  override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    for press in presses {
      #if !os(tvOS)
      if let code = press.key?.keyCode { heldKeys.remove(code) }
      if arrow(press) != nil { steer = .zero }
      #endif
      if let button = key(press) { game.up(button) }
      else { super.pressesEnded([press], with: event) }
    }
  }

  private func clearPad() {
    #if !os(tvOS)
    // a stick held as the controller went would aim or walk on for good
    (padAim, padStand) = (.zero, .zero)
    #endif
    if let inputs = pad?.extendedGamepad {
      inputs.buttonA.pressedChangedHandler = nil
      inputs.rightTrigger.pressedChangedHandler = nil
      inputs.buttonX.pressedChangedHandler = nil
      inputs.dpad.valueChangedHandler = nil
      #if !os(tvOS)
      inputs.buttonB.pressedChangedHandler = nil
      inputs.buttonMenu.pressedChangedHandler = nil
      inputs.leftThumbstick.valueChangedHandler = nil
      inputs.rightThumbstick.valueChangedHandler = nil
      for button in [inputs.buttonY, inputs.leftShoulder, inputs.rightShoulder] { button.pressedChangedHandler = nil }
      #endif
    }
    if pad != nil {
      game.up(.controllerA)
      game.up(.rightTrigger)
      game.up(.remoteDirection)
    }
    pad = nil
  }
  private func padUsed(_ device: GCController) {
    #if targetEnvironment(macCatalyst)
    InputMarks.shared.use(InputMarks.family(device))
    #endif
  }
  @objc private func padsChanged() {
    clearPad()
    guard listening, let device = GCController.controllers().first(where: { $0.extendedGamepad != nil }),
      let inputs = device.extendedGamepad else { return }
    pad = device
    let generation = input.generation
    device.handlerQueue = .main
    func bind(_ control: GCControllerButtonInput, _ button: HandThrow.Button) {
      control.pressedChangedHandler = { [weak self, weak device] _, _, down in
        MainActor.assumeIsolated {
          guard let self, let device, self.pad === device, self.input.accepts(generation) else { return }
          #if os(tvOS)
          guard !self.shell.paused else { return }
          #endif
          let time = device.physicalInputProfile.lastEventTimestamp
          guard down else { self.game.up(button); return }
          self.padUsed(device)
          #if !os(tvOS)
          if self.blocked { return }
          if self.choosing || !self.game.canThrow {
            if button == .controllerA { self.proceed() }
            return
          }
          #endif
          if !self.shell.paused { self.shell.run { try self.game.down(button, at: time) } }
        }
      }
    }
    bind(inputs.buttonA, .controllerA)
    bind(inputs.rightTrigger, .rightTrigger)
    // Power's moves, and nothing in another game
    inputs.buttonX.pressedChangedHandler = { [weak self, weak device] _, _, down in
      MainActor.assumeIsolated {
        guard down, let self, let device, self.pad === device, self.input.accepts(generation) else { return }
        #if !os(tvOS)
        guard !self.blocked else { return }
        #endif
        self.padUsed(device)
        self.shell.moves += 1
      }
    }
    #if os(tvOS)
    inputs.dpad.valueChangedHandler = { [weak self, weak device] _, x, y in
      MainActor.assumeIsolated {
        guard let self, let device, self.pad === device, self.input.accepts(generation), !self.shell.paused else { return }
        let time = device.physicalInputProfile.lastEventTimestamp
        let delta = abs(x) > 0.5 ? (x > 0 ? 1 : -1) : abs(y) > 0.5 ? (y > 0 ? -1 : 1) : 0
        self.shell.run { try self.game.direction(delta, at: time, size: self.bounds.size) }
      }
    }
    #else
    for control in [inputs.buttonB, inputs.buttonMenu] {
      control.pressedChangedHandler = { [weak self, weak device] _, _, down in
        MainActor.assumeIsolated {
          guard down, let self, let device, self.pad === device, self.input.accepts(generation),
            self.hearsBack else { return }
          self.shell.backs += 1
        }
      }
    }
    func pressed(_ control: GCControllerButtonInput, _ act: @escaping (HandBoard) -> Void) {
      control.pressedChangedHandler = { [weak self, weak device] _, _, down in
        MainActor.assumeIsolated {
          guard down, let self, let device, self.pad === device, self.input.accepts(generation), !self.blocked,
            !self.choosing, !self.shell.paused else { return }
          self.padUsed(device)
          act(self)
        }
      }
    }
    pressed(inputs.buttonY) { $0.view() }
    pressed(inputs.leftShoulder) { board in board.shell.run { try board.game.step(-1, size: board.bounds.size) } }
    pressed(inputs.rightShoulder) { board in board.shell.run { try board.game.step(1, size: board.bounds.size) } }
    inputs.rightThumbstick.valueChangedHandler = { [weak self, weak device] _, x, y in
      MainActor.assumeIsolated {
        guard let self, let device, self.pad === device, self.input.accepts(generation) else { return }
        let still = hypot(x, y) < 0.35 || self.blocked || self.choosing || self.shell.paused
        self.padStand = still ? .zero : CGVector(dx: Double(x), dy: -Double(y))
        if !still { self.padUsed(device) }
      }
    }
    // The stick aims and moves about, but a nudge of it in a swing is never a press.
    for (input, stick) in [(inputs.dpad, false), (inputs.leftThumbstick, true)] {
      input.valueChangedHandler = { [weak self, weak device] _, x, y in
        MainActor.assumeIsolated {
          guard let self, let device, self.pad === device, self.input.accepts(generation), !self.blocked else { return }
          let aims = stick && !self.choosing && !self.shell.paused && !self.game.placing && hypot(x, y) >= 0.35
          self.padAim = aims ? CGVector(dx: Double(x), dy: -Double(y)) : .zero
          let way = abs(x) > 0.5 ? CGVector(dx: x > 0 ? 1 : -1, dy: 0) : abs(y) > 0.5 ? CGVector(dx: 0, dy: y > 0 ? -1 : 1) : .zero
          guard way != self.crossing[stick, default: .zero] else { return }
          self.crossing[stick] = way
          self.padUsed(device)
          if self.steer(way) { return }
          if stick || self.shell.paused || !self.game.mayAim || self.game.swinging || self.game.lesson != nil { return }
          // the D-pad: up and down pick ARC or TILT, left and right change it
          if way.dy != 0 { InputMarks.shared.arc = way.dy < 0 }
          else if way.dx != 0 { self.shell.run { try self.board.adjustPlan(arc: InputMarks.shared.arc, step: Int(way.dx)) } }
        }
      }
    }
    #endif
  }
}
#endif
