#if os(tvOS)
import KubbPitch
import KubbRenderer
import SwiftUI

// The television's Home (the web's wide Home at 1920 by 1080, src/ui/look): the shown mode's
// scenery over the whole screen, one bar at the top, the greeting, the mode's picture in the
// middle with an arrow either side, its card at the bottom left and the ways more to play at
// the bottom right. The web's sizes about half as big again, for a couch, and all of it
// inside the TV's safe area. Left and Right on the picture change the mode, round the end;
// Select on it shows them all. Pitches is the bar's other page (DisplayHome.swift).

typealias HomeSpot = DisplayStart.Spot

/// The shown mode's scenery, the whole screen.
struct TVScenery: View {
  let mode: String
  @Environment(\.displayScale) private var scale
  @Environment(\.accessibilityReduceMotion) private var still
  var body: some View {
    GeometryReader { g in
      ZStack {
        if let image = HomeArt.scenery(mode, size: CGSize(width: g.size.width * scale, height: g.size.height * scale)) {
          Image(decorative: image, scale: scale).resizable().saturation(HomeArt.look.saturation)
            .id(mode).transition(.opacity)
        }
        Color(cgColor: HomeArt.look.overColor).opacity(HomeArt.look.dim)
      }
      .animation(still ? nil : .linear(duration: HomeArt.look.fade), value: mode)
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}

/// The logo, the tabs in one ink pill in the middle, and the chips or SIGN IN with the gear.
struct TVBar: View {
  let model: DisplayModel
  let chips: Int?
  let focus: FocusState<HomeSpot?>.Binding
  let open: (HomeTab) -> Void
  let signIn: () -> Void
  let settings: () -> Void

  private var tabs: [HomeTab] { HomeTabs.tabs(model.homeWho, badges: false, locker: false) }

  var body: some View {
    ZStack {
      HStack(spacing: 20) {
        logo
        Spacer(minLength: 0)
        if let chips {
          HStack(spacing: 10) {
            TVChip(size: 54)
            Text(HomeTabs.chipsWords(chips)).font(bigDisplay(36)).foregroundStyle(Color.displayInk)
          }
          .padding(.leading, 6).padding(.trailing, 20).frame(height: 68)
          .background(Plate(shape: Capsule(), fill: ModeLook.wood))
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(BarWords.chipsOnly(chips))
          .accessibilityIdentifier("tv-chips")
        }
        if model.homeWho == .out {
          Button(action: signIn) {
            Lit { focused in
              Text(BarWords.signIn.uppercased()).font(bigDisplay(32)).foregroundStyle(Color.displayInk)
                .padding(.horizontal, 22).frame(height: 68)
                .background(Plate(shape: RoundedRectangle(cornerRadius: 10), fill: focused ? .displayGo : .displayPaper))
            }
          }
          .buttonStyle(BareButton())
          .accessibilityLabel(BarWords.signIn)
          .focused(focus, equals: .other("tv-signin-head"))
          .accessibilityIdentifier("tv-signin-head")
        }
        Button(action: settings) {
          Lit { focused in
            Image(systemName: "gearshape").font(.system(size: 34, weight: .bold)).foregroundStyle(Color.displayInk)
              .frame(width: 68, height: 68)
              .background(Plate(shape: Circle(), fill: focused ? .displayGo : .displayPaper))
          }
        }
        .buttonStyle(BareButton())
        .accessibilityLabel(BarWords.settings)
        .focused(focus, equals: .other("display-settings"))
        .accessibilityIdentifier("display-settings")
      }
      pill
    }
    .frame(height: 88)
    .remoteSection()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("tv-bar")
  }

  @ViewBuilder private var logo: some View {
    if let image = ThrowingWoodLogo.image {
      Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit()
        .frame(width: 168, height: 84)
        .accessibilityElement().accessibilityLabel(BarWords.logo).accessibilityAddTraits(.isImage)
    }
  }

  private var pill: some View {
    HStack(spacing: 8) {
      ForEach(tabs, id: \.self) { tab in
        let on = tab == model.page, name = tab == .you ? model.account.account?.card?.name : nil
        Button { open(tab) } label: {
          Lit { focused in
            HStack(spacing: 12) {
              picture(tab)
              Text(name ?? BarWords.tab(tab)).font(bigDisplay(32)).lineLimit(1).frame(maxWidth: 260)
            }
            .foregroundStyle(on || focused ? Color.displayInk : Color.displayPaper)
            .padding(.leading, tab == .play ? 8 : 16).padding(.trailing, 24).frame(height: 70)
            .background(Capsule().fill(focused ? Color.displayGo : on ? ModeLook.wood : .clear))
            .overlay(Capsule().strokeBorder(Color.displayPaper, lineWidth: focused ? 6 : on ? 4 : 0))
          }
        }
        .buttonStyle(BareButton())
        .accessibilityLabel(name.map(BarWords.youLabel) ?? BarWords.tab(tab).capitalized)
        .accessibilityAddTraits(on ? .isSelected : [])
        .focused(focus, equals: .tab(tab))
        .accessibilityIdentifier("tv-tab-" + tab.rawValue)
      }
    }
    .fixedSize()
    .padding(.horizontal, 10).frame(height: 88)
    .background(Capsule().fill(Color.displayInk))
    .accessibilityElement(children: .contain)
    .accessibilityLabel(BarWords.main)
  }

  @ViewBuilder private func picture(_ tab: HomeTab) -> some View {
    switch tab {
    case .pitches: PitchArt(height: 50)
    case .you:
      FacePicture(face: model.account.account?.card.map { PitchFace.card(king: $0.king) } ?? .guest, size: 50)
        .overlay(Circle().stroke(Color.displayPaper, lineWidth: 3))
    default: FacePicture(face: .card(king: "day-king"), size: 58)
    }
  }
}

/// PLAY's page under the bar.
struct TVHome: View {
  let model: DisplayModel
  let modes: [HomeMode]
  let mode: HomeMode
  let chips: MyChips?
  let focus: FocusState<HomeSpot?>.Binding
  let act: (Act) -> Void
  enum Act { case play, change, all, friend, practice, watch, rules }

  var body: some View {
    ZStack {
      TVPop(text: hello, size: 60)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, 30)
        .accessibilityElement(children: .ignore).accessibilityLabel(hello).accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("tv-hello")
      VStack(spacing: 0) {
        Spacer(minLength: 0)
        if modes.count > 1 { TVCarousel(modes: modes, mode: mode, focus: focus, choose: model.homeMode.choose) { act(.all) } }
        Spacer(minLength: 0)
      }
      .padding(.top, 20).padding(.bottom, 270)
      HStack(alignment: .bottom) {
        card.frame(width: 620)
        Spacer(minLength: 20)
        if !model.notice.isEmpty || model.announcement != nil {
          DisplayPlate {
            VStack(alignment: .leading, spacing: 18) {
              // why nothing started: a pitch the api refused, no connection, an old version
              if !model.notice.isEmpty {
                Text(model.notice).font(bigText(28, .bold)).accessibilityIdentifier("tv-notice")
              }
              // versions.json's line, plain text, until this TV closes it
              if let text = model.announcement {
                Text(verbatim: text).font(bigText(26)).accessibilityIdentifier("tv-announcement")
                DisplayButton(title: DisplayWords.closeAnnouncement, small: true) {
                  model.closeAnnouncement()
                  focus.wrappedValue = mode.locked ? .picture : .play
                }
                  .focused(focus, equals: .other("close-announcement"))
                  .accessibilityIdentifier("close-announcement")
              }
            }
            .foregroundStyle(Color.displayInk).fixedSize(horizontal: false, vertical: true)
          }
          .frame(maxWidth: 520)
          Spacer(minLength: 20)
        }
        if !mode.locked && !mode.resumeOnly { tiles.frame(width: 500) }
      }
      // the whole row, so that Down from the picture has somewhere to go (the start screen
      // makes it the big button)
      .frame(maxWidth: .infinity)
      .remoteSection()
      .frame(maxHeight: .infinity, alignment: .bottom)
      .padding(.trailing, 6).padding(.bottom, 6)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("tv-home")
  }

  private var hello: String {
    mode.hello ?? PlayWords.hello(model.homeWho == .signedIn && model.modes.returning ? model.account.account?.card?.name : nil)
  }

  private var line: String {
    if mode.locked { return ModeLaunch.lockedLine }
    guard mode.isKubb else { return mode.versus(HomeModes.level(mode.id)) }
    let scene = model.lastScene
    return (SceneWords.info[scene] != nil ? SceneID.entry(scene).name : scene) + " · " + PickWords.youVs(SeatWords.botName(model.playLevel))
  }

  private var chipLine: String? {
    if mode.isKubb { return HomeTabs.chipLine(model.homeWho, paid: chips?.paid, of: chips?.of) }
    let today = chips?.modes.first { $0.id == mode.id }
    return HomeTabs.chipLine(model.homeWho, paid: today?.paid, of: today?.of)
  }

  private var card: some View {
    VStack(spacing: 18) {
      HStack(spacing: 18) {
        face.frame(width: 80, height: 80)
        VStack(alignment: .leading, spacing: 2) {
          Text(mode.place).font(bigDisplay(42)).foregroundStyle(Color.displayInk).lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityAddTraits(.isHeader)
          Text(line).font(bigText(25)).foregroundStyle(Color.displayMuted).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(mode.locked ? "tv-mode-locked-line" : "tv-mode-line")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !mode.locked && !mode.resumeOnly {
          DisplayLink(title: PlayWords.change, size: 30) { act(.change) }
            .focused(focus, equals: .change)
            .accessibilityLabel(mode.isKubb ? PlayWords.changeLabel : PlayWords.change)
            .accessibilityIdentifier("tv-change")
        }
      }
      if !mode.locked {
        Button { act(.play) } label: {
          Lit { focused in
            Text(mode.go).font(bigDisplay(54)).foregroundStyle(Color.displayOnGo).lineLimit(1).minimumScaleFactor(0.6)
              .frame(maxWidth: .infinity).frame(height: 100)
              .background(RoundedRectangle(cornerRadius: 10).fill(Color.displayGo))
              .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.displayInk, lineWidth: focused ? 9 : 4))
              .background(RoundedRectangle(cornerRadius: 10).fill(Color.displayInk).offset(x: 7, y: 7))
          }
        }
        .buttonStyle(BareButton())
        .accessibilityLabel([mode.go.capitalized, mode.isKubb ? mode.place : mode.name, line].joined(separator: ", "))
        .focused(focus, equals: .play)
        .accessibilityIdentifier(mode.isKubb ? "tv-play-computer" : "tv-mode-play")
        if let chipLine {
          HStack(spacing: 10) {
            if model.homeWho != .out { TVChip(size: 34) }
            Text(chipLine).font(bigText(24, .bold)).foregroundStyle(Color.displayInk)
          }
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("tv-chipline")
        }
      }
    }
    .padding(26)
    .background(Plate(shape: RoundedRectangle(cornerRadius: 16), fill: .displayPaper))
    .overlay(alignment: .topLeading) {
      if mode.beta && !mode.locked {
        Text(gameText("Beta")).font(bigText(24, .bold)).foregroundStyle(Color.displayInk)
          .padding(.horizontal, 12).padding(.vertical, 3)
          .background(RoundedRectangle(cornerRadius: 8).fill(Color.displayPaper))
          .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.displayInk, lineWidth: 3))
          .offset(x: 26, y: -22)
      }
    }
    .remoteSection()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("tv-card")
  }

  @Environment(\.displayScale) private var scale
  @ViewBuilder private var face: some View {
    if mode.locked {
      LockMark().scaleEffect(1.6)
    } else if mode.isKubb {
      TVBotFace(level: model.playLevel, size: 80)
    } else if let image = HomeArt.scenery(mode.id, size: CGSize(width: 120 * scale, height: 80 * scale)) {
      Image(decorative: image, scale: scale).resizable().scaledToFill().frame(width: 80, height: 80).clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.displayInk, lineWidth: 4))
    }
  }

  /// Kubb's three. A mode has its rules: its own shared pitch is made on a phone or the web,
  /// and this TV watches it (Enter a code).
  private var tiles: some View {
    VStack(spacing: 16) {
      if mode.isKubb {
        tile("friend", "person.2", PlayWords.friend, PlayWords.friendLine, .friend)
        tile("practice", "target", PlayWords.practice, PlayWords.practiceLine, .practice)
        tile("watch", "eye", PlayWords.watch, PlayWords.watchLine, .watch)
      } else {
        tile("how", "scroll", HomeModeWords.how, HomeModeWords.howLine, .rules)
      }
    }
    .remoteSection()
  }

  private func tile(_ id: String, _ icon: String, _ word: String, _ line: String, _ what: Act) -> some View {
    Button { act(what) } label: {
      Lit { focused in
        HStack(spacing: 20) {
          Image(systemName: icon).font(.system(size: 34, weight: .semibold)).frame(width: 52)
          VStack(alignment: .leading, spacing: 2) {
            Text(word).font(bigDisplay(32))
            Text(line).font(bigText(23)).foregroundStyle(Color.displayMuted)
          }
          .lineLimit(1).minimumScaleFactor(0.7)
          Spacer(minLength: 0)
        }
        .foregroundStyle(Color.displayInk)
        .padding(.horizontal, 18).frame(height: 88)
        .background(Plate(shape: RoundedRectangle(cornerRadius: 10), fill: .white, line: focused ? 8 : 4))
      }
    }
    .buttonStyle(BareButton())
    .accessibilityLabel(word + ", " + line)
    .focused(focus, equals: .tile(id))
    .accessibilityIdentifier("tv-" + id)
  }
}

/// The mode's picture, name and line, an arrow either side. The arrows are where a sideways
/// move ends: the start screen turns the mode there and gives the picture its focus back.
private struct TVCarousel: View {
  let modes: [HomeMode]
  let mode: HomeMode
  let focus: FocusState<HomeSpot?>.Binding
  let choose: (HomeMode) -> Void
  let all: () -> Void
  @State private var turn = 0
  @State private var from: CGFloat = 0
  @Environment(\.accessibilityReduceMotion) private var still

  var body: some View {
    HStack(spacing: 0) {
      edge(-1)
      Button(action: all) { Picture(mode: mode) }
        .buttonStyle(BareButton())
        .accessibilityLabel(HomeModeWords.all(mode.name))
        .accessibilityValue(mode.locked ? mode.line + ". " + ModeLaunch.lockedLine : mode.line)
        .focused(focus, equals: .picture)
        // a card with two lines of words stands up beside the picture: nothing is under it then
        .onMoveCommand { if $0 == .down, !mode.locked { focus.wrappedValue = .play } }
        .accessibilityIdentifier("tv-modes-now")
        .keyframeAnimator(initialValue: 0.0, trigger: turn) { view, x in
          view.offset(x: x)
        } keyframes: { _ in
          MoveKeyframe(still ? 0 : from * 1400)
          LinearKeyframe(0, duration: ModeLook.slideTime, timingCurve: ModeLook.slide)
        }
        .frame(width: 620)
      edge(1)
    }
    // the whole row, so that Up from a corner's card comes to it
    .frame(maxWidth: .infinity)
    .remoteSection()
    .onChange(of: mode.id) { was, now in
      from = HomeModes.beside(was, by: 1, in: modes)?.id == now ? 1 : HomeModes.beside(was, by: -1, in: modes)?.id == now ? -1 : 0
      turn += 1
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(HomeModeWords.region(mode.name))
    .accessibilityIdentifier("tv-modes")
  }

  @ViewBuilder private func edge(_ by: Int) -> some View {
    if let to = HomeModes.beside(mode.id, by: by, in: modes) {
      ArrowMark(back: by < 0, height: 130)
        .frame(width: 110, height: 420).contentShape(Rectangle())
        .focusable()
        .focused(focus, equals: .edge(by))
        // a second press before the picture has the focus back turns the mode again
        .onMoveCommand { if $0 == (by < 0 ? .left : .right) { choose(to) } }
        .accessibilityElement()
        .accessibilityLabel(by < 0 ? HomeModeWords.previous(to.name) : HomeModeWords.next(to.name))
        .accessibilityIdentifier(by < 0 ? "tv-modes-prev" : "tv-modes-next")
    }
  }

  private struct Picture: View {
    let mode: HomeMode
    @Environment(\.isFocused) private var focused
    var body: some View {
      VStack(spacing: 0) {
        ModeArt(mode: mode, width: 430)
        if mode.locked { LockPlate().scaleEffect(1.6) }
        TVPop(text: mode.name, size: 84)
        OutlinedLine(text: mode.line, font: bigText(30, .bold), line: 4)
      }
      .padding(.horizontal, 30).padding(.vertical, 8)
      .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.displayPaper, lineWidth: focused ? 7 : 0))
      .scaleEffect(focused ? 1.03 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
    }
  }
}

/// A button's label that knows it has the focus, and lifts.
private struct Lit<Content: View>: View {
  @ViewBuilder let content: (Bool) -> Content
  @Environment(\.isFocused) private var focused
  var body: some View {
    content(focused)
      .scaleEffect(focused ? 1.05 : 1)
      .animation(.easeOut(duration: 0.15), value: focused)
  }
}

/// A filled shape with the ink line and the hard shadow.
private struct Plate<S: InsettableShape>: View {
  let shape: S
  let fill: Color
  var line: CGFloat = 4
  var body: some View {
    shape.fill(fill).overlay(shape.strokeBorder(Color.displayInk, lineWidth: line))
      .background(shape.fill(Color.displayInk).offset(x: 6, y: 6))
  }
}

private struct TVChip: View {
  let size: CGFloat
  @Environment(\.displayScale) private var scale
  var body: some View {
    Group {
      if let image = Art.chip(points: size, scale: scale) { Image(decorative: image, scale: scale).resizable().interpolation(.high).scaledToFit() }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

extension DisplayModel {
  /// Who the bar shows (the phone's `GameModel.homeWho`).
  var homeWho: HomeWho {
    guard accountsOn else { return .unknown }
    guard account.signedIn else { return .out }
    return account.account?.card == nil ? .noCard : .signedIn
  }
}
#endif
