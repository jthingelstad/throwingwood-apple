import AVFAudio
import KubbEngine
import KubbPitch
import KubbRenderer
import Observation
import SwiftUI

/// The pitch display's state: the Apple TV app's (docs/TVOS.md), and an iPad's or a Mac's
/// opened from Play online (docs/ONLINE.md "An iPad as the pitch display"). It opens on a
/// pitch of its own, whose code the room scans, and only ever watches it: the first phone
/// there is its host, and the phones start, change and end every game. Off every pitch a TV
/// also plays practice and matches with the remote (`play`, docs/TVOS.md "Playing on the
/// TV"). Everything about the pitch is the kit's `OnlinePitch`, as on the iPhone.
@MainActor @Observable final class DisplayModel {
  /// `play`: the TV's own practice or match against the computer (TVPlay.swift), on a TV only.
  enum Screen: Equatable { case start, pitch, play }

  static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
  /// A Debug build's UI test reads the board's last action and hash (`pitch-probe`).
  static let probing = ProcessInfo.processInfo.environment["TV_PITCH_PROBE"] == "1"
  /// The review pictures (simulator only, docs/TVOS.md "Review pictures"): TV_REVIEW=emotes
  /// shows one emote at each place over the attract match. Nothing invented is ever sent.
  static let review: String? = {
    #if targetEnvironment(simulator)
      ProcessInfo.processInfo.environment["TV_REVIEW"]
    #else
      nil
    #endif
  }()
  /// A Debug build may replay any throw that knocks something down, for the review pictures.
  static let replayAny: Bool = {
    #if DEBUG
      ProcessInfo.processInfo.environment["TV_REPLAY_ANY"] == "1"
    #else
      false
    #endif
  }()

  var screen = Screen.start {
    didSet {
      if screen != oldValue { screenChanged(from: oldValue) }
      countScreen()
    }
  }
  /// The last screen counted (countScreen): in memory.
  @ObservationIgnored private var countedScreen: CountedScreen?
  private(set) var online: OnlinePitch? {
    didSet {
      // a pitch left (or another taken up): its emotes' sounds go with their pictures, as
      // `silence()` keeps them through a SKIP (Codex on #285)
      if oldValue !== online { audio?.emote(.stopAll) }
      syncEmotes()
    }
  }
  private(set) var connecting = false
  var notice = ""
  /// The engine's wide view instead of the thrower's (the remote's Play/Pause).
  var wide = false

  /// What the broadcast shows over the pitch, read from the board after each frame.
  private(set) var show = Broadcast()
  private(set) var replay: ShotReplay?
  @ObservationIgnored let recorder = ShotRecorder()
  private(set) var probe = ""

  @ObservationIgnored private var request: Task<Void, Never>?
  @ObservationIgnored private let updates = UpdateCheck(url: PitchEndpoints.versions, app: version)
  /// The rest of /versions.json (the web's docs/VERSIONS.md "What the Apple apps mirror"),
  /// as last read: the pitch server, the switches and the announcement.
  private(set) var settings: RemoteSettings? {
    didSet {
      announcement = ClosedAnnouncements.shown(settings?.announcement)
      syncEmotes()
    }
  }
  /// Emotes are shown on this display (3.0, the web's `emotesOn`): pitches, accounts and
  /// `social.emotes` on. The display never signs in, so it has no preview of its own.
  var emotesShown: Bool { socialOn(.pitches) && socialOn(.accounts) && socialOn(.emotes) }
  /// Each pitch this display holds joins with `emotes: 1` while emotes are shown, and plays
  /// what the players and watchers send. It sends none and has no shop.
  private func syncEmotes() {
    let on = emotesShown
    for game in [online, kioskPitch].compactMap({ $0 }) {
      // their sounds, as on the phone, on this display's audio: the mix's level applies
      // (the start screen's kiosk pitch at the screensaver's level, or none)
      game.emotes.soundOn = { [weak self] in self?.emoteSound == true }
      game.emotes.soundOut = { [weak self] cue in self?.emote(cue) }
      game.emotes.turn(on)
    }
  }
  /// Emotes sound while the display is active with its audio up (docs/FEEL.md "Emotes"),
  /// and on an iPad while the app's SOUND is on (the TV has no such setting: unset is on).
  private var emoteSound: Bool {
    active && audio != nil && (UserDefaults.standard.object(forKey: "pitch.sound") as? Bool ?? true)
  }
  private func emote(_ cue: EmoteSoundCue) {
    if case .start = cue, !emoteSound { return }
    audio?.emote(cue)
  }
  /// The file's announcement on the TV's start screen, unless this TV closed that exact
  /// line (an iPad shows it on its own Home, the game's first screen).
  private(set) var announcement: String?
  func closeAnnouncement() {
    guard let announcement else { return }
    ClosedAnnouncements.close(announcement)
    self.announcement = nil
  }
  /// A feature's switch: on unless the file says exactly false.
  func isOn(_ feature: RemoteFeature) -> Bool { settings?.isOn(feature) ?? true }
  /// A social part's switch (versions.json's `social`): off unless the file turns it on.
  func socialOn(_ part: SocialPart) -> Bool {
    #if DEBUG
      if let forced = ProcessInfo.processInfo.environment["SOCIAL"],
        forced.split(separator: ",").contains(where: { $0.trimmingCharacters(in: .whitespaces) == part.rawValue })
      {
        return true
      }
    #endif
    return settings?.socialOn(part) == true
  }
  /// Every join is a guest's (no card): the display has no account, and sees the players'
  /// cards for their kings.
  private let cards = PitchCards(current: { nil }, renew: { nil })
  /// A caught error to the api's `report` (ErrorReporter: release device builds, within
  /// its caps, while versions.json's `errorReports` is on).
  private func reportError(_ error: Error, fileID: String = #fileID, line: Int = #line) {
    let mode: ErrorMode =
      switch screen {
      case .start: .home
      case .pitch: online?.observing == true ? .observe : .pitch
      case .play: .solo
      }
    ErrorReporter.shared.report(
      error, engine: online?.board.engine.engineVersion, mode: mode, fileID: fileID, line: line)
  }
  /// The pitch server a new pitch joins on (a joined pitch keeps its own).
  private var server: URL { PitchEndpoints.server(from: settings) }
  @ObservationIgnored private var audio: PitchAudio?
  @ObservationIgnored private var active = false
  @ObservationIgnored private var namesBoard: PitchSession?
  @ObservationIgnored private var handoffShown: (text: String, until: Double)?

  // MARK: - Attract mode and the kiosk (docs/TVOS.md "Attract mode")

  /// The start screen's buttons are up; false: they have faded and the screensaver shows.
  private(set) var menuShown = true
  /// The computer against the computer behind the start menu, on the TV's own engine.
  private(set) var attract: AttractMatch?
  private(set) var attractReplay: ShotReplay?
  @ObservationIgnored let attractRecorder = ShotRecorder()
  /// The pitch it belongs to while the start shows: connected, waiting for someone to scan
  /// its code. One connection for every game played there; `online` while it is on screen.
  private(set) var kioskPitch: OnlinePitch?
  /// The pitch this display belongs to: one somebody chose, or its own (ScreenHome).
  private(set) var place = ScreenHome.load(.standard) {
    didSet { if place != oldValue { place.save(.standard) } }
  }
  /// What its pitch goes by, said over the code; one of its own has only the code.
  var homeTitle: String? { place.own ? nil : place.pitch?.title }
  @ObservationIgnored private var step = ScreenStep()
  /// The PIN typed at the pitch's door, kept with the pitch once it was right.
  @ObservationIgnored private var typedPin: String?
  /// The code on the start screen: only this display's pitch's, only while it is live.
  private(set) var kioskCode: String?
  /// Seconds before an empty pitch goes back to the start (nil: not counting).
  private(set) var backIn: Int?
  /// Where the screensaver's words stand now (KioskTune.driftAt), in points.
  private(set) var drift = CGSize.zero
  /// "Stay on as a kiosk": the screen never sleeps on the start screen. Off, the TV sleeps
  /// as tvOS decides while attract mode plays.
  var kioskOn: Bool {
    didSet {
      UserDefaults.standard.set(kioskOn, forKey: Self.kioskKey)
      syncIdle()
    }
  }
  /// "Screensaver sound": the attract match's knocks, quiet; off, none.
  var attractSound: Bool {
    didSet {
      UserDefaults.standard.set(attractSound, forKey: Self.attractSoundKey)
      syncLevel()
    }
  }
  static let kioskKey = "tv.kiosk", attractSoundKey = "tv.attractSound"
  /// The attract match's sound, against a pitch's match at full.
  static let quietLevel: Float = 0.35
  /// What the UI test reads of the attract match: "<scene> <begun> <finished> <given up>".
  private(set) var attractProbe = ""
  @ObservationIgnored private var lastFront = KioskFront.menu
  @ObservationIgnored private var idle = KioskIdle(now: DisplayModel.now())
  @ObservationIgnored private var keeper = KioskPitchKeeper()
  @ObservationIgnored private var watcher = KioskWatch()
  /// The kiosk pitch has been live (its trouble since is a reconnection, not a start).
  @ObservationIgnored private var kioskWasLive = false
  /// The kiosk pitch's connection is closed while another screen shows.
  @ObservationIgnored private var kioskSuspended = false
  @ObservationIgnored private var kioskLoop: Task<Void, Never>?
  @ObservationIgnored private var asking: Task<Void, Never>?
  /// The first settings check has answered (or failed): until then no pitch is made, since
  /// the switches say whether there are any.
  @ObservationIgnored private var settled = false
  init() {
    NamesWordsCheck.shared.giveKept()
    let d = UserDefaults.standard
    kioskOn = d.object(forKey: Self.kioskKey) as? Bool ?? true
    attractSound = d.object(forKey: Self.attractSoundKey) as? Bool ?? true
    #if os(tvOS)
      // a new player starts against the Beginner Bot, as on the web and the iPhone
      // (Jamie, 2026-12-17: "Make Beginner the default in both places")
      playLevel = d.string(forKey: Self.playLevelKey).flatMap { SeatWords.seatLevels.contains($0) ? $0 : nil } ?? "beginner"
    #endif
    settings = updates.settings
    announcement = ClosedAnnouncements.shown(updates.settings?.announcement)
    #if targetEnvironment(simulator)
      // the screen tests' announcement: they read no file
      if let said = ProcessInfo.processInfo.environment["ANNOUNCEMENT_REVIEW"] { announcement = ClosedAnnouncements.shown(said) }
    #endif
    updates.onSettings = { [weak self] in self?.settings = $0 }
    #if os(tvOS)
      ErrorReporter.shared.isOn = { [weak self] in self?.isOn(.errorReports) ?? true }
      // version 2's context and crumbs (the TV has no MetricKit, so CrashReports never starts)
      ErrorContext.start()
    #endif
  }

  #if os(tvOS)
    // MARK: - Playing on the TV (docs/TVOS.md "Playing on the TV")

    /// The TV's own practice or match, or the latency check alone, while `screen` is `.play`.
    private(set) var play: TVPlay?
    /// The mode the start screen shows (TVModes.swift).
    let homeMode = HomeModePick.launched()
    /// PLAY ON THIS TV is open over the start (TVHome.swift).
    var playing = false {
      didSet { if playing != oldValue { remote() } }
    }
    /// A mode's game with the remote.
    func mode(_ variant: String, after: TVPlay.Kind? = nil) {
      if checkedFirst({ $0.mode(variant, after: after) }) { return }
      open(variant, lag: TVLatency.stored ?? 0) { [weak self] learned in
        if learned, let after { self?.startPlay(after) }
      }
    }
    /// The computer's level for PLAY THE COMPUTER, kept on this TV.
    var playLevel: String {
      didSet { UserDefaults.standard.set(playLevel, forKey: Self.playLevelKey) }
    }
    static let playLevelKey = "tv.level"

    /// Home's PLAY: at once, as last time, in the scene last picked and against `playLevel`.
    func playComputer() { startPlay(.match(scene: lastScene, level: playLevel)) }
    /// Home's Watch bots: the match under the menu, which goes until a press.
    func watchBots() {
      remote()
      menuShown = false
    }
    /// CHECK THE REMOTE: the latency check on its own, then the start again.
    func calibrate() {
      afterCheck = nil
      startPlay(nil)
    }

    /// What waits for this TV's first latency check: its lag is measured before the first
    /// throw on it, the lesson's and a mode's as well.
    @ObservationIgnored private var afterCheck: ((DisplayModel) -> Void)?
    private func checkedFirst(_ next: @escaping (DisplayModel) -> Void) -> Bool {
      guard TVLatency.stored == nil else { return false }
      startPlay(nil)
      afterCheck = next
      return true
    }

    private func startPlay(_ kind: TVPlay.Kind?) {
      if let kind, checkedFirst({ $0.startPlay(kind) }) { return }
      if let kind, !modes.returning, HandMilestones.shared.newPlayer {
        mode("lesson", after: kind)
        return
      }
      remote()
      notice = ""
      var session: PitchSession?
      if kind != nil {
        do {
          session = try PitchSession(appVersion: Self.version)
          // a turn's hand-off is a status cue, never a card to wait on (the web's, 1.33.0)
          session?.handoffCues = true
          session?.handCounts = .shared
        } catch {
          notice = error.localizedDescription
          ErrorReporter.shared.report(error, mode: kind?.isMatch == false ? .practice : .solo)
          return
        }
      }
      let p = TVPlay(kind: kind, session: session) { [weak self] in self?.endPlay() }
      p.finished = { [weak self] in self?.modes.finished() }
      // the play's own mode and engine, `begin`'s errors included (before `play` is set)
      p.onError = { [weak p] error, fileID, line in
        ErrorReporter.shared.report(
          error, engine: p?.session?.engine.engineVersion, mode: p?.kind?.isMatch == false ? .practice : .solo,
          fileID: fileID, line: line)
      }
      if let session {
        attachSound(session)
        p.begin(name: PlayerName.load(.standard, names: session.names))
      }
      play = p
      screen = .play
    }

    /// Back to the start menu from the TV's own pitch: a match left early is discarded.
    func endPlay() {
      play?.end()
      play = nil
      if screen == .play { backToStart() }
      // Menu on an unfinished check goes to the start, as before; the next try checks again
      let next = afterCheck
      afterCheck = nil
      if TVLatency.stored != nil { next?(self) }
    }
  #endif

  // MARK: - The modes

  /// A mode's game or, on a shared pitch, its picture, over the start.
  var modeLaunch: ModeLaunch? {
    didSet {
      guard (modeLaunch == nil) != (oldValue == nil) else { return }
      if modeLaunch != nil { suspendKiosk() }
      syncLevel()
      remote()  // leaving it is someone here: the menu, not the screensaver
      syncIdle()
    }
  }
  @ObservationIgnored lazy var modes: ModeAccess = {
    let access = ModeAccess(api: api, before: { HandMilestones.shared.played })
    #if os(tvOS)
      // the TV keeps no games; its lag is measured before the first throw on it
      access.upgraded(played: TVLatency.stored != nil, taught: HandMilestones.shared.taught)
    #endif
    return access
  }()

  var modeEmotes: ModeEmoteDisplay {
    ModeEmoteDisplay(enabled: { [weak self] in self?.emotesShown == true }, configure: { [weak self] emotes in
      emotes.soundOn = { [weak self] in self?.emoteSound == true }
      emotes.soundOut = { [weak self] in self?.emote($0) }
    }, layer: { emotes, _ in AnyView(EmotePlacesView(emotes: emotes, spots: .tv).displayScaled()) })
  }

  /// The mode's pitch the group went to, watched.
  func watch(_ variant: String, _ link: PitchLink) {
    watcher = KioskWatch()
    open(variant, link: link)
  }

  /// `link`: a watcher throws nothing, so the screen's lag does not matter.
  private func open(_ variant: String, link: PitchLink? = nil, on pitch: OnlinePitch? = nil, lag: TimeInterval = 0, left: @escaping (_ learned: Bool) -> Void = { _ in }) {
    remote()
    var launch = ModeLaunch(variant: variant, name: Names.playerDefault(1), access: modes, account: nil, socket: server,
                            link: link, lag: lag) { [weak self] learned, _ in
      if let pitch, self?.online === pitch { self?.leave() }
      self?.modeLaunch = nil
      left(learned)
    }
    launch.followingHost = link != nil
    launch.screen = link != nil || pitch != nil
    launch.display(api: api, language: language) { nil }
    if let pitch { launch.adopted = pitch }
    modeLaunch = launch
  }

  /// The kiosk's clock: seconds since the system started, never set back.
  static func now() -> Double { ProcessInfo.processInfo.systemUptime }

  // MARK: - Entering and leaving a pitch

  /// The pitch this display opens on, made by the api (`POST pitches` with `quick: true`,
  /// no sign-in): no name (web #408), so it goes by its tag.
  private func makeOwn() async throws -> ScreenPitch {
    let record = try await api.makeScreenPitch()
    guard PitchLink(record.code) != nil else { throw PitchError("make-failed") }
    return ScreenPitch(code: record.code, name: record.name, tag: record.tag)
  }

  private(set) var groupWatcher: PitchMove.Watcher?
  /// The Quick Pitches this display came to by a code or with a group, as the api has them.
  private var quicks: Set<String> = []
  func quick(_ game: OnlinePitch) -> Bool { game.made?.quick == true || quicks.contains(game.link.code) }

  func followGroup(_ watcher: PitchMove.Watcher) {
    remote()
    enter(watcher)
  }

  /// The host took the group to another game: this display goes too where it can (an iPad's
  /// or a Mac's draws Kubb alone), and says so where it cannot.
  private func groupMoved(_ target: PitchMove?, from game: OnlinePitch) {
    guard online === game else { return }
    Task {
      let goes = await PitchMove.follows(target, offers: { modes.offers($0) }, api: api)
      guard online === game, screen == .pitch else { return }
      if goes, let target, let id = target.variant {
        off()
        watch(id, target.link)
        return
      }
      say(gameText("The others went to play something else"))
    }
  }

  /// A line over the pitch for a while.
  private func say(_ line: String) {
    notice = line
    Task {
      try? await Task.sleep(for: .seconds(20))
      if notice == line { notice = "" }
    }
  }

  func retryGroup(_ game: OnlinePitch, next: PitchMove.Watcher) async {
    do { try await Task.sleep(for: .seconds(3)) } catch { return }
    guard !Task.isCancelled, online === game, screen == .pitch,
          groupWatcher?.retry(game.link, stage: game.stage) == next else { return }
    enter(next)
  }

  /// The api, as a guest: this display has no account.
  let api: AccountAPI = {
    let api = AccountAPI(base: PitchEndpoints.api, appVersion: DisplayModel.version, session: MemoryAccountSession())
    api.inUse = false
    return api
  }()
  #if os(tvOS)
    /// A TV signed in before 4.0 signs out, once.
    static func forgetAccount() async {
      let old = AccountAPI(base: PitchEndpoints.api, appVersion: version, session: KeychainAccountSession.shared)
      KeptAccount.save(nil)
      guard old.holdsSession else { return }
      try? await old.signOut()
    }
  #endif

  /// The iPad's or Mac's display speaks the app's language; a TV has its own.
  var sharedLanguage: LanguageSettings?
  @ObservationIgnored private lazy var ownLanguage = LanguageSettings(api: api)
  var language: LanguageSettings { sharedLanguage ?? ownLanguage }

  /// The group's next Kubb pitch, watched.
  private func enter(_ watcher: PitchMove.Watcher) {
    request?.cancel()
    groupWatcher = watcher
    let previous = online
    online = nil
    wide = false
    replay = nil
    recorder.clear()
    notice = ""
    connecting = true
    screen = .pitch
    syncIdle()
    request = Task {
      await previous?.leave()
      await updates.ask()
      guard !Task.isCancelled else { return }
      defer { connecting = false }
      guard !updates.state.blocksOnline else {
        screen = .start
        syncIdle()
        return
      }
      do {
        let game = try watch(watcher.link)
        attachSound(game.board)
        online = game
        self.watcher = KioskWatch()
        if active { game.connect() }
      } catch {
        // another flow cancelled this one: its unwinding error is no failure, and the
        // screen is the newer flow's now (the api's client reports a cancelled request as
        // "closed")
        guard !Task.isCancelled else { return }
        reportError(error)
        notice = error.localizedDescription
        screen = .start
        syncIdle()
      }
    }
  }

  /// A pitch to watch. `home`: the one this display belongs to, which it waits at with
  /// nobody there (PROTOCOL.md "A display that keeps to a pitch") and whose every game it
  /// shows.
  private func watch(_ link: PitchLink, home: ScreenPitch? = nil) throws -> OnlinePitch {
    let game = try OnlinePitch(
      url: server, link: link.observing(true), create: home != nil, name: try deviceName(),
      appVersion: Self.version, api: PitchAPI(base: PitchEndpoints.api, appVersion: Self.version),
      identities: KeychainPitchIdentities.shared, playsAny: home != nil, cards: cards,
      linkPin: home?.pin)
    game.onMove = { [weak self, weak game] target in game.map { self?.groupMoved(target, from: $0) } }
    let own = home != nil && self.place.own
    if own { quicks.insert(link.code) }
    if !own {
      Task { [weak self] in
        guard let self, let record = try? await api.pitchRecord(code: link.code) else { return }
        if record.quick { quicks.insert(link.code) }
        self.place.named(record.name, tag: record.tag, code: link.code)
      }
    }
    // nobody's name in the lobby's Watching
    game.isScreen()
    // faces beside names (3.0, web #403)
    game.facesOn = true
    return game
  }

  /// The TV's own generated name (PlayerName): what the lobby lists it as.
  private func deviceName() throws -> String {
    if let board = ensureAttract()?.board { return PlayerName.load(.standard, names: board.names) }
    if namesBoard == nil { namesBoard = try PitchSession(appVersion: Self.version) }
    return PlayerName.load(.standard, names: namesBoard!.names)
  }

  /// The remote's Menu asks first ("Leave this pitch?", QA tvos 2) over a match under way,
  /// until its winner card.
  /// Never at its own: the pitch is behind the start's buttons, and comes back.
  var asksBeforeLeaving: Bool { online?.stage == .match && show.winner == nil && !atHome }
  /// The pitch on screen is the one this display belongs to.
  var atHome: Bool { online != nil && online?.link.code == place.pitch?.code }

  /// Back to the start screen: its own pitch waits behind it, any other is left for good.
  func leave() {
    remote()
    // the buttons faded behind the game: up again, or the pitch would come straight back
    menuShown = true
    step.stepAside()
    off()
  }

  /// Off the pitch on screen, to the start. Its own stays connected behind the start's code.
  private func off() {
    let keep = atHome
    request?.cancel()
    if modeLaunch?.adopted != nil { modeLaunch = nil }
    groupWatcher = nil
    let game = online
    online = nil
    replay = nil
    recorder.clear()
    connecting = false
    backIn = nil
    screen = .start
    show = Broadcast()
    syncIdle()
    audio?.silence()
    if keep, let game, kioskPitch == nil {
      kioskPitch = game
      kioskWasLive = game.pinGate == nil
      kioskSuspended = false
      syncEmotes()
      return
    }
    Task { await game?.leave() }
  }

  /// Someone is on this display's pitch: its lobby.
  private func show(_ game: OnlinePitch) {
    request?.cancel()
    kioskPitch = nil
    kioskCode = nil
    picking = nil
    #if os(tvOS)
      playing = false
    #endif
    online = game
    wide = false
    replay = nil
    recorder.clear()
    notice = ""
    connecting = false
    watcher = KioskWatch()
    backIn = nil
    attachSound(game.board)
    screen = .pitch
    syncIdle()
  }

  func backToStart() {
    remote()
    menuShown = true
    screen = .start
  }

  // MARK: - Scenes

  /// What the scene picker on the start screen was opened for: a match or a practice with
  /// the remote. A pitch's scene is picked with its game, by the host.
  enum PickFor: Equatable { case bot, practice }
  /// The start screen's scene picker is up, for this.
  private(set) var picking: PickFor?
  /// The scene last picked on this display: the attract match's, and the picker's first focus.
  private(set) var lastScene = SceneID.shown(UserDefaults.standard.string(forKey: DisplayModel.sceneKey)) {
    didSet { UserDefaults.standard.set(lastScene, forKey: Self.sceneKey) }
  }
  static let sceneKey = "tv.scene"

  func pickScene(for what: PickFor) {
    remote()
    notice = ""
    picking = what
  }
  /// The picker's answer: a scene to go on, or nil (Menu) for the start again.
  func picked(_ scene: String?) {
    remote()
    let what = picking
    picking = nil
    guard let scene, let what else { return }
    lastScene = scene
    #if os(tvOS)
      switch what {
      case .bot: startPlay(.match(scene: scene, level: playLevel))
      case .practice: startPlay(.practice(scene: scene))
      }
    #endif
  }

  // MARK: - The app and the TV

  /// The iPad's HOME on the start screen: the pitch display closes and the app is the
  /// game again. Off every pitch, the attract match and the kiosk's clock stopped, and the
  /// screen free to sleep. The model is done with: the app makes a new one next time. A TV's pitch
  /// display is the whole app and never closes.
  func close() {
    guard !closed else { return }
    off()
    closed = true
    active = false
    kioskLoop?.cancel()
    kioskLoop = nil
    asking?.cancel()
    modeLaunch = nil
    dropKioskPitch()
    attract = nil
    attractReplay = nil
    attractRecorder.clear()
    audio?.silence()
    audio?.suspend()
    audio = nil
    UIApplication.shared.isIdleTimerDisabled = false
  }
  /// The iPad app's way back to the game (HOME on the start screen): it closes this model.
  @ObservationIgnored var onClose: (() -> Void)?
  func home() { onClose?() }

  /// `close()` was called: nothing starts again.
  @ObservationIgnored private(set) var closed = false

  /// The scene phase: the pitch goes with the background (the Apple TV sleeps) and comes
  /// back as the same member, the same watcher, on return.
  func phase(_ phase: ScenePhase) {
    guard !closed else { return }
    active = phase == .active
    if active { countScreen() }
    if phase == .background {
      online?.background()
      #if os(tvOS)
        play?.background()
      #endif
      if let p = kioskPitch, !kioskSuspended {
        p.background()
        kioskSuspended = true
      }
      audio?.suspend()
    }
    if phase == .active {
      prepareSound()
      online?.foreground()
      startKiosk()
    }
    syncIdle()
  }

  /// The screen never dims or sleeps while a pitch is shown (a match is watched, not
  /// touched), nor on the start screen while the TV stays on as a kiosk.
  private func syncIdle() {
    guard !closed else { return }
    UIApplication.shared.isIdleTimerDisabled = active && (screen != .start || front.awake(kiosk: kioskOn))
  }

  /// What stands in front of the start screen.
  private var front: KioskFront {
    modeLaunch == nil ? .menu : .mode
  }

  /// The mix's level: the attract match's quiet (or silent) sound on the start screen, a
  /// pitch's match at full.
  private func syncLevel() {
    audio?.level = screen == .start && !modeOpen ? (attractSound ? Self.quietLevel : 0) : 1
  }

  private func prepareSound() {
    let session = AVAudioSession.sharedInstance()
    do {
      if session.category != .ambient { try session.setCategory(.ambient) }
      try session.setActive(true)
      if audio == nil { audio = try PitchAudio() }
      try audio?.start()
      syncLevel()
    } catch {
      // the match is still watched without sound
    }
  }

  /// Whether a mode's game is over the screen, and so what is heard.
  private var modeOpen: Bool { modeLaunch != nil }

  func attachSound(_ board: PitchSession, mode: Bool = false) {
    board.onFeedback = { [weak self, weak board] cue in
      guard let self, active, replay == nil, mode == modeOpen, let s = cue.sound else { return }
      audio?.play(s, scene: board?.scene.look, calm: UIAccessibility.isReduceMotionEnabled)
    }
    board.cancelFeedback = { [weak self] in self?.audio?.silence() }
  }

  // MARK: - The start screen, the screensaver and the pitch behind its code

  /// A press on the remote, anywhere (RemoteActivity, and every button): the menu's idle
  /// time and a kiosk pitch's waits start again.
  func remote() {
    someoneHere()
    presses &+= 1
  }
  /// Someone is here: the menu's idle time and a kiosk pitch's waits start again. The
  /// remote's arrows reach no recognizer, so the start screen calls this when the viewer
  /// moves the focus; without it the menu faded under someone browsing with the arrows.
  func someoneHere() {
    let now = Self.now()
    idle.input(now)
    watcher.input(now)
  }
  /// Presses so far (`remote()`), so the start screen can tell whether anyone moved the
  /// focus since the menu came back.
  @ObservationIgnored private(set) var presses = 0

  /// The screensaver's cover was pressed: the menu comes back at once (faded in, or
  /// straight back under Reduce Motion: the view decides).
  func wake() {
    remote()
    menuShown = true
  }

  private func screenChanged(from old: Screen) {
    // a TV's own play keeps the screen awake, and the start screen sleeps again unless it
    // is a kiosk (Codex on PR #149)
    defer { syncIdle() }
    if screen == .start {
      // the attract match's mix again, and the kiosk pitch is joined again on the next tick
      syncLevel()
    } else {
      if old == .start { attractReplay = nil }
      // another screen: the kiosk pitch's socket goes until the start screen is back (it is
      // the same member then, as after the Apple TV sleeps)
      suspendKiosk()
      audio?.silence()
      syncLevel()
    }
  }

  /// The waiting pitch lets go of its socket, and shows no code.
  private func suspendKiosk() {
    if let p = kioskPitch, !kioskSuspended {
      p.background()
      kioskSuspended = true
    }
    kioskCode = nil
  }

  /// The kiosk's clock, four times a second while the app is active.
  private func startKiosk() {
    askSettings()
    // the served name words on every return to the front: the check keeps its own few asks
    // a day (an Apple TV can stay running for weeks)
    Task { await NamesWordsCheck.shared.ask() }
    Task { await LookCheck.shared.ask() }
    guard kioskLoop == nil else { return }
    kioskLoop = Task { [weak self] in
      while !Task.isCancelled {
        self?.kioskTick()
        try? await Task.sleep(for: .milliseconds(250))
      }
    }
  }

  /// The site's settings, once a launch. With no file ever read (first opened with no
  /// network) it goes on asking until one is, and at once on a return to the front: the
  /// start would say that playing online is closed for as long as the app stayed open.
  private func askSettings() {
    if settled, updates.settings == nil { Task { await updates.ask() } }
    guard asking == nil else { return }
    asking = Task { [weak self, updates] in
      await updates.ask()
      self?.settled = true
      await updates.askUntilRead()
    }
  }

  private func kioskTick() {
    guard active else { return }
    let now = Self.now()
    switch screen {
    case .start:
      if let launch = modeLaunch, launch.screen { watchMode(launch, now) }
      let front = front
      if front != lastFront { lastFront = front; syncIdle() }
      let faded = idle.idle(now, behind: front)
      // a pitch the api was still making when the mode opened is let go of here
      guard front.keepsPitch else { suspendKiosk(); return }
      if menuShown, Self.review == nil, faded {
        menuShown = false
        picking = nil
        #if os(tvOS)
          playing = false
        #endif
        KioskEvents.note(.attractStarted)
      }
      let d = KioskTune.driftAt(now)
      let next = CGSize(width: d.x, height: d.y)
      if next != drift { drift = next }
      keepKioskPitch(now)
    case .pitch: watchOver(now)
    case .play: break
    }
  }

  /// Why the start screen has no code to show, once there is a reason.
  private(set) var noCode: String?

  /// The pitch behind the code: made, kept, joined again and made anew (KioskPitchKeeper),
  /// and someone on it takes the display to its lobby.
  private func keepKioskPitch(_ now: Double) {
    // a build the site says must update plays nothing online (Codex on PR #135), nor does
    // anybody while pitches are off
    guard settled else { return }
    let why = updates.state.blocksOnline ? DisplayWords.updateOnline : socialOn(.pitches) ? nil : DisplayWords.closed
    guard why == nil else {
      if kioskPitch != nil { dropKioskPitch() }
      kioskCode = nil
      if noCode != why { noCode = why }
      return
    }
    // open (again): the words that said it was not go before there is a code to show
    if noCode == DisplayWords.closed || noCode == DisplayWords.updateOnline { noCode = nil }
    // nobody has said where this display belongs: the start asks
    guard place.chosen else {
      if kioskPitch != nil || kioskMaking != nil { dropKioskPitch() }
      return
    }
    if active, let p = kioskPitch, kioskSuspended {
      kioskSuspended = false
      p.connect()
      p.pitch.retryNow()
    }
    // its door asks for a PIN: somebody types it, however long that takes
    if let gate = kioskPitch?.pinGate {
      if gate.digits.count == 4 { typedPin = gate.digits }
      if kioskCode != nil { kioskCode = nil }
      return
    }
    switch keeper.step(Self.health(kioskPitch, wasLive: kioskWasLive), now: now) {
    case .make: joinHome()
    case .drop:
      let end = Self.end(kioskPitch)
      dropKioskPitch()
      if place.ended(end) {
        keeper = KioskPitchKeeper()
        noCode = nil
        menuShown = true
        notice = DisplayWords.pitchGone
        return
      }
      noCode = DisplayWords.noCode
    case .none: break
    }
    let live = KioskPitchKeeper.shows(Self.health(kioskPitch, wasLive: kioskWasLive))
    if live {
      var here = place
      here.reached(pin: typedPin)
      if here != place { place = here }
      typedPin = nil
      kioskWasLive = true
      if noCode != nil { noCode = nil }
    }
    let code = live ? kioskPitch?.link.code : nil
    if code != kioskCode { kioskCode = code }
    // someone is on the pitch: what they do there
    if live, let p = kioskPitch, step.shows(people: Self.people(p), faded: !menuShown) {
      show(p)
      KioskEvents.note(.kioskJoined)
    }
  }

  /// On to the pitch this display belongs to; its own is made first when there is none. An
  /// api that refuses backs off as a dead pitch does.
  private func joinHome() {
    guard kioskMaking == nil else { return }
    if let pitch = place.pitch { return connectHome(pitch) }
    kioskMaking = Task { [weak self] in
      do {
        guard let pitch = try await self?.makeOwn(), let self, !Task.isCancelled else { return }
        kioskMaking = nil
        place.made(pitch)
        connectHome(pitch)
      } catch {
        // dropped while making (dropKioskPitch): no failure to back off from
        guard !Task.isCancelled, let self else { return }
        kioskMaking = nil
        homeFailed(error)
      }
    }
  }
  private func connectHome(_ pitch: ScreenPitch) {
    do {
      guard let link = PitchLink(pitch.code) else { throw PitchError("no-pitch") }
      let game = try watch(link, home: pitch)
      kioskPitch = game
      syncEmotes()
      kioskWasLive = false
      // (the pitch made while the app was behind the home screen connects as it comes back)
      kioskSuspended = !active
      if active { game.connect() }
    } catch { homeFailed(error) }
  }
  private func homeFailed(_ error: any Error) {
    reportError(error)
    noCode = MakeWords.said(error)
    keeper.makeFailed(now: Self.now())
  }

  /// This display belongs to `pitch` from now on.
  func keepTo(_ pitch: ScreenPitch) { choose { $0.watch(pitch) } }
  /// A pitch of its own, made for it.
  func keepToOwn() { choose { $0.makeOwn() } }
  private func choose(_ how: (inout ScreenHome) -> Void) {
    remote()
    dropKioskPitch()
    how(&place)
    keeper = KioskPitchKeeper()
    step.back()
    (noCode, typedPin, notice) = (nil, nil, "")
  }
  /// The start's card has no code because a try failed, and another may be made now.
  var canTryAgain: Bool { noCode != nil && noCode != DisplayWords.updateOnline && noCode != DisplayWords.closed }
  func tryAgain() {
    remote()
    noCode = nil
    keeper.tryNow(now: Self.now())
  }
  /// Somebody plays on the pitch behind the start's buttons.
  var peopleThere: Bool { kioskCode != nil && kioskPitch.map { Self.people($0) > 0 } == true }
  func backToPitch() {
    remote()
    step.back()
  }
  /// The pitches a search finds, for the start's picker; a code or a link finds its own,
  /// listed or not.
  func find(_ text: String) async throws -> [ScreenPitch] {
    var found: [ScreenPitch] = []
    if let code = JoinCode.read(text), let record = try await api.pitchRecord(code: code) {
      found.append(ScreenPitch(code: record.code, name: record.name, tag: record.tag))
    }
    let q = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
    // the way back from a mistaken pick, first
    if q.isEmpty, let before = place.before?.pitch { found.append(before) }
    let page = try await api.pitchList(PitchListQuery(q: q))
    for row in page.pitches where row.house == nil && !found.contains(where: { $0.code == row.code }) {
      found.append(ScreenPitch(code: row.code, name: row.name, tag: row.tag))
    }
    return found
  }

  /// The pitch the api is making.
  @ObservationIgnored private var kioskMaking: Task<Void, Never>?

  private func dropKioskPitch() {
    let game = kioskPitch
    kioskMaking?.cancel()
    kioskMaking = nil
    kioskPitch = nil
    kioskCode = nil
    kioskWasLive = false
    kioskSuspended = false
    Task { await game?.leave() }
  }

  /// Whether a pitch that ended for this display is over, or only out of reach.
  private static func end(_ p: OnlinePitch?) -> ScreenHome.End {
    switch p?.stage {
    case .noGame, .notFound, .kicked, .faded: .gone
    default: .away
    }
  }

  /// What the waiting pitch is doing, for the keeper.
  static func health(_ p: OnlinePitch?, wasLive: Bool) -> KioskPitchKeeper.Health {
    guard let p else { return .none }
    switch p.stage {
    case .lobby, .match: return p.pitch.status == .open ? .live : .waiting
    case .connecting, .reconnecting, .unreachable:
      if p.pitch.finalError != nil { return .dead }
      return wasLive ? .waiting : .starting
    case .update: return .refused
    default: return .dead
    }
  }

  /// The players connected to `game` now (watchers not counted: this display is one).
  static func people(_ game: OnlinePitch) -> Int {
    game.pitch.members.filter {
      $0["connected"]?.bool == true && ($0["role"]?.string ?? "player") == "player"
    }.count
  }

  /// A match of a game mode is shown on the mode's own screen over its pitch, and the lobby
  /// between two games is the pitch's (the iPhone's `followGame`).
  private func followGame(_ game: OnlinePitch) {
    let open = modeLaunch?.adopted === game
    if game.stage == .match, let variant = game.pitch.variant {
      lobbySince = nil
      if !open || modeLaunch?.plays != game.pitch.plays { self.open(variant, on: game) }
      return
    }
    guard open else { return }
    switch game.stage {
    case .connecting, .reconnecting: return
    case .lobby where game.pitch.variant != nil:
      // PLAY AGAIN goes straight on: the lobby waits a moment
      let since = lobbySince ?? Self.now()
      lobbySince = since
      guard Self.now() - since >= 1.2 else { return }
    default: break
    }
    lobbySince = nil
    modeLaunch = nil
    attachSound(game.board)
  }
  @ObservationIgnored private var lobbySince: Double?

  /// A pitch on screen everyone has left goes back to the start: its lobby at once, and
  /// with the same code; a game after long enough for phones that only locked.
  private func watchOver(_ now: Double) {
    guard let game = online else { return }
    // its own pitch asks for its PIN again: the start is where one is typed
    if atHome, game.pinGate != nil {
      menuShown = true
      return off()
    }
    followGame(game)
    // the group's next pitch, waited for (retryGroup)
    if case .noGame = game.stage, groupWatcher?.retry(game.link, stage: game.stage) != nil { return }
    let stage = Self.stage(game)
    if watcher.update(now, stage: stage, people: Self.people(game)) { return off() }
    let left = stage == .lobby ? nil : watcher.left(now, stage: stage)
    if left != backIn { backIn = left }
  }
  /// The same on a mode's pitch, whose screen covers the start.
  private func watchMode(_ launch: ModeLaunch, _ now: Double) {
    let stage = launch.pitch.map(Self.stage) ?? .lost
    if watcher.update(now, stage: stage, people: launch.pitch.map(Self.people) ?? 0) { modeLaunch = nil }
  }

  private static func stage(_ game: OnlinePitch) -> KioskWatch.Stage {
    switch game.stage {
    case .lobby: .lobby
    case .match: game.board.need?.kind == "over" ? .over : .match
    case .outOfStep: .over
    case .connecting, .reconnecting, .unreachable: game.pitch.finalError == nil ? .lost : .gone
    default: .gone
    }
  }

  /// The attract match, made the first time it is wanted (its board's engine also gives
  /// the TV its generated name).
  @discardableResult private func ensureAttract() -> AttractMatch? {
    if let attract { return attract }
    let board: PitchSession
    do { board = try PitchSession(appVersion: Self.version) } catch {
      reportError(error)
      return nil
    }
    board.onFeedback = { [weak self, weak board] cue in
      guard let self, active, screen == .start, front != .mode, attractSound, attractReplay == nil, let s = cue.sound else { return }
      audio?.play(s, scene: board?.scene.look, calm: UIAccessibility.isReduceMotionEnabled)
    }
    board.cancelFeedback = { [weak self] in self?.audio?.silence() }
    let a = AttractMatch(board: board, scene: lastScene)
    a.onError = { [weak self] error in self?.reportError(error) }
    attract = a
    return a
  }

  /// The scene the attract match shows now (the screensaver's words take its colours).
  var attractLook: String { SceneID.shown(attract?.board.scene.look ?? attract?.scene) }

  /// One frame of the attract match behind the start menu: it plays on, a notable throw
  /// is played again (the match waits for its replay). While the start screen shows, the
  /// match is on this display's pitch's own scene; the screensaver goes round them all. True
  /// when the picture changed.
  func attractFrame(_ dt: Double) -> Bool {
    #if os(tvOS)
      // PLAY ON THIS TV's page covers all of it: it waits there and is painted for nobody
      if playing, menuShown { return false }
    #endif
    guard screen == .start, active, let a = ensureAttract() else { return false }
    if menuShown, a.begun > 0, a.scene != lastScene {
      attractReplay = nil
      attractRecorder.clear()
      a.show(lastScene)
      return true
    }
    if let r = attractReplay {
      if !r.tick(dt) { attractReplay = nil }
      return true
    }
    let board = a.board
    let begun = a.begun
    attractRecorder.before(board)
    var drew = a.tick(dt)
    attractRecorder.after(board, dt: dt)
    if a.begun != begun {
      attractRecorder.clear()
      drew = true
    }
    if !board.playing, !UIAccessibility.isReduceMotionEnabled,
      let r = Self.replayAny ? attractRecorder.takeAny() : attractRecorder.takeReplay()
    {
      r.onFeedback = { [weak self, weak board] cue in
        guard let self, active, attractSound, let s = cue.sound else { return }
        audio?.play(s, scene: board?.scene.look, calm: false)
      }
      attractReplay = r
      drew = true
    }
    if Self.probing {
      let text = "\(a.scene) \(a.begun) \(a.finished) \(a.givenUp)"
      if text != attractProbe { attractProbe = text }
    }
    return drew
  }

  // MARK: - Each frame

  /// One frame of the match: the pitch and its board move on, the throw shown is kept for
  /// a replay, and a notable one is played again once it has come to rest. A new throw
  /// always wins over a replay. True when the picture changed.
  func frame(_ dt: Double, size: CGSize) -> Bool {
    guard let game = online else { return false }
    let board = game.board
    syncView(board, size: size)
    recorder.before(board)
    var drew = false
    do { drew = try game.tick(dt) } catch {
      reportError(error)
      game.note = error.localizedDescription
    }
    recorder.after(board, dt: dt)
    let reduced = UIAccessibility.isReduceMotionEnabled
    if replay == nil, !board.playing, game.stage == .match {
      if !reduced, let r = Self.replayAny ? recorder.takeAny() : recorder.takeReplay() {
        r.onFeedback = { [weak self, weak board] cue in
          guard let self, active, let s = cue.sound else { return }
          audio?.play(s, scene: board?.scene.look, calm: UIAccessibility.isReduceMotionEnabled)
        }
        replay = r
      }
    }
    if let r = replay {
      if board.playing || game.stage != .match || !r.tick(dt) { replay = nil }
      drew = true
    }
    let next = Broadcast(game: game, replay: replay, handoff: handoffLine(game))
    if next != show {
      show = next
    }
    countScreen()
    if Self.probing {
      let text = "\(game.displayedSeqForProbe) \(game.displayedHash)"
      if text != probe { probe = text }
    }
    return drew
  }

  /// The screen shown, counted when it is another than the last counted (docs/ANALYTICS.md):
  /// the start, a lobby, a match watched.
  /// A Kid match: the lobby's option, or the engine's `need.kid` on the board (a match
  /// joined to watch after it started never saw the lobby).
  private static func kid(_ game: OnlinePitch) -> Bool { game.kidPitch || game.board.need?.kid == true }

  private func countScreen() {
    let shown: CountedScreen? =
      switch screen {
      case .start: DisplayDevice.startScreen
      case .play: nil
      case .pitch:
        // nothing from a Kid match (docs/ANALYTICS.md)
        online?.stage == .match
          ? (online.map(Self.kid) == true ? nil : DisplayDevice.matchScreen)
          : (online?.stage == .lobby ? DisplayDevice.lobbyScreen : nil)
      }
    guard let shown, shown != countedScreen else { return }
    countedScreen = shown
    AppCounter.shared.count(.screen(shown))
  }

  /// Someone's turn starting (the banner the pitch gives a watcher), held on screen as a
  /// lower third for `HandoffBanner.ms`.
  private func handoffLine(_ game: OnlinePitch) -> String? {
    let now = Date().timeIntervalSince1970
    if let banner = game.watchHandoff {
      handoffShown = (DisplayWords.handoff(banner.handoff), now + Double(HandoffBanner.ms) / 1000)
    } else if let card = game.board.handoff {
      // a card the seat did not turn into a banner: shown and put away, never waited on
      handoffShown = (DisplayWords.handoff(card), now + Double(HandoffBanner.ms) / 1000)
      game.board.dismissHandoff()
    }
    guard let shown = handoffShown, now < shown.until else {
      handoffShown = nil
      return nil
    }
    return shown.text
  }

  /// The thrower's view, or the engine's wide view of the whole pitch.
  private func syncView(_ board: PitchSession, size: CGSize) {
    guard size.width > 0, !board.playing else { return }
    if wide {
      _ = try? board.watchWide(size: size, safe: ScreenInsets(top: 60, left: 80, bottom: 60, right: 80))
    } else if board.wideOn {
      try? board.endWide()
    }
  }
}

/// What the broadcast shows over the pitch, as one value so the overlay changes only when
/// it does.
struct Broadcast: Equatable {
  var stage = ""
  var teams = ["A": "Team A", "B": "Team B"]
  var standing: [String: Int] = [:]
  var throwing: String?
  var thrower: String?
  var line = ""
  var flag: String?
  var handoff: String?
  var replay: String?
  var slow = false
  var winner: String?
  var winnerSide: String?
  var winnerLine: String?
  var look = "day"
  /// WAIT on the out-of-step card: the match shown on its last good state, and it says so
  /// for as long as it is shown (TrustWords.status, docs/ONLINE.md).
  var stale: String?
  /// What both sides are doing at once: the throw to go.
  var both: String?

  init() {}

  @MainActor init(game: OnlinePitch, replay: ShotReplay?, handoff: String?) {
    let board = game.board
    look = SceneID.shown(board.scene.look)
    guard game.stage == .match, let need = board.need else { return }
    stage = "match"
    if game.outOfStepWaiting { stale = TrustWords.status }
    // the match's "Computer" is its level's bot, as the web's shownSide says it: "Club Bot"
    let level = game.options["computer"]
    if let t = need.teams { teams = SeatWords.shownTeams(t, level: level) ?? t }
    standing = need.standing ?? [:]
    throwing = need.side
    // (`need.team` is the side in capitals)
    thrower = (need.setup?.thrower?.name ?? need.side.flatMap { need.teams?[$0] } ?? need.team).map { SeatWords.shown($0, level: need.setup?.thrower?.level ?? level) }
    line = HeaderWords.line(
      turn: need.turn ?? 1, n: need.setup?.n, of: need.setup?.of, projectile: need.setup?.projectile,
      rethrow: need.setup?.rethrow, thrower: need.setup?.thrower)
    // both sides throw for who goes first, so nobody's name is on it
    if need.kind == "togo", replay == nil { both = TogoWords.header }
    if let r = board.result, !board.inFlight { flag = r.headline }
    self.handoff = handoff
    self.replay = replay.map { $0.headline ?? gameText("Replay") }
    // a replay has the screen to itself: the live turn's words come back after it
    if replay != nil {
      thrower = nil
      self.handoff = nil
      flag = nil
    }
    slow = board.slow && board.playing
    // the winner card waits for the winning throw's replay to end
    if let w = need.winner, replay == nil {
      winner = SeatWords.shown(w.winnerName, level: level)
      winnerSide = w.winner
      // the iPhone's end sentence with the sides as shown: "Club Bot toppled the king on
      // turn 9.", "Frosty Fir resigned."
      winnerLine = need.how == nil ? DisplayWords.turns(w.turns) : EndWords.sentence(
        winner: w.winner, turns: w.turns, how: need.how, standing: need.standing, names: teams, me: nil)
      flag = nil
      self.handoff = nil
    }
  }
}
