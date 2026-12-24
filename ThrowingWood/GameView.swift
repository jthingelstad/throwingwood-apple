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
  /// pt each side of the words (a button that must keep to a frame takes less)
  var side: CGFloat = 14
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    Face(configuration: configuration, accent: accent, side: side)
  }
  /// A style cannot read the environment itself, and a button that will not act
  /// must not look as if it will (the web's .btn:disabled).
  private struct Face: View {
    let configuration: ButtonStyleConfiguration
    let accent: Bool
    let side: CGFloat
    @Environment(\.isEnabled) private var enabled
    var body: some View {
      configuration.label.font(.custom("LondrinaSolid-Black", size: 20, relativeTo: .headline))
        // one line, shrinking where the larger text sizes would not fit it: never a word
        // broken across lines (START as STAR / T at AX3, the 2026-11-22 review pictures)
        .lineLimit(1).minimumScaleFactor(0.5)
        .frame(minHeight: TW.touch - 8).padding(.horizontal, side)
        .modifier(Plate(accent: accent, inset: 4))
        .offset(y: configuration.isPressed && enabled ? 2 : 0)
        .opacity(enabled ? 1 : 0.55)
    }
  }
}

/// A card that fits the screen is shown whole; one that does not (a phone on its
/// side is about 390 pt tall) scrolls. One copy of the content either way (FitHeight).
struct FitOrScroll: ViewModifier {
  func body(content: Content) -> some View {
    FitHeight {
      // centred across the scroll view's width, as the content alone was
      ScrollView { content.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity) }
        .scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(.top)
        .scrollIndicatorsFlash(onAppear: true)
    }
  }
}

func displayFont(_ size: CGFloat) -> Font { .custom("LondrinaSolid-Black", size: size) }

struct GameView: View {
  @State private var model = GameModel()
  @Environment(\.scenePhase) private var phase
  @Environment(\.dynamicTypeSize) private var typeSize
  // Keep the game layers and the lifecycle listeners in separate expressions
  // so the extra Catalyst modifiers stay within the Swift type checker’s budget.
  private var gameLayers: some View {
    GeometryReader { geometry in
      ZStack {
        if let pitch = model.pitch {
          let playing = model.screen == .practice || model.screen == .match || model.screen == .replay
          #if targetEnvironment(macCatalyst)
          let live = playing && !model.mac.showControls
          #else
          let live = playing
          #endif
          PitchBoard(
            pitch: pitch, model: model, active: live && phase == .active && model.error == nil,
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
            case .howTo: HowToCard(model: model)
            case .practiceMenu: PracticeMenu(model: model)
            case .practice: practice(wide: WideLayout.isWide(screen(geometry).size), room: meterRoom(geometry))
            case .replay:
              if let replay = model.replay { SoloReplayBar(model: model, replay: replay) }
            case .match:
              MatchScreen(
                model: model, pitch: pitch, revision: model.revision, playing: model.playing)
            case .menu:
              if let online = model.online {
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
        && model.notice == nil && model.update != .updateToKeepPlaying && model.webReplay == nil)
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
    }
    .onChange(of: phase) { if phase != .active { model.mac.placement.save() } }
    #endif
    #if (targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)) && !KUBB_FIELD_PREVIEW
      .modifier(OnlineReview(model: model))
      .modifier(ShareReview(model: model))
    #endif
  }

  var body: some View {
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
      guard let step, model.pitch?.throwsHand == true, UIAccessibility.isVoiceOverRunning else { return }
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
    .fullScreenCover(isPresented: $model.modeLaunch.presentsMode) {
      if let route = model.modeLaunch {
        ModeGameView(launch: route, emotes: model.modeEmotes, move: { [weak model = self.model] target in
          guard model?.modeLaunch?.id == route.id else { return }
          model?.receiveMove(target)
        }, feedback: { [model = self.model] report, done in
          AnyView(ModeFeedback(model: model, report: report, done: done))
        }, strip: { AnyView(ScoreStrip($0)) }, feel: { [weak model = self.model] in model?.feedback.attach($0) })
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
    .sheet(item: $model.webReplay) { WebReplaySheet(url: $0.url).ignoresSafeArea() }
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
        Task { await model.modes.refresh(); await model.modes.history(api: model.account.api) { model.account.account?.id } }
        model.checkForUpdate()  // at launch and on return; a few asks a day at most
        model.refreshAccount()  // who this device is signed in as (2.1, while accounts are on)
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
    .preferredColorScheme(SkinStore.shared.skin.light ? .light : .dark)
    .tint(SkinStore.shared.skin.isDay ? nil : Color(SkinStore.shared.skin.accent))
    .onChange(of: model.shownScene, initial: true) { _, id in SkinStore.shared.use(id) }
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
    }
  }
}

/// The verdict after a throw (the 1.0 design, "Verdict: the reason leads"): the
/// engine's flag, then each off word first, inverted, 18 pt, with an arrow for its
/// direction (VerdictWords.arrow: down for SHORT and LOW, up for LONG and HIGH, left and
/// right for PULLED, a wavy line for SHAKY, a clock hand for SLOW), then the on-target
/// words as small chips after it, then the rest. Told by inversion and arrow, never by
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
  var body: some View {
    Group {
      if row {
        HStack(spacing: 8) {
          flag
          VStack(alignment: .leading, spacing: 6) { words; rest }
        }
      } else {
        VStack(alignment: .leading, spacing: 6) {
          flag
          if cut != .flag || result.headline == nil { words }
          if cut == .full { rest }
        }
      }
    }
    .padding(.horizontal, 10).padding(.vertical, 8)
    .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.controlRadius))
    .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(
      RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.woodDrop)
        .offset(x: TW.controlShadow, y: TW.controlShadow))
    .allowsHitTesting(false)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(VerdictWords.spoken(flag: result.headline, words: result.words, rest: result.shownRest))
  }
  // the caption strip online beside a linear meter on its side is as narrow
  // as 112.6 pt (the SE): a long flag (HELICOPTER) shrinks, never truncates
  @ViewBuilder private var flag: some View {
    if let flag = result.headline {
      Text(flag).font(displayFont(29, relativeTo: .title)).foregroundStyle(Color.woodInk)
        .lineLimit(1).minimumScaleFactor(0.6)
    }
  }
  private var words: some View {
    FlowRow(spacing: 6) {
      ForEach(Array(result.words.enumerated()), id: \.offset) { _, word in
        if word.offTarget {
          HStack(spacing: 6) {
            if let a = VerdictWords.arrow(word.text) { VerdictArrow(arrow: a).frame(width: 14, height: 14) }
            Text(word.displayed).font(bodyFont(18, .black, relativeTo: .body)).tracking(18 * 0.04)
              .lineLimit(1).minimumScaleFactor(0.7)
          }
          .foregroundStyle(Color.woodPaper)
          .padding(.horizontal, 10).padding(.vertical, 5)
          .background(Color.woodInk, in: RoundedRectangle(cornerRadius: TW.controlRadius))
        } else {
          Text(word.displayed).modifier(Chip())
        }
      }
    }
  }
  @ViewBuilder private var rest: some View {
    if let rest = result.shownRest, !rest.isEmpty {
      Text(VerdictWords.restDrawn(rest)).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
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

/// Views in a row, wrapping onto the next line where the width runs out.
struct FlowRow: Layout {
  var spacing: CGFloat = 6
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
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
    var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
    for s in subviews {
      let d = s.sizeThatFits(.init(width: bounds.width, height: nil))
      if x > bounds.minX && x + d.width > bounds.maxX {
        y += line + spacing
        x = bounds.minX
        line = 0
      }
      s.place(at: CGPoint(x: x, y: y), proposal: .init(width: min(d.width, bounds.width), height: d.height))
      x += d.width + spacing
      line = max(line, d.height)
    }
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
