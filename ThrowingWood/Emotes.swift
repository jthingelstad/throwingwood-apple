import KubbPitch
import KubbRenderer
import SwiftUI

// Emotes (3.0; Jamie, 2026-12-14: they replace HOLLER): the web's src/ui/emotes.js and
// src/net/pitch.js "emotes", docs/EMOTES.md. A signed-in player has the Emotes button
// where HOLLER stood, nearly anytime (Jamie, 2026-12-14: "I should be able to send emotes
// pretty much anytime in the game"): through their own aim and throw, on a pitch through
// the match and its end card, and in a match on this device alone (solo against bots, a
// Backyard game, practice), where an emote plays here only. It opens the picker (the eight
// favorites, 4 by 2, in a small panel by the button), and a tap sends one. Every emote plays at its place
// over the pitch (EmotePlaces.swift, shared with the Apple TV). Your profile has the
// Emotes page (the Collection, where the favorites are chosen, and the Shop, bought with
// chips; eight free) and every profile and pitch card the three most used. Every emote in
// a list sits on the catalog's tail-free bubble in its tier's outline (`EmoteTileArt`),
// never bare. The catalog and its art are the site's, read at run time (`EmoteStore`):
// nothing is bundled, so a new emote needs no App Store build. Shown while
// `social.emotes` is on, or for an account the chips answer marks `preview`; with them
// shown HOLLER is gone everywhere.

extension GameModel {
  /// Emotes are shown (the web's `emotesOn`): pitches and accounts on, and emotes'
  /// switch, or this account's preview.
  var emotesShown: Bool {
    socialOn(.pitches) && socialOn(.accounts) && (socialOn(.emotes) || emotesPreview)
  }

  /// The pitch's emotes, this device's own match's with no pitch, or the review
  /// pictures'. A shared match opened by its code (watched from its kept replay) has none.
  var emotes: PitchEmotes? {
    #if targetEnvironment(simulator)
      if let reviewEmotes { return reviewEmotes }
    #endif
    if let online { return online.emotes }
    return sealed == nil ? localEmotes : nil
  }

  /// The Emotes button may show (the web's `mayEmote`; the review pictures' always).
  /// Never hidden for this device's own aim: a tap on it or in the picker is not a touch
  /// on the pitch, so it never starts, moves or lets go a throw.
  var emoteMay: Bool {
    #if targetEnvironment(simulator)
      if reviewEmotes != nil { return true }
    #endif
    return emotes?.may == true
  }

  /// Where this device's own emotes play with no pitch: the near place while a solo
  /// match, a Backyard game or a practice is open (its menu and cards over it included);
  /// none on a pitch, a shared match or away from a match, so what plays goes.
  func syncLocalEmotes() {
    let mine = online == nil && sealed == nil && inMatch
    let place: EmotePlace? = mine ? .near : nil
    if localEmotes.local != place { localEmotes.local = place }
    if !mine, localEmotes.on, online == nil { emoteOpen = false }
  }

  /// The local emotes read the account's emotes, play their sounds with SOUND and send
  /// nothing (made once, with the model).
  func wireLocalEmotes() {
    let emotes = localEmotes
    emotes.loadMine = { [weak self] in
      guard let self, account.isOn, account.signedIn else { return nil }
      #if targetEnvironment(simulator)
        if let review = EmoteReview.mine() { return review }
      #endif
      return try await EmotesCalls(send: account.api.sendCall).mine()
    }
    emotes.signedIn = { [weak self] in self.map { $0.account.isOn && $0.account.signedIn } ?? false }
    emotes.soundOn = { [weak self] in self?.feedback.emoteSound == true }
    emotes.soundOut = { [weak self] cue in self?.feedback.emote(cue) }
    emotes.turn(emotesShown)
  }

  /// The switch, the preview or the pitch changed: the pitch's emotes on or off, HOLLER
  /// the other way round.
  func syncEmotes() {
    let on = emotesShown
    online?.emotes.turn(on)
    localEmotes.turn(on)
    online?.hollersOn = hollerOn && hollers && !on
    if on { hollerOpen = false }
    if emotes?.on != true { emoteOpen = false }
  }

  /// What the chips answer says of the preview (nil: signed out).
  func noteEmotesPreview(_ chips: MyChips?) {
    guard EmotePreview.note(chips) else { return }
    emotesPreview = EmotePreview.on()
    syncEmotes()
  }

  /// A new pitch: its emotes read the account's through the api, then follow the switch.
  /// With the switch off a signed-in player's chips are asked, for the preview (the
  /// web's `learnPreview`).
  func wireEmotes(_ pitch: OnlinePitch) {
    pitch.emotes.loadMine = { [weak self] in
      guard let self, account.isOn, account.signedIn else { return nil }
      return try await EmotesCalls(send: account.api.sendCall).mine()
    }
    // their sounds go with SOUND, on the pitch's audio (docs/FEEL.md "Emotes")
    pitch.emotes.soundOn = { [weak self] in self?.feedback.emoteSound == true }
    pitch.emotes.soundOut = { [weak self] cue in self?.feedback.emote(cue) }
    pitch.emotes.turn(emotesShown)
    learnEmotesPreview()
  }

  func learnEmotesPreview() {
    guard socialOn(.pitches), socialOn(.accounts), !socialOn(.emotes), chipsAsked,
      account.isOn, account.signedIn
    else { return }
    Task { [weak self] in
      guard let self else { return }
      // a failure keeps what was remembered
      guard let chips = try? await ChipsCalls(send: account.api.sendCall).mine() else { return }
      noteEmotesPreview(chips)
    }
  }

  /// Signed in, out or as another: the pitch drops the account's emotes and asks again;
  /// signing out forgets the preview.
  func emotesAccountChanged(signedIn: Bool) {
    online?.emotes.accountChanged()
    localEmotes.accountChanged()
    if !signedIn { noteEmotesPreview(nil) } else { learnEmotesPreview() }
  }

  /// The account's emotes for the shop.
  var emotesCalls: EmotesCalls { EmotesCalls(send: account.api.sendCall) }

  /// Favorites saved in the shop: every picker takes them, the pitch's and this device's
  /// own, so leaving a pitch for solo or practice never shows the old ones (Codex on #287).
  func emotesFavSaved(_ mine: MyEmotes) {
    online?.emotes.favSaved(mine)
    localEmotes.favSaved(mine)
    #if targetEnvironment(simulator)
      reviewEmotes?.favSaved(mine)
    #endif
  }

  /// A purchase: the pitch's card renewed with it, and this device's own picker reads the
  /// account again.
  func emotesBought() {
    online?.emotes.bought()
    localEmotes.bought()
    #if targetEnvironment(simulator)
      reviewEmotes?.bought()
    #endif
  }
}

// MARK: - Over a match

/// The emotes over a match, a practice or an end card: each at its place, and the picker
/// while it is open and this device may send (`open`: nothing stands in its way).
struct EmoteLayer: View {
  let model: GameModel
  let emotes: PitchEmotes
  var open = true
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    EmotePlacesView(
      emotes: emotes,
      spots: .phone(size: screen.size, safe: screen.safe, upright: !screen.wide, headerBottom: model.headerBottom)
    )
    .accessibilitySortPriority(4)
    if open, model.emoteOpen, model.emoteMay {
      EmotePicker(model: model, emotes: emotes).accessibilitySortPriority(30)
    }
  }
}

// MARK: - The button

/// The Emotes button (the web's `.emote-btn`): the catalog's button art on a plain
/// plate, 52 by 48. For 2 s after a send it rests, dimmed with a ring running out.
struct EmoteButton: View {
  let model: GameModel
  let emotes: PitchEmotes
  /// The throw tray's: 56 round on paper (the web's .look-on .emote-btn).
  var round = false
  /// Counted when a rest ends, so the button is drawn again then.
  @State private var rested = 0
  var body: some View {
    let _ = rested
    let resting = emotes.resting()
    Button {
      guard !emotes.resting() else { return }
      model.emoteOpen = true
    } label: {
      let art = EmoteArt(url: emotes.store.catalog?.button.url ?? PitchEndpoints.site.appending(path: "art/emotes/button.png"))
      if round {
        art.frame(width: 40, height: 36)
          .frame(width: 56, height: 56)
          .background(Circle().fill(Color.woodPaper))
          .overlay { if resting { EmoteRestRing(until: emotes.restUntil, round: true) } }
          .opacity(resting ? 0.45 : 1)
          .contentShape(Circle())
      } else {
        art.frame(width: 40, height: 36)
          .frame(width: 52, height: TW.touch)
          .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.controlRadius))
          .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
          .background(
            RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.black.opacity(0.25)).offset(y: 2))
          .overlay { if resting { EmoteRestRing(until: emotes.restUntil) } }
          .opacity(resting ? 0.45 : 1)
          .contentShape(Rectangle())
      }
    }
    .buttonStyle(.plain)
    // quiet while the ring runs, POWER and RELEASE (the web's .look-swing .emote-bar)
    .opacity(model.throwStep != nil ? EmoteTune.swingDim : 1)
    .accessibilityLabel(EmoteWords.button)
    .accessibilityIdentifier("emote-button")
    // the picker opens by it
    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
      if model.emoteButtonFrame != $0 { model.emoteButtonFrame = $0 }
    }
    // the rest ends on its own: drawn again when it does
    .task(id: emotes.restUntil) {
      let left = emotes.restUntil - OnlinePitch.now()
      guard left > 0 else { return }
      try? await Task.sleep(for: .milliseconds(left + 20))
      rested += 1
    }
  }
}

/// The rest's ring: 28% ink sweeping out over the 2 s (the web's conic gradient).
private struct EmoteRestRing: View {
  let until: Int
  var round = false
  var body: some View {
    TimelineView(.animation) { _ in
      let left = Double(max(0, until - OnlinePitch.now())) / Double(EmoteTune.cooldownMs)
      RoundedRectangle(cornerRadius: round ? 28 : TW.controlRadius)
        .fill(Color.black.opacity(0.28))
        .mask(PieMask(fraction: left))
    }
    .allowsHitTesting(false)
  }
  private struct PieMask: Shape {
    var fraction: Double
    func path(in r: CGRect) -> Path {
      var p = Path()
      let c = CGPoint(x: r.midX, y: r.midY)
      p.move(to: c)
      p.addArc(
        center: c, radius: hypot(r.width, r.height), startAngle: .degrees(-90),
        endAngle: .degrees(-90 + 360 * fraction), clockwise: false)
      p.closeSubpath()
      return p
    }
  }
}

// MARK: - A tile

/// How a list draws an emote (the web's `emoteArt` and game.css ".emote-art"): the
/// catalog's tail-free bubble in the emote's tier's outline, the still over it, both in
/// one 164 by 124 box. The bubble stands at the artboard's left ((16, 28), 80 by 68), so
/// the box is drawn 1.15 times its cell and moved to put the bubble's middle (56, 62) on
/// the cell's: the bubble fills the cell, and what pops out of it stops short of the next
/// one's. The band around a grid clips what reaches its edge.
enum EmoteLook {
  /// The web's `--grass`, the band under every grid.
  static let grass = Color(red: 0x4f / 255, green: 0x9a / 255, blue: 0x3b / 255)
  static let ratio: CGFloat = 164 / 124
  static let scale: CGFloat = 1.15
  /// The bubble's middle on the artboard.
  static let middle = CGPoint(x: 56, y: 62)
  /// An empty favorite's place is the bubble at 35%; a price the balance cannot pay at 45%.
  static let emptyPlace = 0.35
  static let short = 0.45
}

/// One emote on its bubble (or, with none, an empty place's bubble), filling its width.
/// Takes no touch: the cell around it does.
struct EmoteTileArt: View {
  let emote: Emote?
  let cat: EmoteCatalog?
  var store: EmoteStore = .shared
  var body: some View {
    Color.clear
      .aspectRatio(EmoteLook.ratio, contentMode: .fit)
      .overlay {
        GeometryReader { g in
          let w = g.size.width, h = g.size.height, k = EmoteLook.scale
          ZStack {
            EmoteArt(url: cat?.listShell(for: emote), store: store)
            if let emote { EmoteArt(url: emote.still, store: store) }
          }
          .frame(width: w * k, height: h * k)
          .offset(x: w / 2 - EmoteLook.middle.x / 164 * w * k, y: h / 2 - h * k / 2)
        }
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}

/// A tile pressed: pushed in a little (the web's `.emote-tile:active`).
private struct EmotePress: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .offset(x: configuration.isPressed ? 1 : 0, y: configuration.isPressed ? 2 : 0)
  }
}

/// Rows of `across`, each cell the same width; a short last row keeps its cells' width.
private struct EmoteRows<Cell: View>: View {
  let ids: [String]
  let across: Int
  var hGap: CGFloat = 4
  var vGap: CGFloat = 6
  @ViewBuilder let cell: (String) -> Cell
  var body: some View {
    let rows = stride(from: 0, to: ids.count, by: across).map { Array(ids[$0..<min($0 + across, ids.count)]) }
    VStack(spacing: vGap) {
      ForEach(rows, id: \.self) { row in
        HStack(alignment: .top, spacing: hGap) {
          ForEach(0..<across, id: \.self) { i in
            if i < row.count {
              cell(row[i]).frame(maxWidth: .infinity)
            } else {
              Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            }
          }
        }
      }
    }
  }
}

// MARK: - The picker

/// The picker (the web's `.emote-pop`): a small grass panel under the Emotes button, at
/// its left, or above it when there is no room below, kept on the screen. The eight
/// favorites, 4 by 2, and nothing else: one tap sends that emote and closes it; a tap
/// anywhere else closes it and goes no further (never a throw).
struct EmotePicker: View {
  let model: GameModel
  let emotes: PitchEmotes
  @Environment(\.screenGeometry) private var screen

  /// The panel's width (`min(352px, 100vw - 24px)`), its inset (3 pt line, 8 pt inside)
  /// and the gap between tiles.
  static let most: CGFloat = 352
  static let inset: CGFloat = TW.line + 8
  static let gap: CGFloat = 4

  /// The panel's size in a screen this wide, less its safe sides.
  static func size(width: CGFloat, count: Int) -> CGSize {
    let w = min(most, width - 24)
    let tile = (w - 2 * inset - 3 * gap) / 4
    // as tall as its rows (the web's grid): one row for up to four favorites
    let rows = CGFloat(max(1, (count + 3) / 4))
    return CGSize(width: w, height: rows * tile / EmoteLook.ratio + (rows - 1) * gap + 2 * inset)
  }

  /// Where the panel's top left stands (screen points): under the button at its left,
  /// above it when it would leave the screen's foot, 6 pt from every edge.
  static func origin(button: CGRect?, panel: CGSize, screen: CGSize, safe: ScreenInsets) -> CGPoint {
    let gap: CGFloat = 6
    guard let b = button else { return CGPoint(x: safe.left + 12, y: safe.top + 140) }
    let x = max(safe.left + gap, min(b.minX, screen.width - safe.right - panel.width - gap))
    var y = b.maxY + gap
    if y + panel.height > screen.height - safe.bottom - gap { y = max(safe.top + gap, b.minY - panel.height - gap) }
    return CGPoint(x: x, y: y)
  }

  var body: some View {
    let size = screen.size, safe = screen.safe
    let panel = Self.size(width: size.width - safe.left - safe.right, count: emotes.picker.count)
    let cat = emotes.store.catalog
    GeometryReader { g in
      let here = g.frame(in: .global).origin
      let button = model.emoteButtonFrame.map { $0.offsetBy(dx: -here.x, dy: -here.y) }
      let at = Self.origin(button: button, panel: panel, screen: g.size, safe: safe)
      ZStack(alignment: .topLeading) {
        // see-through over the pitch: a tap outside the panel closes it
        Color.clear.contentShape(Rectangle())
          .onTapGesture { model.emoteOpen = false }
          .accessibilityHidden(true)
        EmoteRows(ids: emotes.picker, across: 4, hGap: Self.gap, vGap: Self.gap) { id in tile(id, cat) }
          .padding(Self.inset)
          .frame(width: panel.width, height: panel.height, alignment: .top)
          .background(EmoteLook.grass)
          .clipShape(RoundedRectangle(cornerRadius: 14))
          .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.woodInk, lineWidth: TW.line))
          .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.25)).offset(y: 3))
          .offset(x: at.x, y: at.y)
          .accessibilityElement(children: .contain)
          .accessibilityLabel(EmoteWords.title)
          .accessibilityAddTraits(.isModal)
          .accessibilityAction(.escape) { model.emoteOpen = false }
          .accessibilityIdentifier("emote-picker")
          .transition(.opacity)
      }
    }
    .ignoresSafeArea()
    // the catalog asked for (once in five minutes) when the picker opens
    .task { await emotes.store.load() }
  }

  private func tile(_ id: String, _ cat: EmoteCatalog?) -> some View {
    let e = cat?.emote(id)
    return Button {
      model.emoteOpen = false
      emotes.send(id)
    } label: {
      EmoteTileArt(emote: e, cat: cat, store: emotes.store).contentShape(Rectangle())
    }
    .buttonStyle(EmotePress())
    .accessibilityLabel(e?.name ?? id)
    .accessibilityIdentifier("emote-tile-\(id)")
  }
}

// MARK: - The shop

/// Your profile's row to the shop (the web's `shopRow`): the button's art, "Emotes", the
/// chevron.
struct EmoteShopRow: View {
  let model: GameModel
  var body: some View {
    Button {
      model.push(.emotes)
    } label: {
      HStack(spacing: 12) {
        EmoteArt(url: EmoteStore.shared.catalog?.button.url ?? PitchEndpoints.site.appending(path: "art/emotes/button.png"))
          .frame(width: 40, height: 36)
        Text(EmoteWords.shopRow).font(bodyFont(17, .bold)).foregroundStyle(Color.woodInk)
          .frame(maxWidth: .infinity, alignment: .leading)
        Image(systemName: "chevron.right").font(.system(size: 16, weight: .heavy)).foregroundStyle(Color.woodInk)
          .accessibilityHidden(true)
      }
      .frame(minHeight: TW.touch)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("account-emotes-open")
    .task { await EmoteStore.shared.load() }
  }
}

/// The Emotes page (the web's `openEmoteShop`), pushed from your profile: the balance and
/// two tabs at the top, Collection and Shop, and one line for what was said.
/// Collection: the favorites (eight places, 4 across, the empty ones faded), then every
/// other emote owned; a tap puts one in or takes it out (at most eight, the newest last,
/// never none), saved at once. Shop: every emote not owned, by tier then flags, cards 3
/// across with their price; a tap asks once to buy it.
struct EmoteShopPage: View {
  let model: GameModel
  private let store = EmoteStore.shared
  @State private var cat: EmoteCatalog?
  /// The api's answer, with this page's favorites.
  @State private var mine: MyEmotes?
  @State private var tab = EmoteTab.collection
  @State private var said = ""
  /// The newest favorites not yet saved; saves go one at a time, each sending the newest.
  @State private var wantFav: [String]?
  @State private var saving = false
  @State private var buying: Emote?

  enum EmoteTab: Hashable { case collection, market }

  var body: some View {
    VStack(spacing: 0) {
      head
      ScrollViewReader { reader in
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 0).id("top")
            if let cat, let mine {
              switch tab {
              case .collection: collection(cat, mine)
              case .market: market(cat, mine)
              }
            } else {
              Text(EmoteWords.loading).helperText().padding(.top, 12)
            }
          }
          .padding(.horizontal, 18)
          .padding(.top, 8)
          .padding(.bottom, 24)
          .frame(maxWidth: PickLayout.width, alignment: .leading)
          .frame(maxWidth: .infinity)
        }
        // another tab starts at its top
        .onChange(of: tab) { _, _ in reader.scrollTo("top", anchor: .top) }
      }
    }
    .background(Color.woodPaper.ignoresSafeArea())
    .navigationTitle(EmoteWords.title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(Color.woodHeader, for: .navigationBar)
    .accessibilityIdentifier("emote-shop")
    .overlay {
      if let e = buying {
        EmoteBuyCard(
          emote: e, price: mine?.prices.of(e) ?? 0,
          buy: { try await buy(e) }, cancel: { buying = nil })
      }
    }
    .onChange(of: model.account.signedIn) { _, now in
      if !now, model.homePath.last == .emotes { model.popPage() }
    }
    .task {
      async let c = store.load()
      async let m = Self.loadMine(model)
      do {
        let (gotCat, gotMine) = try await (c, m)
        cat = gotCat
        mine = gotMine
        if gotCat == nil || gotMine == nil { said = EmoteWords.failed }
      } catch {
        cat = await c
        said = EmoteWords.failed
      }
      #if targetEnvironment(simulator)
        EmoteReview.page(tab: &tab, buying: &buying, said: &said, cat: cat, mine: mine)
      #endif
    }
  }

  /// The head (the web's `.emote-shop-top`): the balance with the chip, the tabs, and the
  /// line for what was said, on the band.
  private var head: some View {
    VStack(alignment: .leading, spacing: 8) {
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .center, spacing: 12) {
          balance
          Spacer(minLength: 8)
          tabs
        }
        VStack(alignment: .leading, spacing: 8) {
          balance
          tabs
        }
      }
      AccountStatus(text: said).font(bodyFont(15, .bold, relativeTo: .callout))
        .accessibilityIdentifier("emote-shop-said")
    }
    .padding(.horizontal, 18)
    .padding(.top, 6)
    .padding(.bottom, 12)
    .frame(maxWidth: PickLayout.width, alignment: .leading)
    .frame(maxWidth: .infinity)
    .background(Color.woodHeader)
  }

  @ViewBuilder private var balance: some View {
    if let mine {
      HStack(spacing: 8) {
        EmoteArt(url: cat?.chipCounter, store: store).frame(width: 30, height: 30)
        Text(EmoteWords.balance(mine.balance)).font(displayFont(30, relativeTo: .title))
          .foregroundStyle(Color.woodInk).lineLimit(1).minimumScaleFactor(0.7)
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("emote-shop-balance")
    } else {
      Color.clear.frame(width: 1, height: TW.touch)
    }
  }

  private var tabs: some View {
    Segmented(
      label: EmoteWords.title,
      choices: [(EmoteTab.collection, EmoteWords.collection), (.market, EmoteWords.market)],
      value: Binding(
        get: { tab },
        set: {
          guard $0 != tab else { return }
          said = ""
          tab = $0
        }))
  }

  /// A grid on its grass band; the band clips what reaches its edge.
  private func well(_ grid: some View) -> some View {
    grid
      .padding(8)
      .frame(maxWidth: .infinity)
      .background(EmoteLook.grass)
      .clipShape(RoundedRectangle(cornerRadius: 12))
  }

  private func collection(_ cat: EmoteCatalog, _ mine: MyEmotes) -> some View {
    let order = EmoteRules.collectionOrder(cat, mine)
    let places = order.fav + Array(repeating: "", count: max(0, EmoteTune.favMax - order.fav.count))
    return VStack(alignment: .leading, spacing: 4) {
      SectionHead(EmoteWords.favorites, right: EmoteWords.favCount(order.fav.count))
      Text(EmoteWords.favHelp).helperText().padding(.bottom, 4)
      well(
        EmoteRows(ids: places, across: 4) { id in
          if id.isEmpty {
            EmoteTileArt(emote: nil, cat: cat, store: store).opacity(EmoteLook.emptyPlace)
              .accessibilityIdentifier("emote-slot")
          } else {
            tile(id, cat, on: true)
          }
        }
      )
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("emote-favs")
      Rectangle().fill(Color.woodInk).frame(height: TW.line).padding(.top, 16).padding(.bottom, 10)
        .accessibilityHidden(true)
      SectionHead(EmoteWords.more)
      if order.rest.isEmpty {
        Text(EmoteWords.noMore).helperText()
      } else {
        Text(EmoteWords.moreHelp).helperText().padding(.bottom, 4)
        well(EmoteRows(ids: order.rest, across: 4) { id in tile(id, cat, on: false) })
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("emote-owned")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("emote-collection")
  }

  private func tile(_ id: String, _ cat: EmoteCatalog, on: Bool) -> some View {
    let e = cat.emote(id)
    return Button {
      star(id)
    } label: {
      EmoteTileArt(emote: e, cat: cat, store: store).contentShape(Rectangle())
    }
    .buttonStyle(EmotePress())
    .accessibilityLabel(e?.name ?? id)
    .accessibilityAddTraits(on ? .isSelected : [])
    .accessibilityIdentifier("emote-tile-\(id)")
  }

  private func market(_ cat: EmoteCatalog, _ mine: MyEmotes) -> some View {
    let groups = EmoteRules.marketOrder(cat, mine)
    return VStack(alignment: .leading, spacing: 12) {
      if groups.isEmpty {
        Text(EmoteWords.allBought).helperText().padding(.top, 8)
      }
      ForEach(groups, id: \.tier) { g in
        VStack(alignment: .leading, spacing: 4) {
          SectionHead(EmoteWords.tiers[g.tier] ?? g.tier)
          EmoteRows(ids: g.ids, across: 3, hGap: 8, vGap: 8) { id in
            if let e = cat.emote(id) { card(e, cat, mine) }
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emote-tier-\(g.tier)")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("emote-market")
  }

  /// A Shop card (the web's `.emote-card`): the emote on a grass band, its name, and the
  /// price on ink with the chip; a price the balance cannot pay is dimmed, and still opens.
  private func card(_ e: Emote, _ cat: EmoteCatalog, _ mine: MyEmotes) -> some View {
    let price = mine.prices.of(e) ?? 0
    let short = price > mine.balance
    return Button {
      said = ""
      buying = e
    } label: {
      VStack(spacing: 0) {
        EmoteTileArt(emote: e, cat: cat, store: store)
          .padding(.vertical, 6).padding(.horizontal, 8)
          .frame(maxWidth: .infinity)
          .background(EmoteLook.grass)
          .clipped()
        Text(e.name).font(bodyFont(14, .heavy, relativeTo: .footnote)).foregroundStyle(Color.woodInk)
          .lineLimit(1).truncationMode(.tail)
          .padding(.horizontal, 6).padding(.top, 4).padding(.bottom, 2)
          .frame(maxWidth: .infinity)
          .background(Color.woodPaper)
        HStack(spacing: 4) {
          EmoteArt(url: cat.chipIcon, store: store).frame(width: 16, height: 16)
            .opacity(short ? EmoteLook.short : 1)
          Text(EmoteWords.price(price)).font(displayFont(17, relativeTo: .headline))
            .foregroundStyle(Color.woodPaper.opacity(short ? EmoteLook.short : 1))
            .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.vertical, 5).padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(Color.woodInk)
      }
      .clipShape(RoundedRectangle(cornerRadius: TW.cardRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.cardRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .contentShape(Rectangle())
    }
    .buttonStyle(EmotePress())
    .accessibilityLabel(EmoteWords.card(e.name, price))
    .accessibilityIdentifier("emote-card-\(e.id)")
  }

  @MainActor static func loadMine(_ model: GameModel) async throws -> MyEmotes? {
    #if targetEnvironment(simulator)
      if let review = EmoteReview.mine() { return review }
    #endif
    return try await model.emotesCalls.mine()
  }

  /// A tap in the Collection: drawn at once, then saved, one save at a time, each sending
  /// the newest list (an answer to an older list never replaces a newer one; nothing new,
  /// nothing sent). At eight, or on the last one, a line instead.
  private func star(_ id: String) {
    guard let cat, let mine else { return }
    switch EmoteRules.tapFav(cat, mine, id) {
    case .full: said = EmoteWords.favFull
    case .last: said = EmoteWords.favLast
    case .save(let fav):
      said = ""
      wantFav = fav
      self.mine?.fav = fav
      saveFavs()
    }
  }

  private func saveFavs() {
    guard !saving, let sent = wantFav else { return }
    saving = true
    Task { @MainActor in
      defer {
        saving = false
        saveFavs()
      }
      do {
        let r: MyEmotes
        #if targetEnvironment(simulator)
          if var review = EmoteReview.mine() {
            review.fav = sent
            r = review
          } else {
            r = try await model.emotesCalls.setFav(sent)
          }
        #else
          r = try await model.emotesCalls.setFav(sent)
        #endif
        if wantFav == sent { wantFav = nil }
        // only the favorites from this answer: a purchase made while it was out stays
        mine?.fav = wantFav ?? r.fav
        if let mine { model.emotesFavSaved(mine) }
      } catch {
        wantFav = nil
        said = EmoteWords.failed
        if let again = try? await Self.loadMine(model) { mine = again }
      }
    }
  }

  /// BUY's question answered: the api's answer, with this page's favorites (only a
  /// favorites save changes them), and the emote is in the Collection. A refusal is said
  /// on the question.
  private func buy(_ e: Emote) async throws {
    var r = try await model.emotesCalls.buy(e.id)
    r.fav = wantFav ?? mine?.fav ?? r.fav
    mine = r
    model.noteChipsBalance(r.balance)
    buying = nil
    said = EmoteWords.bought(e.name)
    // a new card that carries it, and the pitch joined again; the local picker reads
    // the account again
    model.emotesBought()
  }
}

/// BUY's question (the web's confirmSheet): "Buy <name> for <N> chips?", "It's yours for
/// good.", CANCEL and BUY; a refusal is said under it in the web's words.
private struct EmoteBuyCard: View {
  let emote: Emote
  let price: Int
  let buy: () async throws -> Void
  let cancel: () -> Void
  @State private var said = ""
  @State private var busy = false
  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: 12) {
        Text(EmoteWords.buyAsk(emote.name, price)).cardTitle(30)
        Text(EmoteWords.buyLine).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
        AccountStatus(text: said)
      }
    } buttons: {
      ButtonRow {
        Button(EmoteWords.cancel, action: cancel).buttonStyle(WoodButton())
          .accessibilityIdentifier("emote-buy-no")
      } trailing: {
        Button(EmoteWords.buy) {
          busy = true
          said = ""
          Task { @MainActor in
            defer { busy = false }
            do { try await buy() } catch { said = EmoteWords.buyRefused((error as? PitchError)?.code) }
          }
        }
        .buttonStyle(WoodButton(accent: true))
        .accessibilityIdentifier("emote-buy-yes")
      }
    }
    .disabled(busy)
  }
}

// MARK: - Most used

/// A profile's or a pitch's three most used emotes (the web's `mostUsedSection`): each on
/// its bubble on a grass band, its name and "N times", 3 across. Nothing when there are
/// none, or none the catalog knows.
struct MostUsedSection: View {
  let list: [EmoteCount]
  var title = EmoteWords.mostUsed
  var id = "emotes-most-used"
  private let store = EmoteStore.shared
  var body: some View {
    if !EmoteRules.topUsed(list, nil).isEmpty {
      let cat = store.catalog
      let top = cat.map { EmoteRules.topUsed(list, $0) } ?? []
      Group {
        if !top.isEmpty, let cat {
          VStack(alignment: .leading, spacing: 6) {
            SectionHead(title)
            HStack(alignment: .top, spacing: 8) {
              ForEach(0..<EmoteTune.top, id: \.self) { i in
                if i < top.count {
                  item(top[i], cat)
                } else {
                  Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
              }
            }
          }
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier(id)
        }
      }
      // drawn once the catalog is in
      .task { await store.load() }
    }
  }

  private func item(_ x: EmoteCount, _ cat: EmoteCatalog) -> some View {
    let e = cat.emote(x.id)
    return VStack(spacing: 2) {
      EmoteTileArt(emote: e, cat: cat, store: store)
        .padding(.vertical, 6).padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .background(EmoteLook.grass)
        .clipShape(RoundedRectangle(cornerRadius: 10))
      Text(e?.name ?? x.id).font(bodyFont(14, .heavy, relativeTo: .footnote)).foregroundStyle(Color.woodInk)
        .lineLimit(1).truncationMode(.tail)
        .padding(.top, 4)
      Text(EmoteWords.times(x.count)).font(bodyFont(14, .bold, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("emote-used-\(x.id)")
  }
}

#if targetEnvironment(simulator)
  /// The review pictures' emotes (simulator only, EMOTES_REVIEW with REVIEW_ACCOUNT): an
  /// invented account's, never a real one's. `EMOTES_REVIEW=full` has eight favorites;
  /// `EMOTE_PAGE` opens the page as `market`, `buy` (the question over the Shop) or
  /// `fullsaid` (the line at eight).
  enum EmoteReview {
    static var mode: String? { ProcessInfo.processInfo.environment["EMOTES_REVIEW"] }

    static func mine() -> MyEmotes? {
      guard let mode else { return nil }
      let free = ["crying-baton", "laughing-kubb", "my-bad", "crown-tip", "pitch-wave", "close-one", "heartwood", "ready"]
      let bought = ["side-eye-king", "on-fire", "popcorn-kubb", "flag-se", "still-standing", "big-stretch"]
      let fav =
        mode == "full"
        ? ["on-fire", "ready", "crown-tip", "popcorn-kubb", "my-bad", "flag-se", "heartwood", "still-standing"]
        : ["on-fire", "ready", "crown-tip"]
      return MyEmotes(
        owned: free + bought, fav: fav,
        prices: EmotePrices(beginner: 250, club: 1000, pro: 2500, flags: 250), balance: 1340,
        used: ["on-fire": 12, "ready": 7, "crown-tip": 3])
    }

    /// The page as the review asks for it, once its answers are in.
    static func page(
      tab: inout EmoteShopPage.EmoteTab, buying: inout Emote?, said: inout String, cat: EmoteCatalog?, mine: MyEmotes?
    ) {
      guard self.mode != nil, let page = ProcessInfo.processInfo.environment["EMOTE_PAGE"] else { return }
      if page == "market" || page == "buy" { tab = .market }
      if page == "buy", let cat, let mine {
        // a Club emote not yet owned
        buying = EmoteRules.marketOrder(cat, mine).first { $0.tier == "club" }?.ids.first.flatMap(cat.emote)
      }
      if page == "fullsaid" { said = EmoteWords.favFull }
    }
  }
#endif
