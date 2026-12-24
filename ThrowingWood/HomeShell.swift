import KubbPitch
import KubbRenderer
import SwiftUI

// The game's tabs (3.1; the web's src/ui/look/shell.jsx, bars.jsx and page.jsx, the
// canvas's GHome, GPitches and WHome boards; docs/CLIENT.md "The tabs"; Jamie,
// 2026-12-14: "I think the app and design is right finally"). The home is a top bar (the
// logo, your chips, Sign in, the gear to Settings), the tab's page, and on a phone the
// game bar at the foot: Pitches, Locker, PLAY, Badges and You signed in, Pitches and PLAY
// otherwise (HomeTabs). A window as wide as the web's WIDE_QUERY has one bar at the top
// carrying the tabs in an ink pill. PLAY is first: the Park the opening shows, now at
// rest, behind a hello, the Backyard card and the ways more to play. The other tabs are
// pages on the sky with the paper under them (TabPage): Pitches is Pick a pitch; the
// Locker your chips and emotes, with the Shop (Locker.swift); Badges and You show the
// screens the app already has (the badges board, your profile) until their own pages come. Pages they open are pushed over the
// whole shell, as before.

/// The home's colours outside the scene's skin: the sky the pages sit on, the grass under
/// the Park, the wood of a chosen tab (the web's game.css). The home is always the day.
enum HomeLook {
  static let sky = Color(red: 0x9E / 255, green: 0xCD / 255, blue: 0xEC / 255)
  static let grass = Color(red: 0x5F / 255, green: 0xA4 / 255, blue: 0x3C / 255)
  static let wood = Color(red: 0xEC / 255, green: 0xD0 / 255, blue: 0x9A / 255)
  static let white = Color.white
  /// A page's paper: its top corners' radius over the sky.
  static let paperRadius: CGFloat = 18
}

extension GameModel {
  /// Who the bars show (the web's `whoFrom`).
  var homeWho: HomeWho {
    guard account.isOn, account.checked || account.signedIn else { return .unknown }
    guard let a = account.account else { return .out }
    return a.card == nil ? .noCard : .signedIn
  }

  /// The chips as the profile shows them (the web's `chipsShown`), nil while not.
  var shownChips: MyChips? {
    guard chipsAsked, homeWho.signedIn, let c = homeChips, c.shown(switchOn: socialOn(.chips)) else { return nil }
    return c
  }

  /// The tabs there are (the web's `tabsNow`): Badges with its switch; the Locker with
  /// badges, the chips shown and emotes (or the account's preview).
  var homeTabs: [HomeTab] {
    let locker = shownChips.map { socialOn(.emotes) || $0.preview } ?? false
    return HomeTabs.tabs(homeWho, badges: badgesShown, locker: locker)
  }

  /// The tab on the screen: the one asked for while it is there, else PLAY.
  var shownTab: HomeTab { HomeTabs.shown(homeTab, in: homeTabs) }

  /// A tab, as if tapped: the pages over the shell go.
  func showTab(_ tab: HomeTab) {
    if screen != .home { screen = .home }
    homePath = []
    settingsOver = false
    homeTab = tab
  }

  /// A balance the api gave elsewhere (a buy in the Locker): the top bar's pill follows it
  /// at once (Codex on #290).
  func noteChipsBalance(_ balance: Int) {
    guard let c = homeChips, c.balance != balance else { return }
    homeChips = c.with(balance: balance)
  }

  /// The api's chips for the bars and PLAY: nil signed out or while badges are off; a
  /// failure keeps what was shown.
  func loadHomeChips() async {
    guard chipsAsked, let id = account.account?.id else {
      homeChips = nil
      return
    }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = ChipsReview.mine() {
        homeChips = review
        noteEmotesPreview(review)
        return
      }
    #endif
    do {
      // the kept chips at once, asked again behind them (KeptAnswers)
      let got = try await ChipsCalls(
        send: account.api.keptSend { [weak self] in Task { await self?.loadHomeChips() } }
      ).mine(every: true)
      guard account.account?.id == id else { return }
      homeChips = got
      if let got { noteEmotesPreview(got) }
    } catch {}
    prefetchTabs(id)
  }

  /// Home is back from a game mode: the chips asked for afresh, and again for the game that
  /// ended just now, which the api checks some seconds after (nothing tells the app).
  func modeClosed(waits: [Double] = [0, 8, 25]) async {
    for wait in waits {
      try? await Task.sleep(for: .seconds(wait))
      guard !Task.isCancelled, modeLaunch == nil, account.signedIn else { return }
      account.api.forgetKept()
      await loadHomeChips()
    }
  }

  /// The You and Badges tabs' answers, asked once the home has its chips, one after the
  /// other, so those tabs open full (the web's prefetchTabs; a kept fresh answer is not
  /// asked again).
  func prefetchTabs(_ id: String) {
    guard TabPrefetch.done != id else { return }
    TabPrefetch.done = id
    Task { [weak self] in
      guard let self, account.account?.id == id else { return }
      if badgesShown { _ = try? await BadgeCalls(send: account.api.keptSend()).mine() }
      if socialOn(.pitches), account.account?.id == id { _ = try? await account.api.accountPitches() }
    }
  }
}

/// Whose tabs were asked for ahead.
@MainActor enum TabPrefetch { static var done: String? }

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  /// The tab the simulator opens on: HOME_TAB, else Pitches for the reviews of Pick a
  /// pitch and the pages it pushes, else PLAY.
  @MainActor enum HomeTabReview {
    static var done = false
    static var start: HomeTab? {
      let env = ProcessInfo.processInfo.environment
      if let t = env["HOME_TAB"].flatMap(HomeTab.init(rawValue:)) { return t }
      let pick = ["PICK_REVIEW", "PITCH_CARD_REVIEW", "PLAYER_PAGE_REVIEW", "GAMES_REVIEW"]
      if pick.contains(where: { env[$0] != nil }) || env["MATCH_REVIEW"] == "home" { return .pitches }
      return nil
    }
  }
#endif

/// The tabs, with the pages they push over them.
struct HomeShell: View {
  @Bindable var model: GameModel
  @Environment(\.showingOpening) private var showingOpening
  @Environment(\.scenePhase) private var phase
  /// The app left the front while the home was up.
  @State private var wasAway = false
  /// A game mode was open over the home (its lesson aside).
  @State private var playedMode = false
  /// The Locker's state, here so its card dims the bars too.
  @State private var locker = LockerModel()

  var body: some View {
    GeometryReader { g in
      let i = g.safeAreaInsets
      #if targetEnvironment(macCatalyst)
      let wide = g.size.width >= 960
      #else
      let wide = HomeTabs.wide(width: g.size.width + i.leading + i.trailing, height: g.size.height + i.top + i.bottom)
      #endif
      let tab = model.shownTab
      VStack(spacing: 0) {
        if wide {
          WideBar(model: model, tab: tab)
        } else {
          TopBar(model: model)
        }
        Group {
          // Settings over the tab's page, the bars still showing (the web's shell)
          if model.settingsOver {
            SettingsOver(model: model, wide: wide)
          } else {
            page(tab, wide: wide, height: g.size.height)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        if !wide { GameBar(model: model, tab: tab, paperBehind: tab != .play || model.settingsOver) }
      }
      .background { backdrop(tab, wide: wide, sky: model.settingsOver) }
      .accessibilityHidden(
        showingOpening || (tab == .locker && locker.open != nil && !model.settingsOver)
          || model.giftsShowable(opening: showingOpening, lockerCard: tab == .locker && locker.open != nil))
      .overlay {
        if tab == .locker && !model.settingsOver { LockerCardLayer(model: model, locker: locker, wide: wide) }
      }
      // the gift card over everything on the home, once nothing else is (GiftCard.swift)
      .overlay {
        if model.giftsShowable(opening: showingOpening, lockerCard: tab == .locker && locker.open != nil) { GiftCardLayer(model: model, locker: locker, wide: wide) }
      }
      .animation(.easeOut(duration: 0.2), value: model.giftsShowable(opening: showingOpening, lockerCard: tab == .locker && locker.open != nil))
    }
    // another tab: the Locker opens as the Locker next time, no card
    .onChange(of: model.shownTab) { _, now in if now != .locker { locker.leave() } }
    .accessibilityElement(children: .contain)
    .task(id: ChipsKey(model)) {
      await model.loadHomeChips()
      // the gifts once the chips have answered, so the Locker's tab is known (the web's
      // bootHome)
      await model.loadGifts()
    }
    .task(id: model.modeLaunch == nil) {
      if model.modeLaunch == nil, playedMode { await model.modeClosed() }
      playedMode = model.modeLaunch?.lesson == false
    }
    // a home left open for days still hears of a gift (the web's visibilitychange)
    .onChange(of: phase) { _, now in
      guard now == .active else { return wasAway = true }
      guard wasAway else { return }
      wasAway = false
      Task { await model.loadGifts() }
    }
    .onAppear {
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        if !HomeTabReview.done {
          HomeTabReview.done = true
          if let t = HomeTabReview.start { model.homeTab = t }
        }
      #endif
    }
    .accessibilityIdentifier("home")
  }

  /// What the chips' load depends on: the account and whether badges are on.
  private struct ChipsKey: Equatable {
    let account: String?
    let on: Bool
    @MainActor init(_ model: GameModel) {
      account = model.account.account?.id
      on = model.chipsAsked
    }
  }

  /// PLAY stands on the Park at rest (lifted on a phone, so the King stands between the
  /// hello and the card); every other tab on the sky.
  @ViewBuilder private func backdrop(_ tab: HomeTab, wide: Bool, sky: Bool = false) -> some View {
    if tab == .play && !sky {
      GeometryReader { g in
        ParkStill()
          .frame(width: g.size.width, height: g.size.height)
          .offset(y: wide ? 0 : -0.24 * g.size.height)
      }
      .background(HomeLook.grass)
      .ignoresSafeArea()
    } else {
      HomeLook.sky.ignoresSafeArea()
    }
  }

  @ViewBuilder private func page(_ tab: HomeTab, wide: Bool, height: CGFloat) -> some View {
    switch tab {
    case .play:
      PlayTab(model: model, wide: wide)
    case .pitches:
      TabPage(title: PickWords.title, wide: wide, titleID: "pick-title") {
        Button {
          model.startPitch()
        } label: {
          Text(PickWords.newPitch.uppercased()).font(displayFont(18, relativeTo: .callout))
        }
        .buttonStyle(WoodButton(side: 10))
        .fixedSize()
        .accessibilityIdentifier("pick-new")
      } content: {
        PickAPitch(model: model, wide: wide)
      }
    case .locker:
      LockerTab(model: model, locker: locker, wide: wide)
    case .badges:
      BadgesTab(model: model, wide: wide)
    case .you:
      YouTab(model: model, wide: wide)
    }
  }
}

// MARK: - The parts

/// The outlined "pop" title (the web's `.lk-pop`): paper letters in a 3 pt ink outline
/// with a hard ink shadow.
struct PopTitle: View {
  let text: String
  var size: CGFloat = 44
  var body: some View {
    let face = Text(text).font(displayFont(size, relativeTo: .largeTitle))
    ZStack {
      ForEach(Array(Self.outline.enumerated()), id: \.offset) { _, o in
        face.foregroundStyle(Color.woodInk).offset(x: o.width, y: o.height)
      }
      face.foregroundStyle(Color.woodPaper)
    }
    .lineLimit(1).minimumScaleFactor(0.5)
    .padding(.trailing, 4).padding(.bottom, 5)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(text)
    .accessibilityAddTraits(.isHeader)
  }
  private static let outline: [CGSize] = [
    .init(width: 4, height: 5), .init(width: 3, height: 0), .init(width: -3, height: 0), .init(width: 0, height: 3),
    .init(width: 0, height: -3), .init(width: 2, height: 2), .init(width: -2, height: -2), .init(width: 2, height: -2),
    .init(width: -2, height: 2),
  ]
}

/// A tab's page (the web's `TabPage`): on a phone the title on the sky with the paper
/// under it, its top corners round over the sky, and only the paper's content scrolls;
/// wide, one paper panel under the bar with the title inside it.
struct TabPage<Action: View, Content: View>: View {
  let title: String
  let wide: Bool
  var titleID: String? = nil
  /// A round back button before the title (the Locker's Shop).
  var back: TabBack? = nil
  /// A head of its own in place of the title (You's face, name and tag).
  var head: AnyView? = nil
  @ViewBuilder let action: () -> Action
  @ViewBuilder let content: () -> Content
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    let shape = UnevenRoundedRectangle(topLeadingRadius: HomeLook.paperRadius, topTrailingRadius: HomeLook.paperRadius)
    if wide {
      VStack(alignment: .leading, spacing: 0) {
        top.padding(.horizontal, 26).padding(.top, 22).padding(.bottom, 12)
          // a head of its own (You) stands over the page's centred column
          .frame(maxWidth: head == nil ? .infinity : 1100 + 20)
          .frame(maxWidth: .infinity)
        content().frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .background(Color.woodPaper)
      .clipShape(shape)
      .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line).padding(.bottom, -TW.line))
      .padding(.horizontal, 20).padding(.top, 12)
      .ignoresSafeArea(edges: .bottom)
    } else {
      VStack(spacing: 0) {
        top.padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 14)
        content()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .padding(.top, 4)
          .background(Color.woodPaper)
          .clipShape(shape)
          .overlay(
            shape.strokeBorder(Color.woodInk, lineWidth: TW.line)
              .padding(EdgeInsets(top: 0, leading: -TW.line, bottom: -TW.line, trailing: -TW.line)))
      }
    }
  }

  /// The head, its action beside it; at the largest text sizes under it, so a title with
  /// a button is not cut short ("Pitch…").
  @ViewBuilder private var top: some View {
    if type.isAccessibilitySize && !wide {
      VStack(alignment: .leading, spacing: 8) {
        titleRow
        action()
      }
    } else {
      HStack(alignment: head == nil ? .center : .top, spacing: 12) {
        titleRow
        action()
      }
    }
  }

  private var titleRow: some View {
    HStack(alignment: head == nil ? .center : .top, spacing: 12) {
      if let back {
        Button(action: back.action) {
          Image(systemName: "chevron.left").font(.system(size: 20, weight: .heavy)).foregroundStyle(Color.woodInk)
            .frame(width: 44, height: 44)
            .modifier(InkPlate(shape: Circle()))
            .frame(width: TW.touch, height: TW.touch).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(back.label)
        .accessibilityIdentifier(back.id)
      }
      if let head {
        head.frame(maxWidth: .infinity, alignment: .leading)
      } else {
        PopTitle(text: title, size: 44)
          .accessibilityIdentifier(titleID ?? "page-title")
      }
      Spacer(minLength: 0)
    }
  }
}

/// A tab page's back button: what it says and does.
struct TabBack {
  let label: String
  let id: String
  let action: () -> Void
}

/// A plate's look (the web's `.lk-big`, `.lk-round`, `.lk-signin`): a 3 pt ink line and a
/// hard ink shadow.
struct InkPlate<S: InsettableShape>: ViewModifier {
  let shape: S
  var fill: Color = .woodPaper
  var shadow: CGFloat = 3
  func body(content: Content) -> some View {
    content
      .background(fill, in: shape)
      .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(shape.fill(Color.woodInk).offset(x: shadow, y: shadow))
  }
}

/// The logo (the web's /art/opening.png).
private struct Logo: View {
  let wide: Bool
  var body: some View {
    Group {
      if let image = ThrowingWoodLogo.image {
        Image(decorative: image, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
      } else {
        Text(BarWords.logo).font(displayFont(20, relativeTo: .headline)).foregroundStyle(Color.woodInk)
      }
    }
    .frame(width: wide ? 112 : 100, height: wide ? 56 : 50)
    .accessibilityElement()
    .accessibilityLabel(BarWords.logo)
    .accessibilityAddTraits(.isImage)
    .accessibilityIdentifier("look-logo")
  }
}

/// The wood chip's picture alone (`Art.chip`), at a file this screen never enlarges.
struct ChipPicture: View {
  var kind: Art.Chip = .counter
  let size: CGFloat
  @Environment(\.displayScale) private var scale
  var body: some View {
    Group {
      if let image = Art.chip(kind, points: size, scale: scale) {
        Image(decorative: image, scale: scale).resizable().interpolation(.high).scaledToFit()
      }
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

/// The chip on its wooden coin.
struct ChipArt: View {
  var size: CGFloat = 34
  var body: some View {
    ZStack {
      Circle().fill(HomeLook.wood).overlay(Circle().strokeBorder(Color.woodInk, lineWidth: 2))
      ChipPicture(size: size)
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
    // the emotes' catalog, asked as the home shows: the gift card and the Locker wait for it
    .task { await EmoteStore.shared.load() }
  }
}

/// Your chips: the balance on wood, opening the Locker.
private struct ChipsPill: View {
  let chips: Int
  let wide: Bool
  /// Opens the Locker; nil when there is none (emotes off), and the pill is the balance alone.
  let open: (() -> Void)?
  var body: some View {
    if let open {
      Button(action: open) { plate }
        .buttonStyle(.gamePlain)
        .fixedSize()
        .accessibilityLabel(BarWords.chips(chips))
        .accessibilityIdentifier("look-chips")
    } else {
      plate
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BarWords.chipsOnly(chips))
        .accessibilityIdentifier("look-chips")
    }
  }

  private var plate: some View {
    HStack(spacing: 6) {
      ChipArt(size: wide ? 38 : 34)
      CountingText(chips, format: HomeTabs.chipsWords).font(displayFont(wide ? 24 : 22, relativeTo: .title3))
        .foregroundStyle(Color.woodInk).lineLimit(1)
    }
    .padding(.leading, 4).padding(.trailing, 12)
    .frame(height: wide ? 48 : 44)
    .modifier(InkPlate(shape: Capsule(), fill: HomeLook.wood))
    // the plate is the web's 44; the touch is the design's 48
    .frame(minHeight: TW.touch).contentShape(Rectangle())
  }
}

/// SIGN IN, signed out.
private struct SignInButton: View {
  let model: GameModel
  var body: some View {
    Button {
      model.accountSheet = .signIn
    } label: {
      Text(BarWords.signIn.uppercased()).font(displayFont(19, relativeTo: .headline)).foregroundStyle(Color.woodInk)
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 14).frame(minHeight: 44)
        .modifier(InkPlate(shape: RoundedRectangle(cornerRadius: TW.controlRadius)))
        .frame(minHeight: TW.touch).contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .fixedSize(horizontal: true, vertical: false)
    .accessibilityLabel(BarWords.signIn)
    .accessibilityHint(gameText("Optional. Keeps your profile."))
    .accessibilityIdentifier("home-signin")
  }
}

/// The gear: Settings.
private struct GearButton: View {
  let model: GameModel
  let wide: Bool
  var body: some View {
    let side: CGFloat = wide ? 48 : 44
    Button(action: model.openSettings) {
      Image(systemName: "gearshape").font(.system(size: 20, weight: .bold)).foregroundStyle(Color.woodInk)
        .frame(width: side, height: side)
        .modifier(InkPlate(shape: Circle()))
        .frame(width: TW.touch, height: TW.touch).contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityLabel(BarWords.settings)
    .accessibilityIdentifier("home-settings")
  }
}

/// The phone's top bar: the logo, your chips or SIGN IN, the gear.
private struct TopBar: View {
  let model: GameModel
  var body: some View {
    HStack(spacing: 10) {
      Logo(wide: false)
      Spacer(minLength: 0)
      if let chips = model.shownChips {
        ChipsPill(chips: chips.balance, wide: false, open: model.homeTabs.contains(.locker) ? { open(.locker) } : nil)
      }
      if model.homeWho == .out { SignInButton(model: model) }
      GearButton(model: model, wide: false)
    }
    .padding(.horizontal, 12).padding(.vertical, 10)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("look-topbar")
  }
  private func open(_ tab: HomeTab) { if model.homeTabs.contains(tab) { model.showTab(tab) } }
}

/// A tab's word: your name on You (signed in with a profile).
@MainActor private func tabWords(_ tab: HomeTab, _ model: GameModel) -> String {
  if tab == .you, model.homeWho == .signedIn, let n = model.account.account?.card?.name, !n.isEmpty { return n }
  return BarWords.tab(tab)
}

@MainActor private func tabID(_ tab: HomeTab, _ model: GameModel) -> String {
  guard tab == .you else { return "tab-\(tab.rawValue)" }
  switch model.homeWho {
  case .signedIn: return "home-account"
  case .noCard: return "home-make-card"
  default: return "tab-you"
  }
}

@MainActor private func tabLabel(_ tab: HomeTab, _ model: GameModel) -> String {
  let words = tabWords(tab, model)
  return tab == .you && model.homeWho == .signedIn ? BarWords.youLabel(words) : words
}

/// A tab's picture, the game's own art: the King on PLAY, a pitch on Pitches, the chip on
/// the Locker, a Winner badge on Badges, your face on You.
private struct TabArt: View {
  let tab: HomeTab
  let model: GameModel
  let px: CGFloat
  var body: some View {
    switch tab {
    case .play:
      AvatarPicture(king: "day-king", size: px).clipShape(Circle())
    case .pitches:
      PitchArt(height: px)
    case .locker:
      ChipArt(size: px)
    case .badges:
      BadgeIcon(badge: "winner", level: "club", size: px)
    case .you:
      AvatarPicture(king: model.homeWho == .signedIn ? model.account.account?.card?.king : nil, size: px)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.woodPaper, lineWidth: 2))
    }
  }
}

/// The Pitches tab's picture (the web's `PitchArt`): a pitch from above, its lines, ten
/// kubbs and the King.
struct PitchArt: View {
  let height: CGFloat
  var body: some View {
    Canvas { ctx, size in
      let k = size.height / 36
      func r(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
        CGRect(x: x * k, y: y * k, width: w * k, height: h * k)
      }
      let field = Path(roundedRect: r(0.75, 0.75, 23, 34.5), cornerRadius: 4 * k)
      ctx.fill(field, with: .color(Color(red: 0x4F / 255, green: 0x9A / 255, blue: 0x3B / 255)))
      ctx.stroke(field, with: .color(.woodInk), lineWidth: 1.5 * k)
      var lines = Path()
      for y in [4.7, 18, 31.3] {
        lines.move(to: CGPoint(x: 2.5 * k, y: y * k))
        lines.addLine(to: CGPoint(x: 22 * k, y: y * k))
      }
      ctx.stroke(lines, with: .color(.woodPaper), lineWidth: k)
      var pieces = Path()
      for i in 0..<5 {
        let x = 3.5 + Double(i) * 4.25
        pieces.addRect(r(x, 3, 2.6, 3.4))
        pieces.addRect(r(x, 29.6, 2.6, 3.4))
      }
      pieces.addRect(r(10.6, 15.4, 3.3, 5.2))
      ctx.fill(pieces, with: .color(HomeLook.wood))
      ctx.stroke(pieces, with: .color(.woodInk), lineWidth: 0.6 * k)
    }
    .frame(width: (height * 0.68).rounded(), height: height)
    .accessibilityHidden(true)
  }
}

/// The phone's game bar: the tabs on ink, PLAY the King medallion standing up out of it.
private struct GameBar: View {
  let model: GameModel
  let tab: HomeTab
  /// The page's paper runs on behind the ink's round corners.
  let paperBehind: Bool
  static let ink: CGFloat = 86

  var body: some View {
    let tabs = model.homeTabs
    HStack(alignment: .bottom, spacing: 0) {
      ForEach(tabs, id: \.self) { t in
        let on = t == tab
        Button {
          model.showTab(t)
        } label: {
          plate(t, on: on).frame(maxWidth: .infinity, alignment: .bottom).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(tabLabel(t, model))
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(tabID(t, model))
        // as the system's tab bars: the label keeps its size, and a long press shows it large
        .accessibilityShowsLargeContentViewer()
      }
    }
    .padding(.horizontal, 6).padding(.bottom, 10)
    .frame(height: Self.ink, alignment: .bottom)
    .frame(maxWidth: .infinity)
    .background {
      UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18).fill(Color.woodInk)
        .background(alignment: .top) {
          if paperBehind { Color.woodPaper.frame(height: 18) }
        }
        .ignoresSafeArea(edges: .bottom)
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(BarWords.main)
    .accessibilityIdentifier("look-gamebar")
  }

  @ViewBuilder private func plate(_ t: HomeTab, on: Bool) -> some View {
    if t == .play {
      TabArt(tab: .play, model: model, px: 76)
        .background(Circle().fill(Color.black).offset(y: on ? 5 : 4).padding(on ? -4 : 0))
        .overlay(Circle().strokeBorder(Color.woodGold, lineWidth: on ? 4 : 0).padding(-4))
        .padding(.bottom, 6)
    } else {
      VStack(spacing: 2) {
        TabArt(tab: t, model: model, px: on ? 44 : 36)
        Text(tabWords(t, model)).font(displayFont(on ? 17 : 14, relativeTo: .caption))
          .lineLimit(1).truncationMode(.tail)
          .foregroundStyle(on ? Color.woodInk : Color.woodPaper)
      }
      // a 60 pt plate holds "Pitches" only up to Large: past it the words were cut to
      // "Pit…" (the Large Content Viewer above shows them big instead)
      .dynamicTypeSize(...DynamicTypeSize.large)
      .padding(.horizontal, 2)
      .frame(width: on ? 70 : 60, height: on ? 74 : 60)
      .background {
        if on {
          RoundedRectangle(cornerRadius: 12).fill(HomeLook.wood)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.woodPaper, lineWidth: 3))
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.black).offset(y: 4))
        }
      }
      .padding(.bottom, on ? 4 : 0)
    }
  }
}

/// The wide bar: the logo, the tabs in an ink pill, the chips, the gear. The pill stands
/// in the middle of the window whatever each side holds, as the web's (`.lk-wide-side`),
/// so it lines up with what is centred under it (the Mac's logo on PLAY; Jamie,
/// 2026-12-20: "The bar should be centered in the window so it is center aligned with the
/// logo"). A window too narrow for both sides beside the centred pill drops your chips and
/// the gear below it at the right (CentredBar).
private struct WideBar: View {
  let model: GameModel
  let tab: HomeTab
  var body: some View {
    CentredBar(spacing: 14, rowGap: 6) {
      HStack(spacing: 14) {
        #if targetEnvironment(macCatalyst)
          if tab != .play || model.settingsOver { Logo(wide: true) }
        #else
          Logo(wide: true)
        #endif
      }
      pill
      HStack(spacing: 14) {
        if let chips = model.shownChips {
          ChipsPill(chips: chips.balance, wide: true, open: model.homeTabs.contains(.locker) ? { model.showTab(.locker) } : nil)
        }
        if model.homeWho == .out { SignInButton(model: model) }
        GearButton(model: model, wide: true)
      }
    }
    .padding(.horizontal, 20).padding(.vertical, 10)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("look-widebar")
  }

  private var pill: some View {
    HStack(spacing: 6) {
      ForEach(model.homeTabs, id: \.self) { t in
        let on = t == tab
        Button {
          model.showTab(t)
        } label: {
          HStack(spacing: 8) {
            TabArt(tab: t, model: model, px: t == .play ? 44 : 36)
            Text(tabWords(t, model)).font(displayFont(19, relativeTo: .headline)).lineLimit(1)
              .frame(maxWidth: 160)
          }
          .foregroundStyle(on ? Color.woodInk : Color.woodPaper)
          .padding(.leading, t == .play ? 4 : 8).padding(.trailing, t == .play ? 18 : 16)
          .frame(height: 50)
          .background {
            if on {
              Capsule().fill(HomeLook.wood).overlay(Capsule().strokeBorder(Color.woodPaper, lineWidth: 3))
            }
          }
          .contentShape(Capsule())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(tabLabel(t, model))
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(tabID(t, model))
      }
    }
    .padding(.horizontal, 8)
    .frame(height: 64)
    .background(Capsule().fill(Color.woodInk).background(Capsule().fill(Color.black).offset(y: 4)))
    .accessibilityElement(children: .contain)
    .accessibilityLabel(BarWords.main)
    .accessibilityIdentifier("look-pill")
  }
}

/// Three views in a bar: the first at the leading edge, the second centred on the whole
/// width, the third at the trailing edge, in one row when both sides fit beside the centred
/// one. Otherwise the centre keeps the top row (with the first beside it if that fits) and
/// the third goes under it at the trailing edge (the first too, at the leading edge, when it
/// did not fit). Any other number of views lays out in a row.
struct CentredBar: Layout {
  var spacing: CGFloat = 14
  var rowGap: CGFloat = 6

  private struct Plan {
    var oneRow: Bool
    var leadUp: Bool
  }

  /// The pill at its ideal size, so no label is squeezed; only when that is wider than
  /// the window (the largest text on a window near the threshold) is it offered the
  /// window's width, where its labels shorten as they must, never past the edges.
  private func fitCentre(_ width: CGFloat, _ subviews: Subviews, _ sizes: [CGSize])
    -> (ProposedViewSize, [CGSize])
  {
    guard sizes[1].width > width else { return (.unspecified, sizes) }
    let proposal = ProposedViewSize(width: width, height: nil)
    var sized = sizes
    sized[1] = subviews[1].sizeThatFits(proposal)
    return (proposal, sized)
  }

  private func plan(_ width: CGFloat, _ sizes: [CGSize]) -> Plan {
    let side = (width - sizes[1].width) / 2 - spacing
    let lead = sizes[0].width <= side
    let trail = sizes[2].width <= side
    return Plan(oneRow: lead && trail, leadUp: lead)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    var sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    guard sizes.count == 3 else {
      return CGSize(
        width: sizes.reduce(0) { $0 + $1.width }, height: sizes.map(\.height).max() ?? 0)
    }
    let natural = 2 * max(sizes[0].width, sizes[2].width) + sizes[1].width + 2 * spacing
    let width = proposal.width ?? natural
    let (_, sized) = fitCentre(width, subviews, sizes)
    sizes = sized
    let p = plan(width, sizes)
    let top = max(sizes[1].height, p.leadUp ? sizes[0].height : 0, p.oneRow ? sizes[2].height : 0)
    let under = p.oneRow ? 0 : max(sizes[2].height, p.leadUp ? 0 : sizes[0].height)
    return CGSize(width: width, height: top + (p.oneRow ? 0 : rowGap + under))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    guard sizes.count == 3 else {
      var x = bounds.minX
      for (v, s) in zip(subviews, sizes) {
        v.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(s))
        x += s.width + spacing
      }
      return
    }
    let (centre, sized) = fitCentre(bounds.width, subviews, sizes)
    sizes = sized
    let p = plan(bounds.width, sizes)
    let top = max(sizes[1].height, p.leadUp ? sizes[0].height : 0, p.oneRow ? sizes[2].height : 0)
    let topMid = bounds.minY + top / 2
    let underMid = bounds.minY + top + rowGap + max(sizes[2].height, p.leadUp ? 0 : sizes[0].height) / 2
    subviews[1].place(at: CGPoint(x: bounds.midX, y: topMid), anchor: .center, proposal: centre)
    subviews[0].place(
      at: CGPoint(x: bounds.minX, y: p.leadUp ? topMid : underMid), anchor: .leading,
      proposal: .unspecified)
    subviews[2].place(
      at: CGPoint(x: bounds.maxX, y: p.oneRow ? topMid : underMid), anchor: .trailing,
      proposal: .unspecified)
  }
}

// MARK: - PLAY

/// PLAY (the web's `PlayScreen`): a word from the King, the Backyard card (CHANGE, PLAY,
/// the day's chip line) and the ways more to play. A phone: the hello in a bubble near
/// the top, the card and the tiles at the foot; wide: the hello as a pop title at the top
/// left, the card at the bottom left, the ways in a column at the bottom right.
struct PlayTab: View {
  let model: GameModel
  let wide: Bool

  var body: some View {
    // "Back for more" is for somebody who has played before, not an account made just now
    let hello = PlayWords.hello(
      model.homeWho == .signedIn && model.modes.returning ? model.account.account?.card?.name : nil)
    if wide {
      #if targetEnvironment(macCatalyst)
      // The desktop park has a centred play area below the account bar.
      GeometryReader { room in
        ScrollView {
          VStack(spacing: 16) {
            if let logo = ThrowingWoodLogo.image {
              Image(decorative: logo, scale: 1).resizable().interpolation(.high).scaledToFit()
                .frame(height: min(200, max(104, room.size.height * 0.25)))
                .accessibilityLabel(BarWords.logo)
            }
            if model.homeWho == .signedIn {
              PopTitle(text: hello, size: 32).accessibilityIdentifier("look-hello")
            }
            HStack(spacing: 20) {
              BackyardCard(model: model, wide: true).frame(width: 420)
              tiles(wide: true).frame(width: 340)
            }.fixedSize(horizontal: false, vertical: true)
            // no SETTINGS or HOW TO THROW here (Jamie, 2026-12-20): the bar's gear opens
            // Settings, and How to throw is in Practice's menu, as on the web
          }
          .frame(width: 780).padding(.vertical, 14)
          .frame(maxWidth: .infinity)
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("look-play")
      #else
      ZStack(alignment: .topLeading) {
        PopTitle(text: hello, size: 44).padding(.top, 28).padding(.leading, 40).padding(.trailing, 40)
          .accessibilityIdentifier("look-hello")
        HStack(alignment: .bottom) {
          BackyardCard(model: model, wide: true).frame(width: 420)
          Spacer(minLength: 20)
          tiles(wide: true).frame(width: 340)
        }
        .padding(.horizontal, 40).padding(.bottom, 40)
        .frame(maxHeight: .infinity, alignment: .bottom)
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("look-play")
      #endif
    } else {
      GeometryReader { g in
        ScrollView {
          VStack(spacing: 0) {
            Bubble(text: hello).padding(.top, g.size.height * 0.06)
              .accessibilityIdentifier("look-hello")
            Spacer(minLength: 24)
            VStack(spacing: 14) {
              BackyardCard(model: model, wide: false)
              tiles(wide: false)
            }
            .frame(maxWidth: 480)
          }
          .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
          .frame(maxWidth: .infinity, minHeight: g.size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("look-play")
    }
  }

  /// Play a friend (a pitch of your own: signed in it is made, signed out a Quick Pitch,
  /// as NEW PITCH) and Practice. The web's third, Watch bots, comes with the app's watch
  /// of the bots.
  @ViewBuilder private func tiles(wide: Bool) -> some View {
    let friend = PlayTile(
      icon: "person.2", word: PlayWords.friend, line: PlayWords.friendLine, wide: wide, action: model.startPitch)
      .accessibilityIdentifier("look-friend")
    let practice = PlayTile(
      icon: "target", word: PlayWords.practice, line: PlayWords.practiceLine, wide: wide, action: model.openPractice)
      .accessibilityIdentifier("look-practice")
    if wide {
      VStack(spacing: 10) { friend; practice }
    } else {
      HStack(spacing: 10) { friend; practice }
    }
    let rows = ModeLaunch.home(access: model.modes, player: model.account.player)
    if !rows.isEmpty {
      VStack(spacing: 6) {
        ForEach(rows) { row in
          if row.locked {
            ModeRow(id: row.id, locked: true)
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(ModeLaunch.title(row.id) + ". " + ModeLaunch.lockedLine)
              .accessibilityIdentifier("mode-locked." + row.id)
          } else {
            Button { model.showMode(row.id) } label: { ModeRow(id: row.id, locked: false) }
              .accessibilityIdentifier("mode." + row.id)
          }
        }
      }
    }
  }
}

/// A mode on Home. A brand-new player's has a lock and what opens it, and nothing to press.
private struct ModeRow: View {
  let id: String
  let locked: Bool
  var body: some View {
    HStack {
      Image(systemName: id == "speed" ? "timer" : id == "power" ? "bolt.fill" : "baseball.fill")
        .frame(minWidth: 28)
      VStack(alignment: .leading, spacing: 2) {
        Text(ModeLaunch.title(id)).font(.headline)
        if locked {
          Text(ModeLaunch.lockedLine).font(bodyFont(14, relativeTo: .footnote))
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer()
      Image(systemName: locked ? "lock.fill" : "chevron.right")
    }
    .foregroundStyle(locked ? Color.woodMuted : Color.woodInk)
    .padding(.horizontal, 14).padding(.vertical, locked ? 6 : 0).frame(minHeight: 46)
    .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).stroke(locked ? Color.woodMuted : Color.woodInk, lineWidth: 2))
  }
}

/// The hello in a speech bubble, its tail pointing down at the King.
private struct Bubble: View {
  let text: String
  var body: some View {
    Text(text).font(displayFont(22, relativeTo: .title3)).foregroundStyle(Color.woodInk)
      .multilineTextAlignment(.center)
      .padding(.horizontal, 16).padding(.vertical, 10)
      .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(RoundedRectangle(cornerRadius: 14).fill(Color.woodInk).offset(x: 3, y: 3))
      .overlay(alignment: .bottom) { Tail().offset(y: 11) }
      .accessibilityAddTraits(.isHeader)
  }
  private struct Tail: View {
    var body: some View {
      ZStack {
        Path { p in
          p.move(to: CGPoint(x: 0, y: 0))
          p.addLine(to: CGPoint(x: 24, y: 0))
          p.addLine(to: CGPoint(x: 12, y: 12))
          p.closeSubpath()
        }
        .fill(Color.woodPaper)
        Path { p in
          p.move(to: CGPoint(x: 0, y: 0))
          p.addLine(to: CGPoint(x: 12, y: 12))
          p.addLine(to: CGPoint(x: 24, y: 0))
        }
        .stroke(Color.woodInk, style: StrokeStyle(lineWidth: TW.line, lineJoin: .round))
      }
      .frame(width: 24, height: 12)
      .offset(y: 0)
    }
  }
}

/// The Backyard card: the bot's face, "Backyard", its line, CHANGE (the Backyard's
/// lobby), PLAY (at once, with the last lineup), and the day's chip line.
private struct BackyardCard: View {
  let model: GameModel
  let wide: Bool
  @Environment(\.displayScale) private var scale
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    let scene = SceneID.shown(model.selections["scene"])
    let yard = model.lineup
    let who = model.homeWho
    let chips = model.shownChips
    // at the accessibility sizes the face, the words and CHANGE stack: in one row the words
    // had a third of the card and broke mid-word ("Backy / ard")
    let head =
      type.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
    VStack(spacing: 12) {
      head {
        botFace(yard.computer)
        VStack(alignment: .leading, spacing: 4) {
          Text(PlayWords.backyard).font(displayFont(24, relativeTo: .title2)).foregroundStyle(Color.woodInk)
            .accessibilityAddTraits(.isHeader)
          Text(yard.line(sceneName: SceneWords.info[scene] != nil ? SceneID.entry(scene).name : scene)).font(bodyFont(15, relativeTo: .subheadline))
            .foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("look-backyard-line")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Button(action: model.openBackyard) {
          Text(PlayWords.change).font(displayFont(18, relativeTo: .headline)).underline()
            .foregroundStyle(Color.woodInk).lineLimit(1).fixedSize()
            .frame(minWidth: TW.touch, minHeight: TW.touch).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(PlayWords.changeLabel)
        .accessibilityIdentifier("look-backyard-change")
      }
      Button(action: model.playBackyard) {
        Text(model.leftGame ? gameText("Resume").uppercased() : PlayWords.play)
          .font(displayFont(wide ? 34 : 28, relativeTo: .title)).foregroundStyle(Color.woodOnGold)
          .lineLimit(1).minimumScaleFactor(0.6)
          .frame(maxWidth: .infinity, minHeight: wide ? 72 : 60)
          .background(Color.woodGold, in: RoundedRectangle(cornerRadius: TW.controlRadius))
          .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
          .background(RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.woodInk).offset(x: 5, y: 5))
          .contentShape(Rectangle())
      }
      .buttonStyle(PressDown())
      .accessibilityLabel(model.leftGame ? gameText("Resume") + ", " + PlayWords.backyard : PlayWords.playLabel)
      .accessibilityIdentifier("look-backyard-play")
      if let line = HomeTabs.chipLine(who, paid: chips?.paid, of: chips?.of) {
        if who == .out {
          Button {
            model.accountSheet = .signIn
          } label: {
            Text(line).font(bodyFont(14, .bold, relativeTo: .footnote)).underline().foregroundStyle(Color.woodInk)
              .multilineTextAlignment(.center)
              .frame(minHeight: TW.touch).contentShape(Rectangle())
          }
          .buttonStyle(.gamePlain)
          .accessibilityIdentifier("look-chipline")
        } else {
          HStack(spacing: 6) {
            ChipArt(size: 22)
            Text(line).font(bodyFont(14, .bold, relativeTo: .footnote)).foregroundStyle(Color.woodInk)
          }
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("look-chipline")
        }
      }
    }
    .padding(wide ? 18 : 16)
    .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: wide ? 14 : TW.cardRadius))
    .overlay(RoundedRectangle(cornerRadius: wide ? 14 : TW.cardRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(RoundedRectangle(cornerRadius: wide ? 14 : TW.cardRadius).fill(Color.woodInk).offset(x: 5, y: 5))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("look-backyard")
  }

  @ViewBuilder private func botFace(_ level: String) -> some View {
    Group {
      if let image = Art.bot(level, points: 52, scale: scale) ?? Art.bot("club", points: 52, scale: scale) {
        Image(decorative: image, scale: 1).resizable().interpolation(.high)
      } else {
        Circle().fill(Color.woodField)
      }
    }
    .frame(width: 52, height: 52)
    .clipShape(Circle())
    .accessibilityHidden(true)
  }
}

/// A pressed plate moves down into its shadow.
private struct PressDown: GameButtonStyle {
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    configuration.label.offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 2 : 0)
  }
}

/// One way more to play: its icon and word (wide, its line too).
private struct PlayTile: View {
  let icon: String
  let word: String
  let line: String
  let wide: Bool
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      Group {
        if wide {
          HStack(spacing: 12) {
            symbol
            VStack(alignment: .leading, spacing: 2) {
              Text(word).font(displayFont(18, relativeTo: .headline))
              Text(line).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
            }
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 14).padding(.vertical, 10)
          #if targetEnvironment(macCatalyst)
          .frame(maxWidth: .infinity, minHeight: 80, maxHeight: .infinity)
          #else
          .frame(maxWidth: .infinity, minHeight: 64)
          #endif
        } else {
          VStack(spacing: 6) {
            symbol
            Text(word).font(displayFont(18, relativeTo: .headline)).multilineTextAlignment(.center)
              .lineLimit(2).minimumScaleFactor(0.7)
          }
          .padding(.horizontal, 6).padding(.vertical, 10)
          .frame(maxWidth: .infinity, minHeight: 88)
        }
      }
      .foregroundStyle(Color.woodInk)
      .background(wide ? HomeLook.white : Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.cardRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.cardRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(RoundedRectangle(cornerRadius: TW.cardRadius).fill(Color.woodInk).offset(x: 3, y: 3))
      .contentShape(Rectangle())
    }
    .buttonStyle(PressDown())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(word)
    .accessibilityHint(line)
    .accessibilityAddTraits(.isButton)
  }
  private var symbol: some View {
    Image(systemName: icon).font(.system(size: 24, weight: .semibold)).frame(width: 28, height: 28)
      .accessibilityHidden(true)
  }
}

