import CoreImage
import CoreImage.CIFilterBuiltins
import KubbPitch
import KubbRenderer
import SwiftUI

// The Apple TV's screens (docs/TVOS.md), read from a couch: the 1.0 system's ink, paper
// and marigold at television sizes, every control a big focus target for the remote.

@MainActor enum DisplayWords {
  /// The announcement's close on the TV's start screen.
  static var closeAnnouncement: String { gameText("CLOSE") }
  static var scan: String { gameText("Scan to join") }
  /// The winner card's next match on a pitch (the Words board: NEXT GAME on a pitch).
  static var playAgain: String { gameText("NEXT GAME") }
  static var back: String { gameText("BACK") }
  static var leave: String { gameText("LEAVE PITCH") }
  static var watching: String { gameText("Watching") }
  static var replay: String { gameText("REPLAY") }
  static var slow: String { gameText("SLOW MOTION") }
  static var hostWaits: String { gameText("Waiting for the host to start the next match.") }
  /// A TV updates from its own App Store, and it shows pitches rather than playing them
  /// (QA tvos 9): one plain sentence each, for the site's must-update and a pitch's refusal.
  static var updateOnline: String { gameText("This \(DisplayDevice.full) needs a newer Throwing Wood to show pitches. Update it in the App Store on this \(DisplayDevice.full).") }
  static var updatePitch: String { gameText("This pitch needs a newer Throwing Wood. Update it in the App Store on this \(DisplayDevice.full).") }
  /// The remote's Menu on a pitch the TV hosts or a match being played (QA tvos 2): asked
  /// first, with STAY focused, since leaving hands the pitch to a phone for good.
  static var leaveTitle: String { gameText("Leave this pitch?") }
  static var leaveHosting: String { gameText("The pitch keeps going on the phones, and one of them becomes its host. This \(DisplayDevice.word) cannot host it again.") }
  static var leaveWatching: String { gameText("The match keeps going on the phones.") }
  static var stay: String { gameText("STAY") }
  /// The iPad's: back to the game from the start screen, and the match's two controls a
  /// tap on the pitch shows (a TV has the remote's Menu and Play/Pause for them).
  static var home: String { gameText("HOME") }
  static var wideView: String { gameText("WIDE VIEW") }
  static var throwersView: String { gameText("THROWER’S VIEW") }
  /// Play online's line under PITCH DISPLAY, on an iPad or a Mac.
  static var offer: String {
    #if targetEnvironment(macCatalyst)
      gameText("Put this Mac where everyone can see it. It shows the match, and everyone joins and throws on their phone.")
    #else
      gameText("Stand this iPad where everyone can see it. It shows the match, and everyone joins and throws on their phone.")
    #endif
  }

  /// "Lucky Larch’s turn · They throw 6 batons."
  static func handoff(_ c: MatchNeed.Handoff) -> String {
    HandoffWords.title(c, own: false) + " · " + HandoffWords.throwLine(c, watcher: true)
  }
  static func turns(_ n: Int) -> String { gameText("Won in \(n) \(n == 1 ? gameText("turn") : gameText("turns")).") }
  /// A code in fours, so a room can read it out: "k7mp q2rs twxy".
  static func spaced(_ code: String) -> String {
    stride(from: 0, to: code.count, by: 4).map { i in
      let a = code.index(code.startIndex, offsetBy: i)
      return String(code[a..<code.index(a, offsetBy: min(4, code.count - i))])
    }.joined(separator: " ")
  }
  static func status(_ game: OnlinePitch) -> String {
    switch game.stage {
    case .connecting: gameText("Connecting to the pitch…")
    case .reconnecting: gameText("Reconnecting…")
    case .unreachable: gameText("Cannot reach the pitch. Reconnecting…")
    case .notFound, .noGame: gameText("No game here. Nobody is playing on this pitch now.")
    case .full: gameText("This pitch is full.")
    case .replaced: gameText("This \(DisplayDevice.word) joined this pitch from somewhere else.")
    case .kicked: gameText("Taken off this pitch.")
    // the pitch takes a newer protocol than this build (PROTOCOL.md section 12 item 12)
    case .update: updatePitch
    case .sealed: gameText("This link holds a recorded match.")
    case .namesRefused: gameText("Cannot show this match.")
    case .faded: GoneWords.title
    // a display's pitch joins with no card, so this never comes; the words if it did
    case .elsewhere: ActiveWords.title
    case .sceneUnavailable(let scene): gameText("This pitch uses a scene this \(DisplayDevice.word) cannot draw (\(scene)).")
    case .outOfStep: game.outOfStepLine
    case .lobby, .match: ""
    }
  }
}

extension Color {
  static let displayInk = Color(SceneSkin.day.ink)
  static let displayPaper = Color(SceneSkin.day.paper)
  static let displayGo = Color(SceneSkin.day.accent)
  static let displayOnGo = Color(SceneSkin.day.onAccent)
  static let displayMuted = Color(SceneSkin.day.muted)
  static let displayTeamB = Color(SceneSkin.day.teamB)
  static func team(_ side: String?) -> Color { side == "B" ? Color(SceneSkin.day.teamB) : Color(SceneSkin.day.teamA) }
  static func onTeam(_ side: String?) -> Color { side == "B" ? Color(SceneSkin.day.onTeamB) : Color(SceneSkin.day.onTeamA) }
}

/// A scene's skin as the TV's colours: the day's on the start screen and the lobby, the
/// match's own scene over a match (`SceneSkin`, the iPhone's match-scoped skin).
struct DisplayPaint {
  let ink, paper, go, onGo, muted: Color
  /// Black & White (one bit, so a word cannot stand on a shadow) and Snow: white words on
  /// a white pitch are gone, so a word on the pitch goes on a paper plate (`onPitch`).
  let plated: Bool
  private let a, onA, b, onB: Color
  init(_ skin: SceneSkin, look: String? = nil) {
    plated = skin.mono || look == "snow"
    (ink, paper, go, onGo, muted) = (Color(skin.ink), Color(skin.paper), Color(skin.accent), Color(skin.onAccent), Color(skin.muted))
    (a, onA, b, onB) = (Color(skin.teamA), Color(skin.onTeamA), Color(skin.teamB), Color(skin.onTeamB))
  }
  static let day = DisplayPaint(.day)
  func team(_ side: String?) -> Color { side == "B" ? b : a }
  func onTeam(_ side: String?) -> Color { side == "B" ? onB : onA }
}

extension View {
  /// Words drawn straight on the pitch (the flag, the replay's flag, SLOW MOTION, the
  /// address): paper with a hard ink shadow, or in Black & White and Snow ink on a paper plate.
  @ViewBuilder func onPitch(_ paint: DisplayPaint, shadow: CGFloat) -> some View {
    if paint.plated {
      foregroundStyle(paint.ink)
        .padding(.horizontal, shadow * 3).padding(.vertical, shadow)
        .background(RoundedRectangle(cornerRadius: 8).fill(paint.paper))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(paint.ink, lineWidth: 4))
    } else {
      foregroundStyle(paint.paper).shadow(color: paint.ink, radius: 0, x: shadow, y: shadow)
    }
  }
}

func bigDisplay(_ size: CGFloat) -> Font { .custom("LondrinaSolid-Black", size: size) }
func bigText(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .custom("Inter", size: size).weight(weight) }

/// A paper card with the system's ink line and hard shadow.
struct DisplayPlate<Content: View>: View {
  var paint = DisplayPaint.day
  @ViewBuilder var content: Content
  var body: some View {
    content
      .padding(32)
      .background(RoundedRectangle(cornerRadius: 14).fill(paint.paper))
      .overlay(RoundedRectangle(cornerRadius: 14).stroke(paint.ink, lineWidth: 5))
      .background(RoundedRectangle(cornerRadius: 14).fill(paint.ink).offset(x: 8, y: 8))
  }
}

/// A big focusable button: paper, or marigold for the one go button on a screen; it
/// lifts and takes a thicker line under focus.
struct DisplayButton: View {
  let title: String
  var line: String? = nil
  var go = false
  var paint = DisplayPaint.day
  /// A button inside a card (ADD COMPUTER on a team): smaller words, the same focus.
  var small = false
  /// The menu's buttons: the column's whole width.
  var wide = false
  let action: () -> Void
  var body: some View {
    Button(action: action) { Label(title: title, line: line, go: go, paint: paint, small: small, wide: wide) }
      .buttonStyle(BareButton())
      .accessibilityLabel(title)
  }
  private struct Label: View {
    let title: String, line: String?, go: Bool, paint: DisplayPaint, small: Bool, wide: Bool
    @Environment(\.isFocused) private var focused
    @Environment(\.isEnabled) private var enabled
    var body: some View {
      VStack(alignment: .leading, spacing: 8) {
        Text(title).font(bigDisplay(small ? 30 : line == nil ? 40 : 52)).foregroundStyle(go ? paint.onGo : paint.ink)
        if let line { Text(line).font(bigText(26)).foregroundStyle(paint.ink.opacity(0.8)) }
      }
      .frame(maxWidth: line == nil && !wide ? nil : .infinity, alignment: .leading)
      .padding(.horizontal, small ? 24 : 36).padding(.vertical, small ? 10 : line == nil ? 18 : 30)
      .background(RoundedRectangle(cornerRadius: 10).fill(go ? paint.go : paint.paper))
      .overlay(RoundedRectangle(cornerRadius: 10).stroke(paint.ink, lineWidth: focused ? 8 : 4))
      .background(RoundedRectangle(cornerRadius: 10).fill(paint.ink).offset(x: focused ? 10 : 5, y: focused ? 10 : 5))
      .scaleEffect(focused ? 1.06 : 1)
      .opacity(enabled ? 1 : 0.45)
      .animation(.easeOut(duration: 0.15), value: focused)
    }
  }
}

// MARK: - The app

struct DisplayRoot: View {
  @Bindable var model: DisplayModel
  var body: some View {
    ZStack {
      Color(SceneSkin.day.field).ignoresSafeArea()
      switch model.screen {
      case .start: DisplayAttract(model: model)
      case .pitch: DisplayPitch(model: model)
      case .play:
        #if os(tvOS)
          if let play = model.play { TVPlayScreen(model: model, play: play) }
        #else
          EmptyView()
        #endif
      }
    }
    #if os(tvOS)
    .fullScreenCover(isPresented: $model.modeLaunch.presentsMode) {
      if let launch = model.modeLaunch {
        ModeGameView(launch: launch, emotes: model.modeEmotes, move: { [weak model = self.model] target in
          guard let model, model.modeLaunch?.id == launch.id, target.link.observe else { return }
          if let id = target.variant {
            model.mode(id, link: target.link)
          } else if let watcher = PitchMove.Watcher(target) {
            model.modeLaunch = nil
            model.followGroup(watcher)
          }
        }, feel: { [weak model = self.model] in model?.attachSound($0, mode: true) })
        .id(launch.id) // A moved spectator opens a new room in the same cover.
        .focusProbed()
      }
    }
    .focusProbed()
    #endif
  }
}

/// A pitch: its lobby (the room's join card when this TV made it), the match, or what
/// stands in their way.
struct DisplayPitch: View {
  @Bindable var model: DisplayModel
  @FocusState private var pictureFocused: Bool
  /// Menu was pressed where leaving needs a yes (`DisplayModel.asksBeforeLeaving`).
  @State private var asking = false
  /// The iPad's two match controls show until then (a tap on the pitch), or nil.
  @State private var controlsUntil: Date?
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
  var body: some View {
    ZStack {
      shown.disabled(asking)
      if asking {
        DisplayLeaveCard(model: model, hosting: model.hostsPitch) { asking = false }.displayScaled()
      }
    }
    .onRemotePlayPause { if !asking { model.wide.toggle() } }
    .onRemoteExit {
      // Menu again on the question is STAY; from the start screen and the screensaver it
      // never asks (they are not this view)
      if asking { asking = false } else if model.asksBeforeLeaving { asking = true } else { model.leave() }
    }
    .onChange(of: model.asksBeforeLeaving) { _, ask in if !ask { asking = false } }
    // STAY gives the match's picture the focus back, or the remote's Menu would reach the
    // system and leave the app
    .onChange(of: asking) { _, now in if !now { pictureFocused = true } }
  }
  @ViewBuilder private var shown: some View {
    ZStack {
      if let game = model.online {
        if game.pinGate != nil {
          // a pitch with a PIN: the TV never asks for one (the Pin board's frame 5)
          DisplayStatus(model: model, text: TVPinWords.watchRefused, ends: true).displayScaled()
        } else {
        switch game.stage {
        case .lobby: DisplayLobby(model: model, game: game).displayScaled()
        case .match:
          // the match has no control of its own, but the remote's Menu and Play/Pause go
          // to what has the focus: the picture holds it, or neither would do anything
          DisplayBoard(model: model).ignoresSafeArea()
            .focusable()
            .focusEffectDisabled()
            .focused($pictureFocused)
            .onAppear { pictureFocused = true }
            .accessibilityLabel(gameText("The match"))
          if !DisplayDevice.isTV {
            // an iPad has no remote: a tap on the pitch shows the match's two controls
            Color.clear.contentShape(Rectangle()).ignoresSafeArea()
              .onTapGesture { showControls() }
              .accessibilityHidden(true)
          }
          DisplayBroadcast(model: model, game: game).displayScaled()
          if !DisplayDevice.isTV, voiceOver || controlsUntil != nil {
            matchControls.displayScaled()
          }
        case .outOfStep: DisplayOutOfStep(model: model, game: game).displayScaled()
        case .noGame:
          if let next = model.groupWatcher?.retry(game.link, stage: game.stage) {
            DisplayStatus(model: model, text: gameText("Waiting for the others"), ends: false).displayScaled()
              .task(id: ObjectIdentifier(game)) { await model.retryGroup(game, next: next) }
          } else {
            DisplayStatus(model: model, text: DisplayWords.status(game), ends: true).displayScaled()
          }
        default: DisplayStatus(model: model, text: DisplayWords.status(game), ends: ends(game)).displayScaled()
        }
        }
        if !model.notice.isEmpty {
          VStack {
            DisplayPlate { Text(model.notice).font(bigText(30, .bold)).foregroundStyle(Color.displayInk) }
              .accessibilityIdentifier("pitch-notice")
            Spacer()
          }
          .padding(.top, 54)
          .displayScaled()
        }
      } else {
        DisplayStatus(model: model, text: model.notice.isEmpty ? gameText("Connecting to the pitch…") : model.notice, ends: !model.notice.isEmpty)
          .displayScaled()
      }
      if DisplayModel.probing {
        Text(model.probe).font(bigText(14)).opacity(0.01).accessibilityIdentifier("pitch-probe").accessibilityLabel(model.probe)
      }
    }
  }
  /// The iPad's match controls, top centre between the score bug and the replay's chip:
  /// the wide view or the thrower's (the TV's Play/Pause) and LEAVE PITCH (the TV's Menu,
  /// asking first where leaving loses something). They go 5 s after the last tap, and stay
  /// while VoiceOver is on.
  private var matchControls: some View {
    VStack {
      HStack(spacing: 30) {
        DisplayButton(title: model.wide ? DisplayWords.throwersView : DisplayWords.wideView, small: true) {
          model.wide.toggle()
          showControls()
        }
        .accessibilityIdentifier("display-view")
        DisplayButton(title: DisplayWords.leave, small: true) {
          if model.asksBeforeLeaving { asking = true } else { model.leave() }
        }
        .accessibilityIdentifier("display-leave")
      }
      .padding(.top, 54)
      Spacer()
    }
    .frame(maxWidth: .infinity)
  }

  private func showControls() {
    let until = Date().addingTimeInterval(5)
    controlsUntil = until
    Task { @MainActor in
      try? await Task.sleep(for: .seconds(5))
      if controlsUntil == until { controlsUntil = nil }
    }
  }

  private func ends(_ game: OnlinePitch) -> Bool {
    switch game.stage {
    case .connecting, .reconnecting, .unreachable, .lobby, .match: false
    default: true
    }
  }
}

/// "Leave this pitch?" with STAY focused (the remote's SELECT stays), and LEAVE PITCH.
struct DisplayLeaveCard: View {
  let model: DisplayModel
  let hosting: Bool
  let stay: () -> Void
  @FocusState private var stayFocused: Bool
  var body: some View {
    ZStack {
      Color.displayInk.opacity(0.5).ignoresSafeArea()
      DisplayPlate {
        VStack(alignment: .leading, spacing: 30) {
          Text(DisplayWords.leaveTitle).font(bigDisplay(64)).foregroundStyle(Color.displayInk)
          Text(hosting ? DisplayWords.leaveHosting : DisplayWords.leaveWatching).font(bigText(32)).foregroundStyle(Color.displayInk)
            .fixedSize(horizontal: false, vertical: true)
          HStack(spacing: 30) {
            DisplayButton(title: DisplayWords.stay, go: true, action: stay)
              .focused($stayFocused)
              .accessibilityIdentifier("leave-stay")
            DisplayButton(title: DisplayWords.leave) { stay(); model.leave() }
              .accessibilityIdentifier("leave-confirm")
          }
        }
        .frame(width: 1000, alignment: .leading)
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("leave-question")
    }
    .onAppear { stayFocused = true }
  }
}

struct DisplayStatus: View {
  let model: DisplayModel
  let text: String
  let ends: Bool
  @FocusState private var backFocused: Bool
  var body: some View {
    DisplayPlate {
      VStack(alignment: .leading, spacing: 30) {
        Text(text).font(bigDisplay(56)).foregroundStyle(Color.displayInk).fixedSize(horizontal: false, vertical: true)
        // always a way out with the focus on it (and so the remote's Menu works): BACK when
        // the pitch has ended for this TV, LEAVE PITCH while it is still connecting
        DisplayButton(title: ends ? DisplayWords.back : DisplayWords.leave, go: ends) { model.leave() }
          .focused($backFocused)
      }
      .frame(width: 900, alignment: .leading)
    }
    .onAppear { backFocused = true }
    .onChange(of: ends) { backFocused = true }
  }
}

/// The match is out of step (engine 1.5, `OnlinePitch.Stage.outOfStep`; the iPhone's card,
/// TrustWords): the phones wait for the host, so a TV that hosts must be able to take the
/// sender off and start a new match, or the pitch is stuck until it leaves.
struct DisplayOutOfStep: View {
  let model: DisplayModel
  let game: OnlinePitch
  var body: some View {
    DisplayPlate {
      VStack(alignment: .leading, spacing: 30) {
        Text(TrustWords.title).font(bigDisplay(64)).foregroundStyle(Color.displayInk)
        Text(game.outOfStepLine).font(bigText(32)).foregroundStyle(Color.displayInk).fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 30) {
          if game.isHost, !game.observing {
            if let sender = game.outOfStepSender {
              DisplayButton(title: TrustWords.takeOff(sender.name)) { game.takeOff(sender.id) }
            }
            DisplayButton(title: TrustWords.newMatch, go: true) { model.newMatch() }
              .focused($goFocused)
          } else {
            DisplayButton(title: TrustWords.wait, go: true) { game.waitOutOfStep() }
              .focused($goFocused)
          }
          DisplayButton(title: TrustWords.leave) { model.leave() }
        }
      }
      .frame(width: 1100, alignment: .leading)
    }
    .onAppear { goFocused = true }
  }
  @FocusState private var goFocused: Bool
}

// MARK: - The lobby

/// The lobby (the Devices board's "Apple TV · the lobby, players join from phones"): the
/// pitch's scene behind it; on the left "PITCH ON THIS TV · SNOW", the pitch's name, the two
/// teams with each player's king and name ("<Level> Bot" for the bot that plays a side
/// nobody has taken, "Open seat" where a side has no person) and START; on the right the
/// QR code, the code and "Scan to join with your phone", with the PIN under it when the
/// pitch has one (the Pin board's frame 5).
struct DisplayLobby: View {
  @Bindable var model: DisplayModel
  let game: OnlinePitch
  @FocusState private var startFocused: Bool
  /// The computer seat the host pressed SELECT on: its card (level, across, remove).
  @State private var picked: LobbySeat?
  /// The bot on an empty side, pressed: its level.
  @State private var levelOpen = false
  private var hosting: Bool { game.isHost && !game.observing }
  /// START may be pressed: the kit's `canStart`, and a lineup the engine would take (not
  /// computers alone).
  private var startable: Bool { game.canStart && game.lineupRefusal == nil }
  private var scene: String { SceneID.shown(game.options["scene"] ?? game.lobbyScene) }
  private var sceneName: String {
    game.optionRows.first { $0.id == "scene" }?.choices.first { $0[0] == scene }?.last ?? SceneID.entry(scene).name
  }
  var body: some View {
    ZStack {
      ScenePicture(id: scene, scenery: game.board.scene.scenery).equatable().ignoresSafeArea()
      lobby
    }
    .onAppear { model.lobbySeen(game) }
    .onChange(of: lobbyKey) { model.lobbySeen(game) }
  }
  /// What the lobby needs to see to take a picked scene: hosted, and its option rows.
  private var lobbyKey: String { "\(game.isHost) \(game.stage) " + game.optionRows.map(\.id).joined(separator: ",") }
  private var lobby: some View {
    HStack(alignment: .top, spacing: 40) {
      DisplayPlate {
        VStack(alignment: .leading, spacing: 18) {
          // what the pitch goes by: its typed name, else its tag (web #408)
          Text(game.pitchTitle ?? (game.observing ? DisplayWords.watching : gameText("The pitch")))
            .font(bigDisplay(76)).foregroundStyle(Color.displayInk).lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityIdentifier("pitch-name")
          // one ink pill of facts, the web's 3.1 lobby: "Snow · Invite only · PIN · #TAG"
          factsPill
          if model.kiosk { kioskLine }
          HStack(alignment: .top, spacing: 24) {
            team("A")
            team("B")
          }
          .fixedSize(horizontal: false, vertical: true)
          // "Watching: Lea Moss, Tom Reyes" while anyone watches; nothing while nobody does
          // (the web's 3.1.21). The TV itself is a screen, never a watcher.
          if let watching = LobbyPlan.watchingLine(
            game.watchers.map { ($0.name, false) })
          {
            Text("\(LobbyWords.watching): \(watching)").font(bigText(26)).foregroundStyle(Color.displayInk)
              .lineLimit(2).accessibilityIdentifier("watching")
          }
          Spacer(minLength: 0)
          lines
          HStack(alignment: .bottom, spacing: 30) {
            // no SCENE here: a pitch keeps the scene it was made with (engine 3.0), picked
            // before it on NEW PITCH's screen; the ink pill above says it
            DisplayLink(title: TVLobbyBoardWords.leave, size: 28) { model.leave() }
              .accessibilityIdentifier("lobby-leave")
            Spacer(minLength: 0)
            if hosting {
              DisplayButton(title: TVLobbyBoardWords.start, go: true) { model.startMatch() }
                .disabled(!startable)
                .focused($startFocused)
                .accessibilityIdentifier("start-match")
            }
          }
          .remoteSection()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      joinCard
        .frame(width: 520)
    }
    .padding(.horizontal, 20).padding(.vertical, 10)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    // the remote's focus goes to START as soon as there is a match to start
    .onChange(of: startable, initial: true) { _, can in if can { startFocused = true } }
    .confirmationDialog(
      picked.map { SeatWords.line($0.name, $0.shownLevel) } ?? "",
      isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }),
      titleVisibility: .visible, presenting: picked
    ) { seat in
      seatChoices(seat)
    }
    .confirmationDialog(emptyBot ?? "", isPresented: $levelOpen, titleVisibility: .visible) {
      ForEach(SeatWords.seatLevels, id: \.self) { level in
        Button(TVLobbyWords.levelChoice(level, current: level == game.options["computer"])) { model.pick("computer", level) }
      }
      Button(TVLobbyWords.cancel, role: .cancel) {}
    }
  }

  /// What START will do, tonight's score, and anything the pitch says.
  @ViewBuilder private var lines: some View {
    if hosting {
      Text(startLine).font(bigText(26)).foregroundStyle(Color.displayInk).fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("start-line")
    } else {
      Text(DisplayWords.hostWaits).font(bigText(26)).foregroundStyle(Color.displayInk)
    }
    // tonight's running score (2.1.2, No Games setting: every START is one game); the
    // TV has no browser, so no THIS PITCH'S GAMES and no REPLAY
    if let tonight = game.tonight() {
      Text(tonight).font(bigText(26, .bold)).foregroundStyle(Color.displayInk)
        .accessibilityIdentifier("lobby-tonight")
    }
    if let line = game.engineLine { Text(line).font(bigText(26, .bold)).foregroundStyle(Color.displayInk) }
    if !game.note.isEmpty { Text(game.note).font(bigText(26, .bold)).foregroundStyle(Color.displayInk) }
  }

  /// The join card: the QR code, the code, how to join, and the PIN.
  private var joinCard: some View {
    DisplayPlate {
      VStack(alignment: .center, spacing: 14) {
        QRCode(text: game.link.url.absoluteString).frame(width: 380, height: 380)
          .accessibilityLabel(gameText("Join code for pitch \(game.link.code)"))
        Text(DisplayWords.spaced(game.link.code)).font(.system(size: 46, weight: .heavy, design: .monospaced))
          .foregroundStyle(Color.displayInk).lineLimit(1).minimumScaleFactor(0.7)
          .accessibilityIdentifier("pitch-code").accessibilityLabel(game.link.code)
        Text(TVLobbyBoardWords.scan).font(bigText(28)).foregroundStyle(Color.displayInk)
          .multilineTextAlignment(.center)
        pinBlock
        Spacer(minLength: 0)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
  }

  /// The Pin board's frame 5: "FROSTY LANTERN · JOIN ON YOUR PHONE", "PIN 4827", "Scan the
  /// code, then type the PIN."; the host's SHOW PIN / HIDE PIN; NEW PIN and CLEAR PIN, or
  /// ADD A PIN, only where the lobby may change it (`canSetPin`: never a 3.0 pitch).
  @ViewBuilder private var pinBlock: some View {
    let digits = game.shownPinDigits
    switch model.pinState.block(on: game.pinOn, digits: digits) {
    case .none:
      if game.canSetPin, game.pinRowNote != nil {
        DisplayLink(title: TVPinWords.add, size: 26) { model.newPin() }
          .accessibilityIdentifier("pin-add")
          .padding(.top, 6)
      }
    case .pin(let big, let line):
      VStack(spacing: 8) {
        Rectangle().fill(Color.displayInk.opacity(0.2)).frame(height: 3).padding(.vertical, 6)
        Text(TVPinWords.kicker(game.pitchName)).font(bigText(20, .bold)).tracking(1.2).foregroundStyle(Color.displayMuted)
          .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.7)
        Text(big).font(bigDisplay(72)).foregroundStyle(Color.displayInk)
          .accessibilityIdentifier("pin-digits")
        Text(line).font(bigText(24)).foregroundStyle(Color.displayInk).multilineTextAlignment(.center)
        if hosting {
          HStack(spacing: 14) {
            if let toggle = model.pinState.toggleTitle(on: game.pinOn, digits: digits) {
              DisplayLink(title: toggle, size: 24) { model.pinState.toggle() }
                .accessibilityIdentifier("pin-toggle")
            }
            if game.canSetPin {
              DisplayLink(title: TVPinWords.fresh, size: 24) { model.newPin() }
              DisplayLink(title: TVPinWords.clear, size: 24) { model.clearPin() }
            }
          }
          .remoteSection()
        }
      }
    case .unknown(let text):
      VStack(spacing: 8) {
        Text(text).font(bigText(24, .bold)).foregroundStyle(Color.displayInk).multilineTextAlignment(.center)
        if game.canSetPin {
          HStack(spacing: 14) {
            DisplayLink(title: TVPinWords.fresh, size: 24) { model.newPin() }
            DisplayLink(title: TVPinWords.clear, size: 24) { model.clearPin() }
          }
          .remoteSection()
        }
      }
    }
  }

  /// A kiosk pitch (someone scanned the screensaver's code): the countdown to the match
  /// that starts by itself, or what it waits for.
  @ViewBuilder private var kioskLine: some View {
    Group {
      if let n = model.countdownLeft {
        HStack(alignment: .firstTextBaseline, spacing: 24) {
          Text(n > 0 ? KioskWords.startsIn(n) : KioskWords.starting).font(bigDisplay(48)).foregroundStyle(Color.displayOnGo)
            .padding(.horizontal, 24).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.displayGo))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.displayInk, lineWidth: 4))
          if n > 0 { Text(KioskWords.startNow).font(bigText(26)).foregroundStyle(Color.displayInk) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("kiosk-countdown")
        .accessibilityLabel(n > 0 ? KioskWords.startsIn(n) : KioskWords.starting)
      } else if let n = model.backIn {
        Text(KioskWords.backIn(n)).font(bigText(28, .bold)).foregroundStyle(Color.displayInk)
          .accessibilityIdentifier("kiosk-back")
      } else {
        let away = ["A", "B"].contains { game.players($0).contains { $0.member?.connected == false } }
        Text(away ? KioskWords.waitAway : KioskWords.pickTeam).font(bigText(28, .bold)).foregroundStyle(Color.displayInk)
      }
    }
  }

  private var startLine: String {
    func side(_ s: String) -> TVLobbyWords.Side {
      let list = game.players(s)
      return .init(people: list.filter { $0.member != nil }.count, seats: list.filter { $0.seat != nil }.count)
    }
    return TVLobbyWords.startLine(
      a: side("A"), b: side("B"), refusal: game.lineupRefusal, emptyLevel: emptyLevel.map { SeatWords.level($0) },
      kid: game.kidPitch, screen: DisplayDevice.word)
  }

  /// The level of the bot that plays an empty side (the pitch's `computer` option).
  private var emptyLevel: String? {
    let level = game.options["computer"]
    return SeatWords.seatLevels.contains(level ?? "") ? level : nil
  }
  /// "Club Bot", the bot an empty side would get while the other has players; nil else.
  private var emptyBot: String? { TVLobbyBoardWords.emptySideBot(emptyLevel) }

  /// A side of five or six takes smaller cards, so both teams fit.
  private var crowded: Bool { max(game.players("A").count, game.players("B").count) > 4 }

  /// The facts under the name (`LobbyWords.headFacts`, the web's pill): the scene, who
  /// can join, the PIN and the tag; a house pitch's level.
  private var factsPill: some View {
    let f = LobbyWords.headFacts(
      scene: sceneName, mode: game.houseLevel != nil ? nil : (game.isOpen ? .open : .invite), pin: game.pinOn,
      quick: game.made?.quick == true, house: game.houseLevel, tag: game.pitchName != nil ? game.pitchTag : nil)
    let words = [f.words, f.pin ? "PIN" : nil, f.tag].compactMap { $0 }.joined(separator: " · ")
    return Text(words).font(bigText(28, .bold)).foregroundStyle(Color.displayPaper).lineLimit(1)
      .minimumScaleFactor(0.7)
      .padding(.horizontal, 22).padding(.vertical, 8)
      .background(Capsule().fill(Color.displayInk))
      .accessibilityIdentifier("lobby-facts")
  }

  /// A side as the web's 3.1 lobby draws it: its team name on its colour (Team A
  /// marigold, Team B violet; the TV is nobody's "Us"), then each seat a card, two a row,
  /// and an open seat dashed. The host's open seat adds a bot (the remote's SELECT).
  private func team(_ side: String) -> some View {
    let players = game.players(side)
    let other = game.players(side == "A" ? "B" : "A")
    let full = players.count >= game.teamMax
    let a = side == "A"
    let height: CGFloat = crowded ? 112 : 136
    return VStack(alignment: .leading, spacing: 10) {
      Text(game.teamNames[side] ?? SeatWords.team(side)).font(bigDisplay(32))
        .foregroundStyle(a ? Color.displayInk : Color.displayPaper).lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 10).fill(a ? Color.displayGo : Color.displayTeamB))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.displayInk, lineWidth: 3))
        .accessibilityAddTraits(.isHeader)
      LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
        ForEach(players) { entry in
          if let m = entry.member {
            let line = LobbyPlan.personLine(
              you: false, host: m.host, ready: m.ready, away: !m.connected, throwLevel: m.throwLevel, guest: false)
            TVSeatCard(face: m.card.map { .card($0.king) } ?? .guest, name: m.name, line: line, ring: a, height: height)
              .opacity(m.connected ? 1 : 0.55)
              .accessibilityElement(children: .combine)
          } else if let s = entry.seat {
            let card = TVSeatCard(
              face: .bot(s.shownLevel), name: s.name,
              line: LobbyPlan.botLine(named: SeatWords.saysBot(s.name), level: s.level, kid: s.shownLevel == "kid"),
              ring: a, height: height)
            if hosting {
              // the remote's way to a seat: focus it, SELECT, and its card says what may change
              Button { picked = s } label: { card }
                .buttonStyle(BareButton())
                .accessibilityLabel(s.spoken)
                .accessibilityIdentifier("seat-\(s.id)")
            } else {
              card.accessibilityElement(children: .ignore).accessibilityLabel(s.spoken)
            }
          }
        }
        if players.isEmpty, !other.isEmpty, !game.kidPitch, let bot = emptyBot {
          // the bot that plays this side if nobody takes it (the engine's empty-side computer)
          let card = TVSeatCard(face: .bot(emptyLevel), name: bot, line: TVLobbyBoardWords.playsUnlessJoined, ring: a, height: height)
          if hosting {
            Button { levelOpen = true } label: { card }
              .buttonStyle(BareButton())
              .accessibilityLabel(bot + gameText(", plays this side if nobody joins it"))
              .accessibilityIdentifier("empty-bot-\(side)")
          } else {
            card
          }
        }
        if hosting, !full {
          // a bot last in this team's order, at Club, as many times as the side has room
          Button { model.addComputer(side) } label: {
            TVOpenSeat(words: TVLobbyBoardWords.addBot, height: height)
          }
          .buttonStyle(BareButton())
          .accessibilityLabel(SeatWords.addLabel(side))
          .accessibilityIdentifier("add-computer-\(side)")
        } else if !hosting, !full, players.isEmpty || !players.contains(where: { $0.member != nil }) {
          TVOpenSeat(words: TVLobbyBoardWords.openSeat, height: height)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .topLeading)
    // the remote moves within a team before it leaves it
    .remoteSection()
  }

  /// A computer seat's card: its level (the engine's three), across to the other team
  /// while that has room, and Remove.
  @ViewBuilder private func seatChoices(_ seat: LobbySeat) -> some View {
    if seat.shownLevel != "kid" {
      ForEach(SeatWords.seatLevels, id: \.self) { level in
        Button(TVLobbyWords.levelChoice(level, current: level == seat.level)) { model.seatLevel(seat, level) }
      }
    }
    let other = seat.side == "A" ? "B" : "A"
    if game.players(other).count < game.teamMax {
      Button(TVLobbyWords.moveTo(other)) { model.moveSeat(seat, to: other) }
    }
    Button(TVLobbyWords.remove, role: .destructive) { model.removeSeat(seat) }
    Button(TVLobbyWords.cancel, role: .cancel) {}
  }
}

/// A scene's postcard (the iPhone's scene tile picture, `PitchScene.postcard`) with its
/// name under it, or beside it in the lobby's SCENE row; the game's own focus: a thicker
/// ink line and a lift, the scene in play inverted.
struct ScenePostcardButton: View {
  let scenery: PitchScene
  let id: String
  let name: String
  var picked = false
  /// The lobby's one-line form: a smaller picture, the name and CHOOSE beside it.
  var wide = false
  /// The tile's width (the picture is 0.6 of it high): 340 in a grid of three, smaller in
  /// the scene picker's labelled rows.
  var width: CGFloat = 340
  @Environment(\.isFocused) private var focused
  var body: some View {
    let picture = Canvas { ctx, size in
      ctx.withCGContext { cg in
        PitchRenderer.draw(
          in: cg, size: size, camera: PitchScene.postcard, scene: scenery.dressed(id), look: id, scenery: true)
      }
    }
    let label = Text(name.uppercased()).font(bigDisplay(width < 340 ? 26 : 30)).lineLimit(1).minimumScaleFactor(0.7)
      .foregroundStyle(picked ? Color.displayOnGo : Color.displayInk)
    Group {
      if wide {
        HStack(spacing: 0) {
          picture.frame(width: 160, height: 96)
          Rectangle().fill(Color.displayInk).frame(width: 4)
          HStack(spacing: 18) {
            label
            Text(gameText("CHOOSE")).font(bigText(22, .bold)).foregroundStyle(Color.displayInk.opacity(0.75))
          }
          .padding(.horizontal, 22)
          .frame(maxHeight: .infinity)
          .background(Color.displayPaper)
        }
        .frame(height: 96)
      } else {
        VStack(spacing: 0) {
          picture.frame(width: width, height: width * 0.6)
          Rectangle().fill(Color.displayInk).frame(height: 4)
          label.padding(.vertical, 8).frame(maxWidth: .infinity)
            .background(picked ? Color.displayGo : Color.displayPaper)
        }
        .frame(width: width)
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.displayInk, lineWidth: focused ? 8 : 4))
    .background(RoundedRectangle(cornerRadius: 10).fill(Color.displayInk).offset(x: focused ? 10 : 5, y: focused ? 10 : 5))
    .scaleEffect(focused ? 1.05 : 1)
    .animation(.easeOut(duration: 0.15), value: focused)
  }
}

/// A button that draws only its label (which draws its own focus, the game's ink and
/// paper): no system lift, halo or glass. Every button on the TV and the pitch display uses
/// it (the owner, 2026-12-04: the system's glass round the focused button "looks really
/// strange"); a press dims it a moment.
struct BareButton: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.8 : 1)
  }
}

/// A seat as the web's 3.1 lobby draws it (`.lb-seat`): white, a 3 pt ink line, radius
/// 10, the face ringed in its side's colour, the name in display type and its line muted
/// under it. Focused (a host's bot), it takes the game's own focus: thicker ink, a lift.
private struct TVSeatCard: View {
  let face: PlayerKing.Kind
  let name: String
  let line: String
  /// Team A's marigold ring, else Team B's violet.
  let ring: Bool
  let height: CGFloat
  @Environment(\.isFocused) private var focused
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 10)
    VStack(spacing: 4) {
      PlayerKing(kind: face, size: height * 0.42)
        .padding(3)
        .overlay(Circle().stroke(ring ? Color.displayGo : Color.displayTeamB, lineWidth: 4))
      Text(name).font(bigDisplay(height > 120 ? 28 : 24)).foregroundStyle(Color.displayInk)
        .lineLimit(1).minimumScaleFactor(0.6)
      if !line.isEmpty {
        Text(line).font(bigText(20)).foregroundStyle(Color.displayMuted).lineLimit(1).minimumScaleFactor(0.7)
      }
    }
    .padding(.horizontal, 8)
    .frame(maxWidth: .infinity, minHeight: height)
    .background(shape.fill(Color.white))
    .overlay(shape.stroke(Color.displayInk, lineWidth: focused ? 7 : 3))
    .scaleEffect(focused ? 1.04 : 1)
    .animation(.easeOut(duration: 0.15), value: focused)
  }
}

/// An open seat (`.lb-seat-open`): dashed, "+" in a ring and its words.
private struct TVOpenSeat: View {
  let words: String
  let height: CGFloat
  @Environment(\.isFocused) private var focused
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 10)
    VStack(spacing: 6) {
      Text("+").font(bigDisplay(34)).foregroundStyle(Color.displayInk)
        .frame(width: 52, height: 52)
        .background(Circle().fill(Color.white))
        .overlay(Circle().stroke(Color.displayInk, lineWidth: 3))
      Text(words).font(bigDisplay(24)).foregroundStyle(Color.displayInk).lineLimit(1).minimumScaleFactor(0.7)
    }
    .frame(maxWidth: .infinity, minHeight: height)
    .background(shape.fill(focused ? Color.displayGo.opacity(0.5) : Color.white.opacity(0.55)))
    .overlay(shape.stroke(Color.displayInk, style: StrokeStyle(lineWidth: focused ? 7 : 3, dash: focused ? [] : [10, 6])))
    .scaleEffect(focused ? 1.04 : 1)
    .animation(.easeOut(duration: 0.15), value: focused)
  }
}

struct SceneChip: View {
  let name: String
  let picked: Bool
  @Environment(\.isFocused) private var focused
  var body: some View {
    Text(name.uppercased()).font(bigDisplay(28))
      .foregroundStyle(picked ? Color.displayOnGo : Color.displayInk)
      .padding(.horizontal, 20).padding(.vertical, 10)
      .background(RoundedRectangle(cornerRadius: 8).fill(picked ? Color.displayGo : Color.displayPaper))
      .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.displayInk, lineWidth: focused ? 6 : 3))
      .scaleEffect(focused ? 1.08 : 1)
  }
}

/// The join link as a QR code, black on white with its quiet zone (the screensaver's on
/// the paper colour, which a TV left on is kinder to than white).
struct QRCode: View {
  let text: String
  var ground = Color.white
  var body: some View {
    if let image = Self.image(text) {
      Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFit()
        .colorMultiply(ground)
        .padding(ground == .white ? 24 : 14).background(ground)
    }
  }
  static func image(_ text: String) -> CGImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(text.utf8)
    filter.correctionLevel = "M"
    guard let out = filter.outputImage else { return nil }
    return CIContext().createCGImage(out, from: out.extent)
  }
}

// MARK: - The match

/// The broadcast over the pitch: the score bug, the thrower's lower third, the flag a throw
/// ends on, the replay's chip and the winner card. Nothing here takes a throw.
struct DisplayBroadcast: View {
  @Bindable var model: DisplayModel
  let game: OnlinePitch
  @FocusState private var againFocused: Bool
  /// The match's own scene's colours (Black & White stays one bit).
  private var paint: DisplayPaint { DisplayPaint(SceneSkin.of(model.show.look), look: model.show.look) }
  var body: some View {
    let s = model.show
    ZStack {
      VStack {
        HStack(alignment: .top) {
          scoreBug(s)
          Spacer()
          if let r = s.replay {
            VStack(alignment: .trailing, spacing: 6) {
              Text(DisplayWords.replay).font(bigDisplay(48)).foregroundStyle(paint.onGo)
                .padding(.horizontal, 26).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(paint.go))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(paint.ink, lineWidth: 4))
              Text(r).font(bigDisplay(36)).onPitch(paint, shadow: 3)
            }
            .accessibilityElement(children: .combine).accessibilityLabel(gameText("Replay, \(r)"))
            .accessibilityIdentifier("replay")
          } else if s.slow {
            Text(DisplayWords.slow).font(bigDisplay(36)).onPitch(paint, shadow: 3)
          }
        }
        if model.kiosk, s.winner == nil, model.kioskPeople == 0, let n = model.backIn {
          Text(KioskWords.emptyMatch(n)).font(bigText(28, .bold)).foregroundStyle(paint.ink)
            .padding(.horizontal, 24).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 8).fill(paint.paper))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(paint.ink, lineWidth: 3))
            .padding(.top, 20)
            .accessibilityIdentifier("kiosk-back")
        }
        // the member whose turn it is has gone (the web's awayLine): who plays for them,
        // or that everyone waits
        if s.winner == nil, !game.awayLine.isEmpty {
          Text(game.awayLine).font(bigText(28, .bold)).foregroundStyle(paint.ink)
            .padding(.horizontal, 24).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 8).fill(paint.paper))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(paint.ink, lineWidth: 3))
            .padding(.top, 20)
            .accessibilityIdentifier("away-line")
        }
        if let stale = s.stale {
          Text(stale).font(bigDisplay(44)).foregroundStyle(paint.onGo)
            .padding(.horizontal, 26).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 8).fill(paint.go))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(paint.ink, lineWidth: 4))
            .padding(.top, 24)
            .accessibilityIdentifier("out-of-step")
        }
        Spacer()
        if let flag = s.flag, s.replay == nil, s.winner == nil {
          Text(flag).font(bigDisplay(110)).onPitch(paint, shadow: 6)
            .accessibilityIdentifier("flag")
        }
        Spacer()
        HStack(alignment: .bottom) {
          lowerThird(s)
          Spacer()
          Text(PitchEndpoints.shownLink(game.link.code)).font(bigText(24, .semibold)).onPitch(paint, shadow: 2)
        }
      }
      .padding(.horizontal, 80).padding(.vertical, 54)
      if let w = s.winner { winnerCard(s, w) }
      // emotes (3.0) at twice the phone's size: far under the score, near above the lower third, the crowd at the right; over the winner card
      // too, as the players send them between games (Jamie, 2026-12-14: "pretty much
      // anytime")
      if game.emotes.on {
        EmotePlacesView(emotes: game.emotes, spots: .tv)
      }
    }
  }

  private func scoreBug(_ s: Broadcast) -> some View {
    HStack(spacing: 0) {
      ForEach(["A", "B"], id: \.self) { side in
        HStack(spacing: 16) {
          Text(s.teams[side] ?? gameText("Team \(side)")).font(bigDisplay(34)).lineLimit(1)
          Text(s.standing[side].map(String.init) ?? "–").font(bigDisplay(44))
            .frame(minWidth: 56).padding(.horizontal, 10)
            .background(RoundedRectangle(cornerRadius: 6).fill(paint.paper))
            .foregroundStyle(paint.ink)
        }
        .foregroundStyle(paint.onTeam(side))
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(paint.team(side))
        .overlay(alignment: .bottom) {
          // the throwing side's underline in the side's own word colour: the go colour is
          // Team A's own in the Park (marigold on marigold) and Team B's in Black & White
          // (black on black), where it could not be seen
          if s.throwing == side { Rectangle().fill(paint.onTeam(side)).frame(height: 8) }
        }
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).stroke(paint.ink, lineWidth: 4))
    .accessibilityElement(children: .combine)
    // every kubb standing on each side's half, field kubbs too (`need.standing`, the
    // iPhone's header numbers): the iPhone's words (QA tvos 4)
    .accessibilityLabel(
      HeaderWords.counts(a: s.standing["A"] ?? 0, b: s.standing["B"] ?? 0, teamA: s.teams["A"], teamB: s.teams["B"]))
    .accessibilityIdentifier("score-bug")
  }

  @ViewBuilder private func lowerThird(_ s: Broadcast) -> some View {
    if let handoff = s.handoff {
      Text(handoff).font(bigDisplay(40)).foregroundStyle(paint.ink)
        .padding(.horizontal, 30).padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 10).fill(paint.paper))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(paint.ink, lineWidth: 4))
    } else if let thrower = s.thrower, s.winner == nil {
      VStack(alignment: .leading, spacing: 4) {
        Text(s.line).font(bigText(24, .bold)).foregroundStyle(paint.onTeam(s.throwing)).textCase(.uppercase)
        Text(thrower).font(bigDisplay(52)).foregroundStyle(paint.onTeam(s.throwing))
      }
      .padding(.horizontal, 30).padding(.vertical, 14)
      .background(RoundedRectangle(cornerRadius: 10).fill(paint.team(s.throwing)))
      .overlay(RoundedRectangle(cornerRadius: 10).stroke(paint.ink, lineWidth: 4))
      .accessibilityElement(children: .combine)
    }
  }

  private func winnerCard(_ s: Broadcast, _ name: String) -> some View {
    DisplayPlate(paint: paint) {
      VStack(alignment: .leading, spacing: 24) {
        Text(gameText("GAME")).font(bigText(26, .bold)).foregroundStyle(paint.muted)
        Text(gameText("\(name) wins")).font(bigDisplay(96)).foregroundStyle(paint.ink)
        if let line = s.winnerLine { Text(line).font(bigText(32)).foregroundStyle(paint.ink) }
        if model.kiosk, let n = model.backIn {
          Text(KioskWords.backIn(n)).font(bigText(26)).foregroundStyle(paint.muted)
            .accessibilityIdentifier("kiosk-back")
        }
        HStack(spacing: 30) {
          DisplayButton(title: DisplayWords.leave, paint: paint) { model.leave() }
          if game.isHost && !game.observing {
            DisplayButton(
              title: DisplayWords.playAgain, go: true,
              paint: paint
            ) { model.playAgain() }
              .focused($againFocused)
              .onAppear { againFocused = true }
          }
        }
      }
      .frame(width: 900, alignment: .leading)
    }
    .accessibilityIdentifier("winner")
  }
}
