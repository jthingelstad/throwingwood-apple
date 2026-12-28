import KubbPitch
import KubbRenderer
import SwiftUI

// Pick a pitch, the Pitches tab (Throwing Wood 3.0 polish, a tab since 3.1; the web's
// src/ui/pick-pitch.js, the Pitches, Filters, Kinds and States boards; Jamie, 2026-12-11).
// The tab's page (HomeShell.swift) carries the title "Pitches" and NEW PITCH, the top bar
// your chips, Sign in and the gear; here the one field "Name, code or #tag", the filters
// (All, Playing and Yours in one joined bar, and MORE, whose card holds the rest: the
// web's 3.1.3 look, src/styles/game/look.css "Pitches"); then the list, each row a white
// card: your Backyard first (All only, nothing typed), then the api's ranked rows
// (`GET pitches/list`, KubbPitch PitchList.swift), never reordered, 20 a page with SHOW 20
// MORE, asked again every 30 s while the first page shows. At the foot YOUR GAMES and the
// version. The pages it opens (a pitch's card, a player, your profile, Settings, Your
// games) are NavigationStack pushes, never sheets (Jamie, 2026-12-11: "you should tap a
// pitch and it would slide left revealing the thing you tapped").

/// A page pushed over the tabs.
enum HomePage: Hashable {
  /// A pitch's card, by its code.
  case pitch(String)
  /// What a tag names (a player's page, a pitch's card, a game), by the tag.
  case tag(String)
  case profile
  case settings
  case games
  /// A game mode's own games, by the mode.
  case modeGames(String)
  /// One game of Your games.
  case game(PlayedGame)
  /// Every pitch of yours (your profile's SEE ALL).
  case yourPitches
  /// Everyone who played on a pitch (the card's SEE ALL).
  case played(PlayedHere)
  /// The emotes' shop (your profile's Emotes row).
  case emotes
}

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  @MainActor enum PickReviewOpen {
    static var done = false
    /// MORE's card is the review's to open until it has been closed: a Mac's window lays
    /// the list out twice as it opens, and the first copy takes its card away with it.
    static var moreClosed = false
  }
#endif

/// The home: the tabs (HomeShell), with the pages they push.
struct PickHome: View {
  @Bindable var model: GameModel
  var body: some View {
    NavigationStack(path: $model.homePath) {
      HomeShell(model: model)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: HomePage.self) { page in
          HomePageView(model: model, page: page)
        }
    }
    .tint(Color.woodInk)
  }
}

/// A page over the list: its own head ("Profile", "Settings", ...) with the system's back.
struct HomePageView: View {
  @Bindable var model: GameModel
  let page: HomePage
  var body: some View {
    Group {
      switch page {
      case .settings: SettingsOver(model: model)
      case .profile: YouPushed(model: model)
      case .games: YourGamesPage(model: model)
      case .modeGames(let id): ModeGamesPage(model: model, mode: HomeMode(id: id))
      case .game(let g): OneGamePage(model: model, game: g)
      case .yourPitches: YourPitchesPage(model: model)
      case .pitch(let code): PitchCardSheet(model: model, code: code, page: true) { model.popPage() }
      case .tag(let tag): TagSheet(model: model, start: tag, page: true) { model.popPage() }
      case .played(let of): PlayedHerePage(model: model, of: of)
      case .emotes: LockerPushed(model: model)
      }
    }
    .background(Color.woodPaper.ignoresSafeArea())
    .toolbarBackground(Color.woodPaper, for: .navigationBar)
    .toolbarBackground(.visible, for: .navigationBar)
  }
}

struct PickAPitch: View {
  @Bindable var model: GameModel
  /// A wide window (HomeTabs.wide; the Mac's): the list is a grid of cards (PitchGridCard)
  /// that reflows with the width, as the web's; a phone's and a narrow window's stay rows.
  var wide = false
  @Environment(\.showingOpening) private var showingOpening
  @State private var list: PickList
  @State private var field = ""
  @FocusState private var fieldFocused: Bool
  /// The field's width: the magnifier shows only where the words still fit beside it.
  @State private var fieldWidth: CGFloat = 400
  /// The filters' own width: MORE takes at most 40% of it (the web's `max-width: 40%`).
  @State private var filtersWidth: CGFloat = 340
  /// MORE's card, over the whole screen.
  @State private var moreOpen = false
  @Environment(\.scenePhase) private var phase
  @Environment(\.dynamicTypeSize) private var type

  init(model: GameModel, wide: Bool = false) {
    self.model = model
    self.wide = wide
    _list = State(initialValue: model.pickList)
    // the list keeps its search across a match: the field shows what it searches
    _field = State(initialValue: model.pickList.q)
  }

  private var listOn: Bool { model.isOn(.openGames) }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        // a newer version in the App Store, then versions.json's announcement: quiet lines
        // under the head, never in the way of play (UpdateCards.swift)
        if model.update == .available { HomeUpdateLine(model: model).padding(.bottom, 10) }
        if let text = model.announcement { HomeAnnouncementLine(model: model, text: text).padding(.bottom, 6) }
        if listOn {
          if wide {
            // a wide page: the field, and the filters at its right (the web's 360)
            HStack(spacing: 16) {
              fieldBox
              filters.frame(width: PickLayout.wideFilters)
            }
            .padding(.bottom, 14)
          } else {
            fieldBox.padding(.bottom, 12)
            filters.padding(.bottom, 12)
          }
          if list.filter == .scene { sceneTiles.padding(.bottom, 12) }
        }
        if listOn { rowsAndStates } else { BackyardPickRow(model: model, plate: true) }
        foot.padding(.top, 20)
      }
      .accessibilityHidden(showingOpening)
      .padding(.horizontal, wide ? PickLayout.wideSide : PickLayout.side)
      .padding(.top, wide ? 2 : 12).padding(.bottom, 16)
      .frame(maxWidth: wide ? .infinity : PickLayout.width)
      .frame(maxWidth: .infinity)
    }
    .scrollDismissesKeyboard(.immediately)
    .accessibilityIdentifier("pick-a-pitch")
    .fullScreenCover(isPresented: $moreOpen) {
      MoreFiltersCard(picked: list.filter) { f in
        #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
          PickReviewOpen.moreClosed = true
        #endif
        showMore(false)
        if let f { list.press(f) }
      }
      .presentationBackground(.clear)
    }
    .onAppear {
      list.level = model.selections["computer"]
      list.setSignedIn(model.account.isOn && model.account.signedIn)
      PickShown.count += 1
      if listOn { list.start() }
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        // the review pictures: the card (PITCH_CARD_REVIEW) or a player's page
        // (PLAYER_PAGE_REVIEW) pushed once over the list, as a tap would
        if !PickReviewOpen.done {
          PickReviewOpen.done = true
          if let code = PitchCardReview.opened {
            model.push(.pitch(code))
          } else if PlayerPageReview.mode != nil {
            model.push(.tag("#K7QM3RXT"))
          }
          // one of MORE's filters picked (PICK_REVIEW)
          switch PickReview.mode {
          case "scene": list.press(.scene)
          case "near": list.press(.near)
          default: break
          }
        }
        // MORE's card up over the list (PICK_REVIEW=more)
        if PickReview.mode == "more", !PickReviewOpen.moreClosed { showMore(true) }
      #endif
    }
    .onDisappear {
      // a window turning wide puts the wide list up before the narrow one goes: the list
      // they share stops only when neither shows
      PickShown.count -= 1
      if PickShown.count <= 0 {
        PickShown.count = 0
        list.stop()
      }
    }
    .onChange(of: listOn) { _, on in if on { list.start() } else { list.stop() } }
    .onChange(of: model.account.signedIn) { _, on in list.setSignedIn(model.account.isOn && on) }
    .onChange(of: model.account.isOn) { _, on in list.setSignedIn(on && model.account.signedIn) }
    .onChange(of: phase) { _, p in if p == .active { list.resumed() } }
    .onReceive(NotificationCenter.default.publisher(for: NetworkPath.online).receive(on: RunLoop.main)) { _ in
      if listOn && list.state == .offline { list.retry() }
    }
  }

  // MARK: the field and the filters

  private var offline: Bool { list.state == .offline }

  private var fieldBox: some View {
    HStack(spacing: 8) {
      if fieldWidth >= 200 || type.isAccessibilitySize {
        Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .bold)).accessibilityHidden(true)
      }
      TextField(PickWords.field, text: $field, prompt: fieldPrompt(PickWords.field))
        .font(bodyFont(17, relativeTo: .body))
        .textInputAutocapitalization(.never).autocorrectionDisabled()
        .submitLabel(.go)
        .focused($fieldFocused)
        .onChange(of: field) { _, t in list.typed(t) }
        .onSubmit { Task { await go() } }
        .accessibilityIdentifier("pick-field")
      if !field.isEmpty {
        Button {
          field = ""
        } label: {
          Image(systemName: "xmark.circle.fill").font(.system(size: 18)).frame(width: 36, height: 36)
        }
        .accessibilityLabel(gameText("Clear"))
      }
    }
    .foregroundStyle(Color.woodInk)
    .padding(.horizontal, 12)
    .frame(minHeight: TW.touch)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { fieldWidth = $0 }
    .background(HomeLook.white, in: RoundedRectangle(cornerRadius: TW.controlRadius))
    .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .opacity(offline ? 0.45 : 1)
    .disabled(offline)
  }

  private func go() async {
    switch await list.submit(field) {
    case .tag(let tag): model.openTag(tag)
    case .code(let code):
      fieldFocused = false
      // the whole link as pasted, so a watch link (?observe=1) watches and a game's
      // (#<n>) opens that game; the code alone when the text is not one
      if !model.joinCode(field) { model.joinCode(code) }
    case nil: break
    }
  }

  /// MORE's card opens and closes at once, as the web's does: no slide from the foot.
  private func showMore(_ on: Bool) {
    var now = Transaction()
    now.disablesAnimations = true
    withTransaction(now) { moreOpen = on }
  }

  /// All, Playing and Yours as one joined bar, the pressed part ink with paper words, and
  /// MORE beside it: it opens the card of the other filters, and while one of those is
  /// the filter it is pressed too and says that filter's name.
  private var filters: some View {
    HStack(spacing: 8) {
      HStack(spacing: 0) {
        ForEach(Array(PickFilter.bar.enumerated()), id: \.element) { i, f in
          let on = list.filter == f
          if i > 0 { Rectangle().fill(Color.woodInk).frame(width: TW.line) }
          Button {
            list.press(f)
          } label: {
            Text(f.words).font(displayFont(17, relativeTo: .callout)).lineLimit(1).minimumScaleFactor(0.7)
              .padding(.horizontal, 6)
              .frame(maxWidth: .infinity, minHeight: PickLayout.filter, maxHeight: .infinity)
              .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
              .background(on ? Color.woodInk : HomeLook.white)
              .contentShape(Rectangle())
          }
          .buttonStyle(.gamePlain)
          .accessibilityAddTraits(on ? .isSelected : [])
          .accessibilityIdentifier("pick-filter-\(f.rawValue)")
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: PickLayout.filterRadius))
      .overlay(RoundedRectangle(cornerRadius: PickLayout.filterRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
      let extra = list.filter.isMore
      Button {
        fieldFocused = false
        showMore(true)
      } label: {
        Text(PickFilter.moreWords(list.filter).uppercased()).font(displayFont(17, relativeTo: .callout))
          .lineLimit(1).truncationMode(.tail)
          .padding(.horizontal, 12)
          .frame(minWidth: TW.touch, maxWidth: max(TW.touch, 0.4 * filtersWidth), minHeight: PickLayout.filter, maxHeight: .infinity)
          .fixedSize(horizontal: true, vertical: false)
          .foregroundStyle(extra ? Color.woodPaper : Color.woodInk)
          .background(extra ? Color.woodInk : HomeLook.white, in: RoundedRectangle(cornerRadius: PickLayout.filterRadius))
          .overlay(
            RoundedRectangle(cornerRadius: PickLayout.filterRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
          .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityLabel(extra ? "\(PickWords.moreFilters), \(list.filter.words)" : PickWords.moreFilters)
      .accessibilityAddTraits(extra ? .isSelected : [])
      .accessibilityIdentifier("pick-filters-more")
    }
    .fixedSize(horizontal: false, vertical: true)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { filtersWidth = $0 }
    .opacity(offline ? 0.45 : 1)
    .disabled(offline)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(gameText("Filters"))
  }

  /// By scene: the nine as picture tiles, three by three; one press picks, and the one
  /// picked wears a marigold ring (the web's `.pick-scene`).
  @ViewBuilder private var sceneTiles: some View {
    if let scenery = model.pitch?.scene.scenery {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: wide ? 9 : 3), spacing: 8) {
        ForEach(PitchListQuery.sceneOrder, id: \.self) { id in
          let on = list.scene == id
          Button {
            list.pick(scene: id)
          } label: {
            VStack(alignment: .leading, spacing: 4) {
              ScenePostcard(scenery: scenery, id: id)
                .aspectRatio(88 / 56, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.woodInk, lineWidth: 2))
                .modifier(PickedRing(on: on, radius: 6))
              Text(SceneID.entry(id).name).font(bodyFont(14, .bold, relativeTo: .footnote))
                .foregroundStyle(Color.woodInk).lineLimit(1).minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.gamePlain)
          .accessibilityLabel(SceneID.entry(id).name)
          .accessibilityAddTraits(on ? .isSelected : [])
          .accessibilityIdentifier("pick-scene-\(id)")
        }
      }
      // room for the ring past the pictures' edges
      .padding(.horizontal, 5).padding(.top, 5)
      .accessibilityIdentifier("pick-scenes")
    }
  }

  // MARK: the rows

  @ViewBuilder private var rowsAndStates: some View {
    if wide { cards } else { rows }
  }

  /// Wide: the Backyard and the rows as cards in a grid that reflows with the width, the
  /// states above it, SHOW 20 MORE and the count under it.
  private var cards: some View {
    let ready = list.state == .ready && !(list.filter == .scene && list.scene == nil)
    let rows = ready ? listed(list.rows.isEmpty ? list.fallback : list.rows) : []
    return VStack(alignment: .leading, spacing: 14) {
      if list.state != .ready {
        states
      } else if ready, list.rows.isEmpty {
        let e = PickEmpty.of(list.filter, q: list.q, scene: list.scene, sceneName: sceneName)
        PickState(title: e.title, text: e.text, id: "pick-empty") {
          if e.make {
            Button(PickWords.newPitch.uppercased()) { model.startPitch() }.buttonStyle(WoodButton(page: true))
          } else if e.code != nil {
            Button(JoinWords.join) { Task { await go() } }.buttonStyle(WoodButton(accent: true))
              .accessibilityIdentifier("pick-code-join")
          }
        }
      }
      if list.showsBackyard || !rows.isEmpty {
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: PickLayout.card, maximum: PickLayout.card * 2), spacing: 16)],
          alignment: .leading, spacing: 16
        ) {
          if list.showsBackyard { BackyardGridCard(model: model) }
          ForEach(rows) { r in
            PitchGridCard(model: model, row: r, filter: list.filter, sceneName: sceneName)
          }
        }
      }
      if ready, !list.rows.isEmpty {
        if list.next != nil {
          Button(action: list.more) {
            Text(PickWords.more.uppercased()).frame(maxWidth: 680)
          }
          .buttonStyle(WoodButton())
          .disabled(list.loadingMore)
          .frame(maxWidth: .infinity)
          .accessibilityIdentifier("pick-more")
        } else if let count = PickEmpty.count(list.filter, list.total ?? list.rows.count, q: list.q) {
          Text(count).helperText().accessibilityIdentifier("pick-count")
        }
      }
    }
  }

  /// Your own Backyard is the first row already.
  private func listed(_ rows: [PitchRow]) -> [PitchRow] {
    guard list.showsBackyard, let own = model.ownBackyard?.code else { return rows }
    return rows.filter { $0.code != own }
  }

  /// A phone's list: each row a white card of its own, 10 pt apart (the web's
  /// `.lk-host .pick-list`).
  private var rows: some View {
    VStack(alignment: .leading, spacing: PickLayout.gap) {
      if list.showsBackyard { BackyardPickRow(model: model, plate: true) }
      switch list.state {
      case .ready:
        ready
      default:
        states
      }
    }
  }

  /// The list's states other than ready: loading, no signal, failed, Near me's ask, a bad
  /// tag, a filter that needs a sign-in.
  @ViewBuilder private var states: some View {
    VStack(alignment: .leading, spacing: 0) {
      switch list.state {
      case .ready:
        EmptyView()
      case .loading:
        Text(PickWords.loading).helperText().padding(.vertical, 14).accessibilityIdentifier("pick-loading")
      case .offline:
        PickState(title: PickWords.offline, text: PickWords.offlineMore, id: "pick-offline") {
          Button(PickWords.tryAgain.uppercased(), action: list.retry).buttonStyle(WoodButton())
        }
      case .failed:
        PickState(title: PickWords.failed, text: PickWords.failedMore, id: "pick-failed") {
          QuietButton(PickWords.tryAgain.uppercased(), action: list.retry)
        }
      case .nearAsk:
        PickState(title: PickWords.nearAsk, text: PickWords.nearAskMore, id: "pick-near-ask") {
          QuietButton(PickWords.tryAgain.uppercased(), action: list.retry)
        }
      case .badTag:
        PickState(title: PickWords.badTag, text: nil, id: "pick-bad-tag") { EmptyView() }
      case .noCode:
        PickState(title: JoinWords.wrong, text: nil, id: "pick-no-code") { EmptyView() }
      case .signedOut:
        let e = PickEmpty.of(list.filter, signedIn: false)
        PickState(title: e.title, text: nil, id: "pick-signed-out") {
          Button(PickWords.signIn.uppercased()) { model.accountSheet = .signIn }.buttonStyle(WoodButton())
            .accessibilityIdentifier("pick-sign-in")
        }
      }
    }
  }

  @ViewBuilder private var ready: some View {
    if list.filter == .scene && list.scene == nil {
      EmptyView()
    } else if list.rows.isEmpty {
      let e = PickEmpty.of(list.filter, q: list.q, scene: list.scene, sceneName: sceneName)
      PickState(title: e.title, text: e.text, id: "pick-empty") {
        if e.make {
          Button(PickWords.newPitch.uppercased()) { model.startPitch() }.buttonStyle(WoodButton(page: true))
        } else if e.code != nil {
          Button(JoinWords.join) { Task { await go() } }.buttonStyle(WoodButton(accent: true))
            .accessibilityIdentifier("pick-code-join")
        }
      }
      ForEach(listed(list.fallback)) { r in
        PitchListRow(model: model, row: r, filter: list.filter, sceneName: sceneName)
      }
    } else {
      ForEach(listed(list.rows)) { r in
        PitchListRow(model: model, row: r, filter: list.filter, sceneName: sceneName)
      }
      if list.next != nil {
        Button(action: list.more) {
          Text(PickWords.more.uppercased()).frame(maxWidth: .infinity)
        }
        .buttonStyle(WoodButton())
        .disabled(list.loadingMore)
        .padding(.top, 4)
        .accessibilityIdentifier("pick-more")
      } else if let count = PickEmpty.count(list.filter, list.total ?? list.rows.count, q: list.q) {
        Text(count).helperText().padding(.top, 2).accessibilityIdentifier("pick-count")
      }
    }
  }

  private func sceneName(_ id: String) -> String { SceneWords.info[id] != nil ? SceneID.entry(id).name : id }

  // MARK: the foot

  private var foot: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .firstTextBaseline) {
        footButtons
        Spacer()
        version
      }
      VStack(alignment: .leading, spacing: 6) {
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .firstTextBaseline) { footButtons }
          VStack(alignment: .leading, spacing: 0) { footButtons }
        }
        version
      }
    }
  }

  @ViewBuilder private var footButtons: some View {
    QuietButton(PickWords.yourGames.uppercased()) { model.push(model.gamesMode.map(HomePage.modeGames) ?? .games) }
      .padding(.leading, -8)  // its words stand at the list's edge
      .accessibilityIdentifier("home-games")
    // Practice is Home's tile, as on the web: the list's foot has YOUR GAMES and the
    // version alone
    if model.offersDisplay {
      // the Apple TV's pitch display on a spare iPad (docs/ONLINE.md "An iPad as the
      // pitch display")
      QuietButton(gameText("PITCH DISPLAY"), action: model.openDisplay)
        .accessibilityHint(DisplayWords.offer)
        .accessibilityIdentifier("home-display")
    }
  }

  @ViewBuilder private var version: some View {
    if let label = model.pitch?.versionLabel {
      // the game's name before the label, as the web's foot has it
      Text(verbatim: "Throwing Wood \(label.text)").font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
        .accessibilityIdentifier("home-version")
    }
  }
}

/// How many Pick a pitch lists are on screen: one, or two for the moment a window changes
/// between a phone's rows and a wide page's cards.
@MainActor enum PickShown {
  static var count = 0
}

/// A row's picture and words: side by side, or at an accessibility text size the picture
/// over the words, so a name never breaks inside a word.
enum PickRowLayout {
  static func of(_ type: DynamicTypeSize) -> AnyLayout {
    type.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
  }
}

/// Pick a pitch's numbers.
enum PickLayout {
  static let side: CGFloat = 18
  /// A wide window's page side and its cards' narrowest width (the web's 260).
  static let wideSide: CGFloat = 26
  static let card: CGFloat = 260
  /// The list's width at most (an iPad, a phone on its side): the board's phone column.
  static let width: CGFloat = 640
  static let picture = CGSize(width: 86, height: 50)
  /// A phone's row in the list (the web's `.lk-host .pick-row`): a 48 pt square of the
  /// scene's picture, the row at least 66 tall, 8 and 10 in, 10 between rows.
  static let square = CGSize(width: 48, height: 48)
  static let row: CGFloat = 66
  static let gap: CGFloat = 10
  /// The joined bar and MORE: 48 tall in all, radius 10; 360 wide beside a wide page's field.
  static let filter: CGFloat = 48
  static let filterRadius: CGFloat = 10
  static let wideFilters: CGFloat = 360
}

/// A marigold ring round the one picked, 3 pt, 2 pt clear of its edge (the web's
/// `outline: 3px solid var(--marigold); outline-offset: 2px`).
struct PickedRing: ViewModifier {
  let on: Bool
  let radius: CGFloat
  var offset: CGFloat = 2
  func body(content: Content) -> some View {
    content.overlay {
      if on {
        RoundedRectangle(cornerRadius: radius + offset + 3).strokeBorder(Color.woodGold, lineWidth: 3)
          .padding(-(offset + 3))
      }
    }
  }
}

/// A phone's row as a card of its own: white in a 2 pt ink line, radius 8.
struct PickRowPlate: ViewModifier {
  var on = true
  func body(content: Content) -> some View {
    if on {
      content
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(minHeight: PickLayout.row)
        .background(HomeLook.white, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: 2))
    } else {
      content.padding(.vertical, 10)
    }
  }
}

/// MORE's card (the web's "More filters"): the filters past the joined bar as pills that
/// wrap, the one picked ink with paper words. A press picks and closes; the round ×, a
/// press beside the card or Escape closes with no change. `done` gets the pick, or nil.
struct MoreFiltersCard: View {
  let picked: PickFilter
  let done: (PickFilter?) -> Void
  var body: some View {
    OverCard(title: PickWords.moreTitle, id: "pick-filters-card", close: { done(nil) }) {
      FlowRow(spacing: 8) {
        ForEach(PickFilter.more) { f in
          let on = picked == f
          Button {
            done(f)
          } label: {
            Text(f.words).font(bodyFont(15, .bold, relativeTo: .callout)).lineLimit(1)
              .padding(.horizontal, 12).frame(minHeight: 44)
              .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
              .background(on ? Color.woodInk : HomeLook.white, in: Capsule())
              .overlay(Capsule().strokeBorder(Color.woodInk, lineWidth: TW.line))
              .contentShape(Rectangle())
          }
          .buttonStyle(.gamePlain)
          .accessibilityAddTraits(on ? .isSelected : [])
          .accessibilityIdentifier("pick-filter-\(f.rawValue)")
        }
      }
    }
  }
}

/// The Backyard as its row and its card show it: Kubb against the bots as last chosen, or
/// the game mode picked on Home (the web's src/main.ts `backyardRow`).
@MainActor private struct HomeBackyard {
  let mode: String?
  let scene: String
  let line: String
  let open: () -> Void
  let play: () -> Void
  init(_ model: GameModel, mode: String?) {
    self.mode = mode
    scene = SceneID.shown(model.selections["scene"])
    if let mode {
      let home = HomeMode(id: mode)
      line = "\(home.place) \u{00B7} \(home.versus(HomeModes.level(mode)))"
      open = { model.showMode(mode) }
      play = open
    } else {
      line = model.lineup.line(sceneName: SceneWords.info[scene] != nil ? SceneID.entry(scene).name : scene)
      open = model.openBackyard
      play = model.playBackyard
    }
  }
}

/// INVITE: onto the player's own Backyard, where friends come by its link.
private struct BackyardInvite: View {
  let model: GameModel
  var body: some View {
    if model.ownBackyard != nil {
      PickAct(words: PickWords.invite, label: "\(PickWords.invite), \(PickWords.backyard)", wood: true, action: model.inviteToBackyard)
        .accessibilityIdentifier("pick-backyard-invite")
    }
  }
}

/// A game mode's place, filling `size`.
private struct ModePlacePicture: View {
  let mode: String
  let size: CGSize
  @Environment(\.displayScale) private var scale
  var body: some View {
    // drawn wide, so a square frame shows the middle of the place and not a tall page's top
    let wide = max(size.width, size.height * 1.5)
    if size.height > 0, let art = HomeArt.scenery(mode, size: CGSize(width: wide * scale, height: size.height * scale)) {
      Image(decorative: art, scale: scale).frame(width: size.width, height: size.height).clipped()
    } else {
      Color.woodMuted.opacity(0.2)
    }
  }
}

/// Your Backyard (the device's own pitch, no signal needed): the scene's picture,
/// "Backyard", "<Scene> · you vs Club Bot", PLAY starting at once with the last lineup;
/// the rest of the row opens the Backyard. Pick a pitch's first row, and a dead link's.
struct BackyardPickRow: View {
  let model: GameModel
  /// In Pick a pitch's list: a white card of its own with the square picture and a wood
  /// PLAY. Elsewhere (a dead link's card) the flat row it was.
  var plate = false
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    // elsewhere than the list it is Kubb's
    let yard = HomeBackyard(model, mode: plate ? model.gamesMode : nil)
    return HStack(spacing: 12) {
      Button(action: yard.open) {
        PickRowLayout.of(type).callAsFunction {
          PitchPicture(model: model, scene: yard.scene, variant: yard.mode, size: plate ? PickLayout.square : PickLayout.picture)
          VStack(alignment: .leading, spacing: 2) {
            Text(PickWords.backyard).font(displayFont(plate ? 20 : 22, relativeTo: .title3)).foregroundStyle(Color.woodInk)
              .lineLimit(1).minimumScaleFactor(0.5)
            Text(yard.line).font(bodyFont(14, relativeTo: .subheadline))
              .foregroundStyle(plate ? Color.woodMuted : Color.woodInk).fixedSize(horizontal: false, vertical: true)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityIdentifier("pick-backyard-open")
      VStack(spacing: 0) {
        PickAct(words: PickWords.play, label: "\(PickWords.play), \(PickWords.backyard)", wood: plate, action: yard.play)
          .accessibilityIdentifier("pick-backyard-play")
        if plate { BackyardInvite(model: model) }
      }
    }
    .modifier(PickRowPlate(on: plate))
    .accessibilityIdentifier("pick-backyard")
  }
}

/// A scene's picture on a row, framed in ink.
struct PitchPicture: View {
  let model: GameModel
  let scene: String
  /// The game mode played there: its place's picture, not a scene's.
  var variant: String?
  var size = PickLayout.picture
  var body: some View {
    // the postcard keeps its own shape (96 by 56) and fills the frame, cut at the sides
    // where the frame is squarer (the web's `object-fit: cover`)
    let wide = max(size.width, size.height * 96 / 56)
    // a pitch's record names a mode's place as its scene while that mode is the game there
    let played = variant ?? PitchClient.modeScenes.first { $0.value == scene }?.key
    Group {
      if let variant = played {
        ModePlacePicture(mode: variant, size: size)
      } else if let scenery = model.pitch?.scene.scenery, SceneWords.info[scene] != nil {
        ScenePostcard(scenery: scenery, id: scene).frame(width: wide, height: wide * 56 / 96)
      } else {
        Color.woodMuted.opacity(0.2)
      }
    }
    .frame(width: size.width, height: size.height)
    .clipShape(RoundedRectangle(cornerRadius: 5))
    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.woodInk, lineWidth: 2))
    .accessibilityHidden(true)
  }
}

/// The rule between rows.
struct PickRule: View {
  var body: some View {
    Rectangle().fill(Color.woodGold.opacity(0.55)).frame(height: 1.5)
  }
}

/// A row's action, JOIN, WATCH or PLAY. In Pick a pitch (`wood`) a small wood button:
/// a 2 pt ink line, radius 8, 36 tall, display capitals at 16 (the web's `.lk-host
/// .pick-act`), inside a full touch target. Elsewhere an underlined display word.
struct PickAct: View {
  let words: String
  let label: String
  var wood = false
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      Group {
        if wood {
          Text(words.uppercased()).font(displayFont(16, relativeTo: .callout))
            .foregroundStyle(Color.woodInk).lineLimit(1).fixedSize()
            .padding(.horizontal, 10).frame(minHeight: 36)
            .background(HomeLook.wood, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: 2))
        } else {
          Text(words.uppercased()).font(displayFont(20, relativeTo: .headline)).underline()
            .foregroundStyle(Color.woodInk).lineLimit(1).fixedSize()
        }
      }
      .frame(minWidth: TW.touch, minHeight: TW.touch)
      .contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityLabel(label)
  }
}

/// A list's state in place of rows: a bold line, a plain one, at most one way on.
struct PickState<Actions: View>: View {
  let title: String
  let text: String?
  let id: String
  @ViewBuilder let actions: () -> Actions
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).font(displayFont(22, relativeTo: .headline)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
      if let text {
        Text(text).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
          .fixedSize(horizontal: false, vertical: true)
      }
      actions().padding(.top, 6)
    }
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(id)
  }
}

/// One pitch: its scene's picture, its name (else the house's, else the tag in a chip)
/// and line, and JOIN, WATCH or a chevron. The row opens the pitch's card; a house pitch
/// has no card, so its row goes in as JOIN does.
struct PitchListRow: View {
  let model: GameModel
  let row: PitchRow
  let filter: PickFilter
  let sceneName: (String) -> String
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    let t = row.title(houseNames: model.houseNames)
    let act = row.action
    HStack(spacing: 12) {
      Button {
        if row.house != nil { model.joinRow(row, watch: false) } else { model.push(.pitch(row.code)) }
      } label: {
        PickRowLayout.of(type).callAsFunction {
          PitchPicture(model: model, scene: row.scene, variant: row.variant, size: PickLayout.square)
          VStack(alignment: .leading, spacing: 2) {
            if t.isTag {
              TagChip(tag: t.text)
            } else {
              Text(t.text).font(displayFont(20, relativeTo: .title3)).foregroundStyle(Color.woodInk)
                .lineLimit(1).minimumScaleFactor(0.5)
            }
            line
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("pick-row-open")
      switch act {
      case .join:
        PickAct(words: PickWords.join, label: "\(PickWords.join), \(t.text)", wood: true) { model.joinRow(row, watch: false) }
          .accessibilityIdentifier("pick-row-join")
      case .watch:
        PickAct(words: PickWords.watch, label: "\(PickWords.watch), \(t.text)", wood: true) { model.joinRow(row, watch: true) }
          .accessibilityIdentifier("pick-row-watch")
      case .open:
        Button {
          model.push(.pitch(row.code))
        } label: {
          Image(systemName: "chevron.right").font(.system(size: 18, weight: .heavy)).foregroundStyle(Color.woodInk)
            .frame(width: TW.touch, height: TW.touch, alignment: .trailing).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(t.text)
        .accessibilityIdentifier("pick-row-card")
      }
    }
    .modifier(PickRowPlate())
    .accessibilityIdentifier("pick-row")
  }

  private var line: some View {
    let parts = row.line(sceneName: sceneName, filter: filter)
    var text = Text("")
    for (i, p) in parts.enumerated() {
      if i > 0 { text = Text("\(text) · ") }
      switch p {
      case .words(let w): text = Text("\(text)\(w)")
      case .pin: text = Text("\(text)\(Image(systemName: "lock.fill")) \(PickWords.pin)")
      }
    }
    return text.font(bodyFont(14, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A tag shown as a title: a mono chip in an ink line.
struct TagChip: View {
  let tag: String
  var body: some View {
    Text(tag).font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(Color.woodInk)
      .padding(.horizontal, 9).padding(.vertical, 5)
      .background(Color.woodField, in: RoundedRectangle(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.woodInk, lineWidth: 2))
  }
}


// MARK: - A wide window's cards

/// A scene's picture across a card, 2:1, framed in ink.
struct CardPicture: View {
  let model: GameModel
  let scene: String
  var variant: String?
  var body: some View {
    Color.woodMuted.opacity(0.2)
      .aspectRatio(2, contentMode: .fit)
      .overlay {
        if let variant {
          GeometryReader { g in ModePlacePicture(mode: variant, size: g.size) }
        } else if let scenery = model.pitch?.scene.scenery, SceneWords.info[scene] != nil {
          ScenePostcard(scenery: scenery, id: scene)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 8))
      .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: 2))
      .accessibilityHidden(true)
  }
}

/// A card's plate: white in a 3 pt ink line with a hard ink shadow (the web's wide
/// `.pick-row`).
struct CardPlate: ViewModifier {
  func body(content: Content) -> some View {
    content
      .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 6)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(HomeLook.white, in: RoundedRectangle(cornerRadius: 12))
      .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(RoundedRectangle(cornerRadius: 12).fill(Color.woodInk).offset(x: 3, y: 3))
  }
}

/// The Backyard as a card: its scene, "Backyard", the lineup's line, PLAY.
struct BackyardGridCard: View {
  let model: GameModel
  var body: some View {
    let yard = HomeBackyard(model, mode: model.gamesMode)
    VStack(alignment: .leading, spacing: 4) {
      Button(action: yard.open) {
        VStack(alignment: .leading, spacing: 10) {
          CardPicture(model: model, scene: yard.scene, variant: yard.mode)
          VStack(alignment: .leading, spacing: 4) {
            Text(PickWords.backyard).font(displayFont(22, relativeTo: .title3)).foregroundStyle(Color.woodInk)
              .lineLimit(1).minimumScaleFactor(0.5)
            Text(yard.line)
              .font(bodyFont(14, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
              .fixedSize(horizontal: false, vertical: true)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("pick-backyard-open")
      Spacer(minLength: 0)
      HStack {
        Spacer()
        BackyardInvite(model: model)
        PickAct(words: PickWords.play, label: "\(PickWords.play), \(PickWords.backyard)", wood: true, action: yard.play)
          .accessibilityIdentifier("pick-backyard-play")
      }
    }
    .modifier(CardPlate())
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pick-backyard")
  }
}

/// One pitch as a card (the web's wide row, PitchRow.card): its scene across the top with
/// LIVE and the score (or WAITING) over it while someone is on, the name (or its tag),
/// the row's line, the facts the line leaves out, and JOIN, WATCH or the chevron. The card
/// opens the pitch's card; a house pitch's goes in, as JOIN does.
struct PitchGridCard: View {
  let model: GameModel
  let row: PitchRow
  let filter: PickFilter
  let sceneName: (String) -> String
  var body: some View {
    let t = row.title(houseNames: model.houseNames)
    let card = row.card(sceneName: sceneName, filter: filter)
    VStack(alignment: .leading, spacing: 4) {
      Button {
        if row.house != nil { model.joinRow(row, watch: false) } else { model.push(.pitch(row.code)) }
      } label: {
        VStack(alignment: .leading, spacing: 10) {
          CardPicture(model: model, scene: row.scene, variant: row.variant)
            .overlay(alignment: .topLeading) {
              if let badge = card.badge { CardBadge(badge: badge).padding(8) }
            }
          VStack(alignment: .leading, spacing: 4) {
            if t.isTag {
              TagChip(tag: t.text)
            } else {
              Text(t.text).font(displayFont(22, relativeTo: .title3)).foregroundStyle(Color.woodInk)
                .lineLimit(1).minimumScaleFactor(0.5)
            }
            Text(row.lineText(sceneName: sceneName, filter: filter).replacingOccurrences(of: PickWords.pin, with: "🔒 " + PickWords.pin))
              .font(bodyFont(14, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
              .fixedSize(horizontal: false, vertical: true)
            if !card.facts.isEmpty {
              Text(card.facts.joined(separator: " · ")).font(bodyFont(14, relativeTo: .subheadline))
                .foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("pick-row-facts")
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("pick-row-open")
      Spacer(minLength: 0)
      HStack {
        Spacer()
        switch row.action {
        case .join:
          PickAct(words: PickWords.join, label: "\(PickWords.join), \(t.text)", wood: true) { model.joinRow(row, watch: false) }
            .accessibilityIdentifier("pick-row-join")
        case .watch:
          PickAct(words: PickWords.watch, label: "\(PickWords.watch), \(t.text)", wood: true) { model.joinRow(row, watch: true) }
            .accessibilityIdentifier("pick-row-watch")
        case .open:
          Button {
            model.push(.pitch(row.code))
          } label: {
            Image(systemName: "chevron.right").font(.system(size: 18, weight: .heavy)).foregroundStyle(Color.woodInk)
              .frame(width: TW.touch, height: TW.touch, alignment: .trailing).contentShape(Rectangle())
          }
          .buttonStyle(.gamePlain)
          .accessibilityLabel(t.text)
          .accessibilityIdentifier("pick-row-card")
        }
      }
    }
    .modifier(CardPlate())
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pick-row")
  }
}

/// LIVE and the score (a red dot on gold), or WAITING on paper.
private struct CardBadge: View {
  let badge: PitchRow.Card.Badge
  var body: some View {
    HStack(spacing: 6) {
      if badge.live { Circle().fill(Color(red: 0xC8 / 255, green: 0x32 / 255, blue: 0x1E / 255)).frame(width: 8, height: 8) }
      Text(badge.words.uppercased())
      if let score = badge.score { Text(score) }
    }
    .font(displayFont(15, relativeTo: .footnote)).foregroundStyle(Color.woodInk)
    .padding(.horizontal, 9).padding(.vertical, 3)
    .background(badge.live ? Color.woodGold : Color.woodPaper, in: Capsule())
    .overlay(Capsule().strokeBorder(Color.woodInk, lineWidth: 2))
  }
}
