import KubbPitch
import KubbRenderer
import SwiftUI

/// Join with a code (2.1.2, the Arriving board's third phone; the web's `openJoinCode`):
/// one screen that takes the whole code as the host read it out or a pasted link, shows
/// "Pitch K7Q2XBM49HFT" as soon as it reads as one, and JOIN opens that pitch. Anything
/// else says so under the field and keeps the letters.
struct JoinCodeRows: View {
  @Bindable var model: GameModel
  /// A wrong code is said once the field is left or JOIN is pressed, never while typing.
  @State private var loud = false
  @FocusState private var focused: Bool
  private var code: String? { JoinCode.read(model.joinInput) }
  private var said: String {
    if let code { return JoinWords.found(code) }
    if loud, !model.joinInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return JoinWords.wrong }
    return ""
  }
  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(JoinWords.title).cardTitle()
      Spacer(minLength: 8)
      QuietButton(JoinWords.cancel) { model.screen = model.joinReturn }
    }
    Text(JoinWords.lead).fixedSize(horizontal: false, vertical: true)
    TextField(JoinWords.label, text: $model.joinInput, prompt: fieldPrompt(JoinWords.label))
      .tracking(1.4).cardField(.system(size: 18, design: .monospaced))
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled().submitLabel(.go)
      .focused($focused)
      .onSubmit(submit)
      .onChange(of: model.joinInput) { loud = false }
      .onChange(of: focused) { _, on in if !on { loud = true } }
      .accessibilityLabel(JoinWords.label)
      .onAppear { focused = true }
    Text(said).font(bodyFont(15, code == nil ? .regular : .bold))
      .foregroundStyle(code == nil ? Color.woodMuted : Color.woodInk)
      .frame(minHeight: 20, alignment: .leading)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityAddTraits(.updatesFrequently)
    Button(action: submit) { Text(JoinWords.join).frame(maxWidth: .infinity) }
      .buttonStyle(WoodButton(accent: true))
      .disabled(code == nil && PitchLink(model.joinInput) == nil)
  }
  private func submit() {
    loud = true
    if !model.joinCode(model.joinInput) {
      focused = true
      AccessibilityNotification.Announcement(JoinWords.wrong).post()
    }
  }
}

/// The welcome (the 3.0 polish's Join board, "Signed out: play as a guest"; the web's
/// `welcomeCard`): a device that has never thrown, arriving on someone else's pitch, sees
/// BACK and the pitch first (its scene's picture, its name, "Beach · PIN · Sam playing"),
/// then "Jump in as a guest?" over the name the game picked ("A name we picked for you."),
/// PLAY AS GUEST (the one go), SIGN IN (back here, signed in, and the pitch joined again
/// with the card) and one line on what signing in does; JUST WATCH and HOW TO THROW stay
/// quiet at its foot. Signed in it says "Jump in?" over the profile's name and PLAY.
struct WelcomeCard: View {
  let model: GameModel, online: OnlinePitch
  @State private var signing = false
  private var host: String? { online.members.first { $0.host && !$0.you }?.name }
  /// Who is already on a side, people and bots by name, in throwing order.
  private var people: [String] {
    ["A", "B"].flatMap { side in
      online.players(side).compactMap { entry -> String? in
        switch entry {
        case .member(let m): m.you ? nil : m.name
        case .seat(let s): s.name
        }
      }
    }
  }
  /// A Quick Pitch's head says so, never its tag, as its lobby's does (the web's `welcomePitch`).
  @State private var quick = false
  private var line: String {
    WelcomeWords.line(scene: online.lobbySceneName, pin: online.pinOn, people: people, host: host)
  }
  var body: some View {
    ArrivingHead(
      model: model, scene: online.lobbyScene, name: quick ? LobbyWords.quick : online.pitchTitle ?? online.pitchName ?? "",
      line: line, back: model.back)
    WelcomeRows(
      model: model, pitch: online.pitchName, signing: signing, join: {
        model.welcomeCode = nil
        model.fillPlace(online)
      },
      signIn: {
        signing = true
        Task {
          // back here, signed in: the pitch hears the card at once, once the card is in
          // hand (a join before it would go as a guest, and nothing joins again when it
          // lands: Codex on #262)
          if await model.signIn() {
            _ = await model.account.cards.ensure()
            online.joinSignedIn()
          }
          signing = false
        }
      },
      watch: {
        model.welcomeCode = nil
        model.enter(online.link.observing(true), create: false)
      }, howTo: model.openHowTo)
      .task {
        let record = (try? await model.account.api.pitchRecord(code: online.link.code)) ?? nil
        quick = record?.quick == true
      }
  }
}

/// The welcome on a game mode's pitch, over that mode's place (ModeGameView's `welcome`).
/// SIGN IN leaves the mode and comes back to this pitch.
struct ModeWelcomeCard: View {
  let model: GameModel, welcome: ModeWelcome
  @State private var lesson: ModeLaunch?
  var body: some View {
    CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: 12) {
        ArrivingHead(
          model: model, scene: "", name: welcome.mode.name, line: welcome.line, mode: welcome.mode.id,
          back: {
            // BACK, not HOME: the tab the pitch was opened from
            let tab = model.homeTab
            welcome.home()
            model.homeTab = tab
          })
        WelcomeRows(
          model: model, pitch: nil, join: welcome.join, signIn: welcome.signIn, watch: welcome.watch,
          howTo: { lesson = model.lesson { lesson = nil } })
      }
    } buttons: {}
    .environment(\.colorScheme, .light)
    .handCard()
    .modeLesson($lesson, model: model, over: welcome.board)
  }
}

/// The welcome under the pitch's head: who comes on it, and the ways.
private struct WelcomeRows: View {
  let model: GameModel
  /// A pitch that can be followed, by name.
  let pitch: String?
  var signing = false
  let join: () -> Void, signIn: () -> Void, watch: () -> Void, howTo: () -> Void
  var body: some View {
    let mine = model.profileName
    Text(mine == nil ? WelcomeWords.title : WelcomeWords.titleSignedIn).cardTitle()
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityAddTraits(.isHeader)
      .accessibilityIdentifier("welcome-title")
    HStack(spacing: 12) {
      FacePicture(face: model.account.account?.card.map { .card(king: $0.king) } ?? .guest, size: 44)
      VStack(alignment: .leading, spacing: 2) {
        Text(mine ?? model.name).font(displayFont(18)).foregroundStyle(Color.woodInk)
        Text(mine == nil ? WelcomeWords.picked : WelcomeWords.yours).font(bodyFont(15))
          .foregroundStyle(Color.woodMuted)
      }
      .accessibilityElement(children: .combine)
    }
    .accessibilityIdentifier("welcome-you")
    Button(action: join) {
      Text(mine == nil ? WelcomeWords.join : WelcomeWords.joinSignedIn).frame(maxWidth: .infinity)
    }
    .buttonStyle(WoodButton(accent: true))
    .accessibilityIdentifier("welcome-join")
    if mine == nil, model.account.isOn {
      Button(action: signIn) {
        Text(WelcomeWords.signIn).frame(maxWidth: .infinity)
      }
      .buttonStyle(WoodButton())
      .disabled(signing)
      .accessibilityIdentifier("welcome-signin")
      Text(WelcomeWords.why(pitch)).font(bodyFont(15)).foregroundStyle(Color.woodMuted)
        .fixedSize(horizontal: false, vertical: true)
    }
    HStack(spacing: 16) {
      QuietButton(WelcomeWords.watch, action: watch)
      QuietButton(WelcomeWords.howto, action: howTo)
    }
  }
}
