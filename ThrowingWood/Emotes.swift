import KubbPitch
import KubbRenderer
import SwiftUI

// Emotes (3.0; Jamie, 2026-12-14: they replace HOLLER): the web's src/ui/emotes.js and
// src/net/pitch.js "emotes", docs/EMOTES.md. On a pitch a signed-in member in a match has
// the Emotes button where HOLLER stood; it opens the picker (the eight favorites, then
// everything owned), and a tap sends one. Every emote plays at its place over the pitch
// (EmotePlaces.swift, shared with the Apple TV). Your profile has the shop (bought with
// chips; eight free) and every profile and pitch card the three most used. The catalog
// and its art are the site's, read at run time (`EmoteStore`): nothing is bundled, so a
// new emote needs no App Store build. Shown while `social.emotes` is on, or for an
// account the chips answer marks `preview`; with them shown HOLLER is gone everywhere.

extension GameModel {
  /// Emotes are shown (the web's `emotesOn`): pitches and accounts on, and emotes'
  /// switch, or this account's preview.
  var emotesShown: Bool {
    socialOn(.pitches) && socialOn(.accounts) && (socialOn(.emotes) || emotesPreview)
  }

  /// The pitch's emotes (or the review pictures').
  var emotes: PitchEmotes? {
    #if targetEnvironment(simulator)
      if let reviewEmotes { return reviewEmotes }
    #endif
    return online?.emotes
  }

  /// The Emotes button may show (the web's `mayEmote`; the review pictures' always).
  var emoteMay: Bool {
    #if targetEnvironment(simulator)
      if reviewEmotes != nil { return true }
    #endif
    return online?.emotes.may == true
  }
  /// This device aims: no button and no picker.
  var emoteAiming: Bool { online?.aiming == true }

  /// The switch, the preview or the pitch changed: the pitch's emotes on or off, HOLLER
  /// the other way round.
  func syncEmotes() {
    let on = emotesShown
    online?.emotes.turn(on)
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
    if !signedIn { noteEmotesPreview(nil) } else { learnEmotesPreview() }
  }

  /// The account's emotes for the shop.
  var emotesCalls: EmotesCalls { EmotesCalls(send: account.api.sendCall) }
}

// MARK: - The button

/// The Emotes button (the web's `.emote-btn`): the catalog's button art on a plain
/// plate, 52 by 48. For 2 s after a send it rests, dimmed with a ring running out.
struct EmoteButton: View {
  let model: GameModel
  let emotes: PitchEmotes
  /// Counted when a rest ends, so the button is drawn again then.
  @State private var rested = 0
  var body: some View {
    let _ = rested
    let resting = emotes.resting()
    Button {
      guard !emotes.resting() else { return }
      model.emoteOpen = true
    } label: {
      EmoteArt(url: emotes.store.catalog?.button.url ?? PitchEndpoints.site.appending(path: "art/emotes/button.png"))
        .frame(width: 40, height: 36)
        .frame(width: 52, height: TW.touch)
        .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.controlRadius))
        .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
        .background(
          RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.black.opacity(0.25)).offset(y: 2))
        .overlay { if resting { EmoteRestRing(until: emotes.restUntil) } }
        .opacity(resting ? 0.45 : 1)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(EmoteWords.button)
    .accessibilityIdentifier("emote-button")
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
  var body: some View {
    TimelineView(.animation) { _ in
      let left = Double(max(0, until - OnlinePitch.now())) / Double(EmoteTune.cooldownMs)
      RoundedRectangle(cornerRadius: TW.controlRadius)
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

// MARK: - The picker

/// The picker (the web's `.emote-sheet`, HOLLER's sheet's shape): the quick eight, then
/// ALL YOURS, then where to get more. A tap closes it and sends.
struct EmoteSheet: View {
  let model: GameModel
  let emotes: PitchEmotes
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    let size = screen.size, safe = screen.safe
    let width = min(520, size.width)
    let order = emotes.picker
    let cat = emotes.store.catalog
    ZStack(alignment: .bottom) {
      Color.clear.contentShape(Rectangle())
        .onTapGesture { model.emoteOpen = false }
        .accessibilityHidden(true)
      VStack(spacing: 0) {
        Capsule().fill(Color.woodHairline).frame(width: 44, height: 5).padding(.top, 8)
          .accessibilityHidden(true)
        HStack(alignment: .center) {
          Text(EmoteWords.title).font(displayFont(30, relativeTo: .title)).foregroundStyle(Color.woodInk)
            .accessibilityAddTraits(.isHeader)
          Spacer(minLength: 8)
          QuietButton(EmoteWords.close) { model.emoteOpen = false }
            .accessibilityIdentifier("emote-close")
        }
        .padding(.horizontal, 18)
        FitHeight {
          ScrollView {
            VStack(alignment: .leading, spacing: 12) {
              grid(order.quick, cat).accessibilityIdentifier("emote-quick")
              if !order.rest.isEmpty {
                Text(EmoteWords.allYours).labelStyle().foregroundStyle(Color.woodMuted)
                  .accessibilityAddTraits(.isHeader)
                grid(order.rest, cat).accessibilityIdentifier("emote-rest")
              }
              Text(EmoteWords.more).helperText()
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, safe.bottom + 20)
            .fixedSize(horizontal: false, vertical: true)
          }
          .scrollBounceBehavior(.basedOnSize)
        }
      }
      .frame(width: width)
      // as tall as its emotes, up to the cap (a `maxHeight` frame would grow to the cap)
      .modifier(CapHeight(most: min(560, size.height - safe.top - 12)))
      .background(Color.woodPaper, in: UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20))
      .overlay(
        UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20)
          .strokeBorder(Color.woodInk, lineWidth: TW.line)
      )
      .offset(y: TW.line)
      .dynamicTypeSize(.xSmall ... .accessibility1)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(EmoteWords.title)
      .accessibilityAddTraits(.isModal)
      .accessibilityAction(.escape) { model.emoteOpen = false }
      .accessibilityIdentifier("emote-picker")
      .transition(.move(edge: .bottom))
    }
    .ignoresSafeArea(edges: .bottom)
    // the catalog asked for (once in five minutes) when the picker opens
    .task { await emotes.store.load() }
  }

  /// Four to a row (plain rows: a lazy grid misjudges its height in `FitHeight`).
  private func grid(_ ids: [String], _ cat: EmoteCatalog?) -> some View {
    let rows = stride(from: 0, to: ids.count, by: 4).map { Array(ids[$0..<min($0 + 4, ids.count)]) }
    return VStack(spacing: 6) {
      ForEach(rows, id: \.self) { row in
        HStack(spacing: 6) {
          ForEach(0..<4, id: \.self) { i in
            if i < row.count { tile(row[i], cat) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
          }
        }
      }
    }
  }

  private func tile(_ id: String, _ cat: EmoteCatalog?) -> some View {
    let e = cat?.emote(id)
    return Button {
      model.emoteOpen = false
      emotes.send(id)
    } label: {
      EmoteArt(url: e?.still, store: emotes.store)
        .frame(width: 72, height: 72)
        .padding(2)
        .frame(maxWidth: .infinity)
        .background(Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
        .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(e?.name ?? id)
    .accessibilityIdentifier("emote-tile-\(id)")
  }
}

/// Offers its view no more than `most` high and takes the view's own height.
private struct CapHeight: ViewModifier {
  let most: CGFloat
  func body(content: Content) -> some View { CapLayout(most: most) { content } }
}

private struct CapLayout: Layout {
  let most: CGFloat
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard let view = subviews.first else { return .zero }
    return view.sizeThatFits(ProposedViewSize(width: proposal.width, height: min(proposal.height ?? most, most)))
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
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

/// The shop (the web's `openEmoteShop`), a page pushed from your profile: the balance,
/// the filters, then every emote, yours first. Yours have a star (eight at most, the
/// picker's quick eight); the rest a price and BUY, which asks once.
struct EmoteShopPage: View {
  let model: GameModel
  private let store = EmoteStore.shared
  @State private var cat: EmoteCatalog?
  /// The api's answer, with this page's favorites.
  @State private var mine: MyEmotes?
  @State private var filter = EmoteShopFilter.all
  @State private var said = ""
  /// The newest favorites not yet saved; saves go one at a time, each sending the newest.
  @State private var wantFav: [String]?
  @State private var saving = false
  @State private var buying: Emote?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        HStack(alignment: .center) {
          Text(EmoteWords.shopKicker).labelStyle().foregroundStyle(Color.woodMuted)
          Spacer(minLength: 8)
          if let mine {
            HStack(spacing: 6) {
              EmoteArt(url: cat?.chipCounter, store: store).frame(width: 24, height: 24)
              Text(EmoteWords.balance(mine.balance)).font(displayFont(26, relativeTo: .title2))
                .foregroundStyle(Color.woodInk)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("emote-shop-balance")
          }
        }
        if let cat, let mine {
          ScrollView(.horizontal, showsIndicators: false) {
            Segmented(
              label: "Show", choices: EmoteShopFilter.allCases.map { ($0, $0.word) }, value: $filter)
          }
          Text(EmoteWords.favHelp).helperText()
          AccountStatus(text: said).accessibilityIdentifier("emote-shop-said")
          let list = EmoteRules.shopOrder(cat, mine, filter: filter)
          let m = EmoteRules.mine(cat, mine)
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10)], spacing: 10) {
            ForEach(list) { e in
              tile(e, owned: m.owned.contains(e.id), starred: m.fav.contains(e.id), price: mine.prices.of(e))
            }
          }
          .accessibilityIdentifier("emote-shop-list")
        } else {
          Text(EmoteWords.loading).helperText()
          AccountStatus(text: said).accessibilityIdentifier("emote-shop-said")
        }
      }
      .padding(18)
      .frame(maxWidth: PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .background(Color.woodPaper.ignoresSafeArea())
    .navigationTitle(EmoteWords.shop)
    .navigationBarTitleDisplayMode(.inline)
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
    }
  }

  @MainActor static func loadMine(_ model: GameModel) async throws -> MyEmotes? {
    #if targetEnvironment(simulator)
      if let review = EmoteReview.mine() { return review }
    #endif
    return try await model.emotesCalls.mine()
  }

  private func tile(_ e: Emote, owned: Bool, starred: Bool, price: Int?) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      EmoteArt(url: e.still, store: store)
        .frame(maxWidth: 120, maxHeight: 120).aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: .infinity)
      Text(e.name).font(displayFont(16, relativeTo: .headline)).foregroundStyle(Color.woodInk)
        .lineLimit(2).minimumScaleFactor(0.8)
      Text(EmoteWords.tier(e)).font(bodyFont(14, .bold)).foregroundStyle(Color.woodMuted)
      Spacer(minLength: 0)
      HStack(alignment: .center, spacing: 6) {
        if owned {
          Text(EmoteWords.yours).labelStyle().foregroundStyle(Color.woodInk)
          Spacer(minLength: 4)
          Button {
            star(e.id)
          } label: {
            Text(starred ? "★" : "☆").font(.system(size: 22, weight: .bold))
              .foregroundStyle(Color.woodInk)
              .frame(width: 36, height: 36)
              .background(starred ? Color.woodGold : Color.woodPaper, in: Circle())
              .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
              .frame(width: TW.touch, height: TW.touch)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel(EmoteWords.star(e.name))
          .accessibilityAddTraits(starred ? .isSelected : [])
          .accessibilityIdentifier("emote-star")
        } else {
          HStack(spacing: 4) {
            EmoteArt(url: cat?.chipIcon, store: store).frame(width: 14, height: 14)
            Text(EmoteWords.price(price ?? 0)).font(bodyFont(15, .bold)).foregroundStyle(Color.woodInk)
          }
          .accessibilityElement(children: .combine)
          .accessibilityLabel(EmoteWords.balance(price ?? 0))
          Spacer(minLength: 4)
          Button(EmoteWords.buy) {
            said = ""
            buying = e
          }
          .buttonStyle(WoodButton(side: 10))
          .accessibilityLabel("\(EmoteWords.buy) \(e.name)")
          .accessibilityIdentifier("emote-buy")
        }
      }
    }
    .padding(10)
    .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
    .background(owned ? Color.woodField : Color.white, in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("emote-item-\(e.id)")
  }

  /// A star on or off: drawn at once, then saved, one save at a time, each sending the
  /// newest list (an answer to an older list never replaces a newer one; nothing new,
  /// nothing sent).
  private func star(_ id: String) {
    guard let cat, let mine else { return }
    let m = EmoteRules.mine(cat, mine)
    let next = EmoteRules.toggleFav(m.fav, id, owned: m.owned)
    if next.full {
      said = EmoteWords.favFull
      return
    }
    said = ""
    wantFav = next.fav
    self.mine?.fav = next.fav
    saveFavs()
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
        if let mine { model.emotes?.favSaved(mine) }
      } catch {
        wantFav = nil
        said = EmoteWords.failed
        if let again = try? await Self.loadMine(model) { mine = again }
      }
    }
  }

  /// BUY's question answered: the api's answer, with this page's favorites (only a
  /// favorites save changes them). A refusal is said on the question.
  private func buy(_ e: Emote) async throws {
    var r = try await model.emotesCalls.buy(e.id)
    r.fav = wantFav ?? mine?.fav ?? r.fav
    mine = r
    buying = nil
    // a new card that carries it, and the pitch joined again
    model.emotes?.bought()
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

/// A profile's or a pitch's three most used emotes (the web's `mostUsedSection`): each
/// its still, name and "N times". Nothing when there are none, or none the catalog knows.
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
          VStack(alignment: .leading, spacing: 4) {
            SectionHead(title)
            ForEach(Array(top.enumerated()), id: \.element.id) { n, x in
              HStack(spacing: 12) {
                EmoteArt(url: cat.emote(x.id)?.still, store: store).frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 1) {
                  Text(cat.emote(x.id)?.name ?? x.id).font(bodyFont(17, .bold)).foregroundStyle(Color.woodInk)
                    .lineLimit(1).minimumScaleFactor(0.7)
                  Text(EmoteWords.times(x.count)).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
              }
              .frame(minHeight: TW.touch)
              .accessibilityElement(children: .combine)
              .hairlineRow(last: n == top.count - 1)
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
}

#if targetEnvironment(simulator)
  /// The review pictures' emotes (simulator only, EMOTES_REVIEW with REVIEW_ACCOUNT): an
  /// invented account's, never a real one's.
  enum EmoteReview {
    static func mine() -> MyEmotes? {
      guard ProcessInfo.processInfo.environment["EMOTES_REVIEW"] != nil else { return nil }
      let free = ["crying-baton", "laughing-kubb", "my-bad", "crown-tip", "pitch-wave", "close-one", "heartwood", "ready"]
      return MyEmotes(
        owned: free + ["side-eye-king", "on-fire"], fav: ["on-fire", "ready", "crown-tip"],
        prices: EmotePrices(beginner: 250, club: 1000, pro: 2500, flags: 250), balance: 1340,
        used: ["on-fire": 12, "ready": 7, "crown-tip": 3])
    }
  }
#endif
