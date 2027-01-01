import AVFAudio
import AuthenticationServices
import KubbPitch
import KubbRenderer
import SwiftUI

// The plates' colours: the scene's skin (Skin.swift), the day's as they always were.
@MainActor extension Color {
  static var woodInk: Color { Color(skin.ink) }
  static var woodPaper: Color { Color(skin.paper) }
  static var woodGold: Color { Color(skin.accent) }
  /// Type on the accent (a pressed choice, a gold button).
  static var woodOnGold: Color { Color(skin.onAccent) }
  /// A plate's hard shadow.
  static var woodDrop: Color { Color(skin.drop) }
  /// Type on a fill that is light in every scene (the end card's chips, badge and guest
  /// rows, the lobby's white rows): the day's ink and muted, never a dark scene's light
  /// ink, which would be light on light in Camping and Techno.
  static let onLightInk = Color(SceneSkin.day.ink)
  static let onLightMuted = Color(SceneSkin.day.muted)
}

/// A control's plate (the 1.0 system's control shape): a 3 pt ink line, radius 6 and a
/// 3 pt hard ink shadow. `fill` nil: the paper; `accent`: go, its type the skin's
/// on-accent.
struct Plate: ViewModifier {
  var fill: Color? = nil
  var accent = false
  var inset: CGFloat = 16
  func body(content: Content) -> some View {
    content.foregroundStyle(accent ? Color.woodOnGold : Color.woodInk).padding(inset)
      .background(fill ?? (accent ? .woodGold : .woodPaper), in: RoundedRectangle(cornerRadius: TW.controlRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(
        RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.woodDrop)
          .offset(x: TW.controlShadow, y: TW.controlShadow))
  }
}

/// The plain button (paper) and, `accent`, the go button (marigold in the day, one per
/// screen, last in its row): display capitals at 20, 48 pt tall.
struct WoodButton: GameButtonStyle {
  var accent = false
  /// A card's go button has the focus first (the web's `takeFocus`).
  var leads: Bool { accent }
  /// pt each side of the words (a button that must keep to a frame takes less)
  var side: CGFloat = 14
  /// White, on a tab's page (the web's `.lk-big`); a card's are paper.
  var page = false
  /// A card's one go button across it (the web's `.card .btn.go.wide`: 26 at 56 tall).
  var big = false
  /// The words' size, where the web gives the button its own.
  var size: CGFloat?
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    Face(configuration: configuration, accent: accent, side: side, page: page, big: big, size: size ?? (big ? 26 : 20))
  }
  /// A style cannot read the environment itself, and a button that will not act
  /// must not look as if it will (the web's .btn:disabled).
  private struct Face: View {
    let configuration: ButtonStyleConfiguration
    let accent: Bool
    let side: CGFloat
    let page: Bool
    let big: Bool
    let size: CGFloat
    @Environment(\.isEnabled) private var enabled
    var body: some View {
      configuration.label.font(.custom("LondrinaSolid-Black", size: size, relativeTo: .headline))
        // one line, shrinking where the larger text sizes would not fit it: never a word
        // broken across lines (START as STAR / T at AX3, the 2026-11-22 review pictures)
        .lineLimit(1).minimumScaleFactor(0.5)
        .frame(minHeight: big ? TW.touch : TW.touch - 8).padding(.horizontal, side)
        .modifier(Plate(fill: page ? .white : nil, accent: accent, inset: 4))
        .offset(y: configuration.isPressed && enabled ? 2 : 0)
        .compositingGroup()
        .opacity(enabled ? 1 : 0.55)
    }
  }
}

/// A card that fits the screen is shown whole; one that does not (a phone on its
/// side is about 390 pt tall) scrolls. One copy of the content either way (FitHeight).
struct FitOrScroll: ViewModifier {
  /// Where it scrolls, it runs off the screen's lower edge instead of ending at its own
  /// frame, and up to the status bar, never under the clock.
  var spills = false
  func body(content: Content) -> some View {
    FitHeight {
      // centred across the scroll view's width, as the content alone was
      ScrollView { content.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity) }
        .scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(.top)
        .scrollClipDisabled(spills)
        .mask { Rectangle().padding(.horizontal, spills ? -400 : 0).padding(.bottom, spills ? -400 : 0).padding(.top, spills ? -16 : 0) }
        .scrollIndicatorsFlash(onAppear: true)
    }
  }
}

func displayFont(_ size: CGFloat) -> Font { .custom("LondrinaSolid-Black", size: size) }

/// The one game `GameView` keeps. Not observed, so holding it draws nothing again.
@MainActor private final class KeptGame {
  lazy var model = GameModel()
}

struct GameView: View {
  /// Made once, when the body first asks. Built with Xcode 26, a `@State` object's default is
  /// made again each time the app's root is drawn (not with 27). Making a game reads and sets
  /// the skin, so the root followed the skin, and a picked scene and a spare game's Park
  /// changed it back and forth without end.
  @State private var kept = KeptGame()
  private var model: GameModel { kept.model }
  @Environment(\.scenePhase) private var phase
  @Environment(\.dynamicTypeSize) private var typeSize

  /// Home stands under the shown mode's own sky, not the scene's: the clock is light over
  /// the Forge. A page or a sign-in card over it is on paper.
  private var homeSky: ColorScheme? {
    guard model.screen == .home, model.shownTab == .play, !model.settingsOver, model.homePath.isEmpty, model.accountSheet == nil
    else { return nil }
    let shown = model.homeMode.shown(in: HomeModes.list(access: model.modes, player: model.account.player)).id
    return shown == "power" ? .dark : nil
  }
  // Keep the game layers and the lifecycle listeners in separate expressions
  // so the extra Catalyst modifiers stay within the Swift type checker’s budget.
  private var gameLayers: some View {
    GeometryReader { geometry in
      ZStack {
        if let pitch = model.pitch {
          let playing = model.screen == .practice || model.screen == .match
          #if targetEnvironment(macCatalyst)
          let live = playing && !model.mac.showControls
          #else
          let live = playing
          #endif
          PitchBoard(
            // (a mode covers this board: nothing is drawn behind one)
            pitch: pitch, model: model,
            active: live && phase == .active && model.error == nil && !model.modeLaunch.presentsMode,
            // a replay's controls (PLAY, BACK, NEXT THROW, speed) wake the board too
            revision: model.revision + model.onlineRevision + (model.replay?.revision ?? 0), screen: model.screen,
            look: model.shownScene,
            headerBottom: model.headerBottom
          )
          .id(ObjectIdentifier(pitch)).ignoresSafeArea().allowsHitTesting(live)
          if model.update == .updateToKeepPlaying {
            // older than the oldest supported at all (only if the owner sets it): one card
            UpdateKeepCard(model: model)
          } else if let version = model.online?.versionCard {
            VersionNotice(version: version, watch: { model.online?.watch() }, update: model.openAppStore)
          } else {
            switch model.screen {
            case .onlineEntry where model.update.blocksOnline:
              // too old to play online (versions.json): one card, why and UPDATE
              OnlineCards(model: model)
            case .home, .onlineEntry:
              #if DEBUG && targetEnvironment(simulator) && KUBB_FIELD_PREVIEW
                CardScreen(width: 440) {
                  VStack(alignment: .leading, spacing: 10) {
                    Text(gameText("Engine \(pitch.newestVersion)")).cardTitle()
                    Text(gameText("Offline candidate · \(GameModel.fieldDigest?.prefix(12) ?? "")")).helperText()
                    Rule()
                    BackyardPickRow(model: model)
                  }
                } buttons: {
                  HStack(spacing: 12) {
                    Button(action: model.openBackyard) { Text(gameText("SETUP")).frame(maxWidth: .infinity) }
                    Button(action: model.openPractice) { Text(gameText("PRACTICE")).frame(maxWidth: .infinity) }
                      .accessibilityIdentifier("home-practice")
                  }.buttonStyle(WoodButton())
                }
              #else
              // Pick a pitch, the one first screen (3.0 polish; PickAPitch.swift), with the
              // pages it pushes
              PickHome(model: model)
              #endif
            case .options:
              if model.keptWaits { KeptMatchCard(model: model) } else { BackyardLobby(model: model) }
            case .settings: SettingsCard(model: model)
            case .practiceMenu: PracticeMenu(model: model)
            case .practice: practice(wide: WideLayout.isWide(screen(geometry).size), room: meterRoom(geometry))
            case .match where model.online?.arriving == true && model.replay == nil:
              MatchLoading()
            case .match:
              MatchScreen(
                model: model, pitch: pitch, revision: model.revision, playing: model.playing)
                .throwCue(model)
                .id(ObjectIdentifier(pitch))
            case .menu:
              if let online = model.online, model.replay == nil {
                OnlineMenu(model: model, online: online)
              } else {
                MatchMenu(model: model, pitch: pitch)
              }
            case .pitch where model.pinGate != nil:
              // a pitch with a PIN asks someone new for it (PinViews.swift)
              if let gate = model.pinGate {
                PinGateCard(model: model, gate: gate, watch: model.pinGateWatch)
              }
            case .join, .pitch, .invalidLink: OnlineCards(model: model)
            case .makePitch:
              if let making = model.making { MakePitchCard(model: model, state: making) }
            case .report:
              if let report = model.report {
                ReportCard(model: model, report: report, kind: reviewReportKind)
              }
            case .link:
              if let card = model.linkCard { LinkCard(model: model, card: card) }
            case .share:
              if let share = model.share { ShareCard(model: model, share: share) }
            case .sealed:
              if let sealed = model.sealed { SealedCard(model: model, pitch: sealed) }
            case .sheet:
              if let sheet = model.sheet {
                SheetCard(sheet: sheet) { model.screen = model.sheetReturn }
              }
            case .display:
              // the pitch display covers it all (DisplayHost, below)
              EmptyView()
            }
          }
        }
      }
      .overlay {
        if model.otherGameOpen && (!model.groupGames.isEmpty || model.takingGroup) {
          GroupGameCard(model: model)
        }
      }
      .overlay {
        // the account cards (Account.swift) over whatever is on the screen
        if let sheet = model.accountSheet, model.account.isOn {
          AccountLayer(model: model, sheet: sheet).environment(\.screenGeometry, screen(geometry))
            #if targetEnvironment(macCatalyst)
            .modifier(MacLayer(close: model.closeAccountSheet))
            #endif
        }
      }
      .environment(\.reportViewport, geometry.size)
      .environment(\.meterRoom, meterRoom(geometry))
      .environment(\.screenGeometry, screen(geometry))
    }
    // an iPad as the pitch display: the Apple TV's screens over the game while it is open
    .overlay {
      if let display = model.display { DisplayHost(model: display) }
    }
    .throwingWoodOpening(
      onHome: model.screen == .home && model.homePath.isEmpty && model.error == nil
        && model.notice == nil && model.update != .updateToKeepPlaying && model.replayRefusal == nil && !model.replayLoading)
    // clear of an iPad window's controls (WindowControls.swift)
    .background(WindowControlsRoom().ignoresSafeArea())
    #if targetEnvironment(macCatalyst)
    .modifier(MacControls(model: model))
    .environment(model.mac)
    .background(MacSceneView(model: model))
    .focusedSceneValue(model)
    .onChange(of: model.screen) {
      model.mac.resetFocus()
      model.mac.controller.stopRepeats()
      model.mac.settle()
    }
    .onChange(of: model.homePath.count) { model.mac.resetFocus(); model.mac.settle() }
    .onChange(of: model.homeTab) { model.mac.settle() }
    .onChange(of: model.settingsOver) { model.mac.resetFocus(); model.mac.settle() }
    .onChange(of: model.modeLaunch == nil) { model.mac.settle() }
    .onChange(of: phase) { if phase != .active { model.mac.placement.save() } }
    #endif
    #if (targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)) && !KUBB_FIELD_PREVIEW
      .modifier(OnlineReview(model: model))
      .modifier(ShareReview(model: model))
    #endif
  }

  var body: some View {
    // before anything inside is drawn: a header drawn in the update that opened a pitch kept
    // Home's colours when the scene's only came after it
    let _ = SkinStore.shared.use(model.shownScene)
    gameLayers
    // a verdict is announced once when it comes, the off words first
    .onChange(of: model.result) { _, r in
      guard let r, UIAccessibility.isVoiceOverRunning else { return }
      AccessibilityNotification.Announcement(VerdictWords.spoken(flag: r.headline, words: r.words, rest: r.shownRest)).post()
    }
    // "The king is in the way": said once as it comes, not again while it stays
    .onChange(of: model.kingWarning) { _, on in
      guard on, UIAccessibility.isVoiceOverRunning else { return }
      AccessibilityNotification.Announcement(KingWords.inTheWay).post()
    }
    // which tap comes next, with the hand: no chips say it (the button's label does too)
    .onChange(of: model.throwStep) { _, step in
      guard let step, UIAccessibility.isVoiceOverRunning else { return }
      AccessibilityNotification.Announcement(MeterWords.spokenStep(step)).post()
    }
    // a watched raise is one line, not a line a kubb (AutoRaise.swift)
    .onChange(of: model.raiseNewsID) { _, _ in
      guard UIAccessibility.isVoiceOverRunning, !model.raiseNews.isEmpty else { return }
      AccessibilityNotification.Announcement(model.raiseNews).post()
    }
    #if !KUBB_FIELD_PREVIEW
    // The cover stays up when a group changes games. Replace only
    // its board, so dismissing the old room cannot cancel the new join.
    .fullScreenCover(isPresented: Bindable(model).modeLaunch.presentsMode) {
      if let route = model.modeLaunch {
        ModeGameView(launch: route, emotes: model.modeEmotes, move: { [weak model = self.model] target in
          guard model?.modeLaunch?.id == route.id else { return }
          model?.receiveMove(target)
        }, feedback: { [model = self.model] report, done in
          AnyView(ModeFeedback(model: model, report: report, done: done))
        }, strip: { AnyView(ScoreStrip($0)) }, feel: { [weak model = self.model] in model?.feedback.attach($0) },
          tray: { AnyView(TrayView(perform: $2, pitch: $0, revision: $0.revision, tray: $1, grouped: false)) },
          said: { AnyView(ModeSaid(pitch: $0, own: $1, bare: $2, revision: $0.revision)) },
          menu: { [model = self.model] in AnyView(ModeMenuCard(model: model, menu: $0)) },
        replay: { replay, run, close in
          AnyView(GeometryReader { g in
            ReplayBar(replay: replay, view: nil, sheet: false, run: run, close: close)
              .environment(\.screenGeometry, screen(g))
          })
        }, paid: { AnyView(ModePaidView(paid: $0, signIn: $1)) },
          controls: { pitch, wanted in
            switch wanted {
            case .bot(let speed, let skip): AnyView(BotButtons(pitch: pitch, speed: speed, skip: skip))
            case .skip(let skip):
              AnyView(Button(action: skip) { HStack(spacing: 8) { InputMark(nil); Text(gameText("SKIP")) } }
                .buttonStyle(WoodButton()).accessibilityLabel(gameText("Skip playback")))
            case .placing(let need, let bar, let run): AnyView(PlacingPanel(pitch: pitch, n: need, bar: bar, perform: run))
            case .placingOne(let team, let left, let bar, let place): AnyView(PlaceOnePanel(team: team, left: left, bar: bar, place: place))
            }
          }, welcome: { [model = self.model] welcome in
            AnyView(GeometryReader { g in ModeWelcomeCard(model: model, welcome: welcome).environment(\.screenGeometry, screen(g)) })
          }, watchers: { [model = self.model] in AnyView(ModeWatchers(model: model, watchers: $0)) })
        .id(route.id)
        .interactiveDismissDisabled()
      }
    }
    .onOpenURL { model.join($0.absoluteString) }
    // Watch a pitch's alerts open their pitch (PushAlerts.swift)
    .onAppear { model.connectAlerts() }
    // the emotes' art brought onto the device behind the opening, the rest on Wi-Fi
    // (GamePreload; the web's preload.js)
    .task { await GamePreload.shared.start(sound: model.feedback.sound) }
    #if DEBUG
    .task { await BenchRun.start(model) }
    #endif
    #if DEBUG && targetEnvironment(macCatalyst)
    .task { await MacSmoke.check(model) }
    #endif
    // a session restored at launch (or any change of account): the token again, sent once
    .onChange(of: model.account.account?.id) { _, id in
      if id != nil { Task { await PushAlerts.shared.refresh() } }
      // a guest's games of today go with them (GuestBackyardGames)
      if id != nil { Task { await model.retryRecordings(); await model.sendGuestGames() } }
      Task { await model.modes.history(api: model.account.api) { model.account.account?.id } }
      // the pitch's emotes are the account's: dropped and asked again (only the newest
      // answer counts); signing out forgets the emotes' preview
      model.emotesAccountChanged(signedIn: id != nil)
    }
    .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
      if let url = activity.webpageURL { model.join(url.absoluteString) }
    }
    #endif
    .onReceive(NotificationCenter.default.publisher(for: ASAuthorizationAppleIDProvider.credentialRevokedNotification)
      .receive(on: RunLoop.main)) { _ in
      model.refreshAccount()
    }
    .onChange(of: model.account.language.effective, initial: true) { _, language in
      ScreenWords.shared.use(language)
    }
    .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)) { _ in
      model.account.language.systemChanged()
    }
    .onChange(of: phase, initial: true) { _, phase in
      if phase == .active { model.account.language.systemChanged() }
      model.feedback.setActive(phase == .active)
      // a throw being computed lands before anything else (engine 1.7.0's sliced throws)
      if phase != .active { model.finishFlights() }
      if phase == .background {
        model.online?.background()
      }
      if phase == .active, !GameModel.offlineCandidate {
        Task { await model.retryRecordings() }
        // (signed in, the Home call below answers the modes too)
        if !model.account.api.holdsSession { Task { await model.modes.opened() } }
        model.checkForUpdate()  // at launch and on return; a few asks a day at most
        model.refreshAccount()  // who this device is signed in as (2.1, while accounts are on)
        model.localEmotes.again()  // the favorites, chosen perhaps on another device
        model.online?.foreground()
      }
    }
    .onReceive(
      NotificationCenter.default.publisher(for: UIAccessibility.reduceMotionStatusDidChangeNotification).receive(on: RunLoop.main)
    ) { _ in
      model.syncNeighbours()
    }
    .onReceive(NotificationCenter.default.publisher(for: NetworkPath.online).receive(on: RunLoop.main)) { _ in
      model.online?.pitch.retryNow()
      Task { await model.retryRecordings() }
    }
    .onReceive(NotificationCenter.default.publisher(for: .AVAudioEngineConfigurationChange).receive(on: RunLoop.main)) { _ in
      model.feedback.prepare()
    }
    .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: RunLoop.main)) { note in
      if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue {
        model.feedback.prepare()
      }
    }
    .onDisappear {
      model.feedback.setActive(false)
      model.online?.close()
    }
    // a scene skins the system's controls too: its menus and pickers go dark
    .preferredColorScheme(homeSky ?? (SkinStore.shared.skin.light ? .light : .dark))
    .tint(SkinStore.shared.skin.isDay ? nil : Color(SkinStore.shared.skin.accent))
    .alert(
      gameText("Pitch unavailable"),
      isPresented: Binding(
        get: { model.error != nil },
        set: { if !$0 { model.error = nil } })
    ) {
      Button(gameText("Close")) { model.error = nil }
    } message: {
      Text(model.error ?? "")
    }
    // one sentence (a kept match made on an engine this build no longer carries)
    .alert(
      model.notice ?? "",
      isPresented: Binding(
        get: { model.notice != nil && model.error == nil },
        set: { if !$0 { model.notice = nil } })
    ) {
      Button("OK") { model.notice = nil }
    }
    .modifier(ReplayNotice(model: model, shows: !model.gamesOpen))
  }

  /// The feedback card's kind in the simulator's "report" and "feedback" reviews (else the
  /// card's default).
  private var reviewReportKind: ReportCard.Kind? {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      let env = ProcessInfo.processInfo.environment
      return switch env["ONLINE_REVIEW"] ?? env["MATCH_REVIEW"] {
      case "report", "painted": .throw  // the review's match has no last throw yet
      case "feedback": .feedback
      default: nil
      }
    #else
      nil
    #endif
  }

  private func screen(_ g: GeometryProxy) -> ScreenGeometry {
    let i = g.safeAreaInsets
    return ScreenGeometry(
      size: CGSize(width: g.size.width + i.leading + i.trailing, height: g.size.height + i.top + i.bottom),
      safe: ScreenInsets(top: i.top, left: i.leading, bottom: i.bottom, right: i.trailing))
  }

  /// The room the linear meter takes, in the safe area's coordinates: the
  /// plan's buttons keep out of it.
  private func meterRoom(_ g: GeometryProxy) -> MeterRoom {
    let i = g.safeAreaInsets
    let full = CGRect(x: 0, y: 0, width: g.size.width + i.leading + i.trailing, height: g.size.height + i.top + i.bottom)
    let safe = UIEdgeInsets(top: i.top, left: i.leading, bottom: i.bottom, right: i.trailing)
    guard let m = model.meter.layout(bounds: full, safe: safe).linear else { return MeterRoom() }
    // the screens pad their rows 12 from the safe area's edge; leave 8 more
    if m.side == .right {
      return MeterRoom(edge: .trailing, width: max(0, full.width - i.trailing - m.left - 12 + 8))
    }
    return MeterRoom(edge: .leading, width: max(0, m.right + m.shadow - i.leading - 12 + 8))
  }

  /// Practice in the new look, upright and on its side (PracticeLook).
  @ViewBuilder private func practice(wide: Bool, room: MeterRoom) -> some View {
    if let pitch = model.pitch {
      PracticeLook(model: model, pitch: pitch, revision: model.revision)
        // the THROW button and the meter for VoiceOver, as in a match: without them the
        // practice pitch had nothing to throw with
        .overlay {
          MeterReader(model: model, pitch: pitch, need: nil, playing: pitch.playing, revision: model.revision)
        }
        .throwCue(model)
    }
  }
}

/// What a mode's board says as Kubb's does: the last throw's verdict, or the turn's card.
private struct ModeSaid: View {
  let pitch: PitchSession, own: Bool, bare: Bool
  /// The pitch is no observed object: without this a result stayed up after it had gone.
  let revision: Int
  @Environment(\.racePage) private var page
  /// The middle of the pitch's foot on a wide screen, in these words' own room.
  @Environment(\.pitchFoot) private var foot
  var body: some View {
    let _ = revision
    VStack(spacing: 8) {
      if pitch.kingWarning {
        Text(KingWords.inTheWay).font(bodyFont(14, .bold, relativeTo: .footnote)).modifier(Plate(inset: 5))
          .accessibilityIdentifier("kingWarning")
      }
      if foot == nil, let line = pitch.advantageLine { AdvantageChip(text: line) }
      words
    }
    .frame(maxWidth: .infinity)
    .overlay(alignment: .topLeading) {
      // the pitch's foot on a wide screen, as in Kubb (the web's `.look-rail .adv`)
      if let foot, let line = pitch.advantageLine { AdvantageChip(text: line).fixedSize().position(foot) }
    }
  }
  @ViewBuilder private var words: some View {
    if let result = pitch.result, bare {
      Verdict(result: result, row: page.width > page.height).chips
    } else if let result = pitch.result {
      Verdict(result: result, row: page.width > page.height)
    } else if pitch.cueShows {
      if pitch.togoCue {
        card(HandoffWords.title(name: "", own: true), TogoWords.line(pitch.need))
      } else if let c = pitch.cue {
        card(HandoffWords.title(c, own: own), HandoffWords.line(c, at: pitch.railAt),
             SeatWords.handoffFirst(thrower: c.thrower, cpu: c.throwerCpu, level: c.throwerLevel))
      } else if let c = pitch.passCue {
        card(HandoffWords.pass(c).title, HandoffWords.pass(c).line)
      } else if let c = pitch.settleCue {
        card(HandoffWords.title(name: c.toName, own: own), HandoffWords.line(c, kind: pitch.need?.kind ?? "raise"))
      }
    }
  }

  private func card(_ title: String, _ line: String, _ first: String? = nil) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).cardTitle(28).lineLimit(1).minimumScaleFactor(0.6)
      Text(line).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
      if let first {
        Text(first).font(bodyFont(16, relativeTo: .callout)).foregroundStyle(Color.woodMuted)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: 380, alignment: .leading)
    .modifier(Plate(inset: 12))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("hand.turn")
  }
}

/// The advantage line while a throw is aimed (the web's `.adv`): paper with a thin ink edge.
struct AdvantageChip: View {
  let text: String
  var body: some View {
    Text(text).font(bodyFont(14, .heavy, relativeTo: .footnote)).tracking(0.7).lineLimit(1)
      .foregroundStyle(Color.woodInk).padding(.horizontal, 10).padding(.vertical, 2)
      .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 4))
      .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: 2))
      .accessibilityIdentifier("advantage-line")
  }
}

/// The verdict after a throw (the 1.0 design, "Verdict: the reason leads"): the
/// engine's flag, then each off word first, inverted, 18 pt, with an arrow for its
/// direction (VerdictWords.arrow: down for SHORT and LOW, up for LONG and HIGH, left and
/// right for PULLED, a wavy line for SHAKY, a clock hand for SLOW), then the on-target
/// words as small chips after it, then the rest, each on its own plate over the pitch (the
/// web's `.flag`, `.verdicts` and `.rest`). Told by inversion and arrow, never by
/// colour alone. VoiceOver reads it as one element, the off words first; it is
/// announced once when it comes (GameView).
struct Verdict: View {
  let result: ThrowResult
  /// How much of it shows where the room is short (MatchScreen.wide fits the
  /// caption stack to `WideLayout.captionRoom`): all of it, the flag and the
  /// words, or the flag alone (the words where there is no flag).
  enum Cut { case full, short, flag }
  var cut = Cut.full
  /// The flag beside the words and the rest, for a wide, short room.
  var row = false
  @Environment(\.reportViewport) private var viewport
  @Environment(\.racePage) private var page
  var body: some View {
    Group {
      if row {
        VerdictRow {
          flag
          rowWords
          rest
        }
      } else {
        VStack(spacing: 6) {
          flag
          if cut != .flag || result.headline == nil { words }
          if cut == .full { rest }
        }
      }
    }
    .allowsHitTesting(false)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(VerdictWords.spoken(flag: result.headline, words: result.words, rest: result.shownRest))
  }
  /// The words and the line under them (the web's Baseball, which hides `.flag`).
  var chips: some View {
    Group {
      if row { VerdictRow { rowWords; rest } } else { VStack(spacing: 6) { words; rest } }
    }
      .frame(maxWidth: .infinity)
      .allowsHitTesting(false)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(VerdictWords.spoken(flag: result.headline, words: result.words, rest: result.shownRest))
  }
  /// The web's `.flag`: 28 px on a phone, 30 on its side, a twentieth of a wide page, 46 at most.
  private var flagSize: CGFloat {
    let w = max(viewport.width, page.width), h = max(viewport.height, page.height)
    return w > h && h <= 460 ? 30 : min(46, max(28, w * 0.05))
  }
  @ViewBuilder private var flag: some View {
    if let flag = result.headline {
      Text(flag).font(displayFont(flagSize, relativeTo: .title))
        .foregroundStyle(Color.woodPaper)
        // a long flag (HELICOPTER) in a narrow place shrinks, never truncates
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(.horizontal, 18).padding(.top, 4).padding(.bottom, 6)
        .background(Color.woodInk, in: RoundedRectangle(cornerRadius: 6))
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.woodInk.opacity(0.45)).offset(x: 4, y: 4))
    }
  }
  @ViewBuilder private var words: some View {
    if !result.words.isEmpty { FlowRow(spacing: 6, centred: true) { wordChips } }
  }
  @ViewBuilder private var rowWords: some View {
    if !result.words.isEmpty { FlowRow(spacing: 6) { wordChips }.layoutValue(key: VerdictRow.Words.self, value: true) }
  }
  private var wordChips: some View {
    ForEach(Array(result.words.enumerated()), id: \.offset) { _, word in
      if word.offTarget {
        HStack(spacing: 6) {
          if let a = VerdictWords.arrow(word.text) { VerdictArrow(arrow: a).frame(width: 14, height: 14) }
          Text(word.displayed).font(bodyFont(18, .black, relativeTo: .body)).tracking(18 * 0.05)
            .lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(Color.woodPaper)
        .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 5)
        .background(Color.woodInk, in: RoundedRectangle(cornerRadius: TW.controlRadius))
        .background(RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.woodInk.opacity(0.45)).offset(x: 3, y: 3))
      } else {
        Text(word.displayed).tracking(14 * 0.04).modifier(Small(fill: .woodPaper, inset: 9))
      }
    }
  }
  @ViewBuilder private var rest: some View {
    if let line = result.shownRest, !line.isEmpty {
      Text(VerdictWords.restDrawn(line)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .modifier(Small(fill: HomeLook.wood, inset: 10))
    }
  }

  /// The web's `.chip` and `.rest`.
  private struct Small: ViewModifier {
    let fill: Color, inset: CGFloat
    func body(content: Content) -> some View {
      content.font(bodyFont(14, .heavy, relativeTo: .footnote)).foregroundStyle(Color.woodInk)
        .padding(.horizontal, inset).padding(.vertical, 2)
        .background(fill, in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: 2))
    }
  }
}

/// An off word's arrow, drawn in the chip's type colour.
struct VerdictArrow: View {
  let arrow: VerdictWords.Arrow
  var body: some View {
    Canvas { ctx, s in
      let w = s.width, h = s.height
      var p = Path()
      func chevron(_ tip: CGPoint, _ a: CGPoint, _ b: CGPoint) {
        p.move(to: a)
        p.addLine(to: tip)
        p.addLine(to: b)
      }
      switch arrow {
      case .down:
        p.move(to: CGPoint(x: w / 2, y: 1)); p.addLine(to: CGPoint(x: w / 2, y: h - 2))
        chevron(CGPoint(x: w / 2, y: h - 1), CGPoint(x: 2, y: h * 0.5), CGPoint(x: w - 2, y: h * 0.5))
      case .up:
        p.move(to: CGPoint(x: w / 2, y: h - 1)); p.addLine(to: CGPoint(x: w / 2, y: 2))
        chevron(CGPoint(x: w / 2, y: 1), CGPoint(x: 2, y: h * 0.5), CGPoint(x: w - 2, y: h * 0.5))
      case .left:
        p.move(to: CGPoint(x: w - 1, y: h / 2)); p.addLine(to: CGPoint(x: 2, y: h / 2))
        chevron(CGPoint(x: 1, y: h / 2), CGPoint(x: w * 0.5, y: 2), CGPoint(x: w * 0.5, y: h - 2))
      case .right:
        p.move(to: CGPoint(x: 1, y: h / 2)); p.addLine(to: CGPoint(x: w - 2, y: h / 2))
        chevron(CGPoint(x: w - 1, y: h / 2), CGPoint(x: w * 0.5, y: 2), CGPoint(x: w * 0.5, y: h - 2))
      case .wavy:
        p.move(to: CGPoint(x: 0, y: h / 2))
        p.addCurve(to: CGPoint(x: w / 2, y: h / 2), control1: CGPoint(x: w * 0.15, y: 1), control2: CGPoint(x: w * 0.35, y: 1))
        p.addCurve(to: CGPoint(x: w, y: h / 2), control1: CGPoint(x: w * 0.65, y: h - 1), control2: CGPoint(x: w * 0.85, y: h - 1))
      case .clock:
        p.addEllipse(in: CGRect(x: 1.25, y: 1.25, width: w - 2.5, height: h - 2.5))
        p.move(to: CGPoint(x: w / 2, y: h / 2)); p.addLine(to: CGPoint(x: w / 2, y: 3.5))
        p.move(to: CGPoint(x: w / 2, y: h / 2)); p.addLine(to: CGPoint(x: w * 0.75, y: h * 0.62))
      }
      ctx.stroke(p, with: .foreground, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
    }
    .accessibilityHidden(true)
  }
}

/// The verdict in a row (the web's `.verdict-row .center`): the flag whole, the words in
/// what is left of its line, the rest on the next line where it has no room.
private struct VerdictRow: Layout {
  struct Words: LayoutValueKey { static let defaultValue = false }
  private let gap: CGFloat = 6

  private func frames(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
    let least = subviews.map { s -> CGFloat in
      s[Words.self] && width.isFinite ? s.sizeThatFits(.zero).width : min(width, s.sizeThatFits(.unspecified).width)
    }
    var lines: [[Int]] = [], used: CGFloat = 0
    for i in subviews.indices {
      if !lines.isEmpty, used + gap + least[i] <= width { lines[lines.count - 1].append(i); used += gap + least[i] }
      else { lines.append([i]); used = least[i] }
    }
    var out = [CGRect](repeating: .zero, count: subviews.count), y: CGFloat = 0, wide: CGFloat = 0
    var rows: [(ClosedRange<Int>, CGFloat)] = []
    for line in lines {
      let own = line.reduce(-gap) { $0 + least[$1] + gap }
      var x: CGFloat = 0, high: CGFloat = 0
      for i in line {
        let room = subviews[i][Words.self] && width.isFinite ? least[i] + width - own : least[i]
        let size = subviews[i].sizeThatFits(.init(width: room, height: nil))
        out[i] = CGRect(x: x, y: y, width: size.width, height: size.height)
        x += size.width + gap
        high = max(high, size.height)
      }
      for i in line { out[i].origin.y += (high - out[i].height) / 2 }
      rows.append((line[0]...line[line.count - 1], x - gap))
      wide = max(wide, x - gap)
      y += high + gap
    }
    for (line, w) in rows { for i in line { out[i].origin.x += (wide - w) / 2 } }
    return (CGSize(width: wide, height: max(0, y - gap)), out)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    frames(subviews, width: proposal.width ?? .infinity).size
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (s, f) in zip(subviews, frames(subviews, width: proposal.width ?? .infinity).frames) {
      s.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: .init(f.size))
    }
  }
}

/// Views in a row, wrapping onto the next line where the width runs out. Asked for no width
/// at all, it is as wide as its widest view.
struct FlowRow: Layout {
  var spacing: CGFloat = 6
  /// Each line in the middle.
  var centred = false
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    if proposal.width == 0 {
      return CGSize(width: subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0, height: 0)
    }
    let width = proposal.width ?? .infinity
    var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
    for s in subviews {
      let d = s.sizeThatFits(.init(width: width, height: nil))
      if x > 0 && x + d.width > width {
        y += line + spacing
        x = 0
        line = 0
      }
      x += d.width + spacing
      line = max(line, d.height)
      widest = max(widest, x - spacing)
    }
    return CGSize(width: min(widest, width), height: y + line)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY, row: [(LayoutSubview, CGSize)] = []
    func place() {
      let wide = row.reduce(-spacing) { $0 + $1.1.width + spacing }
      var x = bounds.minX + (centred ? max(0, (bounds.width - wide) / 2) : 0)
      for (s, d) in row {
        s.place(at: CGPoint(x: x, y: y), proposal: .init(width: min(d.width, bounds.width), height: d.height))
        x += d.width + spacing
      }
      y += (row.map(\.1.height).max() ?? 0) + spacing
      row = []
    }
    for s in subviews {
      let d = s.sizeThatFits(.init(width: bounds.width, height: nil))
      let taken = row.reduce(0) { $0 + $1.1.width + spacing }
      if !row.isEmpty && taken + d.width > bounds.width { place() }
      row.append((s, d))
    }
    place()
  }
}

private struct PitchBoard: UIViewRepresentable {
  let pitch: PitchSession, model: GameModel, active: Bool, revision: Int, screen: GameModel.Screen
  /// The scene on the screen: a change draws the pitch again.
  let look: String
  /// The header's foot (upright): the minimap hangs under it, so a change draws again.
  let headerBottom: CGFloat?
  func makeUIView(context: Context) -> BoardView { BoardView(pitch: pitch, model: model) }
  func updateUIView(_ view: BoardView, context: Context) {
    view.setActive(active)
    view.wake()
    view.setNeedsDisplay()
  }
  static func dismantleUIView(_ view: BoardView, coordinator: ()) { view.stop() }
}
