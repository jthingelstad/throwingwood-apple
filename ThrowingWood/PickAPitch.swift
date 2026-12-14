import KubbPitch
import KubbRenderer
import SwiftUI

// Pick a pitch, the first screen (Throwing Wood 3.0 polish; the web's src/ui/pick-pitch.js
// and src/site/landing.mjs homeScreen, the Pitches, Filters, Kinds and States boards;
// Jamie, 2026-12-11). The title on one line with your face and name (the profile) or a
// plain "Sign in"; the one field "Name, #tag or code" with NEW PITCH and the gear
// (Settings, every player) beside it; the filters;
// then the list: your Backyard first (All only, nothing typed), then the api's ranked rows
// (`GET pitches/list`, KubbPitch PitchList.swift), never reordered, 20 a page with SHOW 20
// MORE, asked again every 30 s while the first page shows. At the foot YOUR GAMES and the
// version. The pages it opens (a pitch's card, a player, your profile, Settings, Your
// games) are NavigationStack pushes, never sheets (Jamie, 2026-12-11: "you should tap a
// pitch and it would slide left revealing the thing you tapped").

/// A page pushed over Pick a pitch.
enum HomePage: Hashable {
  /// A pitch's card, by its code.
  case pitch(String)
  /// What a tag names (a player's page, a pitch's card, a game), by the tag.
  case tag(String)
  case profile
  case settings
  case games
  /// One game of Your games.
  case game(PlayedGame)
  /// Every pitch of yours (your profile's SEE ALL).
  case yourPitches
  /// Everyone who played on a pitch (the card's SEE ALL).
  case played(PlayedHere)
  /// The emotes' shop (your profile's Emotes row).
  case emotes
}

#if targetEnvironment(simulator)
  @MainActor enum PickReviewOpen { static var done = false }
#endif

/// The first screen, with the pages it pushes.
struct PickHome: View {
  @Bindable var model: GameModel
  var body: some View {
    NavigationStack(path: $model.homePath) {
      PickAPitch(model: model)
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
      case .settings: SettingsPage(model: model)
      case .profile: ProfilePage(model: model)
      case .games: YourGamesPage(model: model)
      case .game(let g): OneGamePage(model: model, game: g)
      case .yourPitches: YourPitchesPage(model: model)
      case .pitch(let code): PitchCardSheet(model: model, code: code, page: true) { model.popPage() }
      case .tag(let tag): TagSheet(model: model, start: tag, page: true) { model.popPage() }
      case .played(let of): PlayedHerePage(model: model, of: of)
      case .emotes: EmoteShopPage(model: model)
      }
    }
    .background(Color.woodPaper.ignoresSafeArea())
    .toolbarBackground(Color.woodPaper, for: .navigationBar)
    .toolbarBackground(.visible, for: .navigationBar)
  }
}

struct PickAPitch: View {
  @Bindable var model: GameModel
  @Environment(\.showingOpening) private var showingOpening
  @State private var list: PickList
  @State private var field = ""
  @FocusState private var fieldFocused: Bool
  /// The field's width: the magnifier shows only where the words still fit beside it.
  @State private var fieldWidth: CGFloat = 400
  @Environment(\.scenePhase) private var phase
  @Environment(\.dynamicTypeSize) private var type

  init(model: GameModel) {
    self.model = model
    _list = State(initialValue: model.pickList)
    // the list keeps its search across a match: the field shows what it searches
    _field = State(initialValue: model.pickList.q)
  }

  private var listOn: Bool { model.isOn(.openGames) }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        head.padding(.bottom, 14)
        // a newer version in the App Store, then versions.json's announcement: quiet lines
        // under the head, never in the way of play (UpdateCards.swift)
        if model.update == .available { HomeUpdateLine(model: model).padding(.bottom, 10) }
        if let text = model.announcement { HomeAnnouncementLine(model: model, text: text).padding(.bottom, 6) }
        if listOn {
          searchRow.padding(.bottom, 12)
          filters.padding(.bottom, 4)
          if list.filter == .scene { sceneTiles.padding(.vertical, 8) }
        } else {
          HStack { newPitch; Spacer(); gear }.padding(.bottom, 12)
        }
        Rectangle().fill(Color.woodInk).frame(height: TW.line)
        if listOn { rowsAndStates } else { BackyardPickRow(model: model); PickRule() }
        foot.padding(.top, 20)
      }
      .accessibilityHidden(showingOpening)
      .padding(.horizontal, PickLayout.side)
      .padding(.top, 8).padding(.bottom, 16)
      .frame(maxWidth: PickLayout.width)
      .frame(maxWidth: .infinity)
    }
    .scrollDismissesKeyboard(.immediately)
    .background(Color.woodPaper.ignoresSafeArea())
    .accessibilityIdentifier("home")
    .onAppear {
      list.level = model.selections["computer"]
      list.setSignedIn(model.account.isOn && model.account.signedIn)
      if listOn { list.start() }
      #if targetEnvironment(simulator)
        // the review pictures: the card (PITCH_CARD_REVIEW) or a player's page
        // (PLAYER_PAGE_REVIEW) pushed once over the list, as a tap would
        if !PickReviewOpen.done {
          PickReviewOpen.done = true
          if let code = PitchCardReview.opened {
            model.push(.pitch(code))
          } else if PlayerPageReview.mode != nil {
            model.push(.tag("#K7QM3RXT"))
          }
        }
      #endif
    }
    .onDisappear { list.stop() }
    .onChange(of: listOn) { _, on in if on { list.start() } else { list.stop() } }
    .onChange(of: model.account.signedIn) { _, on in list.setSignedIn(model.account.isOn && on) }
    .onChange(of: model.account.isOn) { _, on in list.setSignedIn(on && model.account.signedIn) }
    .onChange(of: phase) { _, p in if p == .active { list.resumed() } }
    .onReceive(NotificationCenter.default.publisher(for: NetworkPath.online).receive(on: RunLoop.main)) { _ in
      if listOn && list.state == .offline { list.retry() }
    }
  }

  // MARK: the head

  /// Two rows (Jamie, 2026-12-11: "Only "New Pitch" would be a button… put "New Pitch" as
  /// a button to the right of the search box… Settings could go there too and leave the
  /// profile by itself at the top"): the title with your face and name, plain, or a plain
  /// "Sign in"; then the field, NEW PITCH (the one boxed button) and a plain gear. At an
  /// accessibility text size the profile goes under the title and the buttons under the field.
  private var head: some View {
    Group {
      if type.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 10) {
          title
          PickAccount(model: model)
        }
      } else {
        // the title gives way (it shrinks, on one line) before the profile does
        HStack(alignment: .center, spacing: 8) {
          title.layoutPriority(-1)
          Spacer(minLength: 0)
          PickAccount(model: model)
        }
      }
    }
    .padding(.top, 6)
  }

  private var newPitch: some View {
    Button {
      model.startPitch()
    } label: {
      Text(PickWords.newPitch.uppercased()).font(displayFont(17, relativeTo: .callout))
    }
    .buttonStyle(WoodButton(side: 8))
    .fixedSize()
    .accessibilityIdentifier("pick-new")
  }

  /// The gear, plain: no box, the full touch target.
  private var gear: some View {
    Button(action: model.openSettings) {
      Image(systemName: "gearshape.fill").font(.system(size: 24, weight: .semibold))
        .foregroundStyle(Color.woodInk)
        .frame(width: 44, height: TW.touch)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(SettingsWords.title)
    .accessibilityIdentifier("home-settings")
  }

  /// The field, then NEW PITCH and the gear beside it (under it at an accessibility size).
  private var searchRow: some View {
    Group {
      if type.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 10) {
          fieldBox
          HStack(spacing: 8) { newPitch; gear }
        }
      } else {
        HStack(spacing: 6) {
          fieldBox
          newPitch
          gear
        }
      }
    }
  }

  private var title: some View {
    Text(PickWords.title).font(displayFont(30, relativeTo: .largeTitle)).foregroundStyle(Color.woodInk)
      .lineLimit(1).minimumScaleFactor(0.5)
      .accessibilityAddTraits(.isHeader)
      .accessibilityIdentifier("pick-title")
  }

  // MARK: the field and the filters

  private var offline: Bool { list.state == .offline }

  private var fieldBox: some View {
    HStack(spacing: 8) {
      if fieldWidth >= 200 || type.isAccessibilitySize {
        Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .bold)).accessibilityHidden(true)
      }
      TextField(PickWords.field, text: $field)
        .font(bodyFont(16, relativeTo: .body))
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
        .accessibilityLabel("Clear")
      }
    }
    .foregroundStyle(Color.woodInk)
    .padding(.horizontal, 10)
    .frame(minHeight: TW.touch)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { fieldWidth = $0 }
    .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.controlRadius))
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

  private var filters: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(PickFilter.allCases) { f in
          let on = list.filter == f
          Button {
            list.press(f)
          } label: {
            Text(f.words).font(bodyFont(16, .semibold, relativeTo: .callout)).lineLimit(1)
              .padding(.horizontal, 14).frame(minHeight: 40)
              .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
              .background(on ? Color.woodInk : Color.woodPaper, in: Capsule())
              .overlay(Capsule().strokeBorder(Color.woodInk, lineWidth: 2))
              .frame(minHeight: TW.touch)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(on ? .isSelected : [])
          .accessibilityIdentifier("pick-filter-\(f.rawValue)")
        }
      }
      .padding(.vertical, 2)
    }
    .opacity(offline ? 0.45 : 1)
    .disabled(offline)
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Filters")
  }

  /// By scene: the nine as picture tiles, three by three; one press picks.
  @ViewBuilder private var sceneTiles: some View {
    if let scenery = model.pitch?.scene.scenery {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
        ForEach(PitchListQuery.sceneOrder, id: \.self) { id in
          let on = list.scene == id
          Button {
            list.pick(scene: id)
          } label: {
            VStack(spacing: 4) {
              ScenePostcard(scenery: scenery, id: id)
                .aspectRatio(96 / 56, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                  RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: on ? TW.line : 1.5))
              Text(SceneID.entry(id).name).font(bodyFont(14, .semibold, relativeTo: .footnote))
                .foregroundStyle(Color.woodInk).lineLimit(1).minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel(SceneID.entry(id).name)
          .accessibilityAddTraits(on ? .isSelected : [])
          .accessibilityIdentifier("pick-scene-\(id)")
        }
      }
    }
  }

  // MARK: the rows

  @ViewBuilder private var rowsAndStates: some View {
    VStack(alignment: .leading, spacing: 0) {
      if list.showsBackyard { BackyardPickRow(model: model); PickRule() }
      switch list.state {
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
      case .signedOut:
        let e = PickEmpty.of(list.filter, signedIn: false)
        PickState(title: e.title, text: nil, id: "pick-signed-out") {
          Button(PickWords.signIn.uppercased()) { model.accountSheet = .signIn }.buttonStyle(WoodButton())
            .accessibilityIdentifier("pick-sign-in")
        }
      case .ready:
        ready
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
          Button(PickWords.newPitch.uppercased()) { model.startPitch() }.buttonStyle(WoodButton())
        }
      }
      ForEach(list.fallback) { r in
        PitchListRow(model: model, row: r, filter: list.filter, sceneName: sceneName)
        PickRule()
      }
    } else {
      ForEach(list.rows) { r in
        PitchListRow(model: model, row: r, filter: list.filter, sceneName: sceneName)
        PickRule()
      }
      if list.next != nil {
        Button(action: list.more) {
          Text(PickWords.more.uppercased()).frame(maxWidth: .infinity)
        }
        .buttonStyle(WoodButton())
        .disabled(list.loadingMore)
        .padding(.top, 14)
        .accessibilityIdentifier("pick-more")
      } else if let count = PickEmpty.count(list.filter, list.total ?? list.rows.count, q: list.q) {
        Text(count).helperText().padding(.top, 12).accessibilityIdentifier("pick-count")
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
    QuietButton(PickWords.yourGames.uppercased()) { model.push(.games) }
      .accessibilityIdentifier("home-games")
    // the practice pitch, where nothing counts (the web's is /practice/ on its landing)
    QuietButton("PRACTICE", action: model.openPractice)
      .accessibilityIdentifier("home-practice")
    if model.offersDisplay {
      // the Apple TV's pitch display on a spare iPad (docs/ONLINE.md "An iPad as the
      // pitch display")
      QuietButton("PITCH DISPLAY", action: model.openDisplay)
        .accessibilityHint(DisplayWords.offer)
        .accessibilityIdentifier("home-display")
    }
  }

  @ViewBuilder private var version: some View {
    if let label = model.pitch?.versionLabel {
      Text(label.text).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
        .accessibilityLabel("Throwing Wood \(label.text)")
        .accessibilityIdentifier("home-version")
    }
  }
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
  /// The list's width at most (an iPad, a phone on its side): the board's phone column.
  static let width: CGFloat = 640
  static let picture = CGSize(width: 86, height: 50)
}

/// Your Backyard (the device's own pitch, no signal needed): the scene's picture,
/// "Backyard", "<Scene> · you vs Club Bot", PLAY starting at once with the last lineup;
/// the rest of the row opens the Backyard. Pick a pitch's first row, and a dead link's.
struct BackyardPickRow: View {
  let model: GameModel
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    let scene = SceneID.shown(model.selections["scene"])
    let yard = model.lineup
    return HStack(spacing: 12) {
      Button(action: model.openBackyard) {
        PickRowLayout.of(type).callAsFunction {
          PitchPicture(model: model, scene: scene)
          VStack(alignment: .leading, spacing: 2) {
            Text(PickWords.backyard).font(displayFont(22, relativeTo: .title3)).foregroundStyle(Color.woodInk)
              .lineLimit(1).minimumScaleFactor(0.5)
            Text(yard.line(sceneName: SceneWords.info[scene] != nil ? SceneID.entry(scene).name : scene)).font(bodyFont(14, relativeTo: .subheadline))
              .foregroundStyle(Color.woodInk).fixedSize(horizontal: false, vertical: true)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("pick-backyard-open")
      PickAct(words: PickWords.play, label: "\(PickWords.play), \(PickWords.backyard)", action: model.playBackyard)
        .accessibilityIdentifier("pick-backyard-play")
    }
    .padding(.vertical, 10)
    .accessibilityIdentifier("pick-backyard")
  }
}

/// A scene's picture on a row, framed in ink.
struct PitchPicture: View {
  let model: GameModel
  let scene: String
  var size = PickLayout.picture
  var body: some View {
    Group {
      if let scenery = model.pitch?.scene.scenery, SceneWords.info[scene] != nil {
        ScenePostcard(scenery: scenery, id: scene)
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

/// A row's action: JOIN, WATCH or PLAY, an underlined display word at the right.
struct PickAct: View {
  let words: String
  let label: String
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      Text(words.uppercased()).font(displayFont(20, relativeTo: .headline)).underline()
        .foregroundStyle(Color.woodInk).lineLimit(1).fixedSize()
        .frame(minWidth: TW.touch, minHeight: TW.touch)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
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
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(displayFont(20, relativeTo: .headline)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
      if let text {
        Text(text).font(bodyFont(16, relativeTo: .body)).foregroundStyle(Color.woodInk)
          .fixedSize(horizontal: false, vertical: true)
      }
      actions()
    }
    .padding(.vertical, 14)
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
          PitchPicture(model: model, scene: row.scene)
          VStack(alignment: .leading, spacing: 3) {
            if t.isTag {
              TagChip(tag: t.text)
            } else {
              Text(t.text).font(displayFont(22, relativeTo: .title3)).foregroundStyle(Color.woodInk)
                .lineLimit(1).minimumScaleFactor(0.5)
            }
            line
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("pick-row-open")
      switch act {
      case .join:
        PickAct(words: PickWords.join, label: "\(PickWords.join), \(t.text)") { model.joinRow(row, watch: false) }
          .accessibilityIdentifier("pick-row-join")
      case .watch:
        PickAct(words: PickWords.watch, label: "\(PickWords.watch), \(t.text)") { model.joinRow(row, watch: true) }
          .accessibilityIdentifier("pick-row-watch")
      case .open:
        Button {
          model.push(.pitch(row.code))
        } label: {
          Image(systemName: "chevron.right").font(.system(size: 18, weight: .heavy)).foregroundStyle(Color.woodInk)
            .frame(width: TW.touch, height: TW.touch).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.text)
        .accessibilityIdentifier("pick-row-card")
      }
    }
    .padding(.vertical, 10)
    .accessibilityIdentifier("pick-row")
  }

  private var line: some View {
    let parts = row.line(sceneName: sceneName, filter: filter)
    var text = Text("")
    for (i, p) in parts.enumerated() {
      if i > 0 { text = text + Text(" · ") }
      switch p {
      case .words(let w): text = text + Text(w)
      case .pin: text = text + Text(Image(systemName: "lock.fill")) + Text(" " + PickWords.pin)
      }
    }
    return text.font(bodyFont(14, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A tag shown as a title: a mono chip in an ink line.
struct TagChip: View {
  let tag: String
  var body: some View {
    Text(tag).font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(Color.woodInk)
      .padding(.horizontal, 7).padding(.vertical, 2)
      .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.woodInk, lineWidth: 2))
  }
}

/// Your face and full name (signed in), opening Your profile, or a plain "Sign in" (signed
/// out), alone at the head's right, with no box. Nothing while accounts are off.
struct PickAccount: View {
  let model: GameModel
  var body: some View {
    let store = model.account
    if store.isOn, store.checked || store.signedIn {
      if store.signedIn {
        Button {
          model.push(.profile)
        } label: {
          HStack(spacing: 8) {
            AvatarPicture(king: store.account?.card?.king, size: 36)
            if let name = store.account?.card?.name {
              Text(name).font(bodyFont(17, .bold, relativeTo: .callout))
                .lineLimit(1).minimumScaleFactor(0.8)
            }
          }
          .foregroundStyle(Color.woodInk)
          .frame(minHeight: TW.touch)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.account?.card.map { "Your profile, \($0.name)" } ?? "Your profile")
        .accessibilityIdentifier("home-account")
      } else {
        Button {
          model.accountSheet = .signIn
        } label: {
          Text(PickWords.signIn).font(bodyFont(17, .bold, relativeTo: .callout))
            .foregroundStyle(Color.woodInk)
            .frame(minHeight: TW.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Optional. Keeps your profile.")
        .accessibilityIdentifier("home-signin")
      }
    }
  }
}
