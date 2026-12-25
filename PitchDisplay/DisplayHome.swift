import KubbPitch
import KubbRenderer
import SwiftUI

// Pick a pitch at TV size, scene first (Throwing Wood 3.0 polish, the canvas's TV board;
// 2.1.2's Scenes board; docs/TVOS.md "The screens"). Shared by the Apple TV and the iPad's pitch display, never forked per app.

/// The start screen over the attract match: Pick a pitch (the TV board). The head is the
/// title, then the profile (or a plain Sign in) and the gear; down the left the filters,
/// NEW PITCH, Enter a code and PRACTICE; on the right the list: the Backyard first (the TV's
/// own match against a bot), then the api's pitches, each WATCH, or HOST for the owner's
/// own. The TV never joins a side. Enter a code takes the list's place. NEW PITCH, the
/// Backyard and PRACTICE open the scene picker first. The kiosk's switches, the account
/// and CHECK THE REMOTE are behind the gear.
struct DisplayStart: View {
  @Bindable var model: DisplayModel
  @FocusState private var focus: Spot?
  /// The viewer moved the focus since the menu came back (the arrows reach no recognizer,
  /// so this is read from the focus itself).
  /// Until then the focus is still on its way back to where the menu starts.
  @State private var settled = Date.distantPast
  /// The menu came back and nothing has had the focus yet.
  @State private var waking = false
  @State private var moved = false
  @Environment(\.isEnabled) private var enabled
  @State private var settingsOpen = false
  /// The signed-in name's read-only profile card (3.1; TVProfileCard).
  @State private var profileOpen = false
  @State private var signingIn = false
  @State private var codeOpen = false
  @State private var code = ""
  @Namespace private var namespace
  #if os(tvOS)
    /// What is over Home: every mode, a mode's bot or a mode's rules.
    private enum Over: Equatable { case modes, level(String), rules(String) }
    @State private var over: Over?
    @State private var chips: MyChips?
    @State private var played = false
    private var overOpen: Bool { over != nil }
    /// PLAY, not Pitches.
    private var home: Bool { model.page != .pitches }
    private var modes: [HomeMode] { HomeModes.list(access: model.modes, player: model.account.player) }
  #else
    private let overOpen = false
    private let home = false
  #endif
  enum Spot: Hashable {
    /// The TV's bar and Home (TVHome.swift): the edges are where the focus is turned back.
    case tab(HomeTab), play, change, picture, edge(Int), tile(String)
    case host, enterCode, codeField, filter(PickFilter), row(String)
    /// Every other control, by its identifier, so a move onto it is seen (`moved`).
    case other(String)
  }
  private var list: PickList { model.pickList }
  private var covered: Bool { model.picking != nil || settingsOpen || profileOpen || signingIn || overOpen }
  private var signedIn: Bool { model.accountsOn && model.account.signedIn }
  /// versions.json's openGames switch: off, the list asks nothing and shows nothing (the
  /// Backyard, NEW PITCH, Enter a code and PRACTICE stay)
  private var listOn: Bool { model.isOn(.openGames) }

  var body: some View {
    ZStack {
      menu
        // Home stays under its cards, as the web's does; the list gives them the pitch
        .opacity(covered && !(home && model.picking == nil) ? 0 : 1)
        .disabled(covered)
        .accessibilityHidden(covered)
      if let what = model.picking, let scenery = model.attract?.board.scene.scenery {
        picker(what, scenery)
      }
      if settingsOpen {
        DisplaySettingsCard(
          model: model,
          signIn: {
            settingsOpen = false
            beginSignIn()
          }
        ) {
          settingsOpen = false
          hostFocus()
        }
      }
      if profileOpen {
        TVProfileCard(model: model) {
          profileOpen = false
          hostFocus()
        }
      }
      #if os(tvOS)
        switch over {
        case .modes:
          TVModePicker(modes: modes, shown: model.homeMode.shown(in: modes).id) { mode in
            if let mode { model.homeMode.choose(mode) }
            over = nil
            hostFocus()
          }
        case .level(let id):
          TVLevelPicker(level: HomeModes.level(id)) { level in
            if let level { HomeModes.setLevel(level, for: id) }
            over = nil
            hostFocus()
          }
        case .rules(let id):
          TVModeRules(id: id) {
            over = nil
            hostFocus()
          }
        case nil: EmptyView()
        }
      #endif
      if signingIn {
        TVSignInCard(account: model.account) {
          model.account.endSignIn()
          signingIn = false
          hostFocus()
        }
      }
    }
    // a signed-in TV (3.0): who it is, from its kept session
    .task(id: model.accountsOn) { if model.accountsOn { await model.account.refresh() } }
    // the owner's lasting pitches, so their rows say HOST
    .task(id: signedIn) { if signedIn { await model.account.loadPitches() } }
    .onAppear {
      listShown(model.menuShown)
      #if targetEnvironment(simulator)
        if DisplayModel.review == "picker" { model.pickScene(for: .bot) }
        if DisplayModel.review == "signin" {
          let m = TVSignInModel(api: model.account.api)
          model.account.reviewSignIn(m)
          m.review(code: "K7QM3RXT")
          signingIn = true
        }
        if DisplayModel.review == "lobby" {
          model.pickScene(for: .host)
          model.picked("snow")
        }
        if DisplayModel.review == "code" {
          codeOpen = true
          code = "k7m"
          Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            focus = .codeField
          }
        }
      #endif
    }
    .onDisappear { list.stop() }
    #if os(tvOS)
      .task(id: ChipsAsk(id: signedIn ? model.account.account?.id : nil, playing: model.modeLaunch != nil)) { await askChips() }
      .onChange(of: modes, initial: true) { _, now in model.homeMode.opened(now) }
      .onChange(of: model.page) { _, _ in listShown(model.menuShown) }
    #endif
    .onChange(of: listOn) { _, _ in listShown(model.menuShown) }
    .onChange(of: signedIn) { _, on in
      list.setSignedIn(on)
      if !on, list.filter.needsSignIn { list.press(.all) }
    }
  }

  /// The list asks only while the menu shows (an Apple TV may sit on its screensaver for
  /// weeks).
  private func listShown(_ shown: Bool) {
    if shown && listOn && !home {
      #if os(tvOS)
        list.level = model.playLevel
      #endif
      list.setSignedIn(signedIn)
      list.start()
    } else {
      list.stop()
    }
  }

  private func beginSignIn() {
    model.account.beginSignIn()
    signingIn = true
  }

  #if os(tvOS)
    private struct ChipsAsk: Equatable { let id: String?, playing: Bool }
    /// The chips, and after a mode's game afresh: at once, and again for the game that ended
    /// just now, which the api checks some seconds after (the iPhone's `modeClosed`).
    private func askChips() async {
      if model.modeLaunch != nil { played = true; return }
      for wait in played ? [0, 8, 25] : [0] {
        try? await Task.sleep(for: .seconds(wait))
        guard !Task.isCancelled else { return }
        if played { model.account.api.forgetKept() }
        await loadChips()
      }
      played = false
    }

    /// The account's chips, for the bar and the card: the kept ones at once, asked again
    /// behind them (KeptAnswers). A failure keeps what was shown.
    private func loadChips() async {
      guard signedIn, model.socialOn(.badges), let id = model.account.account?.id else { chips = nil; return }
      let send = model.account.api.keptSend { Task { await loadChips() } }
      guard let got = try? await ChipsCalls(send: send).mine(every: true),
            model.account.account?.id == id else { return }
      chips = got.shown(switchOn: model.socialOn(.chips)) ? got : nil
    }

    private func act(_ what: TVHome.Act, _ mode: HomeMode) {
      model.remote()
      model.notice = ""
      switch what {
      case .play: if mode.isKubb { model.playComputer() } else { model.mode(mode.id) }
      case .change: if mode.isKubb { model.pickScene(for: .bot) } else { over = .level(mode.id) }
      case .all: over = .modes
      case .friend: model.pickScene(for: .host)
      case .practice: model.pickScene(for: .practice)
      case .watch: model.watchBots()
      case .rules: over = .rules(mode.id)
      }
    }

    /// The bar over PLAY's page or Pitches' paper, with the mode's scenery behind both.
    private var menuPage: some View {
      let modes = modes, mode = model.homeMode.shown(in: modes)
      return VStack(spacing: 18) {
        TVBar(model: model, chips: chips?.balance, focus: $focus, open: { tab in
          model.remote()
          if tab == .you { profileOpen = true } else { model.page = tab }
        }, signIn: beginSignIn, settings: { settingsOpen = true })
        if home {
          TVHome(model: model, modes: modes, mode: mode, chips: chips, focus: $focus) { act($0, mode) }
        } else {
          pitches
        }
      }
      .background { TVScenery(mode: mode.id) }
    }
  #else
    private var menuPage: some View { pitches }
  #endif

  private var menu: some View {
    menuPage
    .padding(.horizontal, DisplayDevice.isTV ? 0 : 20).padding(.vertical, DisplayDevice.isTV ? 0 : 10)
    .remoteFocusScope(namespace)
    // Menu closes Enter a code, and from Pitches goes to PLAY; there it is the system's
    .onRemoteExitIf(back)
    // The opening owns remote focus until it fades or the viewer skips it.
    .onChange(of: enabled) { _, active in
      if active, model.menuShown, !covered { focus = landing }
    }
    // back from the screensaver the focus is on NEW PITCH, once the menu takes it again
    // (it is off for the remote until then, and the cover goes in the same change)
    .onChange(of: focus) { old, new in
      // the system's own picks come from nothing, or jump from NEW PITCH to the first
      // filter (no arrow goes there from NEW PITCH: up is By scene). Every control is
      // bound (`Spot.other`), so a viewer's move always comes from one and lands on one
      // (Codex on #338)
      #if os(tvOS)
        // as a card closes over Home, the system picks what lay under its button first
        if home, let new, new != landing, Date() < settled {
          focus = landing
          return
        }
        // back from the screensaver or Watch bots the first focus is the system's own: the
        // viewer can only move from one. `old` may still be the button pressed before
        if waking, let new {
          waking = false
          if home, new != landing {
            focus = landing
            return
          }
        }
        // back from the screensaver or Watch bots it picks the picture, the nearest to the
        // middle, a while after PLAY was asked. No arrow goes there from PLAY: up is CHANGE,
        // which only a waiting game's card lacks
        if home, old == .play, new == .picture, !model.homeMode.shown(in: modes).resumeOnly {
          focus = .play
          return
        }
        if let new, turned(old, new) { return }
      #endif
      guard let old, let new, new != landing else { return }
      if old == .host, new == .filter(.all) { return }
      moved = true
      model.someoneHere()
    }
    .onChange(of: model.menuShown, initial: true) { _, shown in
      #if os(tvOS)
        // whoever wakes the TV starts from Home
        if !shown { model.page = .play }
      #endif
      listShown(shown)
      guard shown, !covered else { return }
      waking = true
      hostFocus()
    }
  }

  private var back: (() -> Void)? {
    if codeOpen { return { closeCode() } }
    #if os(tvOS)
      if !home {
        return {
          model.page = .play
          hostFocus()
        }
      }
    #endif
    return nil
  }

  /// Where the focus starts: Home's big button (a locked mode's picture), or NEW PITCH.
  private var landing: Spot {
    #if os(tvOS)
      if home { return model.homeMode.shown(in: modes).locked ? .picture : .play }
    #endif
    return .host
  }

  private var pitches: some View {
    DisplayPlate {
      VStack(alignment: .leading, spacing: 18) {
        head
        HStack(alignment: .top, spacing: 40) {
          left.frame(width: 340, alignment: .topLeading)
            .frame(maxHeight: .infinity, alignment: .top)
            .remoteSection()
          Group {
            if codeOpen { codeEntry } else { rows }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .remoteSection()
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  /// NEW PITCH (on a TV's Home the big button) takes the focus, once the menu can give it. Under a card just closed, or
  /// woken over a live kiosk pitch, the menu cannot at once: nothing had it for a moment
  /// (about three seconds after a wake), then the first filter did. So NEW PITCH is asked
  /// again for a few seconds, until the viewer presses something (`presses` counts the
  /// wake's own press) or moves the focus (`moved`). A press while nothing has the focus
  /// went nowhere, so it does not end the asking: a second press right after the wake once
  /// left the menu with no button lit until the next one.
  private func hostFocus() {
    settled = Date().addingTimeInterval(0.5)
    focus = landing
    var pressed = model.presses
    moved = false
    Task { @MainActor in
      for ms in [80, 300, 700, 1200, 2000, 3000, 4500] {
        try? await Task.sleep(for: .milliseconds(ms))
        guard model.menuShown, !covered, !codeOpen, !moved else { return }
        if focus == nil { pressed = model.presses }
        guard model.presses == pressed else { return }
        if focus != landing { focus = landing }
      }
    }
  }

  // MARK: the head

  /// "Pick a pitch" big on the left; on the right, with no box, the profile (or a plain
  /// Sign in) and the gear.
  private var head: some View {
    HStack(alignment: .center, spacing: 28) {
      Text(PickWords.title).font(bigDisplay(84)).foregroundStyle(Color.displayInk)
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("pick-title")
      Spacer(minLength: 0)
      #if !os(tvOS) // the TV's are in its bar
      if model.accountsOn {
        if let account = model.account.account {
          // the profile: SELECT opens the read-only profile card (3.1); the account's
          // sign-out stays in Settings, the gear beside it
          Button { profileOpen = true } label: {
            HeadItem {
              HStack(spacing: 14) {
                if let king = account.card?.king { FacePicture(face: .card(king: king), size: 56) }
                Text(account.card?.name ?? PickWords.signIn).font(bigText(32, .bold))
                  .foregroundStyle(Color.displayInk).lineLimit(1)
              }
            }
          }
          .buttonStyle(BareButton())
          .focused($focus, equals: .other("tv-profile"))
          .accessibilityIdentifier("tv-profile")
        } else {
          Button(action: beginSignIn) {
            HeadItem { Text(PickWords.signIn).font(bigText(32, .bold)).foregroundStyle(Color.displayInk) }
          }
          .buttonStyle(BareButton())
          .accessibilityLabel(PickWords.signIn)
          .focused($focus, equals: .other("tv-signin-head"))
          .accessibilityIdentifier("tv-signin-head")
        }
      }
      Button { settingsOpen = true } label: {
        HeadItem {
          Image(systemName: "gearshape.fill").font(.system(size: 44, weight: .semibold))
            .foregroundStyle(Color.displayInk)
        }
      }
      .buttonStyle(BareButton())
      .accessibilityLabel(TVHomeWords.settings.capitalized)
      .focused($focus, equals: .other("display-settings"))
          .accessibilityIdentifier("display-settings")
      #endif
    }
    .remoteSection()
  }

  // MARK: the left column

  private var filters: [PickFilter] { listOn ? PickFilter.tv.filter { !$0.needsSignIn || signedIn } : [] }

  private var left: some View {
    VStack(alignment: .leading, spacing: 6) {
      ForEach(filters) { f in
        Button {
          model.remote()
          closeCode()
          list.press(f)
        } label: {
          FilterPill(words: f.words, on: !codeOpen && list.filter == f)
        }
        .buttonStyle(BareButton())
        .focused($focus, equals: .filter(f))
        .accessibilityLabel(f.words)
        .accessibilityAddTraits(!codeOpen && list.filter == f ? .isSelected : [])
        .accessibilityIdentifier("pick-filter-\(f.rawValue)")
      }
      Spacer().frame(height: 18)
      DisplayButton(title: TVHomeWords.newPitch, go: true, wide: true) { model.pickScene(for: .host) }
        .focused($focus, equals: .host)
        .remoteDefaultFocus(in: namespace)
        .accessibilityIdentifier("display-host")
        .padding(.bottom, 10)
      Button {
        model.remote()
        model.notice = ""
        codeOpen = true
        focus = .codeField
      } label: {
        FilterPill(words: PickWords.enterCode, on: false, outlined: true)
      }
      .buttonStyle(BareButton())
      .accessibilityLabel(PickWords.enterCode)
      .focused($focus, equals: .enterCode)
      .accessibilityIdentifier("tv-enter-code")
      if !DisplayDevice.isTV {
        // the iPad's way back to the game (a TV's display is the whole app)
        DisplayLink(title: DisplayWords.home) { model.home() }
          .focused($focus, equals: .other("display-home"))
          .accessibilityIdentifier("display-home")
          .padding(.top, 4)
      }
    }
  }

  // MARK: the list

  private func sceneName(_ id: String) -> String { SceneWords.info[id] != nil ? SceneID.entry(id).name : id }

  private static let rowLift: CGFloat = 16
  private var rows: some View {
    ScrollView(.vertical) {
      VStack(alignment: .leading, spacing: 14) {
        notices
        if listOn && list.filter == .scene { sceneTiles }
        #if os(tvOS)
          if list.showsBackyard || !listOn { yard }
        #endif
        if listOn {
          VStack(alignment: .leading, spacing: 14) { states }
            .frame(maxWidth: .infinity, alignment: .leading).remoteSection()
        }
      }
      // room for a focused row: it lifts to 1.03 with a thick frame and a hard shadow, and
      // the scroll view cuts at its edge (given back outside, so the rows stay in place)
      .padding(.horizontal, 18 + Self.rowLift).padding(.vertical, 14)
    }
    .padding(.horizontal, -Self.rowLift)
    #if targetEnvironment(simulator)
      // the review picture's focus: on the first pitch after the Backyard (the board's)
      .onChange(of: list.rows.first?.code, initial: true) { _, first in
        guard DisplayModel.review == "home", let first else { return }
        Task { @MainActor in
          try? await Task.sleep(for: .milliseconds(400))
          focus = .row(first)
        }
      }
    #endif
  }

  #if os(tvOS)
    /// The Backyard, the list's first row: the TV's own match against a bot.
    private var yard: some View {
      PickRowButton(
        scene: model.lastScene, scenery: model.attract?.board.scene.scenery, title: PickWords.backyard,
        line: sceneName(model.lastScene) + " · " + PickWords.youVs(SeatWords.botName(model.playLevel)), word: PlayWords.play
      ) { model.pickScene(for: .bot) }
        .focused($focus, equals: .other("tv-yard"))
        .accessibilityIdentifier("tv-yard")
    }

    /// The remote's moves on Home that the focus alone gets wrong. Left or Right on the
    /// picture comes to its edge: another mode, and the focus goes back. From elsewhere an
    /// edge is the picture. Down from the picture is the big button, Up the shown tab. True
    /// where the move ended here.
    private func turned(_ old: Spot?, _ new: Spot) -> Bool {
      guard home else { return false }
      switch new {
      case .edge(let by):
        let modes = modes
        if old == .picture, let next = HomeModes.beside(model.homeMode.shown(in: modes).id, by: by, in: modes) {
          model.homeMode.choose(next)
        }
        focus = .picture
      case .tile, .change:
        guard old == .picture else { return false }
        focus = .play
      case .tab, .other:
        guard old == .picture, new != .tab(.play) else { return false }
        focus = .tab(.play)
      default: return false
      }
      moved = true
      model.someoneHere()
      return true
    }
  #endif

  @ViewBuilder private var notices: some View {
    if !model.notice.isEmpty {
      Text(model.notice).font(bigText(28, .bold)).foregroundStyle(Color.displayInk)
        .fixedSize(horizontal: false, vertical: true)
    }
    #if os(tvOS)
      // versions.json's line, plain text, until this TV closes it
      if let text = model.announcement {
        HStack(spacing: 24) {
          Text(verbatim: text).font(bigText(26)).foregroundStyle(Color.displayInk)
            .fixedSize(horizontal: false, vertical: true)
          DisplayButton(title: DisplayWords.closeAnnouncement, small: true) { model.closeAnnouncement() }
            .focused($focus, equals: .other("close-announcement"))
          .accessibilityIdentifier("close-announcement")
        }
      }
    #endif
  }

  @ViewBuilder private var states: some View {
    switch list.state {
    case .loading:
      stateText(PickWords.loading, nil).accessibilityIdentifier("pick-loading")
    case .failed, .offline:
      stateText(PickWords.failed, PickWords.failedMore).accessibilityIdentifier("pick-failed")
      DisplayButton(title: PickWords.tryAgain.uppercased(), small: true) { list.retry() }
        .focused($focus, equals: .other("pick-retry"))
          .accessibilityIdentifier("pick-retry")
    case .signedOut:
      stateText(PickEmpty.of(list.filter, signedIn: false).title, nil).accessibilityIdentifier("pick-signed-out")
      if model.accountsOn {
        DisplayButton(title: PickWords.signIn.uppercased(), small: true, action: beginSignIn)
          .focused($focus, equals: .other("pick-sign-in"))
          .accessibilityIdentifier("pick-sign-in")
      }
    case .nearAsk, .badTag:
      EmptyView()
    case .ready:
      ready
    }
  }

  @ViewBuilder private var ready: some View {
    if list.filter == .scene && list.scene == nil {
      EmptyView()
    } else if list.rows.isEmpty {
      let e = PickEmpty.of(list.filter, scene: list.scene, sceneName: sceneName)
      stateText(e.title, e.text).accessibilityIdentifier("pick-empty")
      ForEach(list.fallback.filter(shown)) { pitchRow($0) }
    } else {
      ForEach(list.rows.filter(shown)) { pitchRow($0) }
      if list.next != nil {
        DisplayButton(title: PickWords.more.uppercased(), small: true) { list.more() }
          .disabled(list.loadingMore)
          .padding(.top, 6)
          .focused($focus, equals: .other("pick-more"))
          .accessibilityIdentifier("pick-more")
      } else if let count = PickEmpty.count(list.filter, list.total ?? list.rows.count) {
        Text(count).font(bigText(26)).foregroundStyle(Color.displayMuted).accessibilityIdentifier("pick-count")
      }
    }
  }

  /// The TV never types a PIN, so a pitch with one is left off, unless it is this
  /// account's own to host (its PIN is carried as the maker's).
  private func shown(_ row: PitchRow) -> Bool { !row.pin || row.mine }

  private func stateText(_ title: String, _ text: String?) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(bigText(32, .bold)).foregroundStyle(Color.displayInk)
      if let text { Text(text).font(bigText(28)).foregroundStyle(Color.displayMuted) }
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(.vertical, 10)
  }

  /// HOST on one of the owner's lasting pitches: its record (the fields and the PIN), from
  /// the kept list, or asked again when the pitch is newer than it (made on a phone while
  /// this screen showed, or the first ask failed).
  private func host(_ row: PitchRow) async {
    var own = model.account.pitches.first { $0.code == row.code }
    if own == nil {
      await model.account.loadPitches(fresh: true)
      own = model.account.pitches.first { $0.code == row.code }
    }
    if let own { model.hostOwn(own) } else { model.notice = TVHomeWords.cannotHost }
  }

  /// A pitch's row: WATCH, or HOST for one of the owner's own lasting pitches (signed in).
  /// Never JOIN: the TV is a screen, not a player.
  private func pitchRow(_ r: PitchRow) -> some View {
    let title = r.title(houseNames: model.houseNames).text
    return PickRowButton(
      scene: r.scene, scenery: model.attract?.board.scene.scenery, title: title,
      line: r.lineText(sceneName: sceneName, filter: list.filter),
      word: r.mine ? TVHomeWords.hostOwn : TVHomeWords.watch
    ) {
      if r.mine { Task { await host(r) } } else { model.watch(r.code) }
    }
    .focused($focus, equals: .row(r.code))
    .accessibilityIdentifier("pick-row-\(r.code)")
  }

  /// By scene: the nine as picture tiles; one press picks.
  private var sceneTiles: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.fixed(300), spacing: 28), count: 3), alignment: .leading, spacing: 24) {
      ForEach(PitchListQuery.sceneOrder, id: \.self) { id in
        Button {
          model.remote()
          list.pick(scene: id)
        } label: {
          SceneTile(id: id, name: sceneName(id), scenery: model.attract?.board.scene.scenery, on: list.scene == id)
        }
        .buttonStyle(BareButton())
        .accessibilityLabel(sceneName(id))
        .accessibilityAddTraits(list.scene == id ? .isSelected : [])
        .focused($focus, equals: .other("pick-scene-\(id)"))
        .accessibilityIdentifier("pick-scene-\(id)")
      }
    }
    .padding(.bottom, 8)
  }

  // MARK: Enter a code

  private var readCode: String? { JoinCode.read(code) }

  private func closeCode() {
    guard codeOpen else { return }
    codeOpen = false
    focus = .enterCode
  }

  /// Twelve boxes in three fours showing what is typed, the TV's own keyboard (the field
  /// behind the boxes; SELECT brings it up), then WATCH. No PIN step: the TV never asks for
  /// one.
  private var codeEntry: some View {
    VStack(alignment: .leading, spacing: 28) {
      Text(TVHomeWords.codeLabel).font(bigText(26, .bold)).tracking(1.5).foregroundStyle(Color.displayMuted)
      ZStack(alignment: .topLeading) {
        CodeBoxes(code: code, focused: focus == .codeField)
        TextField(PickWords.enterCode, text: $code)
          .textInputAutocapitalization(.never).autocorrectionDisabled()
          .focused($focus, equals: .codeField)
          .onSubmit { if readCode != nil { model.watch(code) } }
          .foregroundStyle(.clear).tint(.clear)
          .frame(width: CodeBoxes.width, height: CodeBoxes.height)
          .opacity(0.02)
          .accessibilityLabel(TVHomeWords.codeLabel)
          .accessibilityValue(code)
          .accessibilityIdentifier("tv-code-field")
      }
      Text(TVHomeWords.codeLine).font(bigText(30)).foregroundStyle(Color.displayInk)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 1100, alignment: .leading)
      DisplayButton(title: TVHomeWords.watch, go: true) { if readCode != nil { model.watch(code) } }
        .disabled(readCode == nil)
        .accessibilityIdentifier("tv-code-watch")
      if !model.notice.isEmpty {
        Text(model.notice).font(bigText(28, .bold)).foregroundStyle(Color.displayInk)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
    }
    .padding(.top, 8)
    .onChange(of: code) { _, typed in
      // the code's own letters only, lower case, at most twelve
      let kept = String(typed.lowercased().filter { CodeBoxes.letters.contains($0) }.prefix(CodeBoxes.count))
      if kept != typed { code = kept }
    }
  }

  private func picker(_ what: DisplayModel.PickFor, _ scenery: PitchScene) -> some View {
    let go: (String) -> String =
      switch what {
      case .host: TVHomeWords.startOn
      case .bot: SceneWords.play
      case .practice: TVHomeWords.practiceOn
      }
    #if os(tvOS)
      let level: Binding<String>? = what == .bot ? $model.playLevel : nil
    #else
      let level: Binding<String>? = nil
    #endif
    return ScenePicker(
      scenery: scenery, row: .catalogueScenes, value: model.lastScene, go: go, level: level
    ) { picked in
      model.picked(picked)
      // after a pick too: a pitch refused at once leaves this menu up
      hostFocus()
    }
  }
}

/// A plain thing in the head (the profile, Sign in, the gear): no box until the focus
/// is on it, then marigold with the ink line, lifted.
private struct HeadItem<Content: View>: View {
  @ViewBuilder var content: Content
  @Environment(\.isFocused) private var focused
  var body: some View {
    content
      .padding(.horizontal, 16).padding(.vertical, 8)
      .background(RoundedRectangle(cornerRadius: 10).fill(focused ? Color.displayGo : Color.clear))
      .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.displayInk, lineWidth: focused ? 5 : 0))
      .scaleEffect(focused ? 1.08 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
  }
}

/// A filter down the left: the chosen one an ink pill with paper words (the board), the
/// focused one marigold with the ink line. Enter a code is the outlined one.
private struct FilterPill: View {
  let words: String
  let on: Bool
  var outlined = false
  @Environment(\.isFocused) private var focused
  var body: some View {
    Text(words).font(bigText(30, .bold)).lineLimit(1).minimumScaleFactor(0.8)
      .foregroundStyle(on && !focused ? Color.displayPaper : Color.displayInk)
      .padding(.horizontal, 22).frame(height: 56)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Capsule().fill(focused ? Color.displayGo : on ? Color.displayInk : Color.clear))
      .overlay(Capsule().strokeBorder(Color.displayInk, lineWidth: focused ? 5 : outlined ? 4 : 0))
      .scaleEffect(focused ? 1.05 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
  }
}

/// One row of Pick a pitch at couch size: the scene's picture, the title, the muted line
/// and the word on the right (PLAY, WATCH, HOST). Focus lifts it: a white card, a thick
/// ink line and a hard shadow (the board).
struct PickRowButton: View {
  let scene: String
  let scenery: PitchScene?
  let title: String
  let line: String
  let word: String
  let action: () -> Void
  var body: some View {
    Button(action: action) { Label(scene: scene, scenery: scenery, title: title, line: line, word: word) }
      .buttonStyle(BareButton())
      .accessibilityLabel("\(word.capitalized), \(title), \(line)")
  }
  private struct Label: View {
    let scene: String, scenery: PitchScene?, title: String, line: String, word: String
    @Environment(\.isFocused) private var focused
    var body: some View {
      HStack(spacing: 28) {
        ScenePicture(id: scene, scenery: scenery)
          .frame(width: 200, height: 112)
          .clipShape(RoundedRectangle(cornerRadius: 8))
          .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.displayInk, lineWidth: 4))
        VStack(alignment: .leading, spacing: 6) {
          Text(title).font(bigDisplay(42)).foregroundStyle(Color.displayInk).lineLimit(1).minimumScaleFactor(0.7)
          Text(line).font(bigText(28)).foregroundStyle(Color.displayMuted).lineLimit(1).minimumScaleFactor(0.8)
        }
        Spacer(minLength: 16)
        Text(word).font(bigDisplay(36)).foregroundStyle(Color.displayInk)
      }
      .padding(.horizontal, 18).padding(.vertical, 12)
      .background(RoundedRectangle(cornerRadius: 12).fill(focused ? Color.white : Color.clear))
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.displayInk, lineWidth: focused ? 6 : 0))
      .background(RoundedRectangle(cornerRadius: 12).fill(focused ? Color.displayInk : Color.clear).offset(x: 8, y: 8))
      .scaleEffect(focused ? 1.03 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
    }
  }
}

/// A scene's tile for By scene: its picture and name; the picked one marigold under it.
private struct SceneTile: View {
  let id: String, name: String
  let scenery: PitchScene?
  let on: Bool
  @Environment(\.isFocused) private var focused
  var body: some View {
    VStack(spacing: 8) {
      ScenePicture(id: id, scenery: scenery)
        .frame(width: 300, height: 150)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.displayInk, lineWidth: focused ? 8 : on ? 6 : 3))
      Text(name).font(bigText(26, .bold)).lineLimit(1)
        .foregroundStyle(on ? Color.displayOnGo : Color.displayInk)
        .padding(.horizontal, 14).padding(.vertical, 2)
        .background(Capsule().fill(on ? Color.displayGo : Color.clear))
    }
    .scaleEffect(focused ? 1.06 : 1)
    .animation(.easeOut(duration: 0.15), value: focused)
  }
}

/// Enter a code's twelve boxes in three fours, the typed letters big in them; the next
/// box marigold while the field has the focus.
private struct CodeBoxes: View {
  static let count = 12
  static let letters = Set("abcdefghjkmnpqrstuvwxyz23456789")
  static let box = CGSize(width: 84, height: 108)
  static let gap: CGFloat = 12, groupGap: CGFloat = 36
  static var width: CGFloat { CGFloat(count) * box.width + 9 * gap + 2 * groupGap }
  static var height: CGFloat { box.height }
  let code: String
  let focused: Bool
  var body: some View {
    let letters = Array(code.uppercased())
    HStack(spacing: Self.groupGap) {
      ForEach(0..<3, id: \.self) { g in
        HStack(spacing: Self.gap) {
          ForEach(0..<4, id: \.self) { k in
            let i = g * 4 + k
            Text(i < letters.count ? String(letters[i]) : " ").font(bigDisplay(64))
              .foregroundStyle(Color.displayInk)
              .frame(width: Self.box.width, height: Self.box.height)
              .background(
                RoundedRectangle(cornerRadius: 8).fill(focused && i == min(letters.count, Self.count - 1) ? Color.displayGo : Color.white))
              .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.displayInk, lineWidth: focused ? 6 : 4))
          }
        }
      }
    }
    .accessibilityHidden(true)
  }
}

/// A scene's postcard picture alone (`PitchScene.postcard`), drawn again only when its
/// scene changes: a Pick a pitch row, the lobby's ground.
struct ScenePicture: View, @MainActor Equatable {
  let id: String
  let scenery: PitchScene?
  static func == (a: Self, b: Self) -> Bool { a.id == b.id && (a.scenery == nil) == (b.scenery == nil) }
  var body: some View {
    Canvas { ctx, size in
      guard let scenery else { return }
      ctx.withCGContext { cg in
        PitchRenderer.draw(
          in: cg, size: size, camera: PitchScene.postcard, scene: scenery.dressed(id), look: id, scenery: true)
      }
    }
    .background(Color(SceneSkin.of(id).field))
  }
}

/// A quiet link (PRACTICE, CHECK THE REMOTE): underlined display words,
/// a focus target that turns marigold and lifts.
struct DisplayLink: View {
  let title: String
  var size: CGFloat = 30
  let action: () -> Void
  var body: some View {
    Button(action: action) { Label(title: title, size: size) }
      .buttonStyle(BareButton())
      .accessibilityLabel(title)
  }
  private struct Label: View {
    let title: String
    let size: CGFloat
    @Environment(\.isFocused) private var focused
    @Environment(\.isEnabled) private var enabled
    var body: some View {
      Text(title).font(bigDisplay(size)).underline(true, color: Color.displayInk)
        .foregroundStyle(Color.displayInk)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(focused ? Color.displayGo : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.displayInk, lineWidth: focused ? 5 : 0))
        .scaleEffect(focused ? 1.08 : 1)
        .opacity(enabled ? 1 : 0.45)
        .animation(.easeOut(duration: 0.15), value: focused)
    }
  }
}

/// SETTINGS (the gear): the kiosk's two switches (the 1.x start menu's), on a TV the
/// remote's lag with CHECK THE REMOTE, and the TV's account.
/// Menu or DONE closes it.
struct DisplaySettingsCard: View {
  @Bindable var model: DisplayModel
  /// SIGN IN THIS TV (3.0): the settings card gives way to the sign-in card.
  var signIn: () -> Void = {}
  let close: () -> Void
  @FocusState private var doneFocused: Bool
  #if os(tvOS)
    /// About takes the card's place. An iPad's is in the app's own Settings.
    @State private var about = false
    @State private var throwing = ThrowChoice.load(.standard)
  #endif
  var body: some View {
    #if os(tvOS)
      if about {
        DisplayAboutCard { about = false }
      } else {
        settings
      }
    #else
      settings
    #endif
  }

  private var settings: some View {
    ZStack {
      Color.displayInk.opacity(0.5).ignoresSafeArea()
      DisplayPlate {
        VStack(alignment: .leading, spacing: 22) {
          Text(TVHomeWords.settings.capitalized).font(bigDisplay(64)).foregroundStyle(Color.displayInk)
          languageRow
          setting(KioskWords.stayOn, [("on", KioskWords.on), ("off", KioskWords.off)], model.kioskOn ? "on" : "off") {
            model.kioskOn = $0 == "on"
          }
          Text(KioskWords.stayOnLine).font(bigText(24)).foregroundStyle(Color.displayInk)
            .fixedSize(horizontal: false, vertical: true)
          setting(KioskWords.sound, [("quiet", KioskWords.quiet), ("off", KioskWords.off)], model.attractSound ? "quiet" : "off") {
            model.attractSound = $0 == "quiet"
          }
          #if os(tvOS)
            // Easy, Standard or Hard, for every game thrown on this TV (the web's Settings)
            setting(ThrowChoice.label, ThrowChoice.choices.map { ($0.id, $0.name) }, throwing) {
              throwing = $0
              ThrowChoice.keep($0, in: .standard)
            }
            // the remote's lag, and CHECK THE REMOTE to measure it again (moved here from
            // the start screen in the 3.0 polish)
            HStack(spacing: 24) {
              Text(TVLatency.stored.map(TVPlayWords.lagNow) ?? TVPlayWords.lagNever).font(bigText(24))
                .foregroundStyle(Color.displayInk)
              DisplayLink(title: TVHomeWords.checkRemote, size: 26) {
                close()
                model.calibrate()
              }
              .accessibilityIdentifier("tv-check-remote")
            }
            .remoteSection()
          #endif
          if model.accountsOn {
            // the TV's account (3.0): sign in by a code a phone confirms, or sign out
            HStack(spacing: 24) {
              Text(model.account.account.map { TVSignInWords.signedIn($0.card?.name) } ?? TVSignInWords.signedOut)
                .font(bigText(24)).foregroundStyle(Color.displayInk)
                .fixedSize(horizontal: false, vertical: true)
              if model.account.signedIn {
                DisplayButton(title: TVSignInWords.signOut, small: true) {
                  Task { await model.account.signOut() }
                }
                .accessibilityIdentifier("tv-signout")
              } else {
                DisplayButton(title: TVSignInWords.signIn, small: true, action: signIn)
                  .accessibilityIdentifier("tv-signin")
              }
            }
            .remoteSection()
          }
          HStack(spacing: 24) {
            DisplayButton(title: SceneWords.done, go: true, action: close)
              .focused($doneFocused)
              .accessibilityIdentifier("settings-done")
            #if os(tvOS)
              DisplayButton(title: AboutWords.title, small: true) { about = true }
                .accessibilityIdentifier("settings-about")
            #endif
          }
          .remoteSection()
        }
        .frame(width: 1000, alignment: .leading)
      }
    }
    .onAppear { doneFocused = true }
    .onRemoteExit(close)
  }

  private var languageRow: some View {
    let language = model.language
    let words = language.words
    let session = language.session
    return VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 16) {
        Text(words.languageTitle).font(bigText(24, .bold)).foregroundStyle(Color.displayInk)
        Spacer(minLength: 12)
        ForEach(GameLanguage.choices, id: \.self) { choice in
          let selected = language.selection == choice
          Button {
            model.remote()
            if session == language.session { language.select(choice) }
          } label: {
            SceneChip(name: words.languageName(choice), picked: selected)
          }
          .buttonStyle(BareButton())
          .accessibilityLabel(words.languageName(choice))
          .accessibilityAddTraits(selected ? [.isSelected] : [])
          .accessibilityIdentifier("setting-language-" + (choice?.rawValue ?? "auto"))
        }
      }
      .disabled(language.saving)
      .remoteSection()
      Text(language.languageStatus).font(bigText(22)).foregroundStyle(Color.displayInk)
        .accessibilityIdentifier("setting-language-status")
    }
  }

  private static func settingID(_ label: String) -> String {
    label == KioskWords.stayOn ? "kiosk" : label == ThrowChoice.label ? "throw" : "sound"
  }
  private func setting(
    _ label: String, _ choices: [(String, String)], _ value: String, pick: @escaping (String) -> Void
  ) -> some View {
    HStack(spacing: 16) {
      Text(label).font(bigText(24, .bold)).foregroundStyle(Color.displayInk)
        .frame(width: 360, alignment: .leading)
      ForEach(choices, id: \.0) { choice in
        let on = choice.0 == value
        Button {
          model.remote()
          pick(choice.0)
        } label: { SceneChip(name: choice.1, picked: on) }
          .buttonStyle(BareButton())
          .accessibilityLabel(label.capitalized + ", " + choice.1.lowercased() + (on ? gameText(", selected") : ""))
          .accessibilityIdentifier("setting-\(Self.settingID(label))-\(choice.0)")
      }
    }
    .remoteSection()
  }
}

#if os(tvOS)
  /// About, from the foot of SETTINGS: DONE or Menu goes back to it.
  private struct DisplayAboutCard: View {
    let close: () -> Void
    @FocusState private var doneFocused: Bool
    var body: some View {
      ZStack {
        Color.displayInk.opacity(0.5).ignoresSafeArea()
        DisplayPlate {
          VStack(alignment: .leading, spacing: 22) {
            Text(AboutWords.title).font(bigDisplay(64)).accessibilityIdentifier("about-title")
            Text(AboutWords.name).font(bigText(32, .bold)).accessibilityIdentifier("about-name")
            if let label = AboutWords.version(app: DisplayModel.version) {
              Text(([label.text] + label.detail).joined(separator: "\n")).font(bigText(24))
                .accessibilityIdentifier("about-version")
            }
            Text(AboutWords.credit).font(bigText(24)).fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("about-credit")
            DisplayButton(title: SceneWords.done, go: true, action: close)
              .focused($doneFocused)
              .accessibilityIdentifier("about-done")
          }
          .foregroundStyle(Color.displayInk)
          .frame(width: 1000, alignment: .leading)
        }
      }
      .onAppear { doneFocused = true }
      .onRemoteExit(close)
    }
  }
#endif

/// Pick a scene (the Scenes board, scene first; the iPhone's PickAScene at TV size): the
/// engine's three labelled rows, Everyday, Demanding and Unreal, each scene as a picture.
/// The focused scene's line shows beside them; SELECT on a scene, or the go button, takes
/// it. From PLAY A BOT the bot's level is chosen here too. Menu closes with nothing taken.
struct ScenePicker: View {
  let scenery: PitchScene
  let row: MatchOption
  let value: String
  /// The go button's words for a scene's name: "PLAY SNOW", "START ON SNOW", "DONE".
  let go: (String) -> String
  /// PLAY A BOT's level (Beginner, Club, Pro), nil where nothing else is chosen.
  var level: Binding<String>? = nil
  let done: (String?) -> Void
  @FocusState private var focused: String?
  @State private var picked: String
  init(
    scenery: PitchScene, row: MatchOption, value: String, go: @escaping (String) -> String,
    level: Binding<String>? = nil, done: @escaping (String?) -> Void
  ) {
    self.scenery = scenery
    self.row = row
    self.value = value
    self.go = go
    self.level = level
    self.done = done
    _picked = State(initialValue: value)
  }
  var body: some View {
    let name = row.choices.first { $0.first == picked }?.last ?? SceneID.entry(picked).name
    ZStack {
      Color.displayPaper.ignoresSafeArea()
      HStack(alignment: .top, spacing: 56) {
        VStack(alignment: .leading, spacing: 18) {
          ForEach(SceneWords.groups, id: \.id) { g in
            let mine = row.scenes(in: g.id)
            if !mine.choices.isEmpty {
              HStack(alignment: .center, spacing: 30) {
                Text(g.word).font(bigText(28, .bold)).foregroundStyle(Color.displayMuted)
                  .frame(width: 190, alignment: .leading)
                  .accessibilityAddTraits(.isHeader)
                ForEach(mine.choices, id: \.self) { choice in
                  let id = choice[0], tile = choice.last ?? id
                  Button { done(id) } label: {
                    ScenePostcardButton(scenery: scenery, id: id, name: tile, picked: id == picked, width: 270)
                  }
                  .buttonStyle(BareButton())
                  .focused($focused, equals: id)
                  .accessibilityLabel(tile + (id == value ? gameText(", selected") : ""))
                  .accessibilityIdentifier("scene-\(id)")
                }
              }
            }
          }
        }
        .remoteSection()
        VStack(alignment: .leading, spacing: 26) {
          Text(SceneWords.pick).font(bigDisplay(64)).foregroundStyle(Color.displayInk)
          Text(SceneWords.line(picked, name)).font(bigText(30)).foregroundStyle(Color.displayInk)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 150, alignment: .topLeading)
            .accessibilityAddTraits(.updatesFrequently)
          if let level {
            Text(TVHomeWords.whoYouPlay).font(bigText(24, .bold)).foregroundStyle(Color.displayMuted)
            HStack(spacing: 18) {
              ForEach(SeatWords.seatLevels, id: \.self) { l in
                let on = l == level.wrappedValue
                Button { level.wrappedValue = l } label: { SceneChip(name: SeatWords.botName(l), picked: on) }
                  .buttonStyle(BareButton())
                  .accessibilityLabel(SeatWords.botName(l) + (on ? gameText(", selected") : ""))
                  .accessibilityIdentifier("level-\(l)")
              }
            }
            .remoteSection()
          }
          DisplayButton(title: go(name), go: true) { done(picked) }
            .accessibilityIdentifier("scene-go")
          if !DisplayDevice.isTV {
            // an iPad has no Menu button
            DisplayButton(title: SceneWords.cancel) { done(nil) }
          }
        }
        .frame(width: 560, alignment: .leading)
        .remoteSection()
      }
      .padding(.horizontal, 20).padding(.vertical, 20)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .onAppear { focused = row.choices.first { SceneID.shown($0[0]) == value }?[0] ?? row.choices.first?[0] }
    .onChange(of: focused) { _, now in if let now { picked = now } }
    .onRemoteExit { done(nil) }
  }
}

/// A player's king beside their name in the TV's lobby (the Devices board): a signed-in
/// player's avatar from their card, a bot's the Park king, a guest an outline.
struct PlayerKing: View {
  enum Kind: Equatable {
    case card(String), guest
    /// a bot, by its level's avatar (3.0, web #403); nil the club bot's
    case bot(String?)
    init(_ face: PitchFace) {
      switch face {
      case .card(let king): self = .card(king)
      case .bot(let level): self = .bot(level)
      case .guest: self = .guest
      }
    }
  }
  let kind: Kind
  var size: CGFloat = 44
  @Environment(\.displayScale) private var scale
  var body: some View {
    Group {
      switch kind {
      case .card(let king):
        rendered(king)
      case .bot(let level):
        // the bot's level avatar, the web's art (3.0, web #403)
        if let image = Art.bot(level, points: size, scale: scale) {
          Image(decorative: image, scale: scale).resizable().scaledToFit()
        } else {
          rendered("day-king")
        }
      case .guest:
        // a guest's grey mark: the Park king, greyed (3.0, the web's faceImg)
        rendered("day-king").grayscale(1).opacity(0.5)
      }
    }
    .frame(width: size * 0.75, height: size)
    .accessibilityHidden(true)
  }

  @ViewBuilder private func rendered(_ king: String) -> some View {
    if let image = Art.avatar(king, points: size, scale: scale) {
      Image(decorative: image, scale: scale).resizable().scaledToFit()
    } else {
      KingShape().stroke(Color.displayInk, lineWidth: 3)
    }
  }
}

/// A kubb king's outline: a block with its crown's three points.
struct KingShape: Shape {
  func path(in r: CGRect) -> Path {
    var p = Path()
    let crown = r.height * 0.22
    p.move(to: CGPoint(x: r.minX, y: r.maxY))
    p.addLine(to: CGPoint(x: r.minX, y: r.minY))
    p.addLine(to: CGPoint(x: r.minX + r.width * 0.25, y: r.minY + crown))
    p.addLine(to: CGPoint(x: r.midX, y: r.minY))
    p.addLine(to: CGPoint(x: r.maxX - r.width * 0.25, y: r.minY + crown))
    p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
    p.closeSubpath()
    return p
  }
}
