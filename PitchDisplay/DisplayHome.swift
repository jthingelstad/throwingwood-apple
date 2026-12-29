import KubbPitch
import KubbRenderer
import SwiftUI

// The pitch display's start screen (docs/TVOS.md "The screens"), shared by the Apple TV and
// the iPad's and the Mac's pitch display, never forked per app.

/// Asks for the focus until it has stayed for `seconds` on end, 15 s at most. `held` asks
/// again where it has not got it (false), and is nil once the page is no longer there.
@MainActor enum FocusHold {
  static func until(_ seconds: Double, held: () -> Bool?) async {
    var kept = 0
    for _ in 0..<150 {
      try? await Task.sleep(for: .milliseconds(100))
      guard !Task.isCancelled, let now = held() else { return }
      kept = now ? kept + 1 : 0
      if kept >= Int(seconds * 10) { return }
    }
  }
}

/// The start screen over the attract match: the pitch this display belongs to, its QR code
/// big enough to scan from the couch, and a few small buttons. A display that belongs
/// nowhere yet asks which pitch to watch, or makes one of its own. Scan it and the phones run everything:
/// who plays, bots, START, another game. A TV can also be played on its own, with the remote.
struct DisplayStart: View {
  @Bindable var model: DisplayModel
  @FocusState private var focus: Spot?
  @State private var settingsOpen = false
  @State private var finding = false
  @State private var landed: Task<Void, Never>?
  private enum Spot: Hashable { case watch, make, pin, back, play, change, settings, home, closeAnnouncement }
  private var covered: Bool { model.picking != nil || settingsOpen || finding }
  private var asksPin: Bool { model.kioskPitch?.pinGate != nil }
  private var landing: Spot {
    !model.place.chosen ? .watch : asksPin ? .pin : model.peopleThere ? .back : DisplayDevice.isTV ? .play : .change
  }

  var body: some View {
    ZStack {
      page
        .opacity(covered ? 0 : 1)
        .disabled(covered)
        .accessibilityHidden(covered)
      if let what = model.picking, let scenery = model.attract?.board.scene.scenery {
        DisplayScenePicker(model: model, what: what, scenery: scenery)
      }
      if finding { DisplayFindPitch(model: model) { finding = false } }
      if settingsOpen { DisplaySettingsCard(model: model, change: { (settingsOpen, finding) = (false, true) }) { settingsOpen = false } }
    }
    .onChange(of: model.place.chosen) { land() }
    .onChange(of: asksPin) { land() }
    .onChange(of: covered) { _, now in if !now { land() } }
    .onAppear { land() }
    .onChange(of: model.menuShown) { _, shown in
      if shown { land() } else { (settingsOpen, finding) = (false, false) }
    }
    // the arrows reach no recognizer: a move of the focus is someone at the remote
    .onChange(of: focus) { old, new in if old != nil, new != nil { model.someoneHere() } }
  }

  /// The page's own button, asked for until it has held the focus for a second: a page still
  /// disabled takes no focus, and on a slow start the system's first choice, the
  /// announcement's CLOSE, comes seconds after ours.
  private func land() {
    landed?.cancel()
    focus = landing
    guard DisplayDevice.isTV else { return }
    landed = Task { @MainActor in
      await FocusHold.until(1) {
        guard !covered, model.menuShown else { return nil }
        switch focus {
        case landing: return true
        case nil, .closeAnnouncement: focus = landing
        default: return nil // somebody has moved it
        }
        return false
      }
    }
  }

  private var page: some View {
    HStack(alignment: .bottom, spacing: 40) {
      if !model.place.chosen {
        DisplayFirstChoice(model: model, focus: $focus, watchSpot: .watch, makeSpot: .make) { finding = true }
      } else if let gate = model.kioskPitch?.pinGate {
        DisplayPinPad(model: model, gate: gate, page: $focus, first: .pin)
      } else {
        DisplayJoinCard(
          code: model.kioskCode, title: model.homeTitle, why: model.noCode,
          again: model.canTryAgain ? { model.tryAgain() } : nil)
      }
      Spacer(minLength: 0)
      VStack(alignment: .trailing, spacing: 26) {
        notices
        Spacer(minLength: 0)
        if model.peopleThere {
          DisplayButton(title: ScreenPitchWords.backTo, go: true) { model.backToPitch() }
            .focused($focus, equals: .back)
            .accessibilityIdentifier("tv-back-to-pitch")
        }
        HStack(spacing: 26) {
          #if os(tvOS)
            DisplayButton(title: KioskWords.playHere, small: true) { (model.notice, model.playing) = ("", true) }
              .focused($focus, equals: .play)
              .accessibilityIdentifier("tv-play-here")
          #else
            // the way back to the game (a TV's display is the whole app)
            DisplayButton(title: DisplayWords.home, small: true) { model.home() }
              .focused($focus, equals: .home)
              .accessibilityIdentifier("display-home")
          #endif
          if model.place.chosen {
            DisplayButton(title: ScreenPitchWords.change, small: true) { finding = true }
              .focused($focus, equals: .change)
              .accessibilityIdentifier("display-pitch")
          }
          DisplayGear { settingsOpen = true }
            .focused($focus, equals: .settings)
        }
        .remoteSection()
      }
      // as tall as the page: Right from any button of the card finds the row at the bottom
      .remoteSection()
    }
    .padding(.horizontal, DisplayDevice.isTV ? 0 : 60).padding(.vertical, DisplayDevice.isTV ? 0 : 50)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("display-start")
  }

  @ViewBuilder private var notices: some View {
    if !model.notice.isEmpty || model.announcement != nil {
      DisplayPlate {
        VStack(alignment: .leading, spacing: 18) {
          if !model.notice.isEmpty {
            Text(model.notice).font(bigText(28, .bold)).accessibilityIdentifier("tv-notice")
          }
          // versions.json's line, plain text, until this display closes it
          if let text = model.announcement {
            Text(verbatim: text).font(bigText(26)).accessibilityIdentifier("tv-announcement")
            DisplayButton(title: DisplayWords.closeAnnouncement, small: true) {
              model.closeAnnouncement()
              land()
            }
            .focused($focus, equals: .closeAnnouncement)
            .accessibilityIdentifier("close-announcement")
          }
        }
        .foregroundStyle(Color.displayInk).fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: 640)
      .remoteSection()
    }
  }
}

/// The code to scan, big: what to do, the QR code, and the address and the code for a phone
/// that cannot. Until there is one, that it is on its way or why there is none.
struct DisplayJoinCard: View {
  let code: String?
  /// What the pitch goes by, where it has a name.
  var title: String?
  var why: String?
  /// TRY AGAIN under `why`, where trying again can help.
  var again: (() -> Void)?
  /// The screensaver's: smaller, on paper rather than white, so a TV left on is spared.
  var quiet = false
  private var side: CGFloat { quiet ? 340 : 500 }
  var body: some View {
    DisplayPlate {
      VStack(alignment: .leading, spacing: 16) {
        Text(DisplayWords.scan).font(bigDisplay(quiet ? 56 : 88)).foregroundStyle(Color.displayInk)
          .lineLimit(1).minimumScaleFactor(0.6)
          .accessibilityAddTraits(.isHeader)
        if let title {
          Text(title).font(bigText(quiet ? 28 : 38, .bold)).foregroundStyle(Color.displayInk)
            .lineLimit(1).minimumScaleFactor(0.6).accessibilityIdentifier("home-pitch")
        }
        if !quiet {
          Text(TVLobbyBoardWords.noAccount).font(bigText(28)).foregroundStyle(Color.displayInk)
            .lineLimit(2).minimumScaleFactor(0.8)
        }
        if let code {
          QRCode(text: (PitchLink(code)?.url ?? PitchEndpoints.link(code)).absoluteString, ground: quiet ? .displayPaper : .white)
            .frame(width: side, height: side)
            .accessibilityElement()
            .accessibilityLabel(gameText("Join code for pitch \(code)"))
            .accessibilityIdentifier("attract-qr")
          Text(PitchEndpoints.shownLink(code)).font(bigText(quiet ? 21 : 28, .bold)).foregroundStyle(Color.displayInk)
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityIdentifier("attract-code").accessibilityLabel(code)
        } else {
          VStack(spacing: 34) {
            Text(why ?? gameText("Making a place to play…")).font(bigText(32, .bold)).foregroundStyle(Color.displayInk)
              .multilineTextAlignment(.center)
              .accessibilityIdentifier("no-code")
            if let again {
              DisplayButton(title: gameText("TRY AGAIN"), small: true, action: again)
                .accessibilityIdentifier("no-code-again")
            }
          }
          .padding(30)
          .frame(width: side, height: side)
          .remoteSection()
        }
      }
      .frame(width: side)
    }
    .opacity(quiet ? 0.94 : 1)
  }
}

/// The gear: SETTINGS.
struct DisplayGear: View {
  let action: () -> Void
  var body: some View {
    Button(action: action) { Face() }
      .buttonStyle(BareButton())
      .accessibilityLabel(TVHomeWords.settings.capitalized)
      .accessibilityIdentifier("display-settings")
  }
  private struct Face: View {
    @Environment(\.isFocused) private var focused
    var body: some View {
      Image(systemName: "gearshape").font(.system(size: 34, weight: .bold)).foregroundStyle(Color.displayInk)
        .frame(width: 64, height: 64)
        .background(Circle().fill(focused ? Color.displayGo : Color.displayPaper))
        .overlay(Circle().stroke(Color.displayInk, lineWidth: focused ? 7 : 4))
        .background(Circle().fill(Color.displayInk).offset(x: 5, y: 5))
        .focusRim(Circle(), focused, 7.5)
        .scaleEffect(focused ? 1.06 : 1)
        .animation(.easeOut(duration: 0.15), value: focused)
    }
  }
}

/// The scene picker for the display's own pitch, a match against a bot or practice.
struct DisplayScenePicker: View {
  @Bindable var model: DisplayModel
  let what: DisplayModel.PickFor
  let scenery: PitchScene
  var body: some View {
    #if os(tvOS)
      ScenePicker(
        scenery: scenery, row: .catalogueScenes, value: model.lastScene, go: go,
        level: what == .bot ? $model.playLevel : nil
      ) { model.picked($0) }
    #else
      ScenePicker(scenery: scenery, row: .catalogueScenes, value: model.lastScene, go: go) { model.picked($0) }
    #endif
  }
  private func go(_ name: String) -> String {
    switch what {
    case .bot: SceneWords.play(name)
    case .practice: TVHomeWords.practiceOn(name)
    }
  }
}

/// A scene's postcard picture alone (`PitchScene.postcard`), drawn again only when its
/// scene changes: the lobby's ground.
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
/// remote's lag with CHECK THE REMOTE.
/// Menu or DONE closes it.
struct DisplaySettingsCard: View {
  @Bindable var model: DisplayModel
  /// CHANGE PITCH: the search takes the card's place.
  let change: () -> Void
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
          pitchRow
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

  /// The pitch this screen belongs to, and the way to another.
  @ViewBuilder private var pitchRow: some View {
    if model.place.chosen {
      HStack(spacing: 16) {
        Text(gameText("Pitch")).font(bigText(24, .bold)).foregroundStyle(Color.displayInk)
          .frame(width: 200, alignment: .leading)
        Text(model.place.pitch?.title ?? "").font(bigText(24)).foregroundStyle(Color.displayInk)
          .lineLimit(1).minimumScaleFactor(0.6)
          .accessibilityIdentifier("setting-pitch")
        DisplayLink(title: ScreenPitchWords.change, size: 26, action: change)
          .accessibilityIdentifier("setting-pitch-change")
      }
      .remoteSection()
    }
  }

  private var languageRow: some View {
    let language = model.language
    let words = language.words
    let session = language.session
    return VStack(alignment: .leading, spacing: 8) {
      // two rows: all eight side by side broke their names in the middle
      HStack(alignment: .top, spacing: 16) {
        Text(words.languageTitle).font(bigText(24, .bold)).foregroundStyle(Color.displayInk)
          .frame(width: 200, alignment: .leading).padding(.top, 12)
        VStack(alignment: .leading, spacing: 14) {
          ForEach([0, 4], id: \.self) { first in
            HStack(spacing: 16) {
              ForEach(GameLanguage.choices[first..<min(first + 4, GameLanguage.choices.count)], id: \.self) { choice in
                let selected = language.selection == choice
                Button {
                  model.remote()
                  if session == language.session { language.select(choice) }
                } label: {
                  SceneChip(name: words.languageName(choice), picked: selected).fixedSize()
                }
                .buttonStyle(BareButton())
                .accessibilityLabel(words.languageName(choice))
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .accessibilityIdentifier("setting-language-" + (choice?.rawValue ?? "auto"))
              }
            }
          }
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
  /// About, from the foot of SETTINGS: DONE or Menu goes back to it. The credits are longer
  /// than the screen, so each part of them takes the focus and the remote steps through them.
  private struct DisplayAboutCard: View {
    let close: () -> Void
    private enum Spot: Hashable { case part(Int), done }
    @FocusState private var spot: Spot?
    var body: some View {
      ZStack {
        Color.displayInk.opacity(0.5).ignoresSafeArea()
        DisplayPlate {
          VStack(alignment: .leading, spacing: 18) {
            Text(AboutWords.title).font(bigDisplay(64)).accessibilityIdentifier("about-title")
            Text(AboutWords.name).font(bigText(32, .bold)).accessibilityIdentifier("about-name")
            if let label = AboutWords.version(app: DisplayModel.version) {
              Text(([label.text] + label.detail).joined(separator: " · ")).font(bigText(24)).lineLimit(1)
                .accessibilityIdentifier("about-version")
            }
            ScrollView {
              VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(AboutWords.sections.enumerated()), id: \.offset) { n, blocks in part(n, blocks) }
              }
            }
            .frame(height: 580)
            .remoteSection()
            HStack(spacing: 32) {
              DisplayButton(title: SceneWords.done, go: true, action: close)
                .focused($spot, equals: .done)
                .accessibilityIdentifier("about-done")
              // where the links open: a TV has no browser
              Text(verbatim: "throwingwood.com/about").font(bigText(26, .bold))
            }
          }
          .foregroundStyle(Color.displayInk)
          .frame(width: 1200, alignment: .leading)
        }
      }
      .onAppear { spot = .part(0) }
      .onRemoteExit(close)
    }

    private func part(_ n: Int, _ blocks: [AboutBlock]) -> some View {
      VStack(alignment: .leading, spacing: 8) {
        ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
          HStack(alignment: .firstTextBaseline, spacing: 14) {
            if block.kind == .item { Text(verbatim: "•").accessibilityHidden(true) }
            Text(block.plain).fixedSize(horizontal: false, vertical: true)
          }
          .font(block.kind == .heading ? bigText(30, .bold) : bigText(26))
        }
      }
      .padding(.vertical, 12).padding(.horizontal, 20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .overlay(alignment: .leading) {
        RoundedRectangle(cornerRadius: 3).fill(spot == .part(n) ? Color.displayInk : .clear).frame(width: 6)
      }
      .contentShape(Rectangle())
      .focusable()
      .focused($spot, equals: .part(n))
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("about-part-\(n)")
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
