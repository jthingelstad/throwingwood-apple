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
  let layer: @MainActor (PitchEmotes, Bool) -> AnyView

  public init(enabled: @escaping @MainActor () -> Bool, configure: @escaping @MainActor (PitchEmotes) -> Void,
              layer: @escaping @MainActor (PitchEmotes, Bool) -> AnyView) {
    self.enabled = enabled
    self.configure = configure
    self.layer = layer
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
  @State private var report: PitchReport?
  @State private var other = false
  @State private var stayed = false
  @State private var entered = false
  @State private var shop = false
  @State private var history = false
  @State private var buyID: String?
  @State private var waiting: PitchController.Recovery?
  @State private var shell: HandShell
  @State private var shared = false
  @State private var hostAfterLesson = false
  @State private var digits = ""
  @State private var invite = ""
  @State private var mode = HandGame.Mode.kubb
  @State private var bot = "beginner"
  @State private var innings = 6
  @State private var level: String
  /// The mode whose kept game would not open.
  @State private var unread: HandGame.Mode?
  @Environment(\.scenePhase) private var phase
  @Environment(\.displayScale) private var scale
  @Environment(\.accessibilityReduceMotion) private var reduced

  #if DEBUG
  public init(lag: TimeInterval = 0) {
    launch = nil
    emotes = nil
    move = nil
    feedback = nil
    let model = HandShell(lag: lag)
    _shell = State(initialValue: model)
    _level = State(initialValue: model.game?.level ?? "easy")
  }

  #endif

  public init(launch: ModeLaunch, emotes: ModeEmoteDisplay? = nil, move: (@MainActor (PitchMove) -> Void)? = nil,
              feedback: Feedback? = nil) {
    self.launch = launch
    self.emotes = emotes
    self.move = move
    self.feedback = feedback
    let model = HandShell(lag: launch.lag, launch: launch)
    _shell = State(initialValue: model)
    _mode = State(initialValue: launch.variant == "speed" ? .kingrace : HandGame.Mode(rawValue: launch.variant) ?? .practice)
    _level = State(initialValue: model.game?.level ?? "easy")
  }

  public var body: some View {
    ZStack {
      if let game = shell.game {
        HandPitch(shell: shell, game: game, selection: mode).id(ObjectIdentifier(game))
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
        } else {
          setup(game)
        }
      } else {
        Text(gameText("This game needs a newer version of Throwing Wood."))
      }
    }
    // The presenting Home screen can still be using Park. Match the
    // system status bar to this full-screen venue, including the lesson.
    .preferredColorScheme(shell.game?.venue(selected: mode).darkVenue == true ? .dark : .light)
    .onAppear {
      guard !entered, let launch else { return }
      entered = true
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
    .onChange(of: shell.room != nil) { _, _ in shell.game?.board.reduceMotion = reduced }
    .onChange(of: reduced, initial: true) { _, value in shell.game?.board.reduceMotion = value }
    .disabled(shell.busy)
    .overlay { if shell.busy { ProgressView().padding(16).background(.regularMaterial, in: Capsule()) } }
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
    .onExitCommand {
      guard !shell.busy else { return }
      if other { other = false }
      else if shop { shop = false; shell.resume() }
      else if shell.game?.replay != nil { shell.leave() }
      else if history { history = false }
      else if let room = shell.room, room.online.stage != .match { shell.leave() }
      else if shell.live { shell.paused ? shell.resume() : shell.pause() }
      else if shared { shared = false }
      else { launch?.exit(false, false) }
    }
    .onPlayPauseCommand {
      guard shell.info.lesson && shell.info.canThrow && !shell.paused else { return }
      shell.run { try shell.game?.finishLesson() }
    }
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

  private func setup(_ game: HandGame) -> some View {
    let found = game.kept(mode), kept = found == .resumable && unread == mode ? .unread : found
    let saved = kept == .resumable
    let choices: [HandGame.Mode] = launch == nil ? [.kubb, .baseball, .practice] : mode.racing ? [.kingrace, .many] : []
    return HandCard {
      HStack {
        Text(launch?.title ?? "Throwing Wood").font(.custom("LondrinaSolid-Black", size: 36, relativeTo: .title))
        Spacer()
        Text(game.board.versionLabel.text).font(.caption).foregroundStyle(.secondary)
      }
      HStack {
        ForEach(choices, id: \.self) { choice in
          Button {
            mode = choice
          } label: {
            Text(choice == .practice ? gameText("Practice") : choice == .baseball ? "Baseball Kubb" : choice == .kingrace ? "King Race" : choice == .many ? "Kubb 99" : "Kubb")
          }
          .buttonStyle(HandButton(active: mode == choice))
          .accessibilityIdentifier("hand.mode." + choice.rawValue)
          .accessibilityAddTraits(mode == choice ? .isSelected : [])
        }
      }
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
      if kept == .changed || kept == .unread {
        Text(gameText("This game cannot go on")).font(.headline)
        Text(kept == .changed ? gameText("\(title) has changed since you started it. Start a new one to play by the rules as they are now.")
          : gameText("The game you had going could not be read on this device. Start a new one."))
      }
      if !saved && launch?.canStart == false {
        Text(RefusalWords.paused)
      } else {
      if !saved {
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
          option(gameText("Throw"), id: "throw", values: ThrowChoice.choices.map(\.id), selected: $level) { id in
            ThrowChoice.choices.first { $0.id == id }?.name ?? id
          }
        }
      }
      Button(saved ? gameText("Resume") + " · " + title : gameText("Play") + " · " + title) {
        shell.run {
          if saved {
            do { try game.resume(mode) } catch {
              unread = mode
              throw error
            }
          }
          else {
            guard launch?.canStart != false else { throw PitchError.paused }
            if !mode.racing {
              if launch != nil && game.level != level { AppCounter.shared.count(.action(.handLevelChanged)) }
              game.defaults.set(level, forKey: HandGame.levelKey)
            }
            let name: String = try launch?.playerName ?? game.board.names.roll(NameKind.player)?.text ?? Names.playerDefault(1)
            try game.begin(.init(mode: mode, name: name, level: mode.racing ? ThrowChoice.standard : level,
                                 computer: bot, innings: innings), replacing: kept == .unread)
            unread = nil
          }
        }
      }
      .buttonStyle(HandButton(active: true))
      .accessibilityIdentifier(saved ? "hand.resume" : "hand.start")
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
      Text(title).font(.title.bold())
      if launch?.needsProfile == true {
        // a shared pitch takes a player by their profile's name (the web's modes/door.js)
        Text(gameText("No profile yet. Make one so players see your name and king."))
          .accessibilityIdentifier("hand.noProfile")
        if launch?.store != nil {
          Button(gameText("MAKE YOUR PROFILE")) { launch?.exit(false, true) }
            .buttonStyle(HandButton(active: true)).accessibilityIdentifier("hand.makeProfile")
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
          option(gameText("Throw"), id: "throw", values: ThrowChoice.choices.map(\.id), selected: $level) { id in
            ThrowChoice.choices.first { $0.id == id }?.name ?? id
          }
          }
          Button(gameText("New pitch")) { enter(.host) }
            .buttonStyle(HandButton(active: true)).accessibilityIdentifier("hand.host")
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
      Text(gameText("Play something else")).font(.title.bold())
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
      Text(title).font(.title.bold())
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
        Button(gameText("Back")) { shell.leave() }.frame(maxWidth: 140)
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
        Button(String(Int(replay.speed)) + "×") { replay.nextSpeed() }
      }.frame(maxWidth: 490)
    }.padding(12).buttonStyle(HandButton())
  }

  private func recovery(_ room: BaseballPitch, prompt: PitchController.Recovery) -> some View {
    HandCard {
      switch prompt {
      case .overdue(_, _, let side):
        let name = room.online.sideName(side)
        Text(gameText("\(name) has not thrown for a week")).font(.title.bold())
        Text(gameText("You can keep waiting, or end the game now. It counts as a win for you, as if \(name) had resigned."))
        Button(gameText("WAIT")) { waiting = prompt }.buttonStyle(HandButton())
        Button(gameText("END THE GAME")) { shell.run { try room.recover(prompt) } }
          .buttonStyle(HandButton(active: true)).accessibilityIdentifier("hand.claim")
      case .lost:
        Text(gameText("Opening throw lost")).font(.title.bold())
        Text(gameText("Return to the lobby and start a new game. This game won’t count."))
        Button(gameText("Back to lobby")) { shell.run { try room.recover(prompt) } }.buttonStyle(HandButton(active: true))
        Button(gameText("Home")) { shell.leave(); launch?.exit(false, false) }.buttonStyle(HandButton())
      }
    }
  }

  private func pause(_ game: HandGame) -> some View {
    HandCard {
      Text(title).font(.title.bold())
      Button(gameText("Continue")) { shell.resume() }.buttonStyle(HandButton(active: true))
      if shell.info.prompt != nil {
        Button(gameText("END THE GAME")) { waiting = nil; shell.resume() }.buttonStyle(HandButton())
      }
      if game.power != nil && game.canThrow {
        Button(gameText("Power")) { shop = true }.buttonStyle(HandButton())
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
      if game.board.need != nil && game.board.need?.kind != "over" && shell.room?.offersResign != false {
        Button(gameText("RESIGN")) {
          shell.run {
            if let room = shell.room { try room.resign() }
            else if game.race != nil { try game.clock.resign(game: game, side: "A") }
            else { try game.board.resign() }
            shell.resume()
          }
        }.buttonStyle(HandButton()).disabled(!shell.info.resign).accessibilityIdentifier("hand.resign")
      }
    }
  }

  private func shopCard(_ game: HandGame) -> some View {
    let side = shell.room?.side ?? "A"
    return HandCard {
      Text(gameText("Power") + "  ⚡ \(game.power?.power[side] ?? 0)").font(.title.bold())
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
                  Button(point == nil ? "×" : "●") {
                    if let point { purchase(game, move.id, at: point) }
                  }.accessibilityLabel(label + " " + (point.map { coordinate($0.x, $0.y) } ?? "×"))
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

  private func purchase(_ game: HandGame, _ id: String, kubb: String? = nil, at point: CGPoint? = nil) {
    shop = false
    buyID = nil
    shell.run { try game.buy(id, kubb: kubb, at: point); shell.resume() }
  }

  private func play(_ game: HandGame) -> some View {
    let info = shell.info
    return ZStack {
      VStack(spacing: 4) {
        HStack(alignment: .top, spacing: 8) {
          VStack(alignment: .leading, spacing: 3) {
            Text(info.title).font(.headline)
            if let detail = info.detail { Text(detail).font(.subheadline) }
          }
          .foregroundStyle(.white)
          .padding(10)
          .background(.black.opacity(0.74), in: RoundedRectangle(cornerRadius: 8))
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("hand.status")
          .allowsHitTesting(false)
          Spacer()
          #if !os(tvOS)
          if let power = game.power, info.canThrow, !info.swinging, game.board.need?.kind == "throw" {
            Button("⚡ \(power.power[shell.room?.side ?? "A"] ?? 0)") {
              shell.pause()
              shop = true
            }.accessibilityIdentifier("hand.shop").buttonStyle(HandButton(active: power.moves.contains { $0.ok }))
              .frame(maxWidth: 105)
          }
          #endif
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
            } else if info.punish {
              Button(gameText("PLACE")) { shell.run { try game.board.placePunishment() } }
            } else if info.canThrow {
              Button { shell.run { try game.step(-1, size: shell.size) } } label: {
                Image(systemName: "chevron.left")
              }.accessibilityLabel(gameText("Aim left"))
              Button { shell.run { try game.step(1, size: shell.size) } } label: {
                Image(systemName: "chevron.right")
              }.accessibilityLabel(gameText("Aim right"))
            }
            Spacer(minLength: info.canThrow ? 146 : 0)
          }
          .buttonStyle(HandButton())
          .frame(maxWidth: 520)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      .padding(10)
      #if os(tvOS)
      // While throwing, Select belongs to the board. Menu opens the pause
      // card, and Play/Pause skips either stage of the lesson.
      .disabled(info.canThrow)
      #endif
      if info.canThrow {
        let button = ThrowHud.button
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
      if info.choose || info.over {
        HandCard {
          if info.choose {
            Text(gameText("You won the opening throw. Choose when to bat.")).font(.headline)
            Button(gameText("Bat first")) { shell.run { try game.bat(first: true) } }
              .buttonStyle(HandButton(active: true))
              .accessibilityIdentifier("hand.batFirst")
            Button(gameText("Bat last")) { shell.run { try game.bat(first: false) } }
              .buttonStyle(HandButton())
              .accessibilityIdentifier("hand.batLast")
          } else {
            Text(info.title).font(.title.bold())
            if let detail = info.detail { Text(detail) }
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
            if let payment = shell.payment { Text(payment).font(.subheadline.bold()) }
            if let guest = shell.guest {
              Text(guest).font(.subheadline.bold())
              Button(gameText("SIGN IN")) { shell.leave(); launch?.exit(false, true) }
                .buttonStyle(HandButton()).accessibilityIdentifier("hand.guestSignIn")
            }
            if let room = shell.room, room.side != nil, launch?.canStart != false {
              Button(gameText("Play again")) { shell.request { try await room.rematch() } }
                .disabled(!info.rematch).buttonStyle(HandButton(active: true)).accessibilityIdentifier("hand.rematch")
            }
            switchButton
            Button(gameText("Home")) { shell.leave(); launch?.exit(false, false) }.buttonStyle(HandButton(active: shell.room == nil))
          }
        }
      }
      if let emotes, !info.lesson, launch?.player != nil {
        let current = shell.room?.online.emotes ?? shell.soloEmotes
        Group {
          if current.on { emotes.layer(current, info.swinging) }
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
      Text(ledger.launch.title + " · " + GamesWords.title).font(.title.bold())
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
          .foregroundStyle(.black)
          .environment(\.colorScheme, .light)
          .padding(18)
          .background(RoundedRectangle(cornerRadius: 10).fill(handPaper)
            .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 4))
          .overlay(RoundedRectangle(cornerRadius: 10).stroke(.black, lineWidth: 3))
          .frame(maxWidth: 610)
          .padding(14)
          .frame(maxWidth: .infinity)
      }
      .defaultScrollAnchor(.center, for: .alignment)
    }
  }
}

private var handPaper: Color { Color(red: 0.99, green: 0.97, blue: 0.91) }
private struct HandButton: ButtonStyle {
  var active = false
  @Environment(\.isFocused) private var focused
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.custom("LondrinaSolid-Black", size: 21, relativeTo: .headline))
      .multilineTextAlignment(.center)
      .minimumScaleFactor(0.78)
      .foregroundStyle(.black)
      .padding(.horizontal, 6)
      .frame(maxWidth: .infinity, minHeight: 48)
      .background(active ? Color(red: 1, green: 0.76, blue: 0.12) : handPaper,
                  in: RoundedRectangle(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black, lineWidth: 2.5))
      .background(RoundedRectangle(cornerRadius: 6).fill(.black).offset(y: configuration.isPressed ? 0 : 2))
      .offset(y: configuration.isPressed ? 2 : 0)
      .scaleEffect(focused ? 1.08 : 1)
      .overlay(RoundedRectangle(cornerRadius: 7).stroke(.blue, lineWidth: focused ? 4 : 0))
      .contentShape(Rectangle())
  }
}

private struct HandInfo: Equatable {
  var title = "", detail: String?
  var step: HandThrow.Step = .throw
  var prompt: PitchController.Recovery?
  var hint = ""
  var live = false, canThrow = false, swinging = false, lesson = false
  var bot = false, raising = false, punish = false, choose = false, over = false
  var speed = 1, misses = 0, rematch = false, canMove = false
  var resign = false
}

@MainActor @Observable private final class HandShell {
  let launch: ModeLaunch?
  let solo: HandGame?
  let local: BaseballPlayer?
  let lag: TimeInterval
  let soloEmotes = PitchEmotes()
  var departure: ModeDeparture?
  private var recorded: String?
  private var finished = false
  private var verdict = RaceVerdict.stands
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

  init(lag: TimeInterval, launch: ModeLaunch? = nil) {
    self.launch = launch
    ledger = launch.map(ModeLedger.init)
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

  func leave() {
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
    state.over = !board.playing && board.need?.kind == "over"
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
    state.bot = board.computerTurn
    state.speed = board.cpuSpeed
    state.misses = game.fumbles
    state.raising = !board.playing && board.raiseIsOurs && board.acceptsInput
    state.punish = !board.playing && board.need?.kind == "punish" && board.acceptsInput
    if state.lesson {
      state.title = words.message(game.lesson == .guided ? "timedHand.guided" : "timedHand.field")
      state.detail = game.lesson == .guided ? words.message("timedHand.field") : nil
    } else if state.over {
      if let room, let winner = board.need?.winner?.winner {
        state.title = gameText("\(room.online.sideName(winner)) wins")
      } else { state.title = board.need?.winner?.winner == "A" ? gameText("You won") : gameText("You lost") }
      if let score = game.score { state.detail = words.finalScore(a: score.line["A"]?.R ?? 0, b: score.line["B"]?.R ?? 0) }
      if let race = game.race, let said = race.deadHeat(winner: board.need?.winner?.winner) {
        (state.title, state.detail) = (said.title, said.detail)
      }
      if let said = verdict.words { (state.title, state.detail) = (said.title, said.detail) }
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
      } else { state.title = gameText("Your throw to go: at the king") }
      if let score = game.score {
        state.detail = "Baseball Kubb · " + ScreenWords.shared.label("\(score.innings) innings") + " · 0–0"
      } else { state.detail = "Kubb" }
    } else if let score = game.score {
      let a = score.line["A"]?.R ?? 0, b = score.line["B"]?.R ?? 0
      let half = score.half == "top" ? gameText("Top") : gameText("Bottom")
      let left = room?.online.sideName("A") ?? gameText("You")
      let right = room?.online.sideName("B") ?? gameText("Bot")
      state.title = "\(half) \(score.inning)/\(score.innings)  ·  \(left) \(a) – \(b) \(right)"
      let unit = gameText(score.unlimited != true && score.batonsLeft == 1 ? "baton" : "batons")
      let action = room?.online.turnLabel ?? (state.bot ? gameText("Bot throws") : gameText("Your throw"))
      state.detail = (action.isEmpty ? gameText("Waiting for the others") : action) + " · "
        + (score.unlimited == true ? "∞" : String(score.batonsLeft)) + " " + unit
        + " · " + gameText("Strikes") + " \(score.strikes)/3"
      if score.unlimited == true { state.detail! += "\n" + gameText("The last inning never runs dry: batons keep coming until three strikes.") }
    } else if board.need == nil {
      state.title = gameText("Practice")
    } else {
      state.title = state.bot ? gameText("Bot throws") : gameText("Your throw")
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
    if !state.over, let away = room?.awayLine {
      state.detail = [state.detail, away].compactMap { $0 }.joined(separator: "\n")
    }
    if state != info { info = state }
  }
}

private struct HandPitch: UIViewRepresentable {
  let shell: HandShell
  let game: HandGame
  let selection: HandGame.Mode
  func makeUIView(context: Context) -> HandBoard { HandBoard(shell: shell, game: game) }
  func updateUIView(_ view: HandBoard, context: Context) {
    view.update(selection: selection, running: shell.live && !shell.suspended && (!shell.paused || shell.room != nil))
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
  private var running: Bool { input.running }
  private var aiming: UITouch?
  private var throwing: UITouch?
  private var pad: GCController?
  private var voiceCue: String?
  private var safe: ScreenInsets {
    ScreenInsets(top: safeAreaInsets.top, left: safeAreaInsets.left, bottom: safeAreaInsets.bottom, right: safeAreaInsets.right)
  }
  private var button: CGRect { ThrowHud.throwButton(size: bounds.size, safe: safe) }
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
    NotificationCenter.default.addObserver(self, selector: #selector(padsChanged), name: .GCControllerDidConnect, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(padsChanged), name: .GCControllerDidDisconnect, object: nil)
  }

  required init?(coder: NSCoder) { nil }
  override var canBecomeFirstResponder: Bool { running }
  #if os(tvOS)
  override var canBecomeFocused: Bool { running && game.canThrow }
  #endif

  func update(selection: HandGame.Mode, running: Bool) {
    self.selection = selection
    setNeedsDisplay()
    #if os(tvOS)
    if running && game.canThrow && !isFocused { setNeedsFocusUpdate() }
    #endif
    guard running != self.running else { return }
    last = nil
    if running {
      setRunning(true)
      let link = CADisplayLink(target: self, selector: #selector(drawTick(_:)))
      display = link
      link.add(to: .main, forMode: .common)
      padsChanged()
    } else {
      stop()
    }
  }
  private func setRunning(_ value: Bool) {
    input.setRunning(value) { [weak self] active in
      guard let self else { return }
      if active {
        if window != nil && !isFirstResponder { becomeFirstResponder() }
      } else if isFirstResponder {
        resignFirstResponder()
      }
    }
  }
  func stop() {
    setRunning(false)
    display?.invalidate()
    display = nil
    throwing = nil
    aiming = nil
    clearPad()
    NotificationCenter.default.post(name: .handLeftController, object: nil)
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    shell.size = bounds.size
    setNeedsDisplay()
  }
  @objc private func drawTick(_ link: CADisplayLink) {
    let now = link.timestamp
    let delta = now - (last ?? now - 1.0 / 60)
    last = now
    guard running && (!shell.paused || shell.room != nil) else { return }
    shell.run { try game.tick(dt: delta, at: now) }
    setNeedsDisplay()
  }

  override func draw(_ rect: CGRect) {
    guard let c = UIGraphicsGetCurrentContext() else { return }
    let now = CACurrentMediaTime()
    let scene = game.picture(selected: selection, aiming: running && !shell.paused)
    PitchRenderer.draw(in: c, size: bounds.size, camera: board.shownCamera, scene: scene,
                       effects: board.effects, time: board.lookTime, reduced: board.reduceMotion, scenery: true)
    guard running && !shell.paused && game.canThrow else { return }
    // Keep a full-pitch reference next to the zoomed aim. The hand still
    // covers only the lower third, away from the selected baseline.
    if game.lesson == nil {
      let w = min(78, bounds.width * 0.16, bounds.height * 0.145)
      let rect = CGRect(x: bounds.width - safe.right - w - 14, y: safe.top + 85,
                        width: w, height: w * 1.6)
      if rect.maxY < bounds.height - safe.bottom - 98 { scene.drawMap(in: c, rect: rect) }
    }
    let words = shell.words
    let picture = game.hand?.frame(at: now)
    let box = HandOverlay.bounds(size: bounds.size, safe: safe)
    HandOverlay.draw(in: c, bounds: box, frame: picture, piece: board.projectile == "kubb" ? .kubb : .baton,
                     words: words, reduceMotion: board.reduceMotion)
    let label = words.button(game.hand?.step ?? .throw)
    let hint = game.cue(at: now, words: words)
    if UIAccessibility.isVoiceOverRunning, hint != voiceCue, let hint {
      UIAccessibility.post(notification: .announcement, argument: hint)
    }
    voiceCue = hint
    let tip = picture == nil ? board.result?.headline ?? hint : hint
    if let tip {
      let beside = picture != nil && button.minX - safe.left > 160
      let maxWidth = beside ? min(440, button.minX - safe.left - 20) : min(bounds.width - safe.left - safe.right - 26, 440)
      let font = UIFont.systemFont(ofSize: 16, weight: .semibold)
      let paragraph = NSMutableParagraphStyle()
      paragraph.alignment = .center
      let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white, .paragraphStyle: paragraph]
      let size = (tip as NSString).boundingRect(with: CGSize(width: maxWidth - 22, height: 80),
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
    let font = UIFont(name: "LondrinaSolid-Black", size: 24) ?? .boldSystemFont(ofSize: 22)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
    let s = (label as NSString).size(withAttributes: attrs)
    (label as NSString).draw(at: CGPoint(x: button.midX - s.width / 2, y: button.midY - s.height / 2), withAttributes: attrs)
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    #if !os(tvOS)
    guard running, !shell.paused, touches.count == 1, throwing == nil, aiming == nil,
      let touch = touches.first else { cancel(); return }
    let p = touch.location(in: self)
    if game.swinging || button.insetBy(dx: -5, dy: -5).contains(p) {
      throwing = touch
      shell.run { try game.down(touch.type == .indirectPointer ? .primaryClick : .touch, at: touch.timestamp, onButton: true) }
    } else {
      aiming = touch
      shell.run {
        if board.need?.kind == "punish" { try board.movePunishment(to: p, size: bounds.size) }
        else { try game.aim(p, size: bounds.size) }
      }
    }
    #endif
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    if let aiming, touches.contains(aiming) {
      shell.run { try game.aim(aiming.location(in: self), size: bounds.size) }
    }
  }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    if let throwing, touches.contains(throwing) {
      game.up(throwing.type == .indirectPointer ? .primaryClick : .touch)
      self.throwing = nil
    }
    if let aiming, touches.contains(aiming) { self.aiming = nil }
  }
  private func cancel() {
    throwing = nil
    aiming = nil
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

  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    guard running else { super.pressesBegan(presses, with: event); return }
    for press in presses {
      if press.key?.keyCode == .keyboardEscape || press.type == .menu { shell.pause(); continue }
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

  override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    for press in presses {
      if let button = key(press) { game.up(button) }
      else { super.pressesEnded([press], with: event) }
    }
  }

  private func clearPad() {
    if let inputs = pad?.extendedGamepad {
      inputs.buttonA.pressedChangedHandler = nil
      inputs.rightTrigger.pressedChangedHandler = nil
      inputs.dpad.valueChangedHandler = nil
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
    guard running, let device = GCController.controllers().first(where: { $0.extendedGamepad != nil }),
      let inputs = device.extendedGamepad else { return }
    pad = device
    let generation = input.generation
    device.handlerQueue = .main
    func bind(_ control: GCControllerButtonInput, _ button: HandThrow.Button) {
      control.pressedChangedHandler = { [weak self, weak device] _, _, down in
        MainActor.assumeIsolated {
          guard let self, let device, self.pad === device, self.input.accepts(generation), !self.shell.paused else { return }
          let time = device.physicalInputProfile.lastEventTimestamp
          if !down { self.game.up(button) }
          else { self.shell.run { try self.game.down(button, at: time) } }
        }
      }
    }
    bind(inputs.buttonA, .controllerA)
    bind(inputs.rightTrigger, .rightTrigger)
    inputs.dpad.valueChangedHandler = { [weak self, weak device] _, x, y in
      MainActor.assumeIsolated {
        guard let self, let device, self.pad === device, self.input.accepts(generation), !self.shell.paused else { return }
        let time = device.physicalInputProfile.lastEventTimestamp
        let delta = abs(x) > 0.5 ? (x > 0 ? 1 : -1) : abs(y) > 0.5 ? (y > 0 ? -1 : 1) : 0
        self.shell.run { try self.game.direction(delta, at: time, size: self.bounds.size) }
      }
    }
  }
}
#endif
