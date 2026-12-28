import Foundation
import AuthenticationServices
import KubbEngine
import KubbPitch
import KubbRenderer
import Observation
import UIKit

@MainActor @Observable final class GameModel {
  // The simulator candidate is a separate app. It can play full Backyard
  // games, but it must never join a pitch or share an untagged replay.
  #if DEBUG && targetEnvironment(simulator) && KUBB_FIELD_PREVIEW
    static let offlineCandidate = true
    static let fieldDigest = Bundle.main.object(forInfoDictionaryKey: "TWFieldDigest") as? String
  #else
    static let offlineCandidate = false
  #endif
  enum Screen {
    case home, options, practice, match, menu, sheet, onlineEntry, join, pitch, report, invalidLink,
      link, share, sealed, settings, practiceMenu, display,
      /// 3.0: the making card, before a pitch is made through the api (MakePitch.swift)
      makePitch

    var keepsEndCard: Bool {
      switch self {
      case .match, .menu, .sheet, .settings, .share, .link, .report: true
      default: false
      }
    }

    var usesFeedback: Bool {
      switch self {
      case .options, .practice, .match, .pitch, .menu, .practiceMenu: true
      default: false
      }
    }
  }
  #if targetEnvironment(macCatalyst)
  @ObservationIgnored let mac = MacInput()
  #endif
  let feedback = GameFeedback()
  let meter = MeterPlace()
  let offline: PitchSession?
  var pitch: PitchSession? { replay?.board ?? online?.board ?? sealed?.board ?? bots?.board ?? offline }
  /// A finished match playing again over whatever is under it (ReplayBar.swift), where it
  /// was opened, and why one could not.
  var replay: SoloReplay? { didSet { syncLocalEmotes() } }
  var replayPlace: ReplayPlace?
  var replayRefusal: ReplayRefusal?
  var replayLoading = false
  /// This pitch's games are open over its lobby: a replay opened there comes back to them.
  var gamesOpen = false
  var online: OnlinePitch? { didSet { syncLocalEmotes() } }
  var onlineRevision = 0
  /// The Emotes picker open over a match (Emotes.swift; 3.0).
  var emoteOpen = false
  /// The emotes of a match on this device alone, with no pitch (solo against bots, a
  /// Backyard game, practice): played here only (`PitchEmotes.local`, Emotes.swift).
  let localEmotes = PitchEmotes()
  /// The bots' emotes: asks the engine after each landing (Emotes.swift `botBanterFrame`).
  let botBanter = BotBanter()
  /// This account sees emotes before the switch is on (the chips answer's `preview`,
  /// remembered on the device until signing out; the web's notePreview).
  var emotesPreview = EmotePreview.on()
  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    /// The review pictures' emotes over a solo match (MATCH_REVIEW emotes, emoted).
    var reviewEmotes: PitchEmotes?
  #endif
  /// The end card's badge row or guest strip (BadgeMoment.swift), and the match it was
  /// last worked out for (a pitch's `code#n`, a solo match's final hash): once a match.
  var endBadges: EndBadges?
  /// The end card's chips line (BadgeMoment.swift): what this match paid and the balance.
  var endChips: EndChips?
  /// The tag the api gave the solo match it kept (`POST game`'s `{ ok, tag }`) and that
  /// match's final hash, for an error report while its end card shows (`errorDetail`).
  @ObservationIgnored var keptGame: (key: String, tag: String)?
  @ObservationIgnored let recordings = SoloRecordings.shared
  @ObservationIgnored var badgeStart: (key: String, owner: String, task: Task<(guest: Bool, mine: MyBadges?)?, Never>)?
  @ObservationIgnored var momentFor: String?
  /// The room this app saw a match still being played in: its end card is news, not one
  /// opened again later.
  @ObservationIgnored weak var playedLive: OnlinePitch?
  /// A guest's Backyard games going to the account (BadgeMoment.swift `sendGuestGames`).
  @ObservationIgnored var guestSending: [String: Task<Int, Never>] = [:]
  var report: PitchReport?
  var reportReturn = Screen.match
  /// SHARE's link card for a finished match (LinkCard.swift), and where BACK goes.
  var linkCard: MatchLink?
  var linkReturn = Screen.match
  /// The finished match against the computer on the winner card, and its share card
  /// (ShareCard.swift), while it is the match on the screen.
  var share: SoloShare?
  var shareReturn = Screen.match
  /// A shared match opened by its code (a sealed pitch, ShareCard.swift): shown from its
  /// kept replay on a session of its own, never joined.
  var sealed: SealedPitch? { didSet { syncLocalEmotes() } }
  /// The bots playing each other (WatchBots.swift).
  var bots: BotsMatch? { didSet { syncLocalEmotes() } }
  /// The view a watcher has, of the bots or of a match on a pitch, kept on the device (the
  /// web's "watchView" pref): the button on the pitch, MENU's View and the V key.
  var watchWide = UserDefaults.standard.string(forKey: "watchView") != "thrower" {
    didSet { UserDefaults.standard.set(watchWide ? "wide" : "thrower", forKey: "watchView") }
  }
  /// The header's foot on an upright screen (window points; MatchScreen measures it, a
  /// larger text size grows it): the minimap hangs under its right end.
  var headerBottom: CGFloat?
  /// The pitch whose look-around line has been said (FreeViewControls).
  var lookedAround: ObjectIdentifier?
  /// When that hint first showed for a pitch: its time runs on while the view comes and goes.
  @ObservationIgnored var lookHintSince: (pitch: ObjectIdentifier, at: Date)?
  /// The score strip's height on a wide screen (MatchScreen measures it): it places the
  /// parts under it (MatchLook.wide).
  var stripHeight: CGFloat?
  /// The wide screen's parts (the rail, the strip, the minimap): MatchLook.wide for the
  /// meter's side and the strip as measured.
  func wideLook(size: CGSize, safe: ScreenInsets, corner: Bool = false, watch: Bool = false) -> MatchLook.Wide {
    MatchLook.wide(size: size, safe: safe, side: meter.side, stripHeight: stripHeight, corner: corner, watch: watch)
  }
  /// The THROW button's frame (window points): in the throw tray upright, in the rail on
  /// its side. The board draws it and VoiceOver reads it here.
  func throwButton(size: CGSize, safe: ScreenInsets) -> CGRect {
    WideLayout.isWide(size)
      ? wideLook(size: size, safe: safe).hint
      : MatchLook.tall(size: size, safe: safe, side: meter.side, headerBottom: headerBottom).hint
  }
  /// The Emotes button's frame (window points): the picker opens under it.
  var emoteButtonFrame: CGRect?
  var joinInput = ""
  static let version =
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

  /// What /versions.json says to tell the player (UpdateCards.swift, docs/ONLINE.md
  /// "Telling a player to update"): `.current` until a file says otherwise.
  var update = UpdateState.current
  /// The rest of /versions.json (the web's docs/VERSIONS.md "What the Apple apps mirror"):
  /// the pitch server, the feature switches and the announcement. Nil until a file is read.
  var settings: RemoteSettings? {
    didSet {
      announcement = ClosedAnnouncements.shown(Self.reviewAnnouncement ?? settings?.announcement)
      let on = socialOn(.accounts)
      if account.isOn != on {
        account.isOn = on
        if on { Task { await account.refresh() } }
      }
      syncEmotes()
    }
  }
  /// Asks for the settings file again while none was ever read (UpdateCards.swift).
  @ObservationIgnored var firstSettings: Task<Void, Never>?
  /// The device's sign-in (Account.swift; 2.1), shown only while `social.accounts` is on.
  private static func sessionStore() -> any AccountSessionStore {
    #if DEBUG && targetEnvironment(macCatalyst)
      // A local API must never receive the signed build's cookie.
      return MemoryAccountSession()
    #else
      #if targetEnvironment(simulator)
        // REVIEW_SESSION=<id.token>: a device that holds a session, for a loopback api;
        // "none" is a device that holds none, whatever this simulator's Keychain kept
        if let kept = ProcessInfo.processInfo.environment["REVIEW_SESSION"], !kept.isEmpty {
          let session = MemoryAccountSession()
          if kept != "none" { session.save(name: "tw_session", value: kept) }
          return session
        }
      #endif
      return KeychainAccountSession.shared
    #endif
  }
  let account = AccountStore(
    api: AccountAPI(
      base: PitchConfiguration.api, appVersion: GameModel.version, session: GameModel.sessionStore(),
      kept: KeptAnswers(storage: FileKeptStorage.app())))
  /// The pages pushed over Pick a pitch (3.0 polish; PickAPitch.swift): the pitch card,
  /// a tag's page, the profile, Settings and Your games, NavigationStack pushes.
  var homePath: [HomePage] = []
  /// The home's tab asked for (3.1, HomeShell.swift): PLAY first, as the web opens.
  var homeTab = HomeTab.play
  /// Settings is open over the tab's page, the bars still showing (the web's shell: the
  /// gear opens Settings over the tab, and a tab picked closes it; 3.1).
  var settingsOver = false
  /// The api's chips for the bars and PLAY (the pill, the day's chip line), nil until
  /// asked and while signed out or badges are off.
  var homeChips: MyChips?
  /// The gift card's gifts (GiftCard.swift), nil for none; shown once nothing is over the
  /// home, and gone, seen, whichever way it closes.
  var gifts: GiftView?
  /// The chips after the gifts, for the card's balance.
  var giftBalance: Int?
  /// When `account/news` was last asked, and for whom (`GiftAsks`).
  @ObservationIgnored var giftAsks = GiftAsks()
  /// The account the gifts on `gifts` are for: shown and marked seen only while it is the
  /// one signed in.
  var giftsFor: String?
  /// Pick a pitch's list, kept while the app runs so going back finds it as it was.
  @ObservationIgnored lazy var pickList: PickList = {
    let list = PickList(
      api: { [weak self] in self?.account.api }, online: { NetworkPath.shared.reachable },
      locate: { try await DeviceLocation.shared.locate() })
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      list.review = PickReview.page
    #endif
    return list
  }()
  /// The account card over the screen, nil for none (AccountLayer).
  var accountSheet: AccountSheet?
  /// SIGN OUT EVERYWHERE that failed after this device was signed out: said under SIGN
  /// IN until the next sign-in (Codex on #252).
  var accountSaid: String?
  /// Who waits on `signIn()`, told when the account cards close.
  @ObservationIgnored var signInWaiters: [CheckedContinuation<Bool, Never>] = []
  /// The file's announcement, unless this player closed that exact line (HomeAnnouncement).
  var announcement: String?
  /// The review pictures' announcement (`ANNOUNCEMENT_REVIEW`), with no file read.
  private static var reviewAnnouncement: String? {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      ProcessInfo.processInfo.environment["ANNOUNCEMENT_REVIEW"]
    #else
      nil
    #endif
  }
  func closeAnnouncement() {
    guard let announcement else { return }
    ClosedAnnouncements.close(announcement)
    self.announcement = nil
  }
  @ObservationIgnored let updates = UpdateCheck(
    url: PitchConfiguration.versions, app: GameModel.version, store: GameModel.updateStore)
  /// Where the read /versions.json is kept. A Debug launch that points the site at nothing
  /// (`REELS_DEV_PORT=1`, as the UI tests do) starts from no file, so a file kept by an
  /// earlier run (a local preview's switches) cannot turn a part on under a test.
  static var updateStore: UserDefaults {
    #if DEBUG
      if ProcessInfo.processInfo.environment["REELS_DEV_PORT"] == "1",
        let blank = UserDefaults(suiteName: "tw.no-site")
      {
        blank.removePersistentDomain(forName: "tw.no-site")
        return blank
      }
    #endif
    return .standard
  }
  /// A feature's switch: on unless the file says exactly false. Off hides its way in, never
  /// what is under way.
  func isOn(_ feature: RemoteFeature) -> Bool { settings?.isOn(feature) ?? true }

  var modeLaunch: ModeLaunch? { didSet { feedback.onPitch = feelsPitch } }
  /// A pitch is what the screen shows: Kubb's own, or a mode's over whatever is under it.
  var feelsPitch: Bool { screen.usesFeedback || modeLaunch != nil }
  /// RESIGN was pressed in the menu, and its question stands in the menu's place.
  var askingResign = false
  /// The kept match's card stands in the Backyard lobby's place (KeptMatchCard).
  var keptWaits = false
  /// The mode Home shows (HomeModesView.swift).
  let homeMode = HomeModePick.launched()
  /// The modes' games for their Games tab (ModeGamesTab.swift), and the mode picked on Home
  /// when it is an open one: Games stands in Pitches' place then (HomeShell keeps it).
  let modeGames = ModeGames()
  var gamesMode: String?
  /// The player's own Backyard, their registered pitch; nil signed out or without a card.
  var ownBackyard: OwnBackyard?
  /// What the host of a pitch just opened came to play there, and whether to invite somebody.
  struct Coming { let games: [String]; var invite = false }
  var coming: Coming?
  /// The game they came for is being picked (`arrive`).
  @ObservationIgnored var arriving = false
  /// The lobby opens the link to send, once.
  var inviting = false
  /// The games to choose from where the mode picked has several (Speed); empty when none waits.
  var gamesToPick: [String] = [] {
    didSet {
      // closed with nothing picked: a place in what is played here
      if gamesToPick.isEmpty, !oldValue.isEmpty { Task { if let online { fillPlace(online) } } }
    }
  }
  @ObservationIgnored var backyardPlayer: String?
  @ObservationIgnored lazy var modes = ModeAccess(api: account.api, returning:
    save.finishedMatch() != nil || OnlineGames.list().contains { $0.end != nil },
    before: { HandMilestones.shared.played })
  var linkTask: Task<Void, Never>?
  var otherGameOpen = false
  private(set) var takingGroup = false
  private var modeCloses: Task<Void, Never>?
  private(set) var waitingForGroup = false

  /// Everyone who was on the pitch may follow an invitation. Only its
  /// current host can offer a move, and never to a paused mode.
  var groupGames: [String] {
    _ = onlineRevision
    guard let pitch = online, pitch.mayMove, !update.blocksOnline else { return [] }
    return modes.games(from: pitch.pitch.plays.id)
  }

  /// Takes everyone there; what went wrong, or nil.
  func takeGroup(_ id: String) async -> String? {
    gamesToPick = []
    guard let source = online, !takingGroup, groupGames.contains(id) else { return nil }
    let owner = account.account?.id
    takingGroup = true
    linkTask?.cancel()
    defer { if online === source { takingGroup = false } }
    do {
      if source.pitch.playsAny, let plays = PitchGame(id) {
        try await source.playNext(plays)
        if online === source { otherGameOpen = false }
        return nil
      }
      let destination = try await source.move(to: id, api: account.api)
      guard online === source, account.account?.id == owner else { return nil }
      receiveMove(destination)
      return nil
    } catch {
      return (error as? PitchError)?.code == "slow-down"
        ? gameText("You have made a lot of games just now. Try again in a while.")
        : gameText("That did not work. Try again in a moment.")
    }
  }

  /// The host has the server acknowledgement. A follower checks the target
  /// record first. A failed check leaves the original pitch intact.
  private func followMove(_ target: PitchMove?, from source: OnlinePitch) {
    guard online === source else { return }
    guard let target, target.variant.map(modes.offers) != false else {
      notice = gameText("The others went to play something else")
      return
    }
    let owner = account.account?.id
    linkTask?.cancel()
    linkTask = Task {
      do {
        try await target.verify(api: account.api)
        guard !Task.isCancelled, online === source, owner == account.account?.id else { return }
        receiveMove(target)
      } catch {
        guard !Task.isCancelled, online === source, owner == account.account?.id else { return }
        notice = gameText("The others went to play something else")
      }
    }
  }

  func receiveMove(_ target: PitchMove) {
    guard !update.blocksOnline else { return }
    linkTask?.cancel()
    if online != nil { leaveOnline() }
    modeLaunch = nil
    enter(target.link, create: false, groupTries: target.link.observe ? 11 : 0)
    // brought along by the host: no visitor (the web's `broughtHere`)
    welcomeCode = nil
  }

  func showMode(_ id: String, link: PitchLink? = nil, friend: Bool = false, resume: String? = nil, replay: String? = nil, again: (code: String, n: Int)? = nil, after: (@MainActor () -> Void)? = nil) {
    guard link == nil || !update.blocksOnline else { screen = .onlineEntry; return }
    var lag: TimeInterval = 0
    #if targetEnvironment(macCatalyst)
    lag = mac.correction
    #endif
    var launch = ModeLaunch(variant: id, name: playedName, access: modes,
      account: update.blocksOnline ? nil : account, socket: PitchConfiguration.server(from: settings),
      link: link, lag: lag) { [weak self] learned, wantsAccount in
        guard let self else { return }
        let back = self.modeLaunch?.signedInTo
        // a match on this app's own pitch: HOME leaves the pitch, as from Kubb's end card
        if let pitch = self.modeLaunch?.adopted {
          let link = pitch.link
          self.leaveAdopted(pitch)
          self.homeTab = .play
          self.homePath = []
          if wantsAccount { Task { if await self.signIn() { self.enter(link, create: false) } } }
          return
        }
        self.modeLaunch = nil
        // HOME is Home, whichever tab the game was opened from; a game looked at again goes back to its list
        if replay == nil, again == nil, !learned { self.homeTab = .play; self.homePath = [] }
        if learned { after?() }
        // from a guest's end card, and back to the pitch it was on
        if wantsAccount {
          Task {
            guard await self.signIn() || back != nil else { return }
            if let back { self.enter(back, create: false) } else { self.showMode(id) }
          }
        }
      }
    launch.friend = friend
    launch.welcomes = link?.observe == false && Self.firstVisit
    launch.games = { [weak self] in
      guard let self else { return }
      if let pitch = self.modeLaunch?.adopted { self.leaveAdopted(pitch) }
      self.modeLaunch = nil
      self.showTab(.pitches)
      self.homePath = [.modeGames(id)]
    }
    if !update.blocksOnline {
      launch.invites = { [weak self] in
        self?.modeLaunch = nil
        self?.inviteToBackyard()
      }
    }
    launch.resume = resume
    launch.replay = replay
    launch.again = again
    modeLaunch = launch
  }

  /// The mode's own screen, for a match on the pitch this app is on.
  private func openMatch(_ id: String, on pitch: OnlinePitch) {
    showMode(id)
    modeLaunch?.adopted = pitch
  }
  private func leaveAdopted(_ pitch: OnlinePitch) {
    modeLaunch = nil
    guard online === pitch else { return }
    leaveOnline()
    screen = .home
  }

  /// How to throw, from the menu of a mode's game: over that game, which waits behind it.
  func lesson(done: @escaping @MainActor () -> Void) -> ModeLaunch {
    ModeLaunch(variant: "lesson", name: playedName, access: modes, account: account,
               socket: PitchConfiguration.server(from: settings)) { _, _ in done() }
  }

  private func guideIfNeeded(then next: @escaping @MainActor () -> Void) -> Bool {
    guard Engine.playsModes(offline?.engine.minor), !modes.returning, HandMilestones.shared.newPlayer else { return false }
    showMode("lesson", after: next)
    return true
  }

  var screen = Screen.home {
    didSet {
      if screen != .match {
        // practice has the Emotes button too
        if screen != .practice { emoteOpen = false }
      }
      syncLocalEmotes()
      // leaving a replay any way at all (a pitch link or notification, an error, home)
      // ends it, so the board shown is the screen's own (Codex on #309)
      if replay != nil { leaveReplay() } else if screen != .pitch { gamesOpen = false }
      if bots != nil { leaveBots() }
      // the end card's badge row stays through a visit to MENU, the score sheet, Settings,
      // a share (Codex on #261) or the match's REPLAY (Codex on #309); a new match drops it
      // (`dropMoment`), and so does leaving the game
      if screen == .home || screen == .match, oldValue != screen, replay == nil { noteLeftGame() }
      if !screen.keepsEndCard {
        endBadges = nil
        endChips = nil
      }
      if !Self.offlineCandidate, screen == .home || screen == .onlineEntry, oldValue != .home && oldValue != .onlineEntry {
        checkForUpdate()
      }
      if screen != .menu { askingResign = false }
      if screen != .options { keptWaits = false }
      feedback.onPitch = feelsPitch
      syncNeighbours()
      countScreen()
    }
  }
  /// The last screen counted, and the matches counted (Counts.swift): in memory only.
  @ObservationIgnored var countedScreen: CountedScreen?
  @ObservationIgnored var countedStart: MatchKey?
  @ObservationIgnored var countedFinish: MatchKey?
  @ObservationIgnored var countedSoloOpen = false
  /// The Tournament's live neighbouring pitches (TournamentNeighbours): their own engine,
  /// open while a match, practice or watched match in the Tournament scene is on the
  /// screen or paused under its menu, closed when it is left, held where they are while the
  /// app is in the background (the board's frames stop, so their clock does), never
  /// started under Reduce Motion.
  @ObservationIgnored lazy var neighbours = TournamentNeighbours(catalog: offline?.catalog ?? .bundled)
  /// The screens a match, practice or watched match stays open under (its menu, its sheet,
  /// how to throw, settings from inside it, a throw report).
  var inMatch: Bool {
    switch screen {
    case .practice, .match, .menu, .practiceMenu, .sheet, .report: true
    case .settings: settingsReturn != .home && settingsReturn != .settings
    default: false
    }
  }
  /// A match or practice standing still under its menu, its sheet or another of its cards:
  /// the pitch keeps the place it had on the screen, as the web's does.
  var underCard: Bool { inMatch && screen != .practice && screen != .match }
  /// Opens, reopens or closes the neighbours to what the screen shows now: cheap enough to
  /// ask every frame (a new match's seed, the scene, the layout).
  func syncNeighbours() {
    guard let pitch else {
      neighbours.want(nil)
      return
    }
    neighbours.want(
      TournamentNeighbours.want(
        look: pitch.scene.look, inMatch: inMatch && sealed == nil,
        reduced: UIAccessibility.isReduceMotionEnabled, seed: pitch.neighbourSeed))
  }
  var error: String?
  /// One sentence for the player, shown over the screen until closed: a kept match made
  /// on an engine this build no longer carries (VersionWords.oldKept).
  var notice: String?
  var result: ThrowResult?
  /// A watched raise's one line for VoiceOver (PitchSession.raiseNews), numbered.
  var raiseNewsID = 0
  var raiseNews = ""
  var playing = false
  /// A throw can be aimed now (`PitchSession.canAim`). What VoiceOver throws with follows it
  /// (MeterReader): it can turn with neither `playing` nor `revision` turning.
  private(set) var aims = false
  var slow = false
  /// "The king is in the way" shows (PitchSession.kingWarning, engine 1.13.0): read on
  /// every refresh, so the words come and go with the aim, and VoiceOver says them once
  /// each time they come (GameView).
  var kingWarning = false
  var sheetReturn = Screen.match
  var revision = 0
  var sheet: ScoreSheet?
  var selections = [String: String]()
  /// The Backyard's lineup (3.0 polish; `Backyard`, the web's src/game/backyard.js): you
  /// and the bots on each team, kept on the device with the options.
  var lineup = Backyard()
  /// The scene picker opened over the Backyard lobby as it shows (the review pictures'
  /// `scenes`, the scene picker's UI tests); cleared once the picker opens.
  var sceneFirst = false
  /// The level of the side the game plays, which shows as "Club Bot" (the 2.1.2 Words
  /// board, `SeatWords.botName`): the pitch's `computer` option online, else the solo
  /// match's. A shared match opened from its link (`sealed`) keeps no level this device
  /// reads, so its bot is "Bot", never this device's own setting (Codex on #212).
  var botLevel: String? {
    if let replay { return replay.botLevel }
    if let online { return online.options["computer"] }
    return sealed == nil ? selections["computer"] : nil
  }
  /// The practice pitch's scene (its menu's Scene), kept on the device: one of the
  /// engine's catalogue (an id it does not list is Park).
  var practiceScene = "day" {
    didSet {
      guard practiceScene != oldValue else { return }
      UserDefaults.standard.set(practiceScene, forKey: "pitch.practiceScene")
      if screen == .practiceMenu { count(.scene(practiceScene)) }
      // the engine keeps a practice's scene from its start: a new practice in it, on the
      // scene's own surface (a scene, its surface and its set are one unit)
      perform {
        try offline?.practice(scene: practiceScene, surface: practiceSurface, throw: throwLevel)
        try offline?.aimAtEnd()
      }
    }
  }
  /// The throw's step while the ring runs, "power" or "release" (BoardView), nil
  /// otherwise: the emotes dim to `EmoteTune.swingDim` (the web's look-swing).
  var throwStep: String?
  /// The batons thrown here that the pitch took, for a UI test to read (MatchReaders).
  var batonsThrown = 0
  /// The hand swings: ARC, TILT and Practice's buttons are away (the web's handLocked).
  var handMoves: Bool { throwStep != nil }
  /// What the throw says over the pitch now (BoardView, ThrowTeacher), and the foot of
  /// its plate while it shows.
  var throwCue: ThrowTeacher.Cue?
  var cueBottom: CGFloat?
  /// BoardView's THROW press, for VoiceOver's THROW button (MeterReader).
  @ObservationIgnored var throwPress: ((TimeInterval) -> Void)?
  /// THROW, the idle hint and How to throw all follow the current player's meter.
  var timedThrowLevel: String { ThrowChoice.timed(for: pitch?.need, device: throwLevel) }
  /// The device preference. A change starts a new practice after any throw in flight
  /// and is told to the pitch (`me.throw`). The Backyard can override it for one game.
  var throwLevel = ThrowChoice.load(.standard) {
    didSet {
      guard throwLevel != oldValue else { return }
      // locked for a match on a pitch (OnlinePitch.throwLocked): nothing changes
      if online?.throwLocked == true {
        throwLevel = oldValue
        return
      }
      if Engine.playsModes(pitch?.engine.minor) { count(.handLevelChanged) }
      ThrowChoice.keep(throwLevel, in: .standard)
      if let online { online.profile(throw: throwLevel) }
      if screen == .practiceMenu || screen == .practice {
        // from the next throw: a throw still playing (the menu over it) plays out first
        offline?.whenPlayedOut { [weak self] in
          guard let self, self.screen == .practiceMenu || self.screen == .practice, let offline = self.offline,
            offline.practiceThrow != offline.sentThrowLevel(self.throwLevel)
          else { return }
          self.perform {
            try offline.practice(scene: self.practiceScene, surface: self.practiceSurface, throw: self.throwLevel)
            try offline.aimAtEnd()
          }
        }
      }
    }
  }
  /// The computer's turn against the computer watched at 1x, 2x or 4x (`CpuSpeed`), kept
  /// on the device across turns and matches. Solo only: the session ignores it on a pitch.
  var cpuSpeed = CpuSpeed.load(.standard) {
    didSet {
      CpuSpeed.keep(cpuSpeed, in: .standard)
      offline?.cpuSpeed = cpuSpeed
    }
  }
  /// The practice pitch's surface: its scene's own (engine 1.10.0: "A scene, pitch
  /// surface, set are a single unit"; no scene leaves a choice).
  var practiceSurface: Surface { SceneID.entry(practiceScene).surface }
  /// The practice behind the home card in the practice's scene and surface, then shown.
  func openPractice() {
    if guideIfNeeded(then: { [weak self] in self?.openPractice() }) { return }
    perform {
      if let offline,
        (offline.scene.look ?? "day") != practiceScene || offline.scene.surface != practiceSurface
          || offline.practiceThrow != offline.sentThrowLevel(throwLevel)
      {
        try offline.practice(scene: practiceScene, surface: practiceSurface, throw: throwLevel)
      }
      try offline?.aimAtEnd()
      screen = .practice
      count(.practiceStarted)
      count(.scene(practiceScene))
    }
  }
  /// The scene the screen shows (the pitch's look and the controls' skin): a
  /// match's own (play, watching, a reopened or shared match, its replay), the
  /// solo options' pick over the pitch behind them, the lobby's choice on a
  /// pitch that takes one, the practice's; the day for the cards outside any
  /// pitch. An unknown id is the day (SceneID.shown).
  var shownScene: String {
    switch screen {
    case .home, .onlineEntry, .join, .invalidLink, .display: return "day"
    case .settings: return settingsReturn == .settings ? "day" : scene(on: settingsReturn)
    default: return scene(on: screen)
    }
  }
  private func scene(on screen: Screen) -> String {
    switch screen {
    case .home, .onlineEntry, .join, .invalidLink, .settings, .makePitch: return "day"
    case .options:
      return pitch?.options.takesScene == true ? SceneID.shown(selections["scene"]) : "day"
    case .pitch:
      if let online, online.stage != .match { return online.lobbyScene }
      return SceneID.shown(pitch?.scene.look)
    default: return SceneID.shown(pitch?.scene.look)
    }
  }
  /// How to throw, from a menu's grid; DONE goes back to the menu it came from.
  func openHowTo() {
    showMode("lesson") { [weak self] in
      if self?.screen == .practiceMenu { self?.openPractice() }
    }
  }
  /// Where Settings goes back to.
  var settingsReturn = Screen.home
  /// Settings opened from home (the web's /settings/ page), not over a match: in a window
  /// at least 1100 by 600 it is the profile page in two columns (SettingsCard).
  func openSettings() {
    // from the home, a page over the tab with the bars still showing (the web's shell,
    // 3.1); over a match, the card
    if screen == .home || screen == .onlineEntry {
      if screen != .home { screen = .home }
      homePath = []
      settingsOver = true
      return
    }
    settingsReturn = screen
    screen = .settings
  }
  /// The player's name, the device's one value (PlayerName): a generated name, picked
  /// in Settings (a guest only: signed in, the profile names the player). A change is kept and, on a
  /// pitch, told to the room. Never typed.
  var name = "" {
    didSet {
      guard name != oldValue, let names = offline?.names else { return }
      name = PlayerName.store(name, in: .standard, names: names)
      nameRow?.set(name)
      namePicker?.set(name)
      share?.guestRenamed(name)
      if let online { perform { try online.profile(name: name) } }
    }
  }
  /// Signed in with a profile: its name, typed or made (the web's profileName, #395;
  /// Jamie, 2026-12-10: "All account holders use their username"). Nil for a guest, or
  /// signed in with no profile yet. With one there is no name picker anywhere: the name
  /// changes only with EDIT PROFILE.
  var profileName: String? {
    guard account.isOn, let n = account.account?.card?.name, !n.trimmingCharacters(in: .whitespaces).isEmpty
    else { return nil }
    return n
  }
  /// The name a match is played under: the profile's when the engine takes it (a made
  /// name, or a typed one in the engine's shape), else the device's generated name, as a
  /// guest plays (the web's playedName).
  var playedName: String {
    guard let p = profileName, let names = offline?.names else { return name }
    if names.passes(.player, p) { return p }
    let t = names.typed(.player, p)
    return t.ok && t.text == p ? p : name
  }
  /// The device's name row (NameRowModel), one for every screen that picks the name.
  private(set) var nameRow: NameRowModel?
  /// Settings' name picker (2.1.2, `NamePickerModel`, the Names board).
  private(set) var namePicker: NamePickerModel?
  /// The menu's Raising (Jamie, 2026-11-19): every kubb of this device's raised by the
  /// engine's choice for the rest of this match (AutoRaise). Not kept on the device.
  var raiseAutomatically: Bool {
    get { pitch?.raiseAutomatically ?? false }
    set {
      pitch?.raiseAutomatically = newValue
      refresh()
    }
  }
  let save = MatchSave(file: GameModel.keptMatchFile)
  /// The kept solo match's file. A review launch (`MATCH_REVIEW`, Debug only) keeps its
  /// match apart, so a match a UI test starts there is never carried on by the next launch.
  private static var keptMatchFile: URL {
    #if DEBUG && targetEnvironment(simulator) && KUBB_FIELD_PREVIEW
      // Two candidates can share a major.minor but produce different hashes.
      // Keep each save, replay trail and completed match in its own folder.
      return URL.applicationSupportDirectory.appending(path: "FieldPractice/\(fieldDigest ?? "missing")/solo-match.json")
    #else
      #if DEBUG
        if ProcessInfo.processInfo.environment["MATCH_REVIEW"] != nil {
          return URL.temporaryDirectory.appending(path: "review-kept-match.json")
        }
        // a UI test of a game left and gone back to, over several launches
        if let own = ProcessInfo.processInfo.environment["KEPT_MATCH_REVIEW"], UUID(uuidString: own) != nil {
          return URL.temporaryDirectory.appending(path: "review-kept-\(own).json")
        }
      #endif
      return URL.applicationSupportDirectory.appending(path: "solo-match.json")
    #endif
  }

  init() {
    // the site's served name words kept from the last launch, before any engine is asked
    // to check a name (NamesWordsCheck, ServedNames)
    NamesWordsCheck.shared.giveKept()
    // and the served badge list (BadgeCheck, BadgeDefs)
    BadgeDefs.check.giveKept()
    defer {
      // (a Home call answers the modes too)
      account.api.homeModes = { [weak self] in self?.modes.heard($0) }
      ErrorReporter.shared.isOn = { [weak self] in self?.isOn(.errorReports) ?? true }
      // version 2: a report carries the match's moment and the match, names as placeholders
      ErrorReporter.shared.detail = { [weak self] in self?.errorDetail() ?? ErrorDetail() }
      CrashReports.start()
    }
    do {
      let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
      #if DEBUG && targetEnvironment(simulator) && KUBB_FIELD_PREVIEW
        // A separate simulator product. Never replace a bundled engine or
        // silently show a baseline pitch when the local profile is missing.
        guard Bundle.main.bundleIdentifier == "com.throwingwood.app.fieldpractice",
          let digest = Self.fieldDigest, digest.count == 64, digest.allSatisfy(\.isHexDigit),
          let folder = Bundle.main.url(forResource: "FieldPractice", withExtension: nil)
        else {
          throw EngineError.missingSources("FieldPractice")
        }
        let session = try PitchSession(appVersion: version, catalog: EngineCatalog(newest: folder))
        guard session.catalog.carried.count == 1, session.railAt == "FIELD 5" else {
          throw EngineError.missingSources("Build the development engine with --field")
        }
        offline = session
      #else
        offline = try PitchSession(appVersion: version)
        offline?.handCounts = .shared
      #endif
    } catch {
      offline = nil
      self.error = String(describing: error)
      reportError(error)
      return
    }
    defer {
      feedback.onPitch = feelsPitch
      countScreen()
    }
    if Self.appleEnabled {
      account.appleAuthorized = { user in
        let state = try await ASAuthorizationAppleIDProvider().credentialState(forUserID: user)
        return state == .authorized
      }
    }
    _ = NetworkPath.shared  // a share asked for offline knows at once
    wireLocalEmotes()
    Self.dropOldReels()
    guard let pitch = offline else { return }
    // a turn's hand-off is a status cue, never a card to tap through (the web's, 1.33.0)
    pitch.handoffCues = true
    pitch.cpuSpeed = cpuSpeed
    feedback.attach(pitch)
    let defaults = UserDefaults.standard
    let remembered = defaults.string(forKey: "pitch.practiceScene")
    practiceScene = pitch.options.card(remembered)?.scene ?? "day"
    if let remembered, remembered != practiceScene {
      defaults.set(practiceScene, forKey: "pitch.practiceScene")
    }
    selections = pitch.options.load(defaults)
    lineup = Backyard.load(computer: selections["computer"], from: defaults)
    name = PlayerName.load(defaults, names: pitch.names)
    // a signed-in card's name is the device's name (the web's device.setName)
    account.cardChanged.append { [weak self] card in self?.followCard(card) }
    let row = NameRowModel(names: pitch.names, kind: .player, text: name, label: gameText("Your name"))
    row.onChange = { [weak self] in self?.name = $0 }
    nameRow = row
    let picker = NamePickerModel(names: pitch.names, kind: .player, text: name, label: gameText("Your name"))
    picker.onChange = { [weak self] in self?.name = $0 }
    namePicker = picker
    perform {
      #if (targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)) && !KUBB_FIELD_PREVIEW
        if let mode = ProcessInfo.processInfo.environment["GONE_REVIEW"] {
          beginGoneReview(mode)
          return
        }
        if let mode = ProcessInfo.processInfo.environment["PIN_REVIEW"], mode != "host" {
          beginPinReview(mode)
          return
        }
        if let mode = ProcessInfo.processInfo.environment["ONLINE_REVIEW"] {
          beginReview(mode)
          return
        }
        if let mode = ProcessInfo.processInfo.environment["SHARE_REVIEW"] {
          // a finished match against the computer behind the card, as on the winner card
          let snapshot = try String(
            contentsOf: URL.temporaryDirectory.appending(path: "review-solo.json"), encoding: .utf8)
          try pitch.restore(snapshot, save: nil)
          pitch.dismissHandoff()
          beginShareReview(mode)
          return
        }
        let review = ProcessInfo.processInfo.environment["MATCH_REVIEW"]
        if let mode = review {
          selections = pitch.options.defaults
          lineup = Backyard(b: [selections["computer"] ?? "beginner"])
          // the solo options' Scene row picked (the review tools' --scene), with its ground
          if let look = ProcessInfo.processInfo.environment["REVIEW_SCENE"] {
            selections = pitch.options.choosing(scene: look, selections)
          }
          name = "Brave Birch"  // a generated name for the pictures (the fixtures' own say "You")
          if mode == "home" { return }
          if mode == "options" || mode == "scenes" {
            #if DEBUG
              // Start each review with an empty review save, even on a reused simulator.
              try save.clear()
            #endif
            // `scenes`: the options as PLAY A BOT opens them, on the scene picker
            sceneFirst = mode == "scenes"
            screen = .options
            return
          }
          if mode == "settings" {
            screen = .settings
            return
          }
          if mode == "replay" || mode == "replayend" {
            #if DEBUG
              // REPLAY of a short match against the bots: a throw part way, paused, or the end
              let replay = try SoloReplay(match: SoloReplay.reviewMatch(appVersion: Self.version), appVersion: Self.version)
              for _ in 0..<100_000 where mode == "replayend" ? !replay.ended : (replay.board.playbackProgress ?? 0) < 0.4 {
                try replay.tick(1.0 / 30)
              }
              if mode == "replay" { replay.setPlaying(false) }
              // the match behind it, so its way back has a screen
              showReplay(replay, link: nil)
            #endif
            return
          }
          if mode == "account" {
            // the signed-in profile, which holds Settings (needs SOCIAL=accounts and REVIEW_ACCOUNT)
            openSettings()
            return
          }
          if mode == "emoteshop" || mode == "emoteprofile" {
            // your profile with the emotes' row and most used, or the shop (needs
            // SOCIAL=accounts,pitches,emotes, REVIEW_ACCOUNT, CHIPS_REVIEW and EMOTES_REVIEW)
            // (3.1: the Locker and You tabs, shown once the account and its chips are in)
            homeTab = mode == "emoteshop" ? .locker : .you
            return
          }
          if mode == "avatars" {
            // the profile's 28 avatars (2.1.2 art; needs SOCIAL=accounts)
            accountSheet = .card(first: false)
            return
          }
          if mode == "spin" {
            // the practice pitch in the review's scene, drilling a kubb at SPIN's most
            practiceScene = ProcessInfo.processInfo.environment["REVIEW_SCENE"] ?? "day"
            openPractice()
            try pitch.reviewDrill()
            return
          }
          if mode == "practice" {
            // the practice pitch in the review's scene, aiming (the new look's strip and tray)
            practiceScene = ProcessInfo.processInfo.environment["REVIEW_SCENE"] ?? "day"
            openPractice()
            return
          }
          if mode == "practicemenu" {
            // the practice pitch's menu card (stage 3: its rows segmented bars), in the
            // review's scene
            practiceScene = ProcessInfo.processInfo.environment["REVIEW_SCENE"] ?? "day"
            openPractice()
            screen = .practiceMenu
            return
          }
          let snapshot = try String(
            contentsOf: URL.temporaryDirectory.appending(path: "review-solo.json"), encoding: .utf8)
          try pitch.restore(snapshot, save: nil)
          screen = .match
          if mode != "handoff" { pitch.dismissHandoff() }
          raiseAutomatically = mode == "raiseauto" || mode == "raisetip"
          if mode == "raiserest" { pitch.raiseRest() }
          if mode == "menu" { screen = .menu }
          if mode == "moment" {
            // the end card with its badge row (a guest's strip with MOMENT_GUEST, the
            // MatchEnd board)
            let guest = ProcessInfo.processInfo.environment["MOMENT_GUEST"] != nil
            endBadges = EndBadges(
              key: "review",
              changes: guest
                ? []
                : [
                  BadgeChange(id: "kingsEnd", family: "throws", name: gameText("King's end"), from: "beginner", to: "club"),
                  BadgeChange(id: "played", family: "matches", name: gameText("Played"), from: nil, to: "beginner"),
                ],
              // the board's example player with this match counted
              after: ["kingsEnd": BadgeCount(3, 2), "played": BadgeCount(1, 1), "winner": BadgeCount(1, 1)],
              guest: guest)
            // and the chips this match paid (MOMENT_CHIPS, invented numbers)
            if !guest, ProcessInfo.processInfo.environment["MOMENT_CHIPS"] != nil {
              endChips = EndChips(key: "review", amount: 40, balance: 1_240)
            }
          }
          if mode == "emotes" || mode == "emoted" {
            // the picker open, or one at each place (invented names; the art from the
            // site's stand-in on 127.0.0.1)
            let emotes = PitchEmotes()
            emotes.review(
              mine: EmoteReview.mine(),
              playing: mode == "emoted"
                ? [(.far, "on-fire", "SALTY MOSS"), (.near, "ready", nil), (.crowd, "crown-tip", "CROWD · BRAVE BIRCH")]
                : [])
            reviewEmotes = emotes
            emoteOpen = mode == "emotes"
          }
          // the real picker over this device's own match (EMOTE_OPEN=1, with
          // SOCIAL=accounts,pitches,emotes, REVIEW_ACCOUNT and EMOTES_REVIEW): through the
          // player's aim (aim), or on the end card (winner)
          if ProcessInfo.processInfo.environment["EMOTE_OPEN"] != nil { emoteOpen = true }
          if mode == "report" || mode == "feedback" || mode == "painted" {
            // the feedback card over the match, as FEEDBACK in its menu opens it (the
            // review's kind: ReportCard's own default where it has a last throw)
            report = try pitch.captureReport(size: .zero, scale: 3)
            reportReturn = .match
            screen = .report
          }
          if mode == "matchsettings" {
            // Settings from the match's menu, in the match's scene
            screen = .menu
            openSettings()
          }
          if mode == "sheet" { showSheet() }
          return
        }
        if ProcessInfo.processInfo.environment["PITCH_REVIEW"] != nil {
          openPractice()
          return
        }
      #endif
      // a kept Kid match is never carried on (Kid mode is gone: `PitchSession.isKidMatch`)
      if UserDefaults.standard.bool(forKey: Self.leftGameKey), try save.holdsUnfinished() {
        leftGame = true
      } else if let snapshot = try save.read(), !PitchSession.isKidMatch(snapshot), try resumeKept(snapshot, on: pitch) {
        screen = .match
      }
    }
  }

  /// The kept solo match back on the pitch. One made on an engine this build no longer
  /// carries cannot be played on (docs/ENGINES.md): it is dropped, with its trail, and
  /// the player told in one sentence (a match in progress "can no longer be continued", a
  /// finished one "replayed": `VersionWords.oldKept`); the caller starts afresh. True when
  /// restored.
  func resumeKept(_ snapshot: String, on pitch: PitchSession) throws -> Bool {
    do {
      // the device's own match: the plain restore (typed names from before generated
      // names stay, seen only by this device's player; a share checks the whole match)
      try pitch.restore(snapshot, save: save)
      // a match kept on its winner card was counted finished before the relaunch
      countedSoloOpen = pitch.need?.kind != "over"
      return true
    } catch let old as OldMatch {
      save.dropOld(engine: old.engine)
      notice = VersionWords.oldKept(snapshot)
      count(.oldDataRefused)
      return false
    }
  }

  /// A throw the engine is still computing (engine 1.7.0, sliced a frame at a time) lands
  /// now, its action kept and the match saved, before the app leaves the screen: the scene
  /// going inactive or to the background (kubb-engine docs/CLIENTS.md "1.7.0: sliced
  /// throws", item 6). Leaving a match does it in the session itself (`practice`, `openMatch`).
  func finishFlights() {
    if let online, replay == nil {
      online.finishFlights()  // the board's and the pitch's, this device's own throw sent
    } else {
      perform { try pitch?.finishFlight() }
    }
  }

  func perform(_ body: () throws -> Void, fileID: String = #fileID, line: Int = #line) {
    do {
      try body()
      refresh()
    } catch {
      self.error = String(describing: error)
      reportError(error, fileID: fileID, line: line)
    }
  }
  /// A caught error to the api's `report` (ErrorReporter: release device builds, within
  /// its caps, while versions.json's `errorReports` is on).
  func reportError(_ error: Error, fileID: String = #fileID, line: Int = #line) {
    ErrorReporter.shared.report(error, engine: pitch?.engine.engineVersion, mode: errorMode, fileID: fileID, line: line)
  }
  /// An error report's part from the game (version 2, ErrorDetail.swift): the match's
  /// moment, the match with every name a placeholder, and the computer's level.
  func errorDetail() -> ErrorDetail {
    var detail = pitch?.errorDetail() ?? ErrorDetail()
    if let level = botLevel?.lowercased(), ErrorContext.levels.contains(level) {
      detail.context.append(("level", .string(level)))
    }
    // the match's tags, never a player's: the pitch's on a pitch, the kept solo match's
    // while its end card shows
    let kept = keptGame.flatMap { k in
      online == nil && sealed == nil && bots == nil && replay == nil && momentFor == k.key && offline?.need?.kind == "over" ? k.tag : nil
    }
    detail.context.append(contentsOf: ErrorContext.matchTags(pitch: online?.pitchTag, game: kept))
    return detail
  }
  /// Where the player was, as the api's `mode` names it.
  var errorMode: ErrorMode {
    if replay != nil { return .watch }
    if let online { return online.observing ? .observe : .pitch }
    if sealed != nil || bots != nil { return .watch }
    switch screen {
    case .home: return .home
    case .settings: return .settings
    case .practice, .practiceMenu: return .practice
    case .options, .match, .menu, .sheet, .share, .link: return .solo
    default: return .other
    }
  }
  func refresh() {
    guard let pitch else { return }
    if playing != pitch.playing { playing = pitch.playing }
    if aims != pitch.canAim { aims = pitch.canAim }
    if result != pitch.result { result = pitch.result }
    if let news = pitch.raiseNews, news.id != raiseNewsID {
      raiseNews = news.text
      raiseNewsID = news.id
    }
    if slow != (pitch.playing && pitch.slow) { slow = pitch.playing && pitch.slow }
    if kingWarning != pitch.kingWarning { kingWarning = pitch.kingWarning }
    if revision != pitch.revision { revision = pitch.revision }
    // the session is no observed thing: a scene picked in practice's menu changes the
    // controls' colours here
    SkinStore.shared.use(shownScene)
  }
  func enter(
    _ link: PitchLink, create: Bool, counted: Bool = true, made: PitchMade? = nil, madePin: String? = nil,
    linkPin: String? = nil, groupTries: Int = 0
  ) {
    // a build too old to play online (versions.json's onlinePlay) joins nothing: PLAY
    // ONLINE's card says why, with UPDATE (UpdateCards.swift)
    guard !update.blocksOnline else {
      if online != nil { leaveOnline() }
      screen = .onlineEntry
      return
    }
    perform {
      let pitch = try OnlinePitch(
        url: PitchConfiguration.server(from: settings), link: link, create: create,
        name: name, throw: throwLevel, appVersion: Self.version, api: PitchConfiguration.client,
        identities: KeychainPitchIdentities.shared,
        // one connection and one lobby for every game played here
        playsAny: true, cards: pitchCards, made: made, madePin: madePin, linkPin: linkPin)
      pitch.board.handCounts = .shared
      if online != nil { leaveOnline() }
      // the cards are asked for this pitch, as a player or a watcher: a player's keeps
      // this device the account's one in use (API.md "The device in use"). After the
      // pitch before is left, which takes the cards off it (Codex on #351); an answer
      // asked meanwhile for the one before is dropped.
      account.cards.use(pitch: link.code, watch: link.observe)
      sealed = nil
      pitch.pitchNames = socialOn(.accounts) && socialOn(.names)
      // faces beside names (3.0, web #403)
      pitch.facesOn = socialOn(.pitches)
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        // the host's PIN row with its digits (PIN_REVIEW=host beside ONLINE_REVIEW=host)
        if ProcessInfo.processInfo.environment["PIN_REVIEW"] == "host" { pitch.reviewPin("4071") }
      #endif
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        // the review pictures' games: tonight's three, a streak, and an evening before
        if ProcessInfo.processInfo.environment["GAMES_REVIEW"] != nil {
          let now = Int(Date().timeIntervalSince1970 * 1000), min = 60_000
          let them = ("Brave Birch", "Salty Moss")
          pitch.reviewGames(
            [(1, 2 * 1440, "B"), (2, 2 * 1440 - 30, "A"), (3, 50, "A"), (4, 30, "A"), (5, 8, "A"), (6, 1, nil)]
              .map { n, ago, w in
                GameLine(
                  n: n, v: now - ago * min, winner: w, turn: 14 + n * 3, a: them.0, b: n == 2 ? gameText("Computer") : them.1,
                  tag: "#G4MEZ7W\(n + 1)")
              })
        }
      #endif
      wireEmotes(pitch)
      pitch.board.handoffCues = true
      feedback.silence()
      feedback.attach(pitch.board)
      online = pitch
      screen = .pitch
      // the welcome (2.1.2, the Arriving board): a device that has never thrown, arriving
      // on someone else's pitch to play, sees the pitch first (WelcomeCard)
      welcomeCode = !create && !link.observe && Self.firstVisit ? link.code : nil
      if counted { count(create ? .pitchCreated : link.observe ? .pitchWatched : .pitchJoined) }
      pitch.onMove = { [weak self, weak pitch] target in
        guard let pitch else { return }
        self?.followMove(target, from: pitch)
      }
      pitch.changed = { [weak self, weak pitch] in
        guard let self, let pitch, online === pitch else { return }
        // a replay plays on, and hears of it when it closes (`closeReplay`)
        if replay != nil { return }
        if !pitch.mayMove { otherGameOpen = false }
        arrive(pitch)
        fillPlace(pitch)
        followGame(pitch)
        // As on web, a spectator can arrive before the players. Only a
        // moved watcher waits. Normal empty links keep the No game card.
        if groupTries > 0, pitch.observing, pitch.stage == .noGame, !waitingForGroup {
          waitingForGroup = true
          let owner = account.account?.id
          Task { [weak self, weak pitch] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, let pitch, self.online === pitch else { return }
            self.waitingForGroup = false
            guard pitch.stage == .noGame, self.screen == .pitch, self.account.account?.id == owner else { return }
            self.enter(pitch.link, create: false, counted: false, groupTries: groupTries - 1)
          }
        }
        if let next = pitch.houseCopy {
          // a busy house copy sent this player on (2.1, PROTOCOL.md 4b "Nobody waits"):
          // the next copy, joined as this one was, with nothing said of the move
          enter(next, create: false, counted: false)
          return
        }
        if pitch.stage == .sealed {
          openSealed(pitch.link)  // a shared match: watched from its replay
          return
        }
        if screen == .link, let linkCard {
          // the card stays through a reconnect (the foreground's among them) and a
          // rematch's lobby; a match starting, or the pitch gone, closes it
          if !linkCard.staysOpen(on: pitch.stage, finished: pitch.controller.finishedReplay) {
            screen = pitch.stage == .match && pitch.pitch.variant == nil ? .match : .pitch
          }
        } else if pitch.stage == .match, pitch.pitch.variant != nil {
          // its mode's own screen is over the pitch (followGame)
          if screen == .match { screen = .pitch }
        } else if pitch.stage == .match {
          countMatchStarted()
          if screen == .pitch { screen = .match }
          // Settings opened from the lobby stays open when another player starts
          // the match; its BACK then goes to the match, not to a lobby that is gone
          if screen == .settings, settingsReturn == .pitch { settingsReturn = .match }
          if screen == .report, reportReturn == .pitch { reportReturn = .match }
        } else if screen == .settings {
          // and back to the lobby when the match it would return to is over
          if settingsReturn == .match { settingsReturn = .pitch }
        } else if screen == .report, reportReturn == .pitch || reportReturn == .match {
          // feedback being written stays through a reconnect (a look at another app is one)
          // and the match's end: what was typed is only in the card
          reportReturn = .pitch
        } else {
          screen = .pitch
        }
        onlineRevision += 1
        refresh()
      }
      pitch.connect()
    }
  }
  func join(_ text: String) {
    linkTask?.cancel()
    // a link opened on an iPad showing the pitch display: the game again, then the link
    if display != nil { closeDisplay() }
    guard let link = PitchLink(text) else {
      modeLaunch = nil
      screen = .invalidLink
      return
    }
    // one game's link (`#<n>`): its replay, never a join (ReplayBar.swift)
    if let n = PitchLink.game(in: text), !link.observe {
      modeLaunch = nil
      openGame(code: link.code, n: n)
      return
    }
    // the owner's link may carry its PIN (`#pin=4821`, the Join board): used once, for
    // this join, and never kept or shown
    let variant = URLComponents(string: text)?.queryItems?.first { $0.name == "variant" }?.value
    join(link, linkPin: SharePitch.pin(in: text), variant: variant)
  }
  /// A pitch by its link: the one open already if it is the same (watching or
  /// playing alike), else a new join. `link.observe` joins as an observer.
  func join(_ link: PitchLink, linkPin: String? = nil, variant: String? = nil) {
    linkTask?.cancel()
    modeLaunch = nil
    guard !Self.offlineCandidate, !update.blocksOnline, linkPin == nil || variant != nil else {
      if variant == nil { joinKubb(link, linkPin: linkPin) } else { screen = .invalidLink }
      return
    }
    linkTask = Task { [weak self] in
      guard let self else { return }
      do {
        // no answer about an ordinary link opens Kubb (PitchDoor): an api that is down
        // never keeps players off a pitch
        let door = try await PitchDoor.find(link.code, named: variant, api: account.api)
        guard !Task.isCancelled else { return }
        switch door {
        case .kubb: joinKubb(link, linkPin: linkPin)
        case .none: screen = .invalidLink
        case .mode(let mode):
          // an alert tapped from a cold start is here before the api has said who this is
          if !account.signedIn {
            account.isOn = socialOn(.accounts)
            await account.settle()
          }
          guard !Task.isCancelled else { return }
          // a paused mode too: its game under way is played to its end, and the pitch
          // server starts no new one
          guard ModeAccess.modes.contains(mode) else { notice = gameText("This one is not open yet"); return }
          joinKubb(link, linkPin: linkPin)
        }
      } catch {
        guard !Task.isCancelled else { return }
        notice = AccountWords.of(error)
      }
    }
  }

  /// A pitch opened as Kubb because the api was slow, and refused as too new for this app:
  /// opened in its own mode once the api says it has one (PitchDoor.mode).
  func openInItsMode() async {
    guard let room = online, let mode = await PitchDoor.mode(of: room.link.code, api: account.api),
      !Task.isCancelled, online === room else { return }
    join(room.link, variant: mode)
  }

  private func joinKubb(_ link: PitchLink, linkPin: String?) {
    // a PIN link opened while this pitch's PIN card is up: the join starts again with it,
    // so the link lets them in (Codex on #262)
    if let online, online.link == link, !(linkPin != nil && online.pinGate != nil) {
      switch online.stage {
      case .connecting, .reconnecting, .lobby, .match:
        screen = online.stage == .match && online.pitch.variant == nil ? .match : .pitch
        followGame(online)
        return
      default: break
      }
    }
    enter(link, create: false, linkPin: linkPin)
  }
  /// Join with a code over where it was opened (Play online, a pitch not found); CANCEL
  /// goes back there.
  func openJoinCode() {
    joinInput = ""
    joinReturn = screen == .join ? joinReturn : screen
    screen = .join
  }
  var joinReturn = Screen.home
  /// The making card's choices while it is open, and the screen CANCEL goes back to.
  var making: MakingState?
  var makingReturn = Screen.home
  /// The pitch the welcome is shown for, until JOIN THE GAME (WelcomeCard).
  var welcomeCode: String?
  /// A device that has never thrown (the web's `firstVisit`: no throw of its own kept).
  static var firstVisit: Bool {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      // the welcome's review picture (FIRST_VISIT=1)
      if ProcessInfo.processInfo.environment["FIRST_VISIT"] == "1" { return true }
    #endif
    return HandMilestones.shared.firstVisit
  }
  /// Join with a code (2.1.2, the Arriving board): the whole code or a pasted link
  /// (`JoinCode`), a pitch link as it is (an observer's, one game's); false when it reads
  /// as no pitch, so the screen says so and keeps the letters.
  @discardableResult func joinCode(_ text: String) -> Bool {
    if PitchLink(text) != nil {
      join(text)
      return true
    }
    // a link inside pasted words ("Join me! https://…/p/<code>?observe=1#3"): the link
    // whole, so an observer's link watches and one game's opens that game
    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    if let link = words.first(where: { $0.lowercased().contains("/p/") && PitchLink($0) != nil }) {
      join(link)
      return true
    }
    guard let code = JoinCode.read(text), let link = PitchLink(code) else { return false }
    join(link)
    return true
  }
  /// The card a pitch with a PIN shows someone new (PinViews.swift), while it asks.
  var pinGate: PinGate? {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let reviewPinGate { return reviewPinGate }
    #endif
    return online?.pinGate
  }
  /// JUST WATCH on it: to watch instead (asked for the PIN too); not for a watcher.
  var pinGateWatch: (() -> Void)? {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if reviewPinGate != nil { return {} }
    #endif
    guard let online, !online.observing else { return nil }
    return { [weak self] in self?.enter(online.link.observing(true), create: false) }
  }
  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    /// PIN_REVIEW's gate, with invented names and no pitch behind it (OnlineCards.swift).
    var reviewPinGate: PinGate?
    /// GONE_REVIEW's dead link (OnlineCards.swift).
    struct ReviewGone {
      let closed: Bool
      let scene: String?
      let record: PitchRecord?
      let rows: [PitchRow]
    }
    var reviewGone: ReviewGone?
  #endif
  /// A match of a game mode is played on the mode's own screen, over this pitch; the lobby
  /// is this one for all of them. Between a match and the next the screen waits a moment,
  /// so PLAY AGAIN goes straight on.
  func fillPlace(_ pitch: OnlinePitch) {
    // to play or only to watch is theirs to say first, on the welcome
    guard welcomeCode == nil else { return }
    pitch.fillPlace(picking: coming != nil || arriving || takingGroup || !gamesToPick.isEmpty)
  }
  private func followGame(_ pitch: OnlinePitch) {
    if pitch.stage == .match, let variant = pitch.pitch.variant {
      modeCloses?.cancel()
      modeCloses = nil
      guard modeLaunch?.adopted !== pitch || modeLaunch?.plays != pitch.pitch.plays else { return }
      openMatch(variant, on: pitch)
      return
    }
    guard modeLaunch?.adopted === pitch else { return }
    switch pitch.stage {
    case .connecting, .reconnecting: return
    case .lobby where pitch.pitch.variant != nil:
      guard modeCloses == nil else { return }
      modeCloses = Task { [weak self, weak pitch] in
        try? await Task.sleep(for: .milliseconds(1200))
        guard !Task.isCancelled, let self, let pitch, online === pitch else { return }
        modeCloses = nil
        if pitch.stage != .match { closeMatch(pitch) }
      }
    default:
      modeCloses?.cancel()
      modeCloses = nil
      closeMatch(pitch)
    }
  }
  private func closeMatch(_ pitch: OnlinePitch) {
    guard modeLaunch?.adopted === pitch else { return }
    modeLaunch = nil
    feedback.attach(pitch.board)
    onlineRevision += 1
    refresh()
  }
  func leaveOnline() {
    guard let online else { return }
    modeCloses?.cancel()
    modeCloses = nil
    if modeLaunch?.adopted === online { modeLaunch = nil }
    otherGameOpen = false
    (coming, inviting, gamesToPick) = (nil, false, [])
    takingGroup = false
    waitingForGroup = false
    online.onMove = nil
    online.changed = nil
    online.board.onFeedback = nil
    online.board.cancelFeedback = nil
    self.online = nil
    report = nil
    linkCard = nil
    // off every pitch: a card renewed now is asked for none
    account.cards.use(pitch: nil, watch: false)
    Task { await online.leave() }
  }

  /// USE HERE (web 3.2.25): this device becomes the account's one in use, then the pitch
  /// is entered again with a card asked for it. False when the api did not take it.
  func useHere(_ link: PitchLink) async -> Bool {
    // the card renewed for this pitch, then the pitch joined again with it
    guard await useThisDevice() else { return false }
    guard screen == .pitch, online?.link.code == link.code else { return true }
    enter(link, create: false, counted: false)
    return true
  }
  /// This device becomes the account's one in use, and its card is renewed. False when the
  /// api did not take it.
  func useThisDevice() async -> Bool {
    do { try await account.api.useHere() } catch { return false }
    _ = await account.cards.renew()
    return true
  }
  // MARK: - An iPad as the pitch display

  /// The Apple TV's screens on this iPad (PitchDisplay/, docs/ONLINE.md "An iPad as the
  /// pitch display"), over the game while open: the iPad hosts pitches that the players join and
  /// throw on from their phones, with the TV's attract match, screensaver and kiosk.
  private(set) var display: DisplayModel?
  /// Play online offers it on an iPad only (the owner, 2026-12-04: "bring the kiosk option
  /// to iPad so friends could use a spare iPad as the pitch display while they are playing").
  var offersDisplay: Bool { UIDevice.current.largeScreen }

  func openDisplay() {
    guard display == nil, offersDisplay else { return }
    feedback.silence()
    if online != nil { leaveOnline() }
    let d = DisplayModel()
    d.sharedLanguage = account.language
    d.onClose = { [weak self] in self?.closeDisplay() }
    display = d
    screen = .display
    AppCounter.shared.count(.action(.displayOpened))
  }

  /// HOME on the display's start screen: back to Play online.
  func closeDisplay() {
    guard let d = display else { return }
    display = nil
    d.close()
    screen = .home
    refresh()
  }

  /// HOME: Home itself, as the web's and Android's, not the tab a pitch was opened from.
  /// A replay goes back to the games it was opened from.
  func home() {
    if replay == nil { homeTab = .play }
    back()
  }
  /// BACK: off the pitch, to the tab it was opened from.
  func back() {
    feedback.silence()
    if replay != nil {
      let from = replayPlace?.screen
      dropReplay()
      homePath = []
      if from == .home {
        screen = .home
        refresh()
        return
      }
    }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      reviewPinGate = nil
      reviewGone = nil
    #endif
    if sealed != nil {
      // the solo match behind it, if any, stays as it was
      sealed = nil
      screen = .home
      refresh()
      return
    }
    if bots != nil {
      screen = .home
      refresh()
      return
    }
    if online != nil {
      leaveOnline()
      screen = .home
      refresh()
      return
    }
    perform {
      if pitch?.need?.kind == "over" { try save.clear() }
      try pitch?.practice(scene: practiceScene, surface: practiceSurface, throw: throwLevel)
      screen = .home
    }
  }
  /// The Backyard's game left in the middle: Home's button says Resume.
  private(set) var leftGame = false
  /// Set while a game was left by HOME: the next launch opens on Home, which offers it. A
  /// game the app was closed in still opens again at once.
  private static let leftGameKey = "solo.left"
  private func noteLeftGame() {
    leftGame = (try? save.holdsUnfinished()) == true
    if screen == .home {
      UserDefaults.standard.set(leftGame, forKey: Self.leftGameKey)
    } else if online == nil, bots == nil {
      UserDefaults.standard.set(false, forKey: Self.leftGameKey)
    }
  }
  /// PLAY THE COMPUTER: the kept match carried on, else the Backyard lobby. A kept Kid
  /// match is never carried on (Kid mode is gone from the apps, Jamie, 2026-12-09:
  /// `PitchSession.isKidMatch`): the lobby, and the next match replaces it.
  func solo() {
    perform {
      if let pitch, let text = try save.read(), !PitchSession.isKidMatch(text), try resumeKept(text, on: pitch) {
        screen = .match
      } else {
        // nothing to carry on (an older engine's match was let go just now)
        keptWaits = false
        screen = .options
      }
    }
  }
  /// A match still to finish is asked about first, over the Backyard: RESUME or NEW MATCH.
  func askKept() {
    keptWaits = (try? save.holdsUnfinished()) == true
  }
  /// PLAY in the Backyard lobby: the lineup's match, with this game's throw (`play`, from
  /// the lobby; else the device's). The options and the lineup are kept for next time,
  /// the throw is not (the web's backyard.js).
  func start(throw play: String? = nil) {
    if guideIfNeeded(then: { [weak self] in self?.start(throw: play) }) { return }
    share = nil
    perform {
      // the match plays the scene's set (startSolo), and that is what is kept
      guard let pitch else { return }
      selections["computer"] = lineup.computer
      try pitch.startSolo(
        name: playedName, selections: selections, throw: play ?? throwLevel, save: save, lineup: lineup)
      countMatchStarted()
      lineup.keep(in: .standard)
      pitch.options.keep(selections, in: .standard)
      selections = pitch.options.starting(selections)
      screen = .match
    }
  }
  /// BY HAND on the raise panel: back to choosing the ends.
  func raiseByHand() {
    pitch?.raiseByHand()
    refresh()
  }
  func showSheet() {
    sheetReturn = screen
    perform {
      sheet = try pitch?.sheet()
      screen = .sheet
    }
  }
}
