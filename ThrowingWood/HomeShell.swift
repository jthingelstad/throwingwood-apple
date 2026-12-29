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
  /// badges, the chips shown and emotes (or the account's preview); Games for Pitches in a
  /// mode.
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

  /// Home is back from a game mode: everything it shows asked for afresh in one call, and
  /// once more for the game that ended just now, which the api checks some seconds after
  /// (nothing tells the app).
  func modeClosed(waits: [Double] = [0, 15]) async {
    for wait in waits {
      try? await Task.sleep(for: .seconds(wait))
      guard !Task.isCancelled, modeLaunch == nil, account.signedIn else { return }
      await account.refresh()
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
  /// Every mode, or a mode's levels, over the home (HomeModesView.swift).
  @State private var over: HomeOver?
  /// The keyboard is up.
  @State private var typing = false
  /// A card stands over the tab's page.
  @State private var cardUp = false

  var body: some View {
    let modes = HomeModes.list(access: model.modes, player: model.account.player)
    let now = model.homeMode.shown(in: modes), picked = now.isKubb || now.locked ? nil : now.id
    GeometryReader { g in
      let i = g.safeAreaInsets
      let wide = HomeTabs.wide(width: g.size.width + i.leading + i.trailing, height: g.size.height + i.top + i.bottom)
      let tab = model.shownTab
      // a phone on its side: two bars took 150 of its 390 pt, so the tabs stand in the top
      // bar and the page has the rest (the web's look.css, 460 px and lower)
      let full = CGSize(width: g.size.width + i.leading + i.trailing, height: g.size.height + i.top + i.bottom)
      let side = !wide && full.height <= 460 && full.width >= 560
      VStack(spacing: 0) {
        if wide {
          WideBar(model: model, tab: tab)
        } else {
          TopBar(model: model, side: side ? SidePill(model: model, tab: tab, words: full.width > 940, dimmed: cardUp) : nil)
        }
        Group {
          // Settings over the tab's page, the bars still showing (the web's shell)
          if model.settingsOver {
            SettingsOver(model: model, wide: wide)
          } else {
            page(tab, modes: modes, wide: wide)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        // under the keyboard, as in a browser, never lifted on top of it
        if !wide, !side, !typing { GameBar(model: model, tab: tab, paperBehind: tab != .play || model.settingsOver)
            .overlay { if cardUp { Color.woodInk.opacity(0.45).ignoresSafeArea().contentShape(Rectangle()).onTapGesture {} } }
            .accessibilityHidden(cardUp)
        }
      }
      .onPreferenceChange(OverCardUp.self) { cardUp = $0 }
      .background { backdrop(tab, modes: modes, wide: wide, sky: model.settingsOver && !wide) }
      .accessibilityHidden(
        showingOpening || (over != nil && tab == .play) || (tab == .locker && locker.open != nil && !model.settingsOver)
          || model.giftsShowable(opening: showingOpening, lockerCard: tab == .locker && locker.open != nil))
      .overlay {
        if tab == .locker && !model.settingsOver { LockerCardLayer(model: model, locker: locker, wide: wide) }
      }
      .overlay {
        if tab == .play && !model.settingsOver, !modes.isEmpty, let over {
          HomeOverLayer(over: over, model: model, modes: modes, wide: wide) { self.over = nil }
        }
      }
      // the gift card over everything on the home, once nothing else is (GiftCard.swift)
      .overlay {
        if model.giftsShowable(opening: showingOpening, lockerCard: tab == .locker && locker.open != nil) { GiftCardLayer(model: model, locker: locker, wide: wide) }
      }
      .animation(.easeOut(duration: 0.2), value: model.giftsShowable(opening: showingOpening, lockerCard: tab == .locker && locker.open != nil))
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    // another tab: the Locker opens as the Locker next time, no card
    .onChange(of: model.shownTab) { _, now in
      if now != .locker { locker.leave() }
      over = nil
    }
    .onChange(of: modes, initial: true) { _, now in model.homeMode.opened(now) }
    .onChange(of: picked, initial: true) { _, now in model.gamesMode = now }
    .task(id: GamesKey(player: model.account.player?.id, home: model.modeLaunch == nil, modes: modes)) {
      if model.modeLaunch == nil { await model.loadModeGames(modes) }
    }
    .accessibilityElement(children: .contain)
    .task(id: ChipsKey(model)) {
      await model.loadBackyard()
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

  /// When the modes' games are asked for: another player or modes, and Home again.
  private struct GamesKey: Equatable {
    let player: String?
    let home: Bool
    let modes: [HomeMode]
  }

  /// What the chips' load depends on: the account and whether badges are on.
  private struct ChipsKey: Equatable {
    let account: String?
    /// The first profile brings the player's Backyard, which Play a friend and Settings use.
    let profile: Bool
    let on: Bool
    @MainActor init(_ model: GameModel) {
      account = model.account.account?.id
      profile = model.account.account?.card != nil
      on = model.chipsAsked
    }
  }

  /// PLAY stands on the shown mode's picture; with no modes on the Park at rest (lifted on a phone, so the King stands between the
  /// hello and the card); every other tab on the sky.
  @ViewBuilder private func backdrop(_ tab: HomeTab, modes: [HomeMode], wide: Bool, sky: Bool = false) -> some View {
    if tab == .play && !sky && !modes.isEmpty {
      HomeScenery(mode: model.homeMode.shown(in: modes).id).ignoresSafeArea()
    } else if tab == .play && !sky {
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

  @ViewBuilder private func page(_ tab: HomeTab, modes: [HomeMode], wide: Bool) -> some View {
    switch tab {
    case .play:
      PlayTab(model: model, modes: modes, wide: wide, over: $over)
    case .pitches:
      TabPage(title: PickWords.title, wide: wide, titleID: "pick-title") {
        Button {
          model.startPitch()
        } label: {
          Text(PickWords.newPitch.uppercased()).font(displayFont(wide ? 22 : 18, relativeTo: .callout))
        }
        // marigold and bigger on a wide page, as on the web
        .buttonStyle(wide ? WoodButton(accent: true, big: true) : WoodButton(side: 10, page: true))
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
  /// A wide page whose content carries its own head (You's, in its left column).
  var bare = false
  @ViewBuilder let action: () -> Action
  @ViewBuilder let content: () -> Content
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    let shape = UnevenRoundedRectangle(topLeadingRadius: HomeLook.paperRadius, topTrailingRadius: HomeLook.paperRadius)
    if wide {
      VStack(alignment: .leading, spacing: 0) {
        if !bare { top.padding(.horizontal, 26).padding(.top, 22).padding(.bottom, 12) }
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
          // off the screen's sides and foot, as in a browser: a phone on its side has no bar there
          .background { Color.woodPaper.ignoresSafeArea(edges: [.horizontal, .bottom]) }
          .mask { shape.ignoresSafeArea(edges: [.horizontal, .bottom]) }
          .overlay {
            shape.strokeBorder(Color.woodInk, lineWidth: TW.line)
              .padding(EdgeInsets(top: 0, leading: -TW.line, bottom: -TW.line, trailing: -TW.line))
              .ignoresSafeArea(edges: [.horizontal, .bottom])
              .allowsHitTesting(false)
          }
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
            // the picture alone: a press on the button as it bumped was lost
            .modifier(Bump(count: back.landed))
            .frame(width: TW.touch, height: TW.touch).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { back.onFrame?($0) }
        .onDisappear { back.onFrame?(nil) }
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
  /// How many pictures have flown to it: it bumps as each lands (the Shop's).
  var landed = 0
  /// Told where it stands on the screen, nil once it is gone.
  var onFrame: ((CGRect?) -> Void)? = nil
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

/// The chip in the bars and beside a count, with no disc under it, as the web's.
struct ChipArt: View {
  var size: CGFloat = 34
  var body: some View {
    ChipPicture(size: size)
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
  /// A phone on its side: the tabs, which stand here.
  var side: SidePill?
  var body: some View {
    HStack(spacing: 10) {
      Logo(wide: false)
      Spacer(minLength: 0)
      if let side {
        side
        Spacer(minLength: 0)
      }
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
  if tab == .pitches { return ModeGamesWords.label(model.gamesToFinish) }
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
        .ignoresSafeArea(edges: [.bottom, .horizontal])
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
          // "Spielfelder" whole: a little smaller before it is cut
          .lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.8)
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
      .overlay(alignment: .top) {
        if t == .pitches { GamesCount(n: model.gamesToFinish).frame(width: 0, alignment: .leading).offset(x: 6, y: -8) }
      }
      .padding(.bottom, on ? 4 : 0)
    }
  }
}

/// A phone on its side: the tabs in an ink pill in the top bar (the web's look.css, a phone
/// on its side). A signed-in player's do not all fit with their words: the open tab's alone
/// shows, unless the window has the room (`words`).
private struct SidePill: View {
  let model: GameModel
  let tab: HomeTab
  let words: Bool
  /// A card stands over the page: the tabs wait behind it.
  let dimmed: Bool

  var body: some View {
    let tabs = model.homeTabs
    HStack(spacing: 6) {
      ForEach(tabs, id: \.self) { t in
        let on = t == tab
        Button {
          model.showTab(t)
        } label: {
          plate(t, on: on, word: on || words || tabs.count == 2).contentShape(Capsule())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(tabLabel(t, model))
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(tabID(t, model))
        .accessibilityShowsLargeContentViewer()
      }
    }
    .padding(.horizontal, 6)
    .frame(height: 52)
    .background(Capsule().fill(Color.woodInk).background(Capsule().fill(Color.black).offset(y: 4)))
    .overlay { if dimmed { Capsule().fill(Color.woodInk.opacity(0.45)).accessibilityHidden(true) } }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(BarWords.main)
    .accessibilityIdentifier("look-gamebar")
    .allowsHitTesting(!dimmed)
    .accessibilityHidden(dimmed)
  }

  @ViewBuilder private func plate(_ t: HomeTab, on: Bool, word: Bool) -> some View {
    if t == .play {
      TabArt(tab: .play, model: model, px: TW.touch)
        .overlay(Circle().strokeBorder(Color.woodGold, lineWidth: on ? 3 : 0).padding(-3))
    } else {
      HStack(spacing: 6) {
        TabArt(tab: t, model: model, px: 28)
        if word {
          Text(tabWords(t, model)).font(displayFont(16, relativeTo: .caption)).lineLimit(1).truncationMode(.tail)
            .foregroundStyle(on ? Color.woodInk : Color.woodPaper)
        }
      }
      .dynamicTypeSize(...DynamicTypeSize.large)
      .padding(.leading, word ? 8 : 0).padding(.trailing, word ? 12 : 0)
      .frame(minWidth: TW.touch).frame(height: TW.touch)
      .background {
        if on { Capsule().fill(HomeLook.wood).overlay(Capsule().strokeBorder(Color.woodPaper, lineWidth: 3)) }
      }
      .overlay(alignment: .topTrailing) { if t == .pitches { GamesCount(n: model.gamesToFinish).offset(x: 2, y: -4) } }
    }
  }
}

/// The wide bar: the logo, the tabs in an ink pill, the chips, the gear. The pill stands
/// in the middle of the window whatever each side holds, as the web's (`.lk-wide-side`),
/// so it lines up with what is centred under it (the mode's picture on PLAY; Jamie,
/// 2026-12-20: "The bar should be centered in the window so it is center aligned with the
/// logo", which stood there then). A window too narrow for both sides beside the centred pill drops your chips and
/// the gear below it at the right (CentredBar).
private struct WideBar: View {
  let model: GameModel
  let tab: HomeTab
  var body: some View {
    CentredBar(spacing: 14, rowGap: 6) {
      HStack(spacing: 14) {
        Logo(wide: true)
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
            if t == .pitches { GamesCount(n: model.gamesToFinish) }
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
    #if targetEnvironment(macCatalyst)
    .overlay { TabKeys() }
    #endif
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

/// PLAY (the web's `PlayScreen`): the shown mode's picture with an arrow either side, its
/// card (Kubb's is the Backyard: CHANGE, PLAY, the day's chip line) and the ways more to
/// play. A phone: the picture in the open middle, the card and the ways at the foot; on its
/// side, the picture at the left of them. Wide: the hello as a pop title at the top left,
/// the picture in the middle of the screen, the card at the bottom left, the ways in a
/// column at the bottom right. With no modes the hello is a bubble over the Park.
struct PlayTab: View {
  let model: GameModel
  let modes: [HomeMode]
  let wide: Bool
  @Binding var over: HomeOver?
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    let mode = model.homeMode.shown(in: modes)
    GeometryReader { g in
      let screen = CGSize(
        width: g.size.width, height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom + (wide ? 84 : 0))
      let art = WideArt(room: g.size, screen: screen)
      if wide, art.fits, !type.isAccessibilitySize {
        ZStack(alignment: .topLeading) {
          VStack(alignment: .leading, spacing: 18) {
            PopTitle(text: hello(mode), size: 44).accessibilityIdentifier("look-hello")
            HomeNotices(model: model, wide: true).frame(maxWidth: 380, alignment: .leading)
          }
          .padding(.top, 28).padding(.horizontal, 40)
          if !modes.isEmpty {
            carousel(mode, art: art.width, wide: true).frame(width: 560)
              .position(x: g.size.width / 2, y: art.middle)
          }
          HStack(alignment: .bottom) {
            // narrower in a small window: a mode's line in the middle stays clear of it
            // (the web's clamp(340px, 50vw - 210px, 420px))
            card(mode, wide: true).frame(width: min(420, max(340, g.size.width / 2 - 210)))
            Spacer(minLength: 20)
            tiles(mode, wide: true).frame(width: 340)
          }
          .padding(.horizontal, 40).padding(.bottom, 40)
          .frame(maxHeight: .infinity, alignment: .bottom)
        }
      } else if !wide, !modes.isEmpty, screen.height <= 480, g.size.width >= 600, !type.isAccessibilitySize {
        // a phone on its side: the modes at the left and the card beside them
        ScrollView {
          HStack(alignment: .top, spacing: 14) {
            carousel(mode, art: min(210, screen.height * 0.26), wide: false, small: true).frame(maxWidth: .infinity)
            foot(mode).frame(width: min(860, g.size.width - 32) * 6 / 11)
          }
          .frame(maxWidth: 860)
          .padding(.horizontal, 16).padding(.vertical, 12)
          .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
      } else {
        ScrollView {
          VStack(spacing: 0) {
            if modes.isEmpty {
              Bubble(text: hello(mode)).padding(.top, g.size.height * 0.06)
                .accessibilityIdentifier("look-hello")
              Spacer(minLength: 24)
            } else {
              Spacer(minLength: 0)
              carousel(mode, art: min(210, screen.height * 0.26), wide: false).frame(maxWidth: 480)
              Spacer(minLength: 20)
            }
            foot(mode).frame(maxWidth: 480)
          }
          .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
          .frame(maxWidth: .infinity, minHeight: g.size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("look-play")
  }

  /// "Back for more" is for somebody who has played before, not an account made just now.
  private func hello(_ mode: HomeMode) -> String {
    mode.hello ?? PlayWords.hello(
      model.homeWho == .signedIn && model.modes.returning ? model.account.account?.card?.name : nil)
  }

  private func carousel(_ mode: HomeMode, art: CGFloat, wide: Bool, small: Bool = false) -> some View {
    ModeCarousel(modes: modes, mode: mode, art: art, wide: wide, small: small, keys: over == nil,
                 pick: model.homeMode, onAll: { over = .modes })
  }

  private func foot(_ mode: HomeMode) -> some View {
    VStack(spacing: 14) {
      HomeNotices(model: model, wide: false)
      card(mode, wide: false)
      tiles(mode, wide: false)
    }
  }

  @ViewBuilder private func card(_ mode: HomeMode, wide: Bool) -> some View {
    if mode.isKubb {
      BackyardCard(model: model, wide: wide)
    } else {
      ModeCard(model: model, mode: mode, wide: wide) { over = .levels(mode.id) }.id(mode.id)
    }
  }

  /// Play a friend (your own Backyard, with its link to send), Practice and Watch bots; a
  /// mode's second is its rules.
  @ViewBuilder private func tiles(_ mode: HomeMode, wide: Bool) -> some View {
    if mode.isKubb {
      let friend = PlayTile(
        icon: "friend", word: PlayWords.friend, line: PlayWords.friendLine(backyard: model.ownBackyard != nil), wide: wide,
        action: model.inviteToBackyard)
        .accessibilityIdentifier("look-friend")
      let practice = PlayTile(
        icon: "practice", word: PlayWords.practice, line: PlayWords.practiceLine, wide: wide, action: model.openPractice)
        .accessibilityIdentifier("look-practice")
      let watch = PlayTile(icon: "watch", word: PlayWords.watch, line: PlayWords.watchLine, wide: wide, action: model.watchBots)
        .accessibilityIdentifier("look-watch")
      if wide {
        VStack(spacing: 10) { friend; practice; watch }
      } else {
        HStack(spacing: 10) { friend; practice; watch }.fixedSize(horizontal: false, vertical: true)
      }
    } else if !mode.locked && !mode.resumeOnly {
      let friend = PlayTile(
        icon: "friend", word: PlayWords.friend, line: PlayWords.friendLine(backyard: model.ownBackyard != nil), wide: wide,
        action: model.inviteToBackyard)
        .accessibilityIdentifier("mode-friend")
      let how = PlayTile(icon: "how", word: HomeModeWords.how, line: HomeModeWords.howLine, wide: wide) { over = .rules(mode.id) }
        .accessibilityIdentifier("mode-how")
      if wide {
        VStack(spacing: 10) { friend; how }
      } else {
        HStack(spacing: 10) { friend; how }.fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}

/// Where the picture stands on a wide screen, and how big it is (the web's `.lk-wide
/// .lk-modes`): in the middle of the screen's height, and where the corner cards reach
/// under it its foot stays above them.
struct WideArt {
  let width: CGFloat
  /// From the top of the room under the bar.
  let middle: CGFloat
  /// A window too low for it has the phone's column instead.
  var fits: Bool { width >= 120 }
  init(room: CGSize, screen: CGSize) {
    let most = min(320, 0.36 * screen.height), half = room.height / 2 - 42
    guard screen.width < 1500 else { (width, middle) = (most, half); return }
    width = min(most, (screen.height - 508) * 4 / 3)
    middle = min(half, room.height - 254 - (width * 3 / 4 + 94) / 2)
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
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    let scene = SceneID.shown(model.selections["scene"])
    let yard = model.lineup
    let chips = model.shownChips
    // at the accessibility sizes the face, the words and CHANGE stack: in one row the words
    // had a third of the card and broke mid-word ("Backy / ard")
    let head =
      type.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
    VStack(spacing: 12) {
      head {
        BotFace(level: yard.computer)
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
      BigGo(word: model.leftGame ? gameText("Resume").uppercased() : PlayWords.play, wide: wide, action: model.playBackyard)
      .accessibilityLabel(model.leftGame ? gameText("Resume") + ", " + PlayWords.backyard : PlayWords.playLabel)
      .accessibilityIdentifier("look-backyard-play")
      HomeChipLine(model: model, paid: chips?.paid, of: chips?.of)
    }
    .modifier(HomeCard(wide: wide))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("look-backyard")
  }
}

/// The big gold button of Home's card.
struct BigGo: View {
  let word: String
  let wide: Bool
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      Text(word)
        .font(displayFont(wide ? 34 : 28, relativeTo: .title)).foregroundStyle(Color.woodOnGold)
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, minHeight: wide ? 72 : 60)
        .background(Color.woodGold, in: RoundedRectangle(cornerRadius: TW.controlRadius))
        .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
        .background(RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.woodInk).offset(x: 5, y: 5))
        .contentShape(Rectangle())
    }
    .buttonStyle(HomePress(leads: true))
  }
}

/// The day's chip line at a card's foot.
struct HomeChipLine: View {
  let model: GameModel
  let paid, of: Int?
  var body: some View {
    let who = model.homeWho
    if let line = HomeTabs.chipLine(who, paid: paid, of: of) {
      if who == .out {
        Button {
          model.accountSheet = .signIn
        } label: {
          Text(line).font(bodyFont(14, .bold, relativeTo: .footnote)).underline().foregroundStyle(Color.woodInk)
            .multilineTextAlignment(.center)
            .frame(minHeight: TW.touch).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        // a finger's height, on a line that stands as close as the web's
        .padding(.vertical, -10)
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
}

/// The paper of Home's card.
struct HomeCard: ViewModifier {
  let wide: Bool
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: wide ? 14 : TW.cardRadius)
    content
      .padding(wide ? 18 : 16)
      .background(Color.woodPaper, in: shape)
      .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(shape.fill(Color.woodInk).offset(x: 5, y: 5))
  }
}

struct BotFace: View {
  let level: String
  @Environment(\.displayScale) private var scale
  var body: some View {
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
struct HomePress: GameButtonStyle {
  /// Home's own PLAY has the focus first.
  var leads = false
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    configuration.label.offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 2 : 0)
  }
}

/// One way more to play: its icon and word (wide, its line too).
private struct PlayTile: View {
  /// friend, practice, watch or how: the web's Lucide line drawings (tile-<icon>)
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
          .frame(maxWidth: .infinity, minHeight: 64)
        } else {
          VStack(spacing: 6) {
            symbol
            Text(word).font(displayFont(18, relativeTo: .headline)).multilineTextAlignment(.center)
              .lineLimit(2).minimumScaleFactor(0.7)
          }
          .padding(.horizontal, 6).padding(.vertical, 10)
          // a row's tiles are as tall as the one whose word takes two lines
          .frame(maxWidth: .infinity, minHeight: 88, maxHeight: .infinity)
        }
      }
      .foregroundStyle(Color.woodInk)
      .background(wide ? HomeLook.white : Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.cardRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.cardRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(RoundedRectangle(cornerRadius: TW.cardRadius).fill(Color.woodInk).offset(x: 3, y: 3))
      .contentShape(Rectangle())
    }
    .buttonStyle(HomePress())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(word)
    .accessibilityHint(line)
    .accessibilityAddTraits(.isButton)
  }
  private var symbol: some View {
    Image("tile-\(icon)").resizable().frame(width: 28, height: 28)
      .accessibilityHidden(true)
  }
}

