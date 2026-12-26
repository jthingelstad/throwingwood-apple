import AVFAudio
import KubbPitch
import KubbRenderer
import SwiftUI

// The Locker tab (3.1; the web's src/ui/look/locker.jsx and shop.jsx, the canvas's
// GLocker and WLocker boards): your chips and your emotes. "Locker" and SHOP on the sky;
// the chips card (the balance and how many more of today's games earn chips); Your
// emotes, every one you own, four a row (eight wide), a favorite starred: a tap stars it
// or takes the star off (the favorites are the ones you send in a game, at most eight);
// New in the shop, three you do not own yet; Most used; the day's chips (the five kubbs,
// the run of wins, the newest payments). Wide, the chips stand in a card at the left with
// a large SHOP.
//
// SHOP opens the whole shop in the tab: every emote not owned, large, three a row, in
// groups by price, only the art over the price. A tap on one, here or in New in the shop,
// opens its card in the middle of the screen (never a sheet), which plays it with its
// sound, REPLAY to see and hear it again, its price and the one BUY ("Owned" once it is
// yours, "Need N more" when the chips do not cover it). The back button returns to the
// Locker. The rules are the web's lockerModel (src/ui/emotes.js): saving the favorites
// one save at a time, buying with no further question.

/// The Locker's state: the catalog, the account's emotes, what was said, the Shop or the
/// Locker, and the card open. Kept by the home, so the card can dim the bars too.
/// What the Locker opens on, asked from outside it.
enum LockerWant: Equatable {
  case shop
  case emote(String)
}

@MainActor @Observable final class LockerModel {
  var cat: EmoteCatalog?
  var mine: MyEmotes?
  var said = ""
  var failed = false
  /// The Shop is in the tab.
  var shop = false
  /// The emote whose card is open.
  var open: String?
  /// What the gift card's go button asked the Locker to show (GiftCard.swift): kept for
  /// the load the tab is about to make, which would otherwise start it at the Locker.
  private var want: LockerWant?
  /// A bought emote on its way from its card to the Shop's back button, where that stands,
  /// and how many have landed there.
  var flight: LockerFlight?
  @ObservationIgnored var backFrame: CGRect?
  var landed = 0
  /// Bought on this visit: Your emotes marks them NEW (web 3.1.25).
  var fresh: Set<String> = []
  /// The newest favorites not yet saved; saves go one at a time, each sending the newest.
  private var edits = LockerEdits()
  private var wantFav: [String]? { edits.pending }
  private var buying = false
  private var saving = false
  /// Counts this page's saves and purchases: an answer asked before one is old.
  private var mineFrom = 0
  /// Whose emotes these are.
  private var loadedFor: String?
  private(set) weak var game: GameModel?
  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    private var reviewed = false
  #endif

  var ready: Bool { cat != nil && mine != nil }

  /// The player owns it (the free eight always).
  func owns(_ id: String) -> Bool { ready && EmoteRules.mine(cat, mine).owned.contains(id) }

  /// The tab shown again, or another account: the Locker as it opens, then the catalog
  /// and the account's emotes asked again (what was shown stays until they answer).
  func load(_ model: GameModel) async {
    game = model
    let account = model.account.account?.id
    if loadedFor != account {
      mine = nil
      edits = LockerEdits()
      fresh = []
      mineFrom += 1
      said = ""
      shop = false
      open = nil
      apply(want)
    }
    want = nil
    loadedFor = account
    failed = false
    let ask = mineFrom
    async let c = EmoteStore.shared.load()
    async let m = try? Self.loadMine(model) { [weak self] in
      // a newer answer kept behind the one shown: taken unless a save or purchase since
      Task { @MainActor in
        guard let self, self.loadedFor == account, ask == self.mineFrom, self.wantFav == nil,
          let again = try? await Self.loadMine(model)
        else { return }
        if ask == self.mineFrom, self.wantFav == nil, self.loadedFor == account {
          // newer than the kept answer the first load may still be about to set
          self.mineFrom += 1
          self.mine = again
        }
      }
    }
    let (gotCat, gotMine) = await (c, m)
    guard loadedFor == account else { return }
    if let gotCat { cat = gotCat }
    // a save or purchase since then has set mine itself
    if ask == mineFrom, wantFav == nil, let gotMine { mine = gotMine }
    if cat == nil || mine == nil {
      failed = true
      said = EmoteWords.failed
    } else if said == EmoteWords.failed {
      said = ""
    }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if !reviewed {
        reviewed = true
        LockerReview.open(self)
      }
    #endif
  }

  /// The Shop, or an emote's card in the Locker, from the gift card: shown at once, and
  /// again after the tab's first load for this account.
  func show(_ w: LockerWant) {
    want = w
    apply(w)
  }

  private func apply(_ w: LockerWant?) {
    switch w {
    case .shop?:
      open = nil
      shop = true
    case .emote(let id)?:
      shop = false
      open = id
    case nil:
      break
    }
  }

  /// Leaving the tab: the Locker again next time, no card.
  func leave() {
    open = nil
    shop = false
  }

  @MainActor static func loadMine(
    _ model: GameModel, onFresh: (@MainActor () -> Void)? = nil
  ) async throws -> MyEmotes? {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = EmoteReview.mine() { return review }
    #endif
    return try await model.emotesCalls(onFresh: onFresh).mine()
  }

  /// A tap in Your emotes: drawn at once, then saved, one save at a time, each sending
  /// the newest list (an answer to an older list never replaces a newer one; nothing
  /// new, nothing sent). At eight, or on the last one, a line instead.
  func star(_ id: String) {
    guard let cat, let mine else { return }
    switch EmoteRules.tapFav(cat, mine, id) {
    case .full: said = EmoteWords.favFull
    case .last: said = EmoteWords.favLast
    case .save(let fav):
      said = ""
      mineFrom += 1
      edits.choose(fav, from: mine.fav)
      self.mine?.fav = fav
      saveFavs()
    }
  }

  private func saveFavs() {
    guard !saving, let sent = wantFav, let model = game, let owner = loadedFor,
      model.account.account?.id == owner else { return }
    saving = true
    Task { @MainActor in
      defer {
        saving = false
        saveFavs()
      }
      guard loadedFor == owner, model.account.account?.id == owner else { return }
      do {
        let r: MyEmotes
        #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
          if var review = EmoteReview.mine() {
            review.fav = sent
            r = review
          } else {
            r = try await model.emotesCalls.setFav(sent)
          }
        #else
          r = try await model.emotesCalls.setFav(sent)
        #endif
        guard loadedFor == owner, model.account.account?.id == owner else { return }
        mine?.fav = edits.saved(sent, answer: r.fav)
        if var saved = mine {
          saved.fav = r.fav
          model.emotesFavSaved(saved)
        }
      } catch {
        guard loadedFor == owner, model.account.account?.id == owner, let rollback = edits.failed(sent) else { return }
        mine?.fav = rollback
        said = EmoteWords.failed
      }
    }
  }

  /// BUY on the card, asked nothing more: the api's answer with this page's favorites
  /// (only a favorites save changes them), the chips in the bars at once. Nil when
  /// bought, else the words for the card.
  func buy(_ e: Emote) async -> String? {
    guard !buying, mine != nil, let model = game, let owner = loadedFor,
      model.account.account?.id == owner else { return EmoteWords.failed }
    buying = true
    defer { buying = false }
    do {
      mineFrom += 1
      let r = try await model.emotesCalls.buy(e.id)
      guard loadedFor == owner, model.account.account?.id == owner else { return EmoteWords.failed }
      mine = edits.purchase(r, current: mine)
      if r.bought == true { fresh.insert(e.id) }
      model.noteChipsBalance(r.balance)
      // the day's chips list the purchase; the pitch's card is renewed with it and the
      // local picker reads the account again
      Task { await model.loadHomeChips() }
      model.emotesBought()
      return nil
    } catch {
      return EmoteWords.buyRefused((error as? PitchError)?.code)
    }
  }
}

// MARK: - The tab

/// The Locker's page in the tab, or the Shop's.
struct LockerTab: View {
  let model: GameModel
  let locker: LockerModel
  let wide: Bool
  /// Pushed from a profile: the Locker's own back button, back to it (the bar is hidden).
  var leave: (() -> Void)? = nil

  var body: some View {
    Group {
      if locker.shop {
        TabPage(
          title: LockerWords.shopTitle, wide: wide, titleID: "locker-shop-title",
          back: TabBack(
            label: LockerWords.back, id: "locker-back", landed: locker.landed, onFrame: { locker.backFrame = $0 }
          ) { locker.shop = false }
        ) {
          // no balance here: the top bar's chips are the page's one (web 3.1.26)
          EmptyView()
        } content: {
          LockerShop(locker: locker, wide: wide)
        }
      } else {
        TabPage(
          title: LockerWords.title, wide: wide, titleID: "locker-title",
          back: leave.map { TabBack(label: gameText("Back"), id: "locker-leave", action: $0) }
        ) {
          if !wide { ShopButton(locker: locker, large: false).accessibilityIdentifier("locker-shop") }
        } content: {
          LockerPage(model: model, locker: locker, wide: wide)
        }
      }
    }
    // contained, so the title, SHOP and BACK keep their own ids
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("emote-shop")
    .task(id: model.account.account?.id) { await locker.load(model) }
  }
}

/// SHOP: marigold, the one go on the page; large in the wide side card.
private struct ShopButton: View {
  let locker: LockerModel
  let large: Bool
  var body: some View {
    Button {
      locker.said = ""
      locker.shop = true
    } label: {
      Text(LockerWords.shop).font(displayFont(large ? 22 : 18, relativeTo: .callout))
        .frame(maxWidth: large ? .infinity : nil, minHeight: large ? 48 : nil)
    }
    .buttonStyle(WoodButton(accent: true, side: large ? 18 : 14))
    .fixedSize(horizontal: !large, vertical: false)
  }
}

/// What was said (a refusal, a save that failed): bold 15, nothing when there is nothing.
private struct LockerSaid: View {
  let text: String
  var id = "emote-shop-said"
  var body: some View {
    if !text.isEmpty {
      Text(text).font(bodyFont(15, .bold, relativeTo: .callout)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(.updatesFrequently)
    }
  }
}

/// A section's title in the page (the web's PageHead): Londrina 26, a muted note at the
/// right.
private struct LockerHead: View {
  let title: String
  var note: String? = nil
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      Text(title).font(displayFont(26, relativeTo: .title2)).foregroundStyle(Color.woodInk)
        .accessibilityAddTraits(.isHeader)
      Spacer(minLength: 0)
      if let note { Text(note).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted) }
    }
  }
}

/// A part under a wood line (the web's `.you-section`): Most used, the day's chips.
private struct WoodSection<Content: View>: View {
  @ViewBuilder let content: () -> Content
  var body: some View {
    VStack(alignment: .leading, spacing: 4) { content() }
      .padding(.top, 12).padding(.bottom, 8)
      .overlay(alignment: .top) { Rectangle().fill(HomeLook.wood).frame(height: 2).accessibilityHidden(true) }
  }
}

// MARK: - The Locker

struct LockerPage: View {
  let model: GameModel
  let locker: LockerModel
  let wide: Bool

  var body: some View {
    ScrollView {
      Group {
        if wide {
          HStack(alignment: .top, spacing: 28) {
            side.frame(width: 340)
            VStack(alignment: .leading, spacing: 18) { main }
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        } else {
          VStack(alignment: .leading, spacing: 16) {
            ChipsCard(chips: model.shownChips, balance: locker.mine?.balance, wide: false)
            main
            day
          }
        }
      }
      .padding(.horizontal, wide ? 26 : 16)
      .padding(.top, wide ? 0 : 12)
      .padding(.bottom, wide ? 32 : 24)
      .frame(maxWidth: wide ? .infinity : PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .scrollBounceBehavior(.basedOnSize)
    .defaultScrollAnchor(Self.anchor)
    .accessibilityIdentifier("locker")
  }

  /// Where the page opens: the top, or its foot for a review picture (`EMOTE_PAGE=bottom`).
  static var anchor: UnitPoint {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if EmoteReview.mode != nil, ProcessInfo.processInfo.environment["EMOTE_PAGE"] == "bottom" { return .bottom }
    #endif
    return .top
  }

  /// Wide: the chips card, the day's chips and the large SHOP in a white card.
  private var side: some View {
    VStack(alignment: .leading, spacing: 14) {
      ChipsCard(chips: model.shownChips, balance: locker.mine?.balance, wide: true)
      day
      ShopButton(locker: locker, large: true).accessibilityIdentifier("locker-shop-wide")
    }
    .padding(16)
    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(RoundedRectangle(cornerRadius: 14).fill(Color.woodInk).offset(x: TW.cardShadow, y: TW.cardShadow))
  }

  @ViewBuilder private var main: some View {
    LockerSaid(text: locker.said)
    if let cat = locker.cat, let mine = locker.mine {
      YourEmotes(locker: locker, cat: cat, mine: mine, wide: wide)
      NewInShop(locker: locker, cat: cat, mine: mine, wide: wide)
    } else if locker.failed {
      Button(gameText("TRY AGAIN")) { Task { await locker.load(model) } }
        .buttonStyle(WoodButton(accent: true))
        .accessibilityIdentifier("locker-retry")
    } else {
      Text(EmoteWords.loading).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
    }
    if let a = model.account.account, !EmoteRules.topUsed(a.emotes, nil).isEmpty {
      WoodSection { MostUsedSection(list: a.emotes) }
    }
  }

  /// The day's chips (the profile's Chips with its balance left to the card).
  @ViewBuilder private var day: some View {
    if let chips = model.shownChips {
      WoodSection { ChipsPart(chips: chips, balance: false, falls: true) }
    }
  }
}

/// The chips card: the counter, the balance (the emotes answer's, the newer after a
/// purchase, else the chips answer's) and today's line.
private struct ChipsCard: View {
  let chips: MyChips?
  let balance: Int?
  let wide: Bool
  var body: some View {
    let n = balance ?? chips?.balance ?? 0
    HStack(spacing: 12) {
      ChipPicture(size: wide ? 72 : 64)
      VStack(alignment: .leading, spacing: 0) {
        CountingText(n, format: EmoteWords.price).font(displayFont(wide ? 48 : 40, relativeTo: .largeTitle))
          .foregroundStyle(Color.woodInk)
          .lineLimit(1).minimumScaleFactor(0.6)
          .accessibilityIdentifier("emote-shop-balance")
        Text(LockerWords.cardLine(n, chips)).font(bodyFont(15, .bold, relativeTo: .subheadline))
          .foregroundStyle(Color.woodInk).fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, wide ? 0 : 14).padding(.vertical, wide ? 0 : 12)
    .background {
      if !wide {
        RoundedRectangle(cornerRadius: 14).fill(HomeLook.wood)
          .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.woodInk, lineWidth: TW.line))
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("locker-chips")
  }
}

/// Your emotes: every one owned, favorites first, four a row (eight wide); a favorite
/// has the heavier line, a shadow and the star. A tap stars it or takes the star off.
private struct YourEmotes: View {
  let locker: LockerModel
  let cat: EmoteCatalog
  let mine: MyEmotes
  let wide: Bool
  var body: some View {
    let order = EmoteRules.collectionOrder(cat, mine)
    let favs = Set(order.fav)
    VStack(alignment: .leading, spacing: 10) {
      LockerHead(title: LockerWords.yours, note: LockerWords.yoursNote(order.fav.count + order.rest.count, of: cat.list.count))
      EmoteRows(ids: order.fav + order.rest, across: wide ? 8 : 4, hGap: 10, vGap: 10) { id in
        tile(id, on: favs.contains(id))
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("emote-owned")
      HStack(spacing: 4) {
        Image(systemName: "star.fill").font(.system(size: 13, weight: .bold)).accessibilityHidden(true)
        Text(LockerWords.favCount(order.fav.count))
      }
      .font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("emote-fav-count")
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("emote-collection")
  }

  private func tile(_ id: String, on: Bool) -> some View {
    let e = cat.emote(id)
    let shape = RoundedRectangle(cornerRadius: 10)
    return Button {
      locker.star(id)
    } label: {
      EmoteTileArt(emote: e, cat: cat)
        .padding(on ? 5 : 6)
        .background(shape.fill(Color.white))
        .overlay(shape.strokeBorder(Color.woodInk, lineWidth: on ? TW.line : 2))
        .background { if on { shape.fill(Color.woodInk).offset(x: 3, y: 3) } }
        .overlay(alignment: .topLeading) {
          if locker.fresh.contains(id) {
            Text(EmoteWords.fresh).font(displayFont(14)).foregroundStyle(Color.woodInk)
              .padding(.horizontal, 6).padding(.vertical, 1)
              .background(RoundedRectangle(cornerRadius: 8).fill(Color.woodGold))
              .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: 2))
              .offset(x: -6, y: -9)
              .accessibilityIdentifier("emote-new")
          }
        }
        .overlay(alignment: .topTrailing) {
          if on {
            Image(systemName: "star.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.woodInk)
              .frame(width: 24, height: 24)
              .background(Circle().fill(Color.woodGold))
              .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: 2))
              .offset(x: 9, y: -9)
              .accessibilityHidden(true)
          }
        }
        .contentShape(Rectangle())
    }
    .buttonStyle(EmotePress())
    .modifier(PopIn(delay: 0, once: locker.fresh.contains(id)))
    .accessibilityLabel(locker.fresh.contains(id) ? "\(e?.displayName ?? id), \(EmoteWords.fresh)" : e?.displayName ?? id)
    .accessibilityAddTraits(on ? .isSelected : [])
    .accessibilityIdentifier("emote-tile-\(id)")
  }
}

/// New in the shop: the newest three not owned, by number (the web's NewInShop).
private struct NewInShop: View {
  let locker: LockerModel
  let cat: EmoteCatalog
  let mine: MyEmotes
  let wide: Bool
  var body: some View {
    let newest = EmoteRules.marketOrder(cat, mine).flatMap(\.ids).sorted { (cat.byId[$0]?.n ?? 0) > (cat.byId[$1]?.n ?? 0) }
    let ids = Array(newest.prefix(LockerWords.newInShop))
    VStack(alignment: .leading, spacing: 10) {
      LockerHead(title: LockerWords.newIn)
      if ids.isEmpty {
        Text(EmoteWords.allBought).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
      } else {
        ShopGrid(locker: locker, cat: cat, mine: mine, ids: ids, wide: wide)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("locker-new")
  }
}

// MARK: - The Shop

struct LockerShop: View {
  let locker: LockerModel
  let wide: Bool
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        LockerSaid(text: locker.said)
        if let cat = locker.cat, let mine = locker.mine {
          let groups = EmoteRules.marketOrder(cat, mine)
          VStack(alignment: .leading, spacing: 18) {
            if groups.isEmpty {
              Text(EmoteWords.allBought).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
            }
            ForEach(groups, id: \.tier) { g in
              VStack(alignment: .leading, spacing: 10) {
                LockerHead(title: EmoteWords.tiers[g.tier] ?? g.tier)
                ShopGrid(locker: locker, cat: cat, mine: mine, ids: g.ids, wide: wide)
              }
              .accessibilityElement(children: .contain)
              .accessibilityIdentifier("emote-tier-\(g.tier)")
            }
          }
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("emote-market")
        } else {
          Text(EmoteWords.loading).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
        }
      }
      .padding(.horizontal, wide ? 26 : 16)
      .padding(.top, wide ? 0 : 12)
      .padding(.bottom, wide ? 32 : 24)
      .frame(maxWidth: wide ? .infinity : PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .scrollBounceBehavior(.basedOnSize)
    .accessibilityIdentifier("locker-shop-page")
  }
}

/// Shop tiles: three a row on a phone; wide, as many 168 pt tiles as fill the row.
private struct ShopGrid: View {
  let locker: LockerModel
  let cat: EmoteCatalog
  let mine: MyEmotes
  let ids: [String]
  let wide: Bool
  var body: some View {
    if wide {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
        ForEach(ids, id: \.self) { id in tile(id) }
      }
    } else {
      EmoteRows(ids: ids, across: 3, hGap: 10, vGap: 10) { id in tile(id) }
    }
  }
  @ViewBuilder private func tile(_ id: String) -> some View {
    if let e = cat.emote(id) {
      ShopTile(locker: locker, e: e, cat: cat, price: mine.prices.of(e) ?? 0, balance: mine.balance)
    }
  }
}

/// One emote in the Shop (the web's ShopTile): the art large on the grass, the price
/// beneath, no name (it is the spoken label); a price the balance cannot pay is muted.
/// A tap opens its card.
private struct ShopTile: View {
  let locker: LockerModel
  let e: Emote
  let cat: EmoteCatalog
  let price: Int
  let balance: Int
  /// The art a little lower than its box, so the bubble fills the tile.
  static let drop: CGFloat = 0.1
  var body: some View {
    let short = price > balance
    let shape = RoundedRectangle(cornerRadius: 12)
    Button {
      locker.said = ""
      locker.open = e.id
    } label: {
      VStack(spacing: 0) {
        Color.clear
          .aspectRatio(1 / (1 / EmoteLook.ratio + Self.drop), contentMode: .fit)
          .overlay(alignment: .bottom) { EmoteTileArt(emote: e, cat: cat, scale: 1.6) }
          .clipped()
          .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 2)
          .background(EmoteLook.grass)
          .clipped()
          .overlay(alignment: .bottom) { Rectangle().fill(Color.woodInk).frame(height: 2) }
        HStack(spacing: 4) {
          ChipPicture(kind: .inline, size: 16).opacity(short ? EmoteLook.short : 1)
          Text(EmoteWords.price(price)).font(bodyFont(15, .heavy, relativeTo: .subheadline))
            .foregroundStyle(short ? Color.woodMuted : Color.woodInk)
            .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 7)
        .frame(maxWidth: .infinity)
      }
      .background(Color.white)
      .clipShape(shape)
      .overlay(shape.strokeBorder(Color.woodInk, lineWidth: 2))
      .contentShape(shape)
    }
    .buttonStyle(EmotePress())
    .accessibilityLabel(EmoteWords.card(e.displayName, price))
    .accessibilityAddTraits(.isButton)
    .accessibilityIdentifier("emote-card-\(e.id)")
  }
}

// MARK: - The card

/// The emote's card over the whole home, bars and all: a dim, the card in the middle
/// with its close X, the emote played large with its sound, its name and REPLAY, the
/// price and BUY (or Owned, or the chips still to earn), and what a refusal said. A tap
/// on the dim closes it.
struct LockerCardLayer: View {
  let model: GameModel
  let locker: LockerModel
  let wide: Bool

  var body: some View {
    if let flight = locker.flight { FlyingEmote(locker: locker, flight: flight) }
    if let id = locker.open, let cat = locker.cat, let e = cat.emote(id) {
      GeometryReader { g in
        ZStack {
          Color(red: 22 / 255, green: 19 / 255, blue: 15 / 255).opacity(0.45)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { locker.open = nil }
            .accessibilityHidden(true)
          LockerCard(
            model: model, locker: locker, e: e, cat: cat,
            // smaller on a short screen (a phone on its side), so the card fits
            art: min(360, 0.4 * (g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom) * EmoteLook.ratio)
          )
          .id(e.id)
          .frame(maxWidth: wide ? 480 : 420)
          .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, TW.cardShadow + 1)
          .modifier(FitOrScroll())
          .padding(.vertical, 16)
        }
      }
      .transition(.opacity)
      #if targetEnvironment(macCatalyst)
      .modifier(MacLayer { locker.open = nil })
      #endif
      .accessibilityAddTraits(.isModal)
    }
  }
}

private struct LockerCard: View {
  let model: GameModel
  let locker: LockerModel
  let e: Emote
  let cat: EmoteCatalog
  let art: CGFloat
  @State private var again = 0
  @State private var busy = false
  @State private var said = ""
  /// just bought: the chips fly, the emote pops, Yours!, then the card closes
  @State private var got = false
  /// where the emote stands on the screen: it flies from there
  @State private var stage = CGRect.zero
  @Environment(\.accessibilityReduceMotion) private var still

  var body: some View {
    let price = locker.mine.flatMap { $0.prices.of(e) } ?? 0
    let balance = locker.mine?.balance ?? 0
    let owned = locker.owns(e.id)
    let short = !owned && price > balance
    let shape = RoundedRectangle(cornerRadius: 14)
    VStack(alignment: .leading, spacing: 10) {
      LockerStage(e: e, cat: cat, again: again, sound: model.feedback.sound)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage = $0 }
        .frame(maxWidth: art)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16).padding(.top, 4)
        .background(EmoteLook.grass)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.woodInk, lineWidth: 2))
        .modifier(GotPop(got: got))
      HStack(spacing: 12) {
        Text(e.displayName).font(displayFont(28, relativeTo: .title)).foregroundStyle(Color.woodInk)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("emote-buy-title")
        Button {
          again += 1
        } label: {
          Image(systemName: "arrow.counterclockwise").font(.system(size: 20, weight: .bold)).foregroundStyle(Color.woodInk)
            .frame(width: 44, height: 44)
            .modifier(InkPlate(shape: Circle()))
            .frame(width: TW.touch, height: TW.touch).contentShape(Rectangle())
        }
        .buttonStyle(PressDown())
        .accessibilityLabel(EmoteWords.replay)
        .accessibilityIdentifier("emote-buy-replay")
      }
      HStack(spacing: 12) {
        HStack(spacing: 6) {
          ChipPicture(kind: .inline, size: 26)
          Text(EmoteWords.price(price)).font(displayFont(28, relativeTo: .title)).foregroundStyle(Color.woodInk)
            .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(EmoteWords.balance(price))
        .overlay(alignment: .leading) { if got { ChipBurst() } }
        Spacer(minLength: 0)
        if owned {
          Text(got ? EmoteWords.got : EmoteWords.owned).font(bodyFont(17, .heavy, relativeTo: .headline)).foregroundStyle(Color.woodInk)
            .padding(.horizontal, 16).padding(.vertical, 6)
            .background(Capsule().fill(Color.woodGold))
            .overlay(Capsule().strokeBorder(Color.woodInk, lineWidth: 2))
            .modifier(GotPop(got: got))
            .accessibilityIdentifier("emote-buy-owned")
        } else if short {
          Text(EmoteWords.short(price - balance)).font(bodyFont(17, .heavy, relativeTo: .headline))
            .foregroundStyle(Color.woodMuted)
            .accessibilityIdentifier("emote-buy-short")
        } else {
          Button {
            buy()
          } label: {
            Text(EmoteWords.buy).font(displayFont(18, relativeTo: .callout))
          }
          .buttonStyle(WoodButton(accent: true, side: 18))
          .fixedSize()
          .disabled(busy)
          .accessibilityIdentifier("emote-buy-yes")
        }
      }
      .frame(minHeight: 52)
      if !said.isEmpty {
        Text(said).font(bodyFont(15, .bold, relativeTo: .callout)).foregroundStyle(Color.woodInk)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("emote-buy-said")
        // it stays after a try that failed, to be pressed again
        if said == ActiveWords.shop || said == ActiveWords.failed {
          // this device becomes the one in use; BUY is then pressed again, never for them
          Button(ActiveWords.useHere, action: useHere)
            .buttonStyle(WoodButton(side: 18)).fixedSize().disabled(busy)
            .accessibilityIdentifier("emote-buy-use-here")
        }
      }
    }
    .padding(16)
    .background(shape.fill(Color.woodPaper))
    .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(shape.fill(Color.woodInk).offset(x: TW.cardShadow, y: TW.cardShadow))
    .overlay(alignment: .topTrailing) {
      Button {
        locker.open = nil
      } label: {
        Image(systemName: "xmark").font(.system(size: 17, weight: .heavy)).foregroundStyle(Color.woodInk)
          .frame(width: 40, height: 40)
          .modifier(InkPlate(shape: Circle()))
          .frame(width: TW.touch, height: TW.touch).contentShape(Rectangle())
      }
      .buttonStyle(PressDown())
      .offset(x: 12 + 4, y: -14 - 4)
      .accessibilityLabel(gameText("Close"))
      .accessibilityIdentifier("emote-buy-close")
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(e.displayName)
    .accessibilityIdentifier("emote-buy")
    .accessibilityAction(.escape) { locker.open = nil }
  }

  private func useHere() {
    guard !busy, let model = locker.game else { return }
    busy = true
    Task { @MainActor in
      said = await model.useThisDevice() ? "" : ActiveWords.failed
      busy = false
    }
  }

  private func buy() {
    guard !busy else { return }
    busy = true
    said = ""
    Task { @MainActor in
      let r = await locker.buy(e)
      busy = false
      if let r { return said = r }
      guard locker.open == e.id else { return }
      if !locker.fresh.contains(e.id) { locker.open = nil; return }
      got = true
      // a beat to see it, then it joins Your emotes: it flies to the way back to them
      try? await Task.sleep(for: .seconds(Moments.boughtSeconds))
      guard locker.open == e.id else { return }
      if !still, let to = locker.backFrame, !stage.isEmpty {
        locker.flight = LockerFlight(e: e, cat: cat, from: stage, to: to)
      }
      // at once, as the web's: fading out it stayed, unseen, until the emote had landed, and
      // its dim took the press on the way back
      locker.open = nil
    }
  }
}

/// A bought emote's flight (window points).
struct LockerFlight: Identifiable {
  let id = UUID()
  let e: Emote, cat: EmoteCatalog, from: CGRect, to: CGRect
}

/// The emote flying from its card to the Shop's back button, which bumps as it lands (the
/// web's src/ui/motion.js flyTo): a little rise first, then small into its place.
private struct FlyingEmote: View {
  let locker: LockerModel
  let flight: LockerFlight
  @State private var p = 0.0

  var body: some View {
    GeometryReader { g in
      let o = g.frame(in: .global).origin
      EmoteBubble(e: flight.e, cat: flight.cat, frame: nil)
        .frame(width: flight.from.width, height: flight.from.height)
        .modifier(Arc(p: p, from: flight.from, to: flight.to))
        .offset(x: flight.from.minX - o.x, y: flight.from.minY - o.y)
    }
    .ignoresSafeArea()
    .allowsHitTesting(false)
    .accessibilityHidden(true)
    .id(flight.id)
    .task(id: flight.id) {
      withAnimation(.timingCurve(0.45, 0, 0.3, 1, duration: Moments.flySeconds)) { p = 1 }
      try? await Task.sleep(for: .seconds(Moments.flySeconds))
      guard locker.flight?.id == flight.id else { return }
      locker.flight = nil
      locker.landed += 1
    }
  }

  private struct Arc: ViewModifier, Animatable {
    var p: Double
    let from: CGRect, to: CGRect
    nonisolated var animatableData: Double {
      get { p }
      set { p = newValue }
    }
    func body(content: Content) -> some View {
      let at = Moments.flight(p, from: from, to: to)
      content.scaleEffect(at.scale).opacity(at.opacity).offset(x: at.x, y: at.y)
    }
  }
}

/// A pop when `got` turns on (the bought emote, Yours!); none under Reduce Motion.
private struct GotPop: ViewModifier {
  let got: Bool
  @Environment(\.accessibilityReduceMotion) private var still
  @State private var k: CGFloat = 1
  func body(content: Content) -> some View {
    content.scaleEffect(k)
      .onChange(of: got) { _, on in
        guard on, !still else { return }
        k = 0.7
        withAnimation(.spring(response: 0.38, dampingFraction: 0.5)) { k = 1 }
      }
  }
}

/// The emote, played: its bubble, and over it the still, then the animation once it is in
/// with its sound from its first frame (when SOUND is on), then the still again. Under
/// Reduce Motion the still stays and the sound plays. REPLAY plays it again.
private struct LockerStage: View {
  let e: Emote
  let cat: EmoteCatalog
  let again: Int
  let sound: Bool
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var frame: CGImage?
  @State private var player = EmoteAnimation()
  @State private var voice = LockerVoice()

  var body: some View {
    Color.clear
      .aspectRatio(EmoteLook.ratio, contentMode: .fit)
      .overlay {
        EmoteBubble(e: e, cat: cat, frame: frame)
      }
      .accessibilityHidden(true)
      .accessibilityIdentifier("emote-buy-stage")
      .task(id: again) { await play() }
      .onDisappear {
        player.stop()
        voice.stop()
      }
  }

  private func play() async {
    player.stop()
    voice.stop()
    frame = nil
    let store = EmoteStore.shared
    async let heard: Data? = sound ? previewSound { [e] in await store.sound(e) } : nil
    if reduced {
      if let wav = await heard, !Task.isCancelled { voice.play(wav) }
      return
    }
    guard let data = await store.animation(e), !Task.isCancelled else { return }
    let wav = await heard
    guard !Task.isCancelled else { return }
    var started = false
    let ok = player.play(data) { image in
      frame = image
      if !started {
        started = true
        if let wav { voice.play(wav) }
      }
    }
    guard ok else { return }
    try? await Task.sleep(for: .milliseconds(e.ms > 0 ? e.ms : cat.playMs))
    guard !Task.isCancelled else { return }
    player.stop()
    frame = nil
  }
}

/// An emote in its bubble, filling its place: the still, or `frame` of its animation.
private struct EmoteBubble: View {
  let e: Emote, cat: EmoteCatalog, frame: CGImage?
  var body: some View {
    GeometryReader { g in
      let w = g.size.width, h = g.size.height, k = EmoteLook.scale
      ZStack {
        EmoteArt(url: cat.listShell(for: e))
        if let frame {
          Image(decorative: frame, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        } else {
          EmoteArt(url: e.still)
        }
      }
      .frame(width: w * k, height: h * k)
      .offset(x: w / 2 - EmoteLook.middle.x / 164 * w * k, y: h / 2 - h * k / 2)
    }
  }
}

/// The card's sound: one WAV at a time on the ambient session (it never stops the
/// player's music), let go with the card.
@MainActor private final class LockerVoice {
  private var player: AVAudioPlayer?
  func play(_ wav: Data) {
    stop()
    let session = AVAudioSession.sharedInstance()
    if session.category != .ambient { try? session.setCategory(.ambient) }
    try? session.setActive(true)
    guard let p = try? AVAudioPlayer(data: wav) else { return }
    player = p
    p.play()
  }
  func stop() {
    player?.stop()
    player = nil
  }
}

/// A round plate pressed: pushed in, its shadow taken up.
private struct PressDown: GameButtonStyle {
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    configuration.label.offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 2 : 0)
  }
}

// MARK: - Pushed

/// The Locker pushed as a page (from a profile's Emotes row while the tab is not there):
/// the same page, its card over it.
struct LockerPushed: View {
  let model: GameModel
  @State private var locker = LockerModel()
  var body: some View {
    ZStack {
      HomeLook.sky.ignoresSafeArea()
      LockerTab(model: model, locker: locker, wide: false) { model.popPage() }
    }
    .overlay { LockerCardLayer(model: model, locker: locker, wide: false) }
    .toolbar(.hidden, for: .navigationBar)
    .onChange(of: model.account.signedIn) { _, now in
      if !now, model.homePath.last == .emotes { model.popPage() }
    }
  }
}

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  /// The Locker as a review picture asks for it (EMOTE_PAGE, with EMOTES_REVIEW):
  /// `shop` the Shop, `card` a Club emote's card over it (BUY), `short` a Pro emote's
  /// (the chips still to earn), `owned` an owned emote's, `fullsaid` the line at eight,
  /// `bottom` the Locker at its foot.
  @MainActor enum LockerReview {
    static func open(_ locker: LockerModel) {
      guard EmoteReview.mode != nil, let page = ProcessInfo.processInfo.environment["EMOTE_PAGE"],
        let cat = locker.cat, let mine = locker.mine
      else { return }
      let market = EmoteRules.marketOrder(cat, mine)
      switch page {
      case "shop": locker.shop = true
      case "card":
        locker.shop = true
        locker.open = market.first { $0.tier == "club" }?.ids.first
      case "short":
        locker.shop = true
        locker.open = market.first { $0.tier == "pro" }?.ids.first
      case "owned":
        locker.open = mine.fav.first
      case "fullsaid": locker.said = EmoteWords.favFull
      default: break
      }
    }
  }
#endif
