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
  /// The pitch's emotes, whether a hand swings, and how far down the screen the score reaches.
  let layer: @MainActor (PitchEmotes, Bool, CGFloat) -> AnyView

  public init(enabled: @escaping @MainActor () -> Bool, configure: @escaping @MainActor (PitchEmotes) -> Void,
              layer: @escaping @MainActor (PitchEmotes, Bool, CGFloat) -> AnyView) {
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
  /// NEW GAME was pressed over a kept game: the setup shows, and Play takes its place.
  @State private var fresh = false
  /// RESIGN was pressed, and the question stands in the menu's place.
  @State private var resigning = false
  /// The foot of what stands at the top left, in the screen's points.
  @State private var foot: CGFloat = 0
  @State private var report: PitchReport?
  @State private var other = false
  @State private var stayed = false
  @State private var entered = false
  @State private var shop = false
  @State private var history = false
  @State private var buyID: String?
  /// Power's tray of moves, and the move being put on the pitch (PowerTray, PowerAim).
  @State private var pick = PowerPick()
  @State private var waiting: PitchController.Recovery?
  @State private var shell: HandShell
  @State private var shared = false
  @State private var hostAfterLesson = false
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
    let model = HandShell(lag: lag)
    _shell = State(initialValue: model)
    _level = State(initialValue: model.game?.level ?? "easy")
  }

  #endif

  public init(launch: ModeLaunch, emotes: ModeEmoteDisplay? = nil, move: (@MainActor (PitchMove) -> Void)? = nil,
              feedback: Feedback? = nil, strip: Strip? = nil, feel: Feel? = nil) {
    self.launch = launch
    self.emotes = emotes
    self.move = move
    self.feedback = feedback
    self.strip = strip
    self.feel = feel
    let model = HandShell(lag: launch.lag, launch: launch)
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
            lobby(room)
          } else if let room = shell.room, let prompt = shell.info.prompt, waiting != prompt {
            recovery(room, prompt: prompt)
          } else if shop { shopCard(game) }
          else if shell.paused, resigning, offersResign(game) { resign(game) }
          else if shell.paused { pause(game) }
          else { play(game) }
        } else if history, let ledger = shell.ledger {
          ModeHistory(ledger: ledger, close: { history = false }, join: { code in
            history = false
            #if os(tvOS)
            enter(.watch, link: PitchLink(code))
            #else
            enter(.join, link: PitchLink(code))
            #endif
          })
        } else if shared, let local = shell.local {
          sharedSetup(local, game: game)
        } else if let launch, !launch.lesson, startsFresh(game) {
          newGame(game, launch)
        } else {
          setup(game)
        }
      } else {
        Text(gameText("This game needs a newer version of Throwing Wood."))
      }
    }
    .environment(\.handFocus, shell.focus)
    .onChange(of: shell.backs) { _, _ in back() }
    // The presenting Home screen can still be using Park. Match the
    // system status bar to this full-screen venue, including the lesson.
    .preferredColorScheme(shell.game?.venue(selected: mode).darkVenue == true ? .dark : .light)
    .onAppear {
      guard !entered, let launch else { return }
      entered = true
      // of Speed's two games, the one that is waiting
      if mode == .kingrace, let game = shell.game, game.kept(.kingrace) == .none, game.kept(.many) != .none { mode = .many }
      if launch.lesson {
        shell.run { try shell.solo?.begin(.init(mode: .practice, level: level), guide: true) }
      } else if launch.needsProfile, launch.link != nil {
        shared = true // the link's setup says what is missing
      } else if let link = launch.link {
        #if os(tvOS)
        enter(.watch, link: link)
        #else
        enter(link.observe ? .watch : .join, link: link)
        #endif
      } else if launch.friend, shell.local != nil {
        shared = true
      }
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
      } else if hostAfterLesson {
        hostAfterLesson = false
        shell.leave()
        openPitch(.host, code: nil)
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
      else { stayed = true; return }
      shell.request {
        try await destination.verify(api: api)
        guard !Task.isCancelled, shell.room === room, launch.player?.id == room.accountID else { return }
        await room.online.leave()
        guard !Task.isCancelled, shell.room === room, launch.player?.id == room.accountID else { return }
        move(destination)
      }
    }
    .alert(gameText("The others went to play something else"), isPresented: $stayed) { Button("OK") {} }
    .onChange(of: launch?.player?.id) { _, current in
      if current != shell.ledger?.owner { shell.leave(); launch?.exit(false, false) }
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
    .disabled(shell.busy)
    .overlay {
      if shell.busy {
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
          try await shell.local?.api.useHere()
          if let again = shell.retry { shell.retry = nil; try await again() }
        }
      }.accessibilityIdentifier("hand.useHere")
      Button(gameText("Back"), role: .cancel) { shell.retry = nil }
    } message: { Text(ActiveWords.line) }
    .alert(gameText("Error"), isPresented: $shell.failed) {
      Button("OK") {}
    } message: { Text(shell.issue ?? gameText("The game could not be opened or saved. Try again.")) }
    #if os(tvOS)
    .onExitCommand { back() }
    .onPlayPauseCommand {
      guard shell.info.lesson && shell.info.canThrow && !shell.paused else { return }
      shell.run { try shell.game?.finishLesson() }
    }
    #endif
  }

  /// Menu on the remote, Esc on a keyboard, B or Menu on a controller.
  private func back() {
    if shell.busy {
      switch BusyBack.of(room: shell.room != nil, link: launch?.link != nil) {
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
      // One stray key must not close a pitch friends are joining: its Close button does.
      _ = room
      #endif
    }
    else if shell.live { shell.paused ? shell.resume() : shell.pause() }
    else if shared { shared = false }
    else if fresh { fresh = false }
    else { launch?.exit(false, false) }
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
    // the replay and the games stand here until the mode has its Games tab
    var links: [(id: String, name: String, open: () -> Void)] = []
    if game.save(mode).finishedMatch()?.complete == true {
      links.append(("hand.replay", gameText("REPLAY"), { shell.run { try shell.replay(mode) } }))
    }
    if shell.ledger?.signed == true { links.append(("hand.history", GamesWords.title, { history = true })) }
    let shown = HomeMode(id: launch.variant, beta: launch.beta)
    return ModeSetupCard(mode: shown, innings: $innings, links: links, start: { picked, computer in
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
        Text(game.board.versionLabel.text).font(.caption).foregroundStyle(.secondary)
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
        Text(gameText("Your game is waiting")).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        if let brief = game.brief(mode) { Text(brief).accessibilityIdentifier("hand.brief") }
      } else {
      if mode == .kingrace { Text(gameText("Race the other player down your own pitch: five kubbs, then the king.")) }
      if mode == .many { Text(gameText("Face seven bots. Clear kubbs to send them to rivals. Three cracks knock you out.")) }
      if mode == .power {
        Text(gameText("Moves and balance may change."))
        Text(gameText("Every kubb you topple earns power. Spend it on a move for your next baton."))
      }
      if mode == .baseball {
        Text(gameText("Each baseline kubb scores a run. Field kubbs score no runs."))
          .font(.subheadline)
      }
      }
      if kept == .changed || kept == .unread {
        let placing = kept == .changed && game.beganBeforePlacing(mode)
        Text(placing ? gameText("New rules, new game") : gameText("This game cannot go on")).font(.headline)
        Text(placing ? gameText("A field kubb left standing is now placed on the baseline by hand, by the side that defended. The game you had going began under the old rules, so it cannot go on. A new one is a tap away.")
          : kept == .changed ? gameText("\(title) has changed since you started it. Start a new one to play by the rules as they are now.")
          : gameText("The game you had going could not be read on this device. Start a new one."))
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
      if mode != .many && mode.variant == shell.local?.variant && shell.local != nil {
        #if os(tvOS)
        Button(gameText("Watch a pitch")) { shared = true }
          .buttonStyle(HandButton()).accessibilityIdentifier("hand.shared")
        #else
        Button(gameText("Play a friend")) { shared = true }
          .buttonStyle(HandButton()).accessibilityIdentifier("hand.shared")
        #endif
      }
      if let launch, !launch.lesson, mode != .many, launch.store != nil, shell.local == nil {
        Button(gameText("Sign in to play with a friend.")) { launch.exit(false, true) }.buttonStyle(HandButton())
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
      Text(label).font(.subheadline.bold())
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

  private func sharedSetup(_ local: BaseballPlayer, game: HandGame) -> some View {
    HandCard {
      Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
      if launch?.needsProfile == true {
        // a shared pitch takes a player by their profile's name (the web's modes/door.js)
        Text(gameText("No profile yet. Make one so players see your name and king."))
          .accessibilityIdentifier("hand.noProfile")
        if launch?.store != nil {
          Button(gameText("MAKE YOUR PROFILE")) { launch?.exit(false, true) }
            .buttonStyle(HandButton(active: true, main: true)).accessibilityIdentifier("hand.makeProfile")
        }
      } else if let player = local.player {
        if let name = player.card?.name { Text(name).font(.headline) }
        #if !os(tvOS)
        if let previous = local.recent {
          Button(gameText("Resume") + " · " + previous.code.uppercased()) {
            enter(.join, link: previous)
          }.accessibilityIdentifier("hand.shared.resume")
        }
        if launch?.canStart == false {
          Text(RefusalWords.paused)
        } else {
          if mode == .baseball {
            option(gameText("Innings"), id: "innings", values: Array(6...9), selected: $innings) { String($0) }
          }
          if !mode.racing {
          option(gameText("Throw", sense: "heading"), id: "throw", values: ThrowChoice.choices.map(\.id), selected: $level) { id in
            ThrowChoice.choices.first { $0.id == id }?.name ?? id
          }
          }
          Button(gameText("New pitch")) { enter(.host) }
            .buttonStyle(HandButton(active: true, main: true)).accessibilityIdentifier("hand.host")
        }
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
    .task { if launch?.needsProfile != true { shell.request { try await local.refresh() } } }
  }

  private func enter(_ role: BaseballPitch.Role, link: PitchLink? = nil) {
    guard shell.local != nil else { return }
    let code = role == .host ? nil : link ?? JoinCode.read(invite).flatMap(PitchLink.init)
    // Host before creation only. Never delay an invited player, a
    // returning player, a spectator or a group moving to another pitch.
    if launch != nil, HandMilestones.shared.shouldGuidePitch(creating: role == .host, minor: shell.solo?.board.engine.minor) {
      shell.run {
        try shell.solo?.begin(.init(mode: .practice, level: level), guide: true)
        hostAfterLesson = true
      }
      return
    }
    openPitch(role, code: code)
  }

  private func openPitch(_ role: BaseballPitch.Role, code: PitchLink?) {
    guard let local = shell.local else { return }
    shell.request {
      guard role == .host || code != nil else { throw PitchError("no-pitch") }
      guard role != .host || launch?.canStart != false else { throw PitchError.paused }
      let room = try await open(local, role: role, link: code)
      guard !Task.isCancelled else { room.close(); return }
      if let launch {
        guard launch.player?.id == room.accountID else { room.close(); throw PitchError("account-changed") }
        room.online.board.handCounts = .shared
      }
      shell.room = room
      invite = room.online.link.code
      shared = false
    }
  }

  /// The same pitch entered again, as Kubb does after USE HERE: a new room with a new card.
  private func reopen(_ room: BaseballPitch, useHere: Bool = false) {
    guard let local = shell.local else { return }
    let link = room.online.link
    shell.request {
      if useHere { try await local.api.useHere() }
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

  private func open(_ local: BaseballPlayer, role: BaseballPitch.Role, link: PitchLink?) async throws -> BaseballPitch {
    // A watcher moved to a new pitch can arrive before its first player.
    // Retry an empty room briefly, keeping the observer role on every join.
    for attempt in 1...12 {
      do {
        let supportsMoves = move != nil
        return try await local.open(role, link: link, innings: innings, level: level, lag: shell.lag) { [weak shell] pitch in
          emotes?.prepare(pitch.emotes)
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
    guard let launch, launch.player != nil, move != nil, shell.info.canMove else { return [] }
    return ["kubb", "baseball", "speed", "power"].filter {
      $0 != launch.variant && ($0 == "kubb" || launch.access.offers($0))
    }
  }

  @ViewBuilder private var switchButton: some View {
    if !destinations.isEmpty {
      Button(gameText("Play something else")) { other = true }
        .accessibilityIdentifier("hand.other").buttonStyle(HandButton())
    }
  }

  private func changeGame(_ room: BaseballPitch) -> some View {
    HandCard {
      Text(gameText("Play something else")).font(.title.bold()).accessibilityAddTraits(.isHeader)
      Text(gameText("Everyone here comes along."))
      ForEach(destinations, id: \.self) { id in
        Button(id == "kubb" ? "Kubb" : ModeLaunch.title(id)) {
          shell.request {
            guard destinations.contains(id), let launch, let api = launch.client,
                  let move, room.accountID == launch.player?.id else { throw PitchError("variant") }
            let target: PitchMove
            do { target = try await room.online.move(to: id == "kubb" ? nil : id, api: api) }
            catch let issue as PitchError where issue.code == "slow-down" { throw issue }
            catch { throw PitchError("move-refused") }
            guard !Task.isCancelled, shell.room === room, room.accountID == launch.player?.id else { return }
            await room.online.leave()
            guard !Task.isCancelled, shell.room === room, room.accountID == launch.player?.id else { return }
            move(target)
          }
        }.accessibilityIdentifier("hand.other." + id).buttonStyle(HandButton())
      }
      if shell.busy { Text(gameText("Taking everyone there…")) }
      Button(gameText("Back")) { other = false }.buttonStyle(HandButton())
    }
  }

  private func lobby(_ room: BaseballPitch) -> some View {
    HandCard {
      Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
      switch room.online.stage {
      case .connecting, .reconnecting:
        Text(gameText("Reconnecting…"))
      case .lobby:
        if mode == .baseball { Text(ScreenWords.shared.label("\(room.innings) innings")) }
        Text(room.online.link.code.uppercased()).font(.title2.monospaced().bold())
          .accessibilityIdentifier("hand.invite")
        switchButton
        if let blocked = room.online.engineLine {
          Text(blocked)
        } else if room.refused {
          Text(room.refusal ?? gameText("Could not start the match."))
          Button(gameText("Try again")) { shell.request { try await room.start() } }
        } else if let name = room.waitingFor {
          Text(gameText("Waiting for \(name)"))
          Text(gameText("The race starts when you are both here."))
        } else {
          Text(room.online.observing ? gameText("Waiting for players") : gameText("Waiting for a friend"))
        }
        #if !os(tvOS)
        if !room.online.observing, let local = shell.local {
          ShareLink(item: local.invitation(room.online.link), subject: Text(shell.words.message("sharePitch.modeTitle")),
                    message: Text(String.localizedStringWithFormat(shell.words.message("sharePitch.modeMessage"), title))) {
            Label(local.playPort == nil ? gameText("Share") : shell.words.message("sharePitch.modeShare"),
                  systemImage: "square.and.arrow.up")
          }.accessibilityIdentifier("hand.share")
        }
        #endif
      case .update: Text(gameText("This game needs a newer version of Throwing Wood."))
      case .elsewhere:
        Text(ActiveWords.title).font(.title2.bold())
        Text(ActiveWords.line)
        Button(ActiveWords.useHere) { reopen(room, useHere: true) }.accessibilityIdentifier("hand.useHere")
      default:
        Text(room.online.pitch.finalError.flatMap(RefusalWords.join) ?? gameText("Could not open this pitch"))
        if room.online.stage == .unreachable || room.online.stage == .replaced {
          Button(gameText("Try again")) { reopen(room) }
        }
      }
      Button(gameText("Close")) { shell.leave() }.accessibilityIdentifier("hand.close")
    }
    .buttonStyle(HandButton())
  }

  private func playback(_ replay: SoloReplay) -> some View {
    VStack {
      HStack {
        Text(replay.info.differs ? SoloReplay.differs : replay.info.count)
          .font(.headline).padding(10).foregroundStyle(.white).background(.black.opacity(0.8))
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
        Button { replay.nextSpeed() } label: { Text(verbatim: String(Int(replay.speed))) + TimesSign.text }
      }.frame(maxWidth: 490 * HandScale.of)
    }.padding(12).buttonStyle(HandButton())
  }

  private func recovery(_ room: BaseballPitch, prompt: PitchController.Recovery) -> some View {
    HandCard {
      switch prompt {
      case .overdue(_, _, let side):
        let name = room.online.sideName(side)
        Text(gameText("\(name) has not thrown for a week")).font(.title.bold()).accessibilityAddTraits(.isHeader)
        Text(gameText("You can keep waiting, or end the game now. It counts as a win for you, as if \(name) had resigned."))
        Button(gameText("WAIT")) { waiting = prompt }.buttonStyle(HandButton())
        Button(gameText("END THE GAME")) { shell.run { try room.recover(prompt) } }
          .buttonStyle(HandButton(active: true)).accessibilityIdentifier("hand.claim")
      case .lost:
        Text(gameText("Opening throw lost")).font(.title.bold()).accessibilityAddTraits(.isHeader)
        Text(gameText("Return to the lobby and start a new game. This game won’t count."))
        Button(gameText("Back to lobby")) { shell.run { try room.recover(prompt) } }.buttonStyle(HandButton(active: true, main: true))
        Button(gameText("Home")) { shell.leave(); launch?.exit(false, false) }.buttonStyle(HandButton())
      }
    }
  }

  private func pause(_ game: HandGame) -> some View {
    HandCard {
      Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
      Button(gameText("Continue")) { shell.resume() }.buttonStyle(HandButton(active: true, main: true))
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
      Button(gameText("Close")) {
        shell.leave()
        launch?.exit(false, false)
      }.buttonStyle(HandButton()).accessibilityIdentifier("hand.close")
      if offersResign(game) {
        Button(gameText("RESIGN")) { resigning = true }
          .buttonStyle(HandButton()).disabled(!shell.info.resign).accessibilityIdentifier("hand.resign")
      }
    }
  }

  private func offersResign(_ game: HandGame) -> Bool {
    game.board.need != nil && game.board.need?.kind != "over" && shell.room?.offersResign != false
  }

  /// RESIGN asks first, in the menu's own place (the web's src/ui/menu.js `askResign`), so a
  /// race against the computer stays held and a shared pitch's game goes on behind it.
  private func resign(_ game: HandGame) -> some View {
    HandCard {
      Text(gameText("Resign this game?")).font(.title.bold()).accessibilityAddTraits(.isHeader)
      Text(gameText("This cannot be undone."))
      Button(gameText("KEEP PLAYING")) { shell.resume() }
        .buttonStyle(HandButton(active: true, main: true)).accessibilityIdentifier("hand.resign.no")
      Button(gameText("RESIGN")) {
        shell.run {
          if let room = shell.room { try room.resign() }
          else if game.race != nil { try game.clock.resign(game: game, side: "A") }
          else { try game.board.resign() }
          shell.resume()
        }
      }.buttonStyle(HandButton()).disabled(!shell.info.resign).accessibilityIdentifier("hand.resign.yes")
    }
  }

  private func shopCard(_ game: HandGame) -> some View {
    let side = shell.room?.side ?? "A"
    return HandCard {
      Text(gameText("Power") + "  ⚡ \(game.power?.power[side] ?? 0)").font(.title.bold()).accessibilityAddTraits(.isHeader)
      ForEach(game.power?.moves ?? []) { move in
        let label = ScreenWords.shared.label(move.name)
        Button {
          if move.targets != nil { buyID = buyID == move.id ? nil : move.id }
          else { purchase(game, move.id) }
        } label: {
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              Text(label).font(.headline)
              Spacer()
              Text("⚡ \(move.cost)").monospacedDigit()
            }
            Text(ScreenWords.shared.label(move.words)).font(.caption)
            if !move.ok {
              Text(PowerMoves.note(move, have: game.power?.power[side] ?? 0, can: true)).font(.subheadline.bold())
                .accessibilityIdentifier("hand.why." + move.id)
            }
          }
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
            Text(gameText("Choose a spot in your half.")).font(.headline)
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
    if pick.aiming {
      PowerAim(game: game, pick: pick, top: foot, done: { shell.refresh() }, mark: mark).environment(\.handCard, true)
    } else {
      PowerLayer(
        power: power, me: shell.room?.side ?? "A", can: game.canSpend, pick: pick, foot: foot, game: game,
        open: { if listed { shell.pause(); shop = true } else { pick.show(game) } },
        bought: { id in purchase(game, id) }, mark: mark
      ).environment(\.handCard, pick.open)
    }
  }
  #endif

  private func play(_ game: HandGame) -> some View {
    let info = shell.info
    return ZStack {
      #if !os(tvOS)
      if let race = info.race, !info.ended, !info.lesson {
        GeometryReader { area in
          RaceCount(race: race, clock: { game.clock.ms }).position(x: area.size.width / 2, y: area.size.height * 0.36)
        }.allowsHitTesting(false)
      }
      #endif
      if !info.ended, !info.lesson, !shell.calls.isEmpty {
        GeometryReader { area in
          ForEach(shell.calls) { call in
            RaceCallWords(call: call, reduced: reduced)
              .position(x: area.size.width / 2, y: call.mine ? area.size.height * 0.27 : 178)
          }
        }.allowsHitTesting(false)
      }
      VStack(spacing: 4) {
        HStack(alignment: .top, spacing: 8) {
          HandHeader(info: info, short: shell.size.height < 640, room: shell.size.width - 96, clock: { game.clock.ms }, play: game.clock.many, strip: strip)
            .environment(\.racePage, shell.size)
            .accessibilityIdentifier("hand.status")
            .allowsHitTesting(false)
            // away under a card that says it all, as on the web
            .opacity(info.drawn && info.ended ? 0 : 1)
            .accessibilityHidden(info.drawn && info.ended)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { shell.header = $0; foot = $0.maxY }
          Spacer(minLength: 0)
          Button { shell.pause() } label: {
            #if os(tvOS)
            Image(systemName: "chevron.backward.circle")
            #else
            Image(systemName: "pause.fill")
            #endif
          }
            .buttonStyle(HandButton())
            .frame(width: 56)
            .accessibilityLabel(gameText("Menu"))
            .accessibilityIdentifier("hand.menu")
            #if os(tvOS)
            // A disabled button keeps the focus, and the board cannot take it from there:
            // Select would throw nothing. One that goes away gives it up, so this is another
            // button once a throw is ready, and once a card or other buttons ask something:
            // those lie out of the arrows' reach from here. The remote's own Menu still pauses.
            .disabled(info.asks)
            .id(info.canThrow || info.asks)
            #endif
        }
        Spacer()
        if !info.swinging {
          HStack(spacing: 6) {
            if info.lesson && info.canThrow {
              #if os(tvOS)
              Label(shell.words.message("timedHand.skip"), systemImage: "playpause.fill")
                .padding(8).background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(.white)
              #else
              Button(shell.words.message("timedHand.skip")) { shell.run { try game.finishLesson() } }
                .frame(maxWidth: 150)
                .accessibilityIdentifier("hand.skipLesson")
              if game.fumbles >= 2 && game.lesson == .repeatField {
                Button(shell.words.message("timedHand.again")) { shell.run { try game.guideAgain() } }
              }
              #endif
            } else if info.bot {
              Button(CpuSpeed.label(game.board.cpuSpeed)) {
                game.board.cpuSpeed = CpuSpeed.next(after: game.board.cpuSpeed)
                CpuSpeed.keep(game.board.cpuSpeed, in: game.defaults)
                shell.refresh()
              }
              Button(gameText("SKIP")) { shell.run { try game.board.skipComputer() } }
                .accessibilityIdentifier("hand.skipBot")
            } else if info.raising {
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
            } else if let place = info.place {
              PlaceCard(team: info.names[place.side] ?? "", left: place.left) { shell.run { try game.place() } }
            } else if info.punish {
              Button(gameText("PLACE")) { shell.run { try game.place() } }
            } else if info.canThrow {
              Button { stepAim(game, -1) } label: {
                Image(systemName: "chevron.left")
              }.accessibilityLabel(gameText("Aim left"))
              Button { stepAim(game, 1) } label: {
                Image(systemName: "chevron.right")
              }.accessibilityLabel(gameText("Aim right"))
            }
            Spacer(minLength: info.canThrow ? HandScale.button.width + 6 : 0)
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
      #if os(tvOS)
      if let race = game.race, race.phase == "countdown" {
        Text(String(max(1, (-game.clock.ms + 999) / 1000))).font(.system(size: 82, weight: .black))
          .monospacedDigit().foregroundStyle(.white).shadow(radius: 6)
          .accessibilityIdentifier("hand.countdown")
      }
      #endif
      if info.choose {
        BaseballChoice { first in shell.run { try game.bat(first: first) } }
      } else if info.score != nil, !info.lesson {
        BaseballOverlay(moments: game.moments, need: game.board.need, names: info.names)
      }
      if info.ended {
        HandCard {
          if let score = info.score {
            Text(score.innings == 6 ? gameText("Final · Baseball Kubb") : gameText("Final · Baseball Kubb · \(score.innings) innings"))
              .font(.footnote.bold())
          }
          Text(info.title).font(.title.bold()).accessibilityAddTraits(.isHeader).accessibilityIdentifier("hand.endTitle")
          if let detail = info.detail { Text(detail).fixedSize(horizontal: false, vertical: true) }
          if let score = info.score {
            BaseballFinal(score: score, names: info.names, winner: game.board.need?.winner?.winner)
          }
          if let power = game.power, power.totals != nil {
            PowerFinal(power: power, me: shell.room == nil ? "A" : shell.room?.side, names: info.names)
          }
          #if os(tvOS)
          if let race = game.race {
            Text(gameText("Final standings")).font(.headline)
            ForEach(Array((race.order ?? []).enumerated()), id: \.element) { i, id in
              if let lane = race.lanes[id] {
                HStack {
                  Text("\(i + 1). " + lane.shownName).bold(id == race.lane)
                  Spacer()
                  if let cracks = lane.cracks { Text(gameText("Cracks") + " \(cracks)") }
                  else { Text(lane.time.map { RaceClock.shown($0) } ?? "\(race.kubbs - lane.left)/\(race.kubbs)") }
                }
              }
            }
          }
          #else
          if let race = info.race {
            RaceFinal(race: race, me: info.lane, best: shell.best, placed: shell.placed, early: info.early)
            if info.early {
              Text(shell.waiting ? gameText("Finishing the race…") : gameText("The others finish the race."))
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("hand.finishing")
            }
          }
          #endif
          if let payment = shell.payment { Text(payment).font(.subheadline.bold()) }
          if let guest = shell.guest {
            Text(guest).font(.subheadline.bold())
            Button(gameText("SIGN IN")) { shell.leave(); launch?.exit(false, true) }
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
          Button(gameText("Home")) { shell.once { shell.leave(); launch?.exit(false, false) } }
            .disabled(shell.waiting)
            .buttonStyle(HandButton(active: shell.room == nil && !again, main: shell.room == nil && !again))
        }
      }
      if let emotes, !info.lesson, launch?.player != nil {
        let current = shell.room?.online.emotes ?? shell.soloEmotes
        Group {
          if current.on { emotes.layer(current, info.swinging, foot) }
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
      #if !os(tvOS)
      // over the rest: the open tray's shade takes the pitch's touches, an aimed move the screen's
      if let power = game.power, !info.lesson, !info.over { meters(game, power) }
      #endif
    }
  }
}

private struct ModeHistory: View {
  let ledger: ModeLedger
  let close: () -> Void
  let join: (String) -> Void
  @State private var rows: [ModeEntry] = []
  @State private var next: String?
  @State private var allowance: String?
  @State private var waiting = true
  @State private var failed = false
  var body: some View {
    HandCard {
      Text(ledger.launch.title + " · " + GamesWords.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
      if let allowance { Text(allowance) }
      Button(gameText("Back"), action: close).buttonStyle(HandButton())
      ForEach(rows) { item in
        VStack(alignment: .leading, spacing: 5) {
          Text(item.pitch ?? (item.game == "many" ? "Kubb 99" : ledger.launch.title)).font(.headline)
          Text(([item.result] + item.people).joined(separator: " · "))
          Text(item.at, style: .date).font(.caption)
          if let line = item.payment { Text(line).font(.subheadline.bold()) }
          if let time = item.time { Text(RaceClock.shown(time)).monospacedDigit() }
          if let code = item.code {
            if item.over {
              #if !os(tvOS)
              if let n = item.n, n > 0 { Link(gameText("REPLAY"), destination: PitchLink.replayURL(code: code, n: n)) }
              #endif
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
          .foregroundStyle(.black)
          .environment(\.colorScheme, .light)
          .padding(18)
          .background(RoundedRectangle(cornerRadius: 10).fill(handPaper)
            .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 4))
          .overlay(RoundedRectangle(cornerRadius: 10).stroke(.black, lineWidth: 3))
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
    .foregroundStyle(.black)
    .environment(\.colorScheme, .light)
    .padding(14)
    .background(RoundedRectangle(cornerRadius: 10).fill(handPaper)
      .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 4))
    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.black, lineWidth: 3))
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

private var handPaper: Color { Color(red: 0.99, green: 0.97, blue: 0.91) }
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
  /// Thick black with a light line round it: one or the other shows on yellow, on cream and
  /// on a dark scene.
  private lazy var halo: CALayer = {
    let line = CALayer()
    line.borderColor = UIColor.white.cgColor
    line.borderWidth = 3
    line.cornerRadius = 10
    layer.addSublayer(line)
    return line
  }()
  var chosen = false {
    didSet {
      layer.borderColor = UIColor.black.cgColor
      layer.cornerRadius = 7
      layer.borderWidth = chosen ? 5 : 0
      halo.isHidden = !chosen
    }
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    halo.frame = bounds.insetBy(dx: -3, dy: -3)
    halo.isHidden = !chosen
  }
  var rect: CGRect { convert(bounds, to: nil) }
}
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
    guard let i = FocusStep.next(from: current?.rect, in: targets.map(\.rect), dx: dx, dy: dy) else { return }
    choose(targets[i])
  }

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
  #if os(tvOS)
  @Environment(\.isFocused) private var focused
  #else
  private let focused = false
  #endif
  var body: some View {
    label
      .font(.custom("LondrinaSolid-Black", size: 21 * HandScale.of, relativeTo: .headline))
      .multilineTextAlignment(.center)
      .minimumScaleFactor(0.78)
      .foregroundStyle(.black)
      .padding(.horizontal, 6)
      .frame(maxWidth: .infinity, minHeight: 48 * HandScale.of)
      .background(active ? Color(red: 1, green: 0.76, blue: 0.12) : handPaper,
                  in: RoundedRectangle(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black, lineWidth: 2.5))
      .background(RoundedRectangle(cornerRadius: 6).fill(.black).offset(y: pressed ? 0 : 2))
      .offset(y: pressed ? 2 : 0)
      // round the button, not over it: a row with two lines of words fills it to the edge
      .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.black, lineWidth: focused ? 5 : 0).padding(-4))
      .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white, lineWidth: focused ? 3 : 0).padding(-7))
      // after the outline, so that it grows with the button
      .scaleEffect(focused ? 1.02 : 1)
      .contentShape(Rectangle())
  }
}

/// What stands at the top of the pitch: a mode's own score, else the words.
private struct HandHeader: View {
  let info: HandInfo
  let short: Bool
  let room: CGFloat
  let clock: @MainActor () -> Int
  var play: ManyPlay?
  var strip: ModeGameView.Strip?
  var body: some View {
    #if !os(tvOS)
    if let board = info.strip, let strip, !info.lesson {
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
      BaseballHeader(score: score, status: info.title, note: info.detail, first: info.first, names: info.names, short: short)
    } else if let race = info.race, !info.lesson {
      RaceHeader(race: race, me: info.lane, note: info.away, short: short, room: room, play: play, clock: clock)
    } else { plain }
    #else
    plain
    #endif
  }
  private var plain: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(info.title).font(.headline)
      if let detail = info.detail { Text(detail).font(.subheadline) }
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
  /// Power's score in Kubb's own strip, and a line under it: the move bought, who is away.
  var strip: ModeStrip?
  var note: String?
  /// A race as the screen may tell it, this device's lane, and who is away.
  var race: RaceScore?
  var lane: String?
  var away: String?
  /// A mode's own header stands over the pitch.
  var drawn: Bool {
    #if os(tvOS)
    false
    #else
    !lesson && (score != nil || race != nil || strip != nil)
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
  var live = false, canThrow = false, swinging = false, lesson = false
  var bot = false, raising = false, punish = false, choose = false, over = false
  /// Baseball's card between halves is up, or one of its words.
  var card = false, held = false
  var speed = 1, misses = 0, rematch = false, canMove = false
  var resign = false
}

@MainActor @Observable private final class HandShell {
  let launch: ModeLaunch?
  let solo: HandGame?
  let local: BaseballPlayer?
  let lag: TimeInterval
  let soloEmotes = PitchEmotes()
  /// Where the header stands on the screen; the board draws its map under it.
  @ObservationIgnored var header = CGRect.zero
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
    best = RaceBest.keep(race.lanes[lane]?.time, in: game.defaults)
  }
  /// Kubb's strip for a mode's match: yours at the left, else Team A, and in the pill whose
  /// throw it is and where the turn stands (the words Kubb's own header says).
  private func strip(_ game: HandGame, names: [String: String]) -> ModeStrip? {
    guard let need = game.board.need else { return nil }
    let board = game.board, people = room?.online.endSides().people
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
    let at: String? = switch need.kind {
    case "over", "togo": nil
    default: need.side
    }
    let who = at.map { $0 == me ? us : them }
    strip.pillName = who?.name ?? ""
    strip.pillFace = room == nil ? nil : who?.face
    let line = if need.kind == "togo" { board.togoToThrow ? TogoWords.yours : TogoWords.header }
      else if let r = board.engineRaising { HeaderWords.engineRaise(turn: need.turn ?? 1, k: r.k, of: r.of, placed: r.placed) }
      else if let raise = HeaderWords.handRaise(need) { raise.line }
      else {
        HeaderWords.line(turn: need.turn ?? 1, n: need.setup?.n, of: need.setup?.of, projectile: need.setup?.projectile,
                         watching: false, at: need.kind == "throw" ? board.railAt : nil)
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
  var payment: String?
  /// A guest's end card: what signing in keeps (ModeLedger.guest).
  var guest: String?
  private var receipt: UUID?
  private var activeReceipt: Task<Void, Never>?

  func replay(_ mode: HandGame.Mode) throws {
    guard let solo, !solo.active, let match = solo.save(mode).finishedMatch() else { return }
    let player = try SoloReplay(match: match, appVersion: version, catalog: .development())
    replaying = try HandGame(appVersion: version, defaults: solo.defaults, directory: solo.directory, replay: player)
  }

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
  var live: Bool { info.live }
  @ObservationIgnored var size = CGSize.zero
  @ObservationIgnored let focus = HandFocus()
  /// Counts the times a key or a controller asked to go back.
  var backs = 0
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
      if let account = launch.client, let player = launch.player, !launch.lesson {
        local = BaseballPlayer(socket: launch.socket, account: player, api: account,
                               variant: launch.variant, defaults: defaults)
      } else { local = nil }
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
        case "move-refused": issue = gameText("That did not work. Try again in a moment.")
        case "slow-down": issue = gameText("You have made a lot of games just now. Try again in a while.")
        case "no-pitch": issue = JoinWords.wrong
        case "variant": issue = gameText("This one is not open yet")
        case "version": issue = gameText("This game needs a newer version of Throwing Wood.")
        case "start-refused": issue = room?.refusal ?? gameText("Could not start the match.")
        case "join", "options": issue = gameText("Could not open this pitch")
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
    activeReceipt?.cancel()
    payment = nil
    receipt = nil
    if let replaying {
      try? replaying.close()
      self.replaying = nil
      refresh()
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
    room?.checkWaiting()
    launch?.room.code = room?.online.link.code
    state.prompt = room?.recovery
    state.resign = room?.mayResign ?? true
    state.canMove = room?.online.mayMove == true
    state.swinging = game.swinging
    state.canThrow = game.canThrow
    state.step = game.hand?.step ?? .throw
    state.hint = game.cue(at: CACurrentMediaTime(), words: words) ?? ""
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
                            names: ["A": room.online.sideName("A"), "B": room.online.sideName("B")])
      }
      if state.rematch && !finished {
        OnlineGames.ended(code: room.online.link.code, n: n, winner: board.need?.winner?.winner)
      }
    }
    if !state.live || !state.over {
      finished = false
      if payment != nil { payment = nil; receipt = nil }
      if guest != nil { guest = nil }
      verdict = .stands
      holding?.cancel()
    }
    if game.replay == nil, (room == nil ? state.over : state.rematch && room?.side != nil), let launch, !finished {
      finished = true
      launch.access.finished()
      HandMilestones.shared.finished()
      guest = ledger?.guest(game)
      if let ledger, ledger.signed, game.current?.mode.variant != nil {
        let pending = room == nil ? ledger.reserve(game) : nil
        let key = UUID(), code = room?.online.link.code, number = room?.online.controller.matchNumber
        receipt = key
        payment = gameText("Counting your chips…")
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
          self?.payment = line
        }
      }
    }
    state.choose = game.choosing
    state.bot = board.computerTurn && !state.held
    state.speed = board.cpuSpeed
    state.misses = game.fumbles
    state.raising = game.raising
    state.punish = game.placing
    state.place = game.placing ? board.placeAsked : nil
    if let race = game.race {
      state.lane = room == nil ? race.lane ?? "A" : room?.side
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
        state.names[side] = room?.online.sideName(side)
          ?? SeatWords.shown(board.need?.teams?[side] ?? (side == "A" ? gameText("You") : "Computer"),
                             level: game.current?.computer)
      }
    }
    let baseball = state.score.map { score in
      BaseballWords(score: score) { [names = state.names] in names[$0] ?? "" }
    }
    if state.lesson {
      state.title = words.message(game.lesson == .guided ? "timedHand.guided" : "timedHand.field")
      state.detail = game.lesson == .guided ? words.message("timedHand.field") : nil
    } else if state.over {
      if let room, let winner = board.need?.winner?.winner {
        state.title = gameText("\(room.online.sideName(winner)) wins")
      } else { state.title = board.need?.winner?.winner == "A" ? gameText("You won") : gameText("You lost") }
      if let baseball, let winner = board.need?.winner?.winner {
        (state.title, state.detail) = baseball.finish(winner: winner, me: room == nil ? "A" : room?.side)
      }
      if let race = game.race {
        (state.title, state.detail) = race.headline(winner: board.need?.winner?.winner, me: state.lane)
      }
      if let said = verdict.words { (state.title, state.detail) = (said.title, said.detail) }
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
        state.title = room.online.observing ? gameText("Watching") : gameText("Waiting for the others")
      } else { state.title = baseball?.status(board.need) ?? gameText("Your throw to go: at the king") }
      #if os(tvOS)
      if let score = game.score {
        state.detail = "Baseball Kubb · " + ScreenWords.shared.label("\(score.innings) innings") + " · 0–0"
      } else { state.detail = "Kubb" }
      #else
      if baseball == nil { state.detail = "Kubb" }
      #endif
    } else if let baseball, let score = state.score {
      #if os(tvOS)
      let a = score.line["A"]?.R ?? 0, b = score.line["B"]?.R ?? 0
      let half = score.half == "top" ? gameText("Top") : gameText("Bottom")
      let left = room?.online.sideName("A") ?? gameText("You")
      let right = room?.online.sideName("B") ?? gameText("Bot")
      state.title = "\(half) \(score.inning)/\(score.innings)  ·  \(left) \(a) – \(b) \(right)"
      let unit = gameText(score.unlimited != true && score.batonsLeft == 1 ? "baton" : "batons")
      state.detail = TurnWords.of(room: room?.online.turnLabel, bot: state.bot) + " · "
        + (score.unlimited == true ? "∞" : String(score.batonsLeft)) + " " + unit
        + " · " + gameText("Strikes") + " \(score.strikes)/3"
      if score.phase == "place" { state.detail = baseball.status(board.need) }
      if let first = baseball.firstLine(board.need) { state.detail! += "\n" + first }
      if score.unlimited == true { state.detail! += "\n" + gameText("The last inning never runs dry: batons keep coming until three strikes.") }
      #else
      state.title = baseball.status(board.need)
      state.first = baseball.firstLine(board.need)
      if score.phase == "choose", !game.choosing {
        state.detail = gameText("\(state.names[score.chooser ?? "A"] ?? "") is choosing to bat first or last.")
      }
      #endif
    } else if board.need == nil {
      state.title = gameText("Practice")
    } else {
      state.title = TurnWords.of(room: room?.online.turnLabel, bot: state.bot)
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
    if let power = game.power, !state.lesson {
      if state.over {
        let winner = board.need?.winner?.winner
        state.title = winner == nil ? gameText("Game over") : winner == (room == nil ? "A" : room?.side)
          ? gameText("You win") : gameText("\(state.names[winner ?? ""] ?? "") wins")
        state.detail = PowerWords.how(board.need?.lines, said: board.need?.teams ?? [:]) { [names = state.names] in names[$0] ?? "" }
      }
      state.strip = strip(game, names: state.names)
      state.note = [power.moves.first { $0.id == power.armed }.map { ScreenWords.shared.label($0.name) }, room?.awayLine]
        .compactMap { $0 }.joined(separator: " · ")
      if state.over || state.note?.isEmpty == true { state.note = nil }
    }
    if !state.over, let away = room?.awayLine {
      state.detail = [state.detail, away].compactMap { $0 }.joined(separator: "\n")
      state.away = away
    } else if !state.over, state.race?.computersOnly == true { state.away = gameText("Finishing the race…") }
    if state != info { info = state }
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
  private var last: TimeInterval?
  private var selection = HandGame.Mode.kubb
  private let input = HandInputCycle()
  private var running = false
  private var listening: Bool { input.running }
  private var aiming: UITouch?
  private var press = PitchPress.aim
  private var pressedAt = CGPoint.zero, dragged = false
  /// A direction held while a punishment kubb is placed, and the last one a card had.
  private var steer = CGVector.zero, crossing: [Bool: CGVector] = [:]
  private var throwing: UITouch?
  private var pad: GCController?
  private var voiceCue: String?
  /// Toppling the king (KingMoment): the picture shakes, KING! over it.
  private var king = KingMoment.Clock()
  private let kingWord = KingWordView()
  private var safe: ScreenInsets {
    ScreenInsets(top: safeAreaInsets.top, left: safeAreaInsets.left, bottom: safeAreaInsets.bottom, right: safeAreaInsets.right)
  }
  private var button: CGRect { ThrowHud.throwButton(size: bounds.size, safe: safe, button: HandScale.button) }
  private var board: PitchSession { game.board }

  init(shell: HandShell, game: HandGame) {
    self.shell = shell
    self.game = game
    super.init(frame: .zero)
    #if !os(tvOS)
    isMultipleTouchEnabled = true
    #endif
    backgroundColor = .black
    isAccessibilityElement = false
    addSubview(kingWord)
    NotificationCenter.default.addObserver(self, selector: #selector(padsChanged), name: .GCControllerDidConnect, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(padsChanged), name: .GCControllerDidDisconnect, object: nil)
  }

  required init?(coder: NSCoder) { nil }
  override var canBecomeFirstResponder: Bool { listening }
  #if os(tvOS)
  override var canBecomeFocused: Bool { running && game.canThrow }

  /// UIKit leaves the focus where it is when `canBecomeFocused` turns false: it moves only
  /// when an update is asked for, and from a board as large as the screen no arrow leads to
  /// a button on it. So when something else is to be pressed the board asks. Through a
  /// baton's flight it keeps the focus, or a spare press of Select would open Menu.
  private func letGo() {
    guard isFocused, !canBecomeFocused, shell.info.asks || shell.paused || !shell.live else { return }
    let owner = sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UIViewController }.first
    guard let owner else { return }
    UIFocusSystem.focusSystem(for: self)?.requestFocusUpdate(to: owner)
  }
  #endif

  func update(selection: HandGame.Mode, running: Bool, listening: Bool) {
    self.selection = selection
    setNeedsDisplay()
    #if os(tvOS)
    if running && game.canThrow && !isFocused { setNeedsFocusUpdate() }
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
    steer = .zero
    showKing()
  }
  private func release() {
    clearPad()
    steer = .zero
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
    setNeedsDisplay()
  }
  @objc private func drawTick(_ link: CADisplayLink) {
    let now = link.timestamp
    let delta = now - (last ?? now - 1.0 / 60)
    last = now
    guard running && (!shell.paused || shell.room != nil) else { return }
    shell.run {
      if steer != .zero, game.placing {
        try board.nudgePunishment(by: CGVector(dx: steer.dx * 120 * delta, dy: steer.dy * 120 * delta))
      }
      try game.tick(dt: delta, at: now)
    }
    showKing()
    #if os(tvOS)
    letGo()
    #endif
    setNeedsDisplay()
  }

  private func showKing() {
    let now = CACurrentMediaTime(), open = running && !shell.paused
    king.sync(count: board.kingMoments, now: now, visible: open && window != nil)
    kingWord.show(open ? king.word(now: now, reduced: board.reduceMotion) : nil, in: bounds.size, skin: SceneSkin.of(board.scene.look))
  }

  override func draw(_ rect: CGRect) {
    guard let c = UIGraphicsGetCurrentContext() else { return }
    let now = CACurrentMediaTime()
    let scene = game.picture(selected: selection, aiming: running && !shell.paused)
    king.shaken(c, size: bounds.size, now: now, reduced: board.reduceMotion) {
      PitchRenderer.draw(in: c, size: bounds.size, camera: board.shownCamera, scene: scene,
                         effects: board.effects, time: board.lookTime, reduced: board.reduceMotion, scenery: true)
    }
    if running && !shell.paused && game.raising { drawEnds(in: c) }
    guard running && !shell.paused && game.canThrow else { return }
    // Keep a full-pitch reference next to the zoomed aim. The hand still
    // covers only the lower third, away from the selected baseline.
    if game.lesson == nil {
      let w = min(78, bounds.width * 0.16, bounds.height * 0.145)
      let x = bounds.width - safe.right - w - 14
      // under the menu, and under the score where that reaches over to it
      let header = convert(shell.header, from: nil)
      let y = max(safe.top + 85, header.maxX + 8 > x ? header.maxY + 10 : 0)
      let rect = CGRect(x: x, y: y, width: w, height: w * 1.6)
      if rect.maxY < bounds.height - safe.bottom - 98 { scene.drawMap(in: c, rect: rect) }
    }
    let words = shell.words
    let picture = game.hand?.frame(at: now)
    let box = HandOverlay.bounds(size: bounds.size, safe: safe, button: HandScale.button)
    HandOverlay.draw(in: c, bounds: box, frame: picture, piece: board.projectile == "kubb" ? .kubb : .baton,
                     words: words, reduceMotion: board.reduceMotion)
    let label = words.button(game.hand?.step ?? .throw)
    let hint = game.cue(at: now, words: words)
    if hint != voiceCue, let hint { HandSpeech.post(cue: hint, swinging: picture != nil) }
    voiceCue = hint
    // the lag's own words are "Play ball!" and the line under it
    let tip = picture == nil && !shell.lagPlayed ? board.result?.headline ?? hint : hint
    if let tip {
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
      UIColor.black.withAlphaComponent(0.9).setFill()
      UIBezierPath(roundedRect: area, cornerRadius: 8).fill()
      (tip as NSString).draw(in: area.insetBy(dx: 9, dy: 6), withAttributes: attrs)
    }
    let shape = UIBezierPath(roundedRect: button, cornerRadius: 7)
    UIColor(red: 1, green: 0.79, blue: 0.12, alpha: 1).setFill()
    shape.fill()
    UIColor.black.setStroke()
    shape.lineWidth = 3
    shape.stroke()
    let font = UIFont(name: "LondrinaSolid-Black", size: 24 * HandScale.of) ?? .boldSystemFont(ofSize: 22 * HandScale.of)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
    let s = (label as NSString).size(withAttributes: attrs)
    (label as NSString).draw(at: CGPoint(x: button.midX - s.width / 2, y: button.midY - s.height / 2), withAttributes: attrs)
  }

  /// The two ends the kubb can stand on, and a dashed line round the others still lying.
  private func drawEnds(in c: CGContext) {
    for kubb in board.lyingShapes(in: bounds.size) where kubb.shape.outline.count > 2 {
      let path = UIBezierPath()
      path.move(to: kubb.shape.outline[0])
      kubb.shape.outline.dropFirst().forEach { path.addLine(to: $0) }
      path.close()
      path.lineJoinStyle = .round
      for (color, width) in [(UIColor.white, 5.0), (UIColor.black, 2.5)] {
        color.setStroke()
        path.lineWidth = width
        path.setLineDash([6, 4], count: 2, phase: 0)
        path.stroke()
      }
    }
    for end in board.raiseEnds(in: bounds.size) {
      let r = RaiseTouch.numberR
      let disk = UIBezierPath(ovalIn: CGRect(x: end.label.x - r, y: end.label.y - r, width: 2 * r, height: 2 * r))
      (!end.ok ? UIColor.lightGray : end.lit ? UIColor(red: 1, green: 0.79, blue: 0.12, alpha: 1)
        : UIColor(red: 0.99, green: 0.97, blue: 0.91, alpha: 1)).setFill()
      disk.fill()
      UIColor.black.setStroke()
      disk.lineWidth = 3
      disk.stroke()
      let font = UIFont(name: "LondrinaSolid-Black", size: 22) ?? .boldSystemFont(ofSize: 20)
      let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
      let number = String(end.index + 1) as NSString, s = number.size(withAttributes: attrs)
      number.draw(at: CGPoint(x: end.label.x - s.width / 2, y: end.label.y - s.height / 2), withAttributes: attrs)
    }
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    #if !os(tvOS)
    claim()
    shell.focus.clear()
    guard running, !shell.paused, touches.count == 1, throwing == nil, aiming == nil,
      let touch = touches.first else { cancel(); return }
    let p = touch.location(in: self)
    if game.swinging || button.insetBy(dx: -5, dy: -5).contains(p) {
      throwing = touch
      shell.run { try game.down(touch.type == .indirectPointer ? .primaryClick : .touch, at: touch.timestamp, onButton: true) }
    } else {
      aiming = touch
      press = .aim
      pressedAt = p
      dragged = false
      shell.run { press = try game.press(p, size: bounds.size) }
    }
    #endif
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    if let aiming, touches.contains(aiming) {
      let p = aiming.location(in: self)
      if hypot(p.x - pressedAt.x, p.y - pressedAt.y) > 6 { dragged = true }
      shell.run { try game.drag(press, to: p, size: bounds.size, far: dragged) }
    }
  }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    if let throwing, touches.contains(throwing) {
      game.up(throwing.type == .indirectPointer ? .primaryClick : .touch)
      self.throwing = nil
    }
    if let aiming, touches.contains(aiming) {
      self.aiming = nil
      shell.run { try game.lift(press, at: aiming.location(in: self), size: bounds.size, far: dragged) }
    }
  }
  private func cancel() {
    throwing = nil
    aiming = nil
    steer = .zero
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
    if choosing {
      if way != .zero { shell.focus.move(dx: Int(way.dx), dy: Int(way.dy)) }
      return true
    }
    guard !shell.paused, game.placing else { return false }
    if way != .zero { shell.run { try board.nudgePunishment(by: CGVector(dx: way.dx * 5, dy: way.dy * 5)) } }
    steer = way
    return true
  }
  private var blocked: Bool { shell.busy || presenting }
  private var hearsBack: Bool {
    BusyBack.heard(busy: shell.busy, presenting: presenting, over: shell.info.ended)
  }

  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    guard listening, !presenting else { super.pressesBegan(presses, with: event); return }
    for press in presses {
      guard let key = press.key, key.modifierFlags.intersection([.command, .control, .alternate]).isEmpty else {
        super.pressesBegan([press], with: event)
        continue
      }
      if key.keyCode == .keyboardEscape {
        if hearsBack, !shell.paused, game.moments.reading { game.moments.read(false) }
        else if hearsBack, !shell.paused, game.moments.skip() { continue }
        else if hearsBack { shell.backs += 1 }
      } else if blocked {
        super.pressesBegan([press], with: event)
      } else if let way = arrow(press) {
        if !steer(way), game.canThrow {
          shell.run { try game.direction(way.dx + way.dy < 0 ? -1 : 1, at: press.timestamp, size: bounds.size) }
        }
      } else if let button = self.key(press) {
        if choosing || !game.canThrow { proceed() }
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
      if arrow(press) != nil { steer = .zero }
      #endif
      if let button = key(press) { game.up(button) }
      else { super.pressesEnded([press], with: event) }
    }
  }

  private func clearPad() {
    if let inputs = pad?.extendedGamepad {
      inputs.buttonA.pressedChangedHandler = nil
      inputs.rightTrigger.pressedChangedHandler = nil
      inputs.dpad.valueChangedHandler = nil
      #if !os(tvOS)
      inputs.buttonB.pressedChangedHandler = nil
      inputs.buttonMenu.pressedChangedHandler = nil
      inputs.leftThumbstick.valueChangedHandler = nil
      #endif
    }
    if pad != nil {
      game.up(.controllerA)
      game.up(.rightTrigger)
      game.up(.remoteDirection)
    }
    pad = nil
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
    // The stick aims and moves about, but a nudge of it in a swing is never a press.
    for (input, stick) in [(inputs.dpad, false), (inputs.leftThumbstick, true)] {
      input.valueChangedHandler = { [weak self, weak device] _, x, y in
        MainActor.assumeIsolated {
          guard let self, let device, self.pad === device, self.input.accepts(generation), !self.blocked else { return }
          let time = device.physicalInputProfile.lastEventTimestamp
          let way = abs(x) > 0.5 ? CGVector(dx: x > 0 ? 1 : -1, dy: 0) : abs(y) > 0.5 ? CGVector(dx: 0, dy: y > 0 ? -1 : 1) : .zero
          guard way != self.crossing[stick, default: .zero] else { return }
          self.crossing[stick] = way
          if self.steer(way) { return }
          if stick && self.game.swinging || self.shell.paused { return }
          self.shell.run { try self.game.direction(Int(way.dx + way.dy), at: time, size: self.bounds.size) }
        }
      }
    }
    #endif
  }
}
#endif
