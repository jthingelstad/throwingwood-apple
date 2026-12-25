import AVFAudio
import KubbEngine
import KubbPitch
import KubbRenderer
import Observation
import SwiftUI

/// The pitch display's state: the Apple TV app's (docs/TVOS.md), and an iPad's opened from
/// Play online (docs/ONLINE.md "An iPad as the pitch display"). On a pitch it is a watch-only
/// client: the display never throws for a person (a TV's own practice and match, `play`,
/// are off every pitch: docs/TVOS.md "Playing on the TV"). It either makes a pitch for the room (a player of the pitch with no
/// side, so the pitch makes it host and the people on their phones play), or watches an
/// open game as an observer. Everything about the pitch is the kit's `OnlinePitch`, as on
/// the iPhone and the headset.
@MainActor @Observable final class DisplayModel {
  /// `play`: the TV's own practice or match against the computer (TVPlay.swift), on a TV only.
  enum Screen: Equatable { case start, pitch, play }

  static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
  /// A Debug build's UI test reads the board's last action and hash (`pitch-probe`).
  static let probing = ProcessInfo.processInfo.environment["TV_PITCH_PROBE"] == "1"
  /// The review pictures (simulator only, docs/TVOS.md "Review pictures"): TV_REVIEW=home
  /// lists invented pitches on Pick a pitch; code opens Enter a code with "K7M" typed;
  /// picker opens PLAY A BOT's scene picker;
  /// lobby hosts a pitch on the local server on Snow and shows invented players with
  /// kings and the PIN 4827 under the code; emotes shows one emote at each place over the
  /// attract match. Nothing invented is ever sent.
  static let review: String? = {
    #if targetEnvironment(simulator)
      ProcessInfo.processInfo.environment["TV_REVIEW"]
    #else
      nil
    #endif
  }()
  #if targetEnvironment(simulator)
    /// TV_REVIEW=home's list in place of the api: invented pitches only.
    nonisolated static func reviewPage(_ query: PitchListQuery) -> PitchListPage {
      let all = """
        [
         {"code":"cbhs4uwazzzz","scene":"day","name":"Clubhouse Green","house":true,"level":"club","players":1,"why":"house"},
         {"code":"rdds5uwazzzz","scene":"mars","name":"Red Dust Club","mode":"open","players":1,"free":1,"why":"need"},
         {"code":"cpfn6uwazzzz","scene":"tournament","name":"Cup Final","players":4,"free":0,"watchers":40,"state":"playing","why":"busy"},
         {"code":"fr2stkxazzzz","scene":"snow","name":"Frosty Lantern","players":2,"free":2,"why":"open"},
         {"code":"kpcv3eqazzzz","scene":"beach","name":"Kelp Cove","games":12,"why":"open"}
        ]
        """
      let text = query.filter == .all ? "{\"pitches\":\(all),\"next\":\"2\"}" : "{\"pitches\":\(all),\"total\":5}"
      return (try? JSONNode.parse(text)).map(PitchListPage.read) ?? PitchListPage()
    }
    @ObservationIgnored private var lobbyReviewed = false
    private func reviewLobby(_ game: OnlinePitch) {
      guard Self.review == "lobby", !lobbyReviewed, game.stage == .lobby, game.isHost, pendingScene == nil else { return }
      lobbyReviewed = true
      game.reviewLobby(
        [
          PitchMember(
            id: "review-a", name: "Brave Birch", connected: true, host: false, you: false, side: "A",
            card: MemberCard(name: "Brave Birch", king: "tournament", country: "")),
          PitchMember(id: "review-b", name: "Mighty Maple", connected: true, host: false, you: false, side: "A"),
        ], name: "Frosty Lantern")
      game.reviewPin("4827")
    }
  #endif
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
  /// The last screen counted and the last match counted finished (countScreen): in memory.
  @ObservationIgnored private var countedScreen: CountedScreen?
  @ObservationIgnored private var countedFinish: (pitch: ObjectIdentifier, n: Int)?
  private(set) var online: OnlinePitch? {
    // PLAY AGAIN or NEXT GAME from any player (engine 1.13.1): this TV, the host, starts
    // the next match as its START does, counted as one
    didSet {
      online?.startAgain = { [weak self] in self?.startMatch() }
      // a pitch left (or another taken up): its emotes' sounds go with their pictures, as
      // `silence()` keeps them through a SKIP (Codex on #285)
      if oldValue !== online { audio?.emote(.stopAll) }
      syncEmotes()
    }
  }
  /// This TV made the pitch (it is the pitch's first player, so its host while it is on).
  private(set) var made = false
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
  /// Revision 3 joins (2.1.2, while `social.pitches` is on), always as a guest: the TV
  /// never signs in, so it sends no card, but it sees the players' cards (their kings),
  /// a pitch's PIN, and may set one as host. Nil keeps every join the 2.0 app's revision 2.
  private var guestCards: PitchCards? {
    socialOn(.pitches) ? PitchCards(current: { nil }, renew: { nil }) : nil
  }
  /// A signed-in TV watches with its account's card, a watcher's: the pitch server sends
  /// the group's next game only to a card that has the mode (PROTOCOL.md section 5 "move").
  /// It never makes this TV the account's device in use. A pitch it hosts stays a guest's.
  private func cards(for link: PitchLink) -> PitchCards? {
    guard link.observe, accountsOn, account.signedIn, socialOn(.pitches) else { return guestCards }
    let keeper = CardKeeper(api: account.api)
    keeper.use(pitch: link.code, watch: true)
    return PitchCards(
      current: { keeper.current() }, renew: { await keeper.renew() }, ready: { @MainActor in await keeper.ensure() },
      elsewhere: { keeper.elsewhere })
  }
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

  /// The start menu is up; false: it has faded and the screensaver shows.
  private(set) var menuShown = true
  /// The computer against the computer behind the start menu, on the TV's own engine.
  private(set) var attract: AttractMatch?
  private(set) var attractReplay: ShotReplay?
  @ObservationIgnored let attractRecorder = ShotRecorder()
  /// The screensaver's pitch: an invite-only pitch this TV made and hosts, kept open while
  /// the start screen shows, whose code the QR shows while it is live.
  private(set) var kioskPitch: OnlinePitch?
  /// The code the screensaver shows: only the kiosk pitch's, only while it is live.
  private(set) var kioskCode: String?
  /// The pitch on screen came from the screensaver (someone scanned its code): nobody
  /// holds the remote, so it starts and ends by itself.
  private(set) var kiosk = false
  /// Seconds before the kiosk lobby's match starts by itself (nil: no countdown).
  private(set) var countdownLeft: Int?
  /// Seconds before a kiosk pitch goes back to the screensaver (nil: not counting).
  private(set) var backIn: Int?
  /// The persons connected to the kiosk pitch on screen, other than this TV.
  private(set) var kioskPeople = 0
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
  @ObservationIgnored private var countdown = KioskCountdown()
  @ObservationIgnored private var watcher = KioskWatch()
  /// The kiosk pitch has been live (its trouble since is a reconnection, not a start).
  @ObservationIgnored private var kioskWasLive = false
  /// The kiosk pitch's connection is closed while another screen shows.
  @ObservationIgnored private var kioskSuspended = false
  /// A match has been played on the kiosk pitch on screen (its lobby's countdown is the
  /// rematch's).
  @ObservationIgnored private var kioskPlayed = false
  @ObservationIgnored private var kioskLoop: Task<Void, Never>?
  @ObservationIgnored private var asked = false
  /// The first settings check has answered (or failed): until then the kiosk makes no
  /// pitch, since `social.pitches` decides its revision (Codex on #232).
  @ObservationIgnored private var settled = false
  /// Whether the kiosk's pitch was made as revision 3 (`social.pitches` on then).
  @ObservationIgnored private var kioskSocial = false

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
    var modeLaunch: ModeLaunch? {
      didSet {
        guard (modeLaunch == nil) != (oldValue == nil) else { return }
        if modeLaunch != nil { suspendKiosk() }
        syncLevel()
        remote()  // leaving it is someone here: the menu, not the screensaver
        syncIdle()
      }
    }
    /// The mode the start screen shows (TVModes.swift).
    let homeMode = HomeModePick.launched()
    /// The start screen's page (TVHome.swift): PLAY, or Pitches.
    var page: HomeTab = ["home", "code"].contains(DisplayModel.review) ? .pitches : .play
    @ObservationIgnored lazy var modes: ModeAccess = {
      let access = ModeAccess(api: account.api, before: { HandMilestones.shared.played })
      // the TV keeps no games; its lag is measured before the first throw on it
      access.upgraded(played: TVLatency.stored != nil, taught: HandMilestones.shared.taught)
      return access
    }()

    var modeEmotes: ModeEmoteDisplay {
      ModeEmoteDisplay(enabled: { [weak self] in self?.emotesShown == true }, configure: { [weak self] emotes in
        emotes.soundOn = { [weak self] in self?.emoteSound == true }
        emotes.soundOut = { [weak self] in self?.emote($0) }
      }, layer: { emotes, _ in AnyView(EmotePlacesView(emotes: emotes, spots: .tv).displayScaled()) })
    }

    /// A mode's pitch by its code. The pitch server lets in only a signed-in player, to
    /// watch too (PROTOCOL.md 4e), so that is said here. It refuses a paused mode itself.
    private func watchMode(_ id: String, link: PitchLink) {
      connecting = false
      screen = .start
      syncIdle()
      guard accountsOn, account.player != nil else {
        notice = gameText("Sign in on this TV to watch this pitch.")
        return
      }
      mode(id, link: link)
      // someone typed it: a pitch with nobody on it says so at once
      modeLaunch?.followingHost = false
    }

    func mode(_ variant: String, link: PitchLink? = nil, after: TVPlay.Kind? = nil) {
      // a watcher throws nothing, so this TV's lag does not matter
      if link == nil, checkedFirst({ $0.mode(variant, after: after) }) { return }
      remote()
      let name = account.player?.card?.name ?? Names.playerDefault(1)
      var launch = ModeLaunch(variant: variant, name: name, access: modes, account: nil, socket: server,
                              link: link, lag: TVLatency.stored ?? 0) { [weak self] learned, _ in
        self?.modeLaunch = nil
        if learned, let after { self?.startPlay(after) }
      }
      launch.followingHost = link != nil
      launch.display(api: account.api, language: account.language) { [weak self] in
        guard let self, self.accountsOn else { return nil }
        return self.account.player
      }
      modeLaunch = launch
    }
    /// The computer's level for PLAY THE COMPUTER, kept on this TV.
    var playLevel: String {
      didSet { UserDefaults.standard.set(playLevel, forKey: Self.playLevelKey) }
    }
    static let playLevelKey = "tv.level"

    /// PRACTICE: throws at the kubbs alone, in the scene the attract match shows.
    func practice() { startPlay(.practice(scene: attract?.scene ?? "day")) }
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
      if let kind, !HandMilestones.shared.taught {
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
      p.signedPlayer = { [weak self] in
        guard let self, self.accountsOn, self.socialOn(.badges) else { return nil }
        return self.account.account?.id
      }
      p.submitResult = { [weak self] owner, message, paid in
        guard let self else { return }
        self.account.submit(owner: owner, message: message) { [weak self] reward in
          if reward.preview || self?.socialOn(.chips) == true { paid(reward.amount) }
        }
      }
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

  /// The kiosk's clock: seconds since the system started, never set back.
  static func now() -> Double { ProcessInfo.processInfo.systemUptime }

  // MARK: - Entering and leaving a pitch

  /// "Start a pitch for this TV": the screensaver's pitch when it is live and nobody has
  /// joined it (it is exactly such a pitch, made the same way), else a fresh code, made by
  /// joining it as a player (`create`). Either way the TV hosts it by hand: no countdown.
  func host() {
    remote()
    AppCounter.shared.count(.action(.pitchHosted))
    let quick = socialOn(.pitches)
    let scene = pendingScene ?? lastScene
    // a Quick Pitch the TV hosts is anyone's in the room: the TV signs itself out first
    // (Jamie, 2026-12-10: "if you enable the Quick Pitch mode where it hosts a pitch... it
    // should sign you out... if you don't go into quick pitch... it leaves you logged in")
    if quick, account.signedIn { Task { await account.signOut() } }
    // a Quick Pitch's scene is fixed when it is made: the screensaver's serves only when it
    // is the scene picked
    if !updates.state.blocksOnline, let p = kioskPitch, p.stage == .lobby, p.isHost, Self.people(p) == 0,
      kioskSocial == quick, !quick || kioskScene == scene
    {
      if quick { pendingScene = nil }
      show(p, kiosk: false)
      return
    }
    if quick {
      // 3.0: the api makes the TV's pitch, a Quick Pitch in the picked scene (no sign-in);
      // a code the TV made itself would be a 2.0 pitch
      pendingScene = nil
      enter(nil, create: true, quickScene: scene)
      return
    }
    enter(.fresh(), create: true)
  }

  /// A Quick Pitch made by the api (`POST pitches` with `quick: true`, the web's guest
  /// START A PITCH): no name (web #408), so it goes by its tag.
  private func makeQuick(scene: String) async throws -> (PitchLink, PitchMade) {
    let making = PitchMaking(name: nil, scene: scene, quick: true)
    let api = AccountAPI(base: PitchEndpoints.api, appVersion: Self.version, session: MemoryAccountSession())
    api.inUse = false
    let record = try await api.makePitch(making)
    guard let link = PitchLink(record.code) else { throw PitchError("make-failed") }
    return (link, PitchMade(record: record, making: making))
  }

  private(set) var groupWatcher: PitchMove.Watcher?

  func followGroup(_ watcher: PitchMove.Watcher) {
    remote()
    enter(watcher.link, create: false, watcher: watcher)
  }

  /// The host took the group to another game: this display goes too where it can, and says
  /// so where it cannot (a signed-out TV, an iPad's or a Mac's display).
  private func groupMoved(_ target: PitchMove?, from game: OnlinePitch) {
    guard online === game else { return }
    let owner = account.account?.id
    Task {
      #if os(tvOS)
        let goes = await PitchMove.follows(
          target, signedIn: accountsOn && account.signedIn, offers: { modes.offers($0) }, api: account.api)
        guard online === game, screen == .pitch, owner == account.account?.id else { return }
        if goes, let target, let id = target.variant {
          off(toScreensaver: false)
          mode(id, link: target.link)
          return
        }
      #endif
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
    let owner = account.account?.id
    do { try await Task.sleep(for: .seconds(3)) } catch { return }
    guard !Task.isCancelled, online === game, screen == .pitch, owner == account.account?.id,
          groupWatcher?.retry(game.link, stage: game.stage) == next else { return }
    enter(next.link, create: false, watcher: next)
  }

  /// "Watch": an open game, or a code, as an observer.
  func watch(_ input: String) {
    remote()
    guard let link = PitchLink(Self.typed(input)) else {
      notice = gameText("Enter a Throwing Wood pitch code or link.")
      return
    }
    enter(link.observing(true), create: false, asks: true)
  }

  /// A code as someone types what a screen shows: in fours ("k7mp q2rs twxy", as the TV
  /// shows it) or the address without its scheme ("play.throwingwood.com/p/<code>", as the TV
  /// and the web show it). A full link is left to `PitchLink`.
  static func typed(_ input: String) -> String {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.contains("://") else { return text }
    for host in PitchEndpoints.typedLinkHosts.map({ $0 + "/p/" })
    where text.lowercased().hasPrefix(host) {
      return PitchEndpoints.linkPrefix + text.dropFirst(host.count).filter { !$0.isWhitespace }
    }
    return text.filter { !$0.isWhitespace }
  }

  /// YOUR PITCHES (3.0, a signed-in TV): host one of the owner's lasting pitches, its
  /// fields fixed and its PIN carried as the maker's (PROTOCOL.md 4d).
  func hostOwn(_ p: PitchRecord) {
    remote()
    guard let link = PitchLink(p.code) else { return }
    AppCounter.shared.count(.action(.pitchHosted))
    let fixed = PitchMade(scene: p.scene ?? "day", open: p.open ?? (p.mode != .invite), name: p.name)
    enter(link, create: false, given: fixed, pin: p.pinCode)
  }

  /// The TV's account (3.0, the TV only; docs/TVOS.md "Signing in").
  let account = DisplayAccount(appVersion: DisplayModel.version)
  // The iPad display shares the game app's account. TV has its own session.
  var sharedLanguage: LanguageSettings?
  var language: LanguageSettings { sharedLanguage ?? account.language }
  var accountsOn: Bool { DisplayDevice.isTV && socialOn(.accounts) }

  private func enter(
    _ link: PitchLink?, create: Bool, quickScene: String? = nil, given: PitchMade? = nil, pin: String? = nil,
    watcher: PitchMove.Watcher? = nil, asks: Bool = false
  ) {
    request?.cancel()
    groupWatcher = watcher
    let previous = online
    online = nil
    pinState = TVPinState()
    made = create
    kiosk = false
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
        notice = DisplayWords.updateOnline
        screen = .start
        syncIdle()
        return
      }
      do {
        var link = link
        var made: PitchMade? = given
        if let quickScene {
          (link, made) = try await makeQuick(scene: quickScene)
          guard !Task.isCancelled else { return }
        }
        guard let link else { throw PitchError("make-failed") }
        if asks {
          // a code says nothing of its game: the api does
          let door = try await PitchDoor.find(link.code, api: account.api)
          guard !Task.isCancelled else { return }
          switch door {
          case .kubb: break
          case .none: throw PitchError("no-pitch")
          case .mode(let id):
            #if os(tvOS)
              return watchMode(id, link: link)
            #else
              // this display draws Kubb alone; the pitch server would only say "update"
              notice = gameText("This display shows Kubb only. Open \(ModeLaunch.title(id)) in the game to watch this pitch.")
              screen = .start
              syncIdle()
              return
            #endif
          }
        }
        let game = try OnlinePitch(
          url: server, link: link, create: create, name: try deviceName(),
          appVersion: Self.version, api: PitchAPI(base: PitchEndpoints.api, appVersion: Self.version),
          identities: KeychainPitchIdentities.shared, reveals: KeychainPitchReveals.shared, cards: cards(for: link),
          made: made, madePin: pin)
        if link.observe { game.onMove = { [weak self, weak game] target in game.map { self?.groupMoved(target, from: $0) } } }
        // faces beside names (3.0, web #403)
        game.facesOn = socialOn(.pitches)
        attachSound(game.board)
        online = game
        if active { game.connect() }
      } catch {
        // LEAVE (or another flow) cancelled this one: its unwinding error is no failure,
        // and the screen is the newer flow's now (the api's client reports a cancelled
        // request as "closed")
        guard !Task.isCancelled else { return }
        reportError(error)
        notice = quickScene == nil ? error.localizedDescription : MakeWords.said(error)
        screen = .start
        syncIdle()
      }
    }
  }

  /// The TV's own generated name (PlayerName): what the lobby lists it as.
  private func deviceName() throws -> String {
    if let board = ensureAttract()?.board { return PlayerName.load(.standard, names: board.names) }
    if namesBoard == nil { namesBoard = try PitchSession(appVersion: Self.version) }
    return PlayerName.load(.standard, names: namesBoard!.names)
  }

  /// This TV hosts the pitch on screen (it made it and is not watching).
  var hostsPitch: Bool {
    guard let game = online else { return false }
    return game.isHost && !game.observing
  }

  /// The remote's Menu asks first ("Leave this pitch?", QA tvos 2) where leaving loses
  /// something: a pitch this TV hosts (the host passes to a phone, and the TV cannot take it
  /// back), or a match under way, until its winner card. A status card (connecting, gone,
  /// refused) and the start screen leave at once.
  var asksBeforeLeaving: Bool {
    guard let game = online else { return false }
    switch game.stage {
    case .lobby, .outOfStep: return hostsPitch
    case .match: return hostsPitch || show.winner == nil
    default: return false
    }
  }

  /// Back to the start screen, off the pitch for good (`leave`: a host passes the pitch on).
  func leave() {
    remote()
    off(toScreensaver: false)
  }

  /// Off the pitch on screen for good, to the start screen: with its menu up (someone
  /// pressed LEAVE), or straight to the screensaver (a kiosk pitch nobody is on now).
  private func off(toScreensaver: Bool) {
    request?.cancel()
    groupWatcher = nil
    let game = online
    online = nil
    replay = nil
    recorder.clear()
    connecting = false
    kiosk = false
    countdownLeft = nil
    backIn = nil
    menuShown = !toScreensaver
    screen = .start
    show = Broadcast()
    syncIdle()
    audio?.silence()
    Task { await game?.leave() }
  }

  /// `game` on screen as the pitch this TV hosts: the screensaver's, joined by someone
  /// who scanned its code (`kiosk`), or taken over by START A PITCH.
  private func show(_ game: OnlinePitch, kiosk: Bool) {
    request?.cancel()
    groupWatcher = nil
    kioskPitch = nil
    kioskCode = nil
    online = game
    pinState = TVPinState()
    made = true
    self.kiosk = kiosk
    wide = false
    replay = nil
    recorder.clear()
    notice = ""
    connecting = false
    countdown = KioskCountdown()
    watcher = KioskWatch()
    kioskPlayed = false
    countdownLeft = nil
    backIn = nil
    attachSound(game.board)
    screen = .pitch
    syncIdle()
  }

  // MARK: - The host's lobby (this TV made the pitch)

  func startMatch() {
    guard let game = online, game.isHost, game.canStart else { return }
    countdownLeft = nil
    Task {
      do {
        if try await game.start(seed: Int.random(in: 1...0x7fffffff), at: MatchClock.start().json) {
          // a Kid pitch's match (a 1.13 pitch from a 2.0 host) counts nothing (docs/ANALYTICS.md)
          if !Self.kid(game) { AppCounter.shared.count(.action(DisplayDevice.matchStarted)) }
          return
        }
      } catch {
        reportError(error)
        game.note = gameText("Could not start the match.")
      }
      // not started (the lineup changed under it, a refusal): a kiosk counts down again
      countdown = KioskCountdown()
    }
  }

  /// A lobby option for the next match, by its key (the bot's level).
  func pick(_ key: String, _ value: String) {
    guard let game = online, game.isHost else { return }
    Task { try? await game.option(key, value) }
  }

  /// The host's computer seats (the iPhone host's ADD COMPUTER, level, TO A / TO B and
  /// REMOVE): the same lobby writes, through `OnlinePitch`, the engine's reducers deciding
  /// every rule (six a team, people and computers together).
  func addComputer(_ side: String) {
    seat {
      try await $0.addComputer(side)
      AppCounter.shared.count(.action(.computerAdded))
    }
  }
  func seatLevel(_ seat: LobbySeat, _ level: String) { self.seat { try await $0.seatLevel(seat.id, level) } }
  func moveSeat(_ seat: LobbySeat, to side: String) { self.seat { try await $0.moveSeat(seat, .across(side)) } }
  func removeSeat(_ seat: LobbySeat) { self.seat { try await $0.removeSeat(seat) } }
  private func seat(_ change: @escaping (OnlinePitch) async throws -> Void) {
    guard let game = online, game.isHost, !game.observing else { return }
    Task {
      do { try await change(game) } catch { game.note = gameText("Could not change the bots.") }
    }
  }

  /// The winner card's PLAY AGAIN HERE, or NEXT GAME in a best-of series: the next match
  /// with the same people, at once (engine 1.13.1: `again`, which this TV, the host,
  /// answers with START; a lineup that cannot start waits in the lobby).
  func playAgain() {
    remote()
    guard let game = online, game.isHost, !game.observing else { return }
    if !Self.kid(game) { AppCounter.shared.count(.action(.playAgain)) }
    replay = nil
    recorder.clear()
    Task {
      do { try await game.playAgain(true) } catch { game.note = gameText("Could not go back to the lobby.") }
    }
  }

  /// The out-of-step card's NEW MATCH: the pitch back to its lobby with the same people.
  func newMatch() {
    remote()
    guard let game = online, game.isHost, !game.observing else { return }
    replay = nil
    recorder.clear()
    Task {
      do { try await game.rematch() } catch { game.note = gameText("Could not go back to the lobby.") }
    }
  }

  func backToStart() {
    remote()
    menuShown = true
    screen = .start
  }

  // MARK: - Pick a pitch on the start screen (3.0 polish, the TV board)

  /// The start screen's list (the iPhone's PickList, the api's `GET pitches/list`), asked
  /// while the menu shows. A TV is always taken to be online (a failed ask says so) and
  /// never offers Near me, so it has no place to give.
  @ObservationIgnored lazy var pickList: PickList = {
    let list = PickList(
      api: { [weak self] in self?.account.api }, online: { true }, locate: { throw PitchError("bad-place") })
    #if targetEnvironment(simulator)
      if Self.review == "home" || Self.review == "code" { list.review = Self.reviewPage }
    #endif
    return list
  }()
  /// The engine's house pitch names by level, read once from the attract match's engine.
  @ObservationIgnored private var keptHouseNames: [String: String]?
  var houseNames: [String: String] {
    if let keptHouseNames { return keptHouseNames }
    guard let attract else { return [:] }
    let names = PitchNaming.houseNames(attract.board.engine)
    if !names.isEmpty { keptHouseNames = names }
    return names
  }

  // MARK: - Scene first (the Devices board: PLAY A BOT and START A PITCH HERE open the picker)

  /// What the scene picker on the start screen was opened for.
  enum PickFor: Equatable { case host, bot, practice }
  /// The start screen's scene picker is up, for this.
  private(set) var picking: PickFor?
  /// The scene last picked on this TV, the picker's first focus next time.
  var lastScene: String {
    get { SceneID.shown(UserDefaults.standard.string(forKey: Self.sceneKey) ?? attract?.scene) }
    set { UserDefaults.standard.set(newValue, forKey: Self.sceneKey) }
  }
  static let sceneKey = "tv.scene"
  /// The scene START A PITCH HERE picked, set on the pitch once its lobby is this TV's.
  @ObservationIgnored private var pendingScene: String?

  func pickScene(for what: PickFor) {
    remote()
    notice = ""
    picking = what
  }
  /// The picker's answer: a scene to go on, or nil (Menu) for the start menu again.
  func picked(_ scene: String?) {
    remote()
    let what = picking
    picking = nil
    guard let scene, let what else { return }
    lastScene = scene
    switch what {
    case .host:
      pendingScene = scene
      host()
    case .bot:
      #if os(tvOS)
        startPlay(.match(scene: scene, level: playLevel))
      #endif
    case .practice:
      #if os(tvOS)
        startPlay(.practice(scene: scene))
      #endif
    }
  }
  /// The lobby has moved on (shown, hosted, its option rows in): the scene START A PITCH
  /// HERE picked goes on it. Called by the lobby screen and each frame of the pitch.
  func lobbySeen(_ game: OnlinePitch) {
    applyPendingScene(game)
    #if targetEnvironment(simulator)
      reviewLobby(game)
    #endif
  }
  /// The scene START A PITCH HERE picked, once the lobby takes options from this TV.
  private func applyPendingScene(_ game: OnlinePitch) {
    guard let scene = pendingScene, game.stage == .lobby, game.isHost, !game.observing,
      game.optionRows.contains(where: { $0.id == "scene" })
    else { return }
    pendingScene = nil
    if SceneID.shown(game.options["scene"]) != scene { pick("scene", scene) }
  }

  // MARK: - The PIN under the QR code (the Pin board's frame 5)

  /// SHOW PIN / HIDE PIN, this TV's only (never sent).
  var pinState = TVPinState()
  /// ADD A PIN and NEW PIN: four numbers this TV picks (`TVPinState.fresh`), sent as the
  /// host's `pin` (revision 3 only; `OnlinePitch.setPin` sends nothing otherwise).
  func newPin() {
    remote()
    guard let game = online, game.isHost, !game.observing, game.pinRowNote != nil else { return }
    pinState.shown = true
    game.setPin(TVPinState.fresh(not: game.shownPinDigits))
  }
  func clearPin() {
    remote()
    guard let game = online, game.isHost, !game.observing else { return }
    game.setPin(nil)
  }

  // MARK: - The app and the TV

  /// The iPad's HOME on the start screen: the pitch display closes and the app is the
  /// game again. Off every pitch (a pitch this iPad hosted passes to a phone), the kiosk
  /// pitch left, the attract match and the kiosk's clock stopped, and the screen free to
  /// sleep. The model is done with: the app makes a new one next time. A TV's pitch
  /// display is the whole app and never closes.
  func close() {
    guard !closed else { return }
    off(toScreensaver: false)
    closed = true
    active = false
    kioskLoop?.cancel()
    kioskLoop = nil
    dropKioskPitch()
    pickList.stop()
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

  /// What stands in front of the start screen's menu.
  private var front: KioskFront {
    #if os(tvOS)
      if modeLaunch != nil { return .mode }
    #endif
    return account.signIn?.waiting == true ? .signIn : .menu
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
  private var modeOpen: Bool {
    #if os(tvOS)
      modeLaunch != nil
    #else
      false
    #endif
  }

  func attachSound(_ board: PitchSession, mode: Bool = false) {
    board.onFeedback = { [weak self, weak board] cue in
      guard let self, active, replay == nil, mode == modeOpen, let s = cue.sound else { return }
      audio?.play(s, scene: board?.scene.look, calm: UIAccessibility.isReduceMotionEnabled)
    }
    board.cancelFeedback = { [weak self] in self?.audio?.silence() }
  }

  // MARK: - Attract mode: the start menu, the screensaver and the kiosk pitch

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

  /// The screensaver's pitch lets go of its socket, and shows no code.
  private func suspendKiosk() {
    if let p = kioskPitch, !kioskSuspended {
      p.background()
      kioskSuspended = true
    }
    kioskCode = nil
  }

  /// The kiosk's clock, four times a second while the app is active.
  private func startKiosk() {
    if !asked {
      asked = true
      Task {
        await updates.ask()
        settled = true
      }
    }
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

  private func kioskTick() {
    guard active else { return }
    let now = Self.now()
    switch screen {
    case .start:
      let front = front
      if front != lastFront { lastFront = front; syncIdle() }
      let faded = idle.idle(now, behind: front)
      // a pitch the api was still making when the mode opened is let go of here
      guard front.keepsPitch else { suspendKiosk(); return }
      if menuShown, Self.review == nil, faded {
        menuShown = false
        picking = nil
        KioskEvents.note(.attractStarted)
      }
      let d = KioskTune.driftAt(now)
      let next = CGSize(width: d.x, height: d.y)
      if next != drift { drift = next }
      keepKioskPitch(now)
    case .pitch where kiosk:
      superviseKiosk(now)
    default:
      break
    }
  }

  /// The screensaver's pitch: made, kept, joined again and made anew (KioskPitchKeeper),
  /// and someone on it takes the TV to its lobby.
  private func keepKioskPitch(_ now: Double) {
    // a build the site says must update plays nothing online: no kiosk pitch at all (Codex
    // on PR #135), as START A PITCH would refuse one
    guard !updates.state.blocksOnline else {
      if kioskPitch != nil { dropKioskPitch() }
      kioskCode = nil
      return
    }
    guard settled else { return }
    // the switch moved since the pitch was made and nobody is on it: make it again at the
    // revision the switch now asks for
    if let p = kioskPitch, kioskSocial != socialOn(.pitches), Self.people(p) == 0 {
      dropKioskPitch()
    }
    if let p = kioskPitch, kioskSuspended {
      kioskSuspended = false
      p.connect()
      p.pitch.retryNow()
    }
    let health = Self.health(kioskPitch, wasLive: kioskWasLive)
    switch keeper.step(health, now: now) {
    case .make: makeKioskPitch()
    case .drop: dropKioskPitch()
    case .none: break
    }
    let live = KioskPitchKeeper.shows(Self.health(kioskPitch, wasLive: kioskWasLive))
    if live { kioskWasLive = true }
    let code = live ? kioskPitch?.link.code : nil
    if code != kioskCode { kioskCode = code }
    // someone scanned the code and is on the pitch: its lobby, with the countdown
    if let p = kioskPitch, p.stage == .lobby || p.stage == .match, Self.people(p) > 0 {
      show(p, kiosk: true)
      KioskEvents.note(.kioskJoined)
    }
  }

  private func makeKioskPitch() {
    if socialOn(.pitches) {
      // 3.0: the screensaver's pitch is a Quick Pitch the api makes, in the TV's last scene;
      // an api that refuses (thirty an hour from one network) backs off as a dead pitch does
      guard kioskMaking == nil else { return }
      let scene = lastScene
      kioskMaking = Task { [weak self] in
        do {
          guard let made = try await self?.makeQuick(scene: scene) else { return }
          self?.kioskMaking = nil
          guard let self, !Task.isCancelled, self.kioskPitch == nil, self.socialOn(.pitches) else { return }
          self.joinKioskPitch(made.0, made: made.1, scene: scene)
        } catch {
          // dropped while making (dropKioskPitch): no failure to back off from
          guard !Task.isCancelled else { return }
          self?.kioskMaking = nil
          self?.keeper.makeFailed(now: Self.now())
        }
      }
      return
    }
    joinKioskPitch(.fresh(), made: nil, scene: nil)
  }

  /// The pitch a Quick Pitch's make is waiting on the api for.
  @ObservationIgnored private var kioskMaking: Task<Void, Never>?
  /// The scene the screensaver's Quick Pitch was made in (nil for a 2.0 pitch).
  @ObservationIgnored private var kioskScene: String?

  private func joinKioskPitch(_ link: PitchLink, made: PitchMade?, scene: String?) {
    do {
      let game = try OnlinePitch(
        url: server, link: link, create: true, name: try deviceName(),
        appVersion: Self.version, api: PitchAPI(base: PitchEndpoints.api, appVersion: Self.version),
        identities: KeychainPitchIdentities.shared, reveals: KeychainPitchReveals.shared, cards: guestCards,
        made: made)
      game.facesOn = socialOn(.pitches)
      kioskPitch = game
      syncEmotes()
      kioskScene = scene
      kioskSocial = made != nil
      kioskWasLive = false
      kioskSuspended = false
      if active { game.connect() }
    } catch {
      // the keeper tries again when the next is due (a network or pitch error is not
      // reported; anything else once a launch)
      reportError(error)
    }
  }

  private func dropKioskPitch() {
    let game = kioskPitch
    kioskMaking?.cancel()
    kioskMaking = nil
    kioskScene = nil
    kioskPitch = nil
    kioskCode = nil
    kioskWasLive = false
    kioskSuspended = false
    Task { await game?.leave() }
  }

  /// What the kiosk pitch is doing, for the keeper.
  static func health(_ p: OnlinePitch?, wasLive: Bool) -> KioskPitchKeeper.Health {
    guard let p else { return .none }
    switch p.stage {
    case .lobby: return p.isHost ? .live : .waiting
    // someone else's match on it (the host passed while the TV slept): theirs to end
    case .match: return .waiting
    case .connecting, .reconnecting, .unreachable:
      if p.pitch.finalError != nil { return .dead }
      return wasLive ? .waiting : .starting
    case .update: return .refused
    default: return .dead
    }
  }

  /// The persons on `game` now, other than this TV: connected players (watchers not
  /// counted).
  static func people(_ game: OnlinePitch) -> Int {
    let you = game.pitch.you
    return game.pitch.members.filter {
      $0["id"]?.string != you && $0["connected"]?.bool == true && ($0["role"]?.string ?? "player") == "player"
    }.count
  }

  /// Who would play if START were pressed now, for the countdown.
  static func lineup(_ game: OnlinePitch) -> KioskCountdown.Lineup {
    var people: [String: [String]] = [:], seats: [String: [String]] = [:]
    var away = 0
    for side in ["A", "B"] {
      people[side] = []
      for entry in game.players(side) {
        if let m = entry.member {
          if m.connected { people[side, default: []].append(m.id) } else { away += 1 }
        }
        if let s = entry.seat { seats[side, default: []].append(s.id) }
      }
    }
    return KioskCountdown.Lineup(people: people, seats: seats, away: away)
  }

  /// A pitch the screensaver let someone into: its countdown in the lobby, and back to
  /// the screensaver when everyone has gone or nobody acts on the winner card.
  private func superviseKiosk(_ now: Double) {
    guard let game = online else { return off(toScreensaver: true) }
    let stage: KioskWatch.Stage
    switch game.stage {
    case .lobby: stage = .lobby
    case .match: stage = game.board.need?.kind == "over" ? .over : .match
    // the host's card, which nobody at a kiosk presses: a minute, as a winner card
    case .outOfStep: stage = .over
    case .connecting, .reconnecting, .unreachable: stage = game.pitch.finalError == nil ? .lost : .gone
    default: stage = .gone
    }
    if stage == .match || stage == .over { kioskPlayed = true }
    let people = Self.people(game)
    if people != kioskPeople { kioskPeople = people }
    if watcher.update(now, stage: stage, people: people) { return off(toScreensaver: true) }
    let left = watcher.left(now, stage: stage)
    if left != backIn { backIn = left }
    guard stage == .lobby, game.isHost, !game.observing else {
      countdown = KioskCountdown()
      if countdownLeft != nil { countdownLeft = nil }
      return
    }
    let fire = countdown.update(
      now, lineup: Self.lineup(game), startable: game.canStart && game.lineupRefusal == nil,
      length: kioskPlayed ? KioskTune.rematchCountdown : KioskTune.countdown)
    let shown = countdown.left(now)
    if shown != countdownLeft { countdownLeft = shown }
    if fire { startMatch() }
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
    let a = AttractMatch(board: board)
    a.onError = { [weak self] error in self?.reportError(error) }
    attract = a
    return a
  }

  /// The scene the attract match shows now (the screensaver's words take its colours).
  var attractLook: String { SceneID.shown(attract?.board.scene.look ?? attract?.scene) }

  /// One frame of the attract match behind the start menu: it plays on, a notable throw
  /// is played again (the match waits for its replay), and the next scene follows a
  /// finished match. True when the picture changed.
  func attractFrame(_ dt: Double) -> Bool {
    guard screen == .start, active, let a = ensureAttract() else { return false }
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
    lobbySeen(game)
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
    let next = Broadcast(game: game, replay: replay, made: made, handoff: handoffLine(game))
    if next != show {
      if made, show.winner == nil, next.winner != nil, let n = game.controller.matchNumber,
        countedFinish.map({ $0.pitch != ObjectIdentifier(game) || $0.n != n }) ?? true
      {
        countedFinish = (ObjectIdentifier(game), n)
        if !Self.kid(game) { AppCounter.shared.count(.action(DisplayDevice.matchFinished)) }
      }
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
  /// the start, the lobby of a pitch this TV made, a match watched.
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
          : (made && online?.stage == .lobby ? DisplayDevice.lobbyScreen : nil)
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

  init() {}

  @MainActor init(game: OnlinePitch, replay: ShotReplay?, made: Bool, handoff: String?) {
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
    thrower = (need.setup?.thrower?.name ?? need.team).map { SeatWords.shown($0, level: need.setup?.thrower?.level ?? level) }
    line = HeaderWords.line(
      turn: need.turn ?? 1, n: need.setup?.n, of: need.setup?.of, projectile: need.setup?.projectile,
      watching: false, thrower: need.setup?.thrower)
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
