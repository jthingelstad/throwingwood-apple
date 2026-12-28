import KubbPitch
import KubbRenderer
import SwiftUI

// The gift card (3.2; the web's src/ui/look/gift.jsx, the gift screen canvas, backend/api/
// API.md "The gift screen"; Jamie, 2026-12-18: "Build it into 3.2"): the chips and emotes
// Throwing Wood gave a signed-in player since they last looked, shown once over the home
// when nothing else is over it (the opening, a card, a page), never during a match, never
// for a guest. A paper card over the home dimmed with ink, a wood band in label type, then
//
//   chips      the chip on a baton disc, the gift's title, "+1,000 chips", its message,
//              the balance, LATER and OPEN THE SHOP
//   an emote   the emote in a baton frame, played once without its sound (its still with
//              Reduce Motion), the gift's title ("A new emote" without one), its name and
//              tier, the message, LATER and SEE IT IN THE LOCKER
//   several    "While you were away", a row each (art, amount or name, the words), the
//              balance, LATER and OPEN THE SHOP
//
// LATER, the go button and a tap on the dim all mark every gift shown as seen
// (`account/news/seen`), so no device shows them again. The words of a gift are the
// server's. A failed `account/news` shows nothing. A gift whose emote cannot be shown yet
// stays off the card, unseen, until it can (`GiftView.of`).

extension GameModel {
  /// The home's ask of `account/news`, once its chips have answered (so the Locker's tab,
  /// and the go button, are known) and again when the player comes back to it (`GiftAsks`:
  /// at most every five minutes an account). A failure shows nothing, and the next return
  /// asks again.
  func loadGifts() async {
    // a card another account's answer left (signed out while a page was over the home)
    if let old = giftsFor, old != account.account?.id {
      gifts = nil; giftBalance = nil; giftsFor = nil
      giftAsks.done(old, retry: true)
    }
    guard chipsAsked, homeWho.signedIn, let id = account.account?.id, giftAsks.start(id) else { return }
    guard let news = await askedNews() else { return giftAsks.done(id, retry: true) }
    guard !news.gifts.isEmpty, account.account?.id == id else { return giftAsks.done(id) }
    // the gifts are paid: the chips and emotes kept from before them are old
    account.api.kept.forget(keeping: [KeptAnswers.account])
    if let b = news.balance { noteChipsBalance(b) }
    let cat = await EmoteStore.shared.load()
    guard account.account?.id == id else { return giftAsks.done(id) }
    var known: ((String) -> Bool)? = cat.map { cat in { cat.emote($0) != nil } }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if GiftReview.on { known = GiftReview.known }
    #endif
    // an emote gift with no catalog to show it from waits, unseen, for the next return
    if known == nil, news.gifts.contains(where: { $0.emote != nil }) { giftAsks.retry(id) }
    guard let view = GiftView.of(news.gifts, known: known, locker: homeTabs.contains(.locker)) else {
      return giftAsks.done(id)
    }
    giftBalance = news.balance
    giftsFor = id
    gifts = view
  }

  /// The api's answer, nil when it gave none.
  private func askedNews() async -> GiftNews? {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = GiftReview.news() { return review }
    #endif
    if let told = account.api.takeNews() { return told }
    return (try? await NewsCalls(send: account.api.sendCall).mine()) ?? nil
  }

  /// The card closed, whichever way: every gift it showed is seen, here and on every
  /// device; the balance the answer gives goes to the top bar.
  func giftsSeen() {
    guard let view = gifts else { return }
    gifts = nil
    giftBalance = nil
    let id = account.account?.id
    if let giftsFor { giftAsks.done(giftsFor) }
    // only the account the gifts are for marks them seen
    guard let id, giftsFor == id else { giftsFor = nil; return }
    giftsFor = nil
    Task { [weak self] in
      guard let self else { return }
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        if GiftReview.on { return }
      #endif
      let after = try? await NewsCalls(send: account.api.sendCall).seen(view.ids)
      if let b = after?.balance, account.account?.id == id { noteChipsBalance(b) }
    }
  }

  /// Whether the home may show the card now: nothing else over it (the opening, a Locker
  /// card, a page, a sheet, a game mode), and the gifts are the signed-in account's.
  func giftsShowable(opening: Bool, lockerCard: Bool) -> Bool {
    gifts != nil && giftsFor != nil && giftsFor == account.account?.id && !opening && !lockerCard && screen == .home && modeLaunch == nil && homePath.isEmpty && accountSheet == nil && !settingsOver
      && error == nil && notice == nil && update != .updateToKeepPlaying && replayRefusal == nil && !replayLoading
      && homeWho.signedIn
  }
}

/// The card over the whole home, bars and all.
struct GiftCardLayer: View {
  let model: GameModel
  let locker: LockerModel
  let wide: Bool

  var body: some View {
    if let view = model.gifts {
      ZStack {
        Color(red: 22 / 255, green: 19 / 255, blue: 15 / 255).opacity(0.45)
          .ignoresSafeArea()
          .contentShape(Rectangle())
          .onTapGesture { choose(.later, view) }
          .accessibilityHidden(true)
        GiftCard(view: view, balance: model.giftBalance) { choose($0, view) }
          .frame(maxWidth: 420)
          .padding(.horizontal, TW.cardSide).padding(.top, 14).padding(.bottom, TW.cardShadow + 1)
          .modifier(FitOrScroll())
          .padding(.vertical, 16)
      }
      .transition(.opacity)
      .accessibilityAddTraits(.isModal)
      .accessibilityAction(.escape) { choose(.later, view) }
      .accessibilityIdentifier("gift-layer")
      #if targetEnvironment(macCatalyst)
      .modifier(MacLayer { choose(.later, view) })
      #endif
      .onAppear {
        if UIAccessibility.isVoiceOverRunning { AccessibilityNotification.ScreenChanged(nil).post() }
      }
    }
  }

  /// LATER (or the dim), or the go button: seen either way; the go button opens the Shop,
  /// or the Locker with the emote's card.
  private func choose(_ how: GiftCard.Choice, _ view: GiftView) {
    model.giftsSeen()
    guard how == .go else { return }
    switch view.go {
    case .shop:
      locker.show(.shop)
      model.showTab(.locker)
    case .locker:
      if let id = view.items.first?.emote { locker.show(.emote(id)) }
      model.showTab(.locker)
    case .ok:
      break
    }
  }
}

struct GiftCard: View {
  enum Choice { case later, go }
  let view: GiftView
  let balance: Int?
  let choose: (Choice) -> Void
  @Environment(\.dynamicTypeSize) private var type
  private let store = EmoteStore.shared

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: TW.cardRadius)
    VStack(spacing: 0) {
      Text(view.many ? GiftWords.bandMany : GiftWords.band)
        .labelStyle().foregroundStyle(Color.onLightInk)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(HomeLook.wood)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.woodInk).frame(height: TW.line) }
        .accessibilityIdentifier("gift-band")
      VStack(alignment: view.kind == .several ? .leading : .center, spacing: TW.rowGap) {
        content
        buttons.padding(.top, 6)
      }
      .multilineTextAlignment(view.kind == .several ? .leading : .center)
      .padding(.horizontal, 20).padding(.top, view.kind == .several ? 20 : 24).padding(.bottom, 20)
      .frame(maxWidth: .infinity)
    }
    .foregroundStyle(Color.onLightInk)
    .background(Color.woodPaper, in: shape)
    .clipShape(shape)
    .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(shape.fill(Color.woodInk).offset(x: TW.cardShadow, y: TW.cardShadow))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("gift-card")
    .accessibilityValue(kindValue)
  }

  /// What a UI test reads: the card's kind.
  private var kindValue: String {
    switch view.kind {
    case .chips: "chips"
    case .emote: "emote"
    case .several: "several"
    }
  }

  @ViewBuilder private var content: some View {
    switch view.kind {
    case .several: several
    case .emote: emote(view.items[0])
    case .chips: chips(view.items[0])
    }
  }

  // MARK: - One gift of chips

  @ViewBuilder private func chips(_ g: GiftView.Item) -> some View {
    ZStack {
      Circle().fill(Color.woodBaton).overlay(Circle().strokeBorder(Color.woodInk, lineWidth: TW.line))
      ChipPicture(size: 72)
    }
    .frame(width: 120, height: 120)
    .modifier(PopIn())
    .accessibilityHidden(true)
    .task { await store.load() }
    if !g.title.isEmpty {
      Text(g.title).cardTitle().multilineTextAlignment(.center).accessibilityIdentifier("gift-title")
    }
    Text(GiftWords.chips(g.chips)).font(displayFont(48, relativeTo: .largeTitle))
      .lineLimit(1).minimumScaleFactor(0.6)
      .modifier(PopIn(delay: 0.12))
      .accessibilityIdentifier("gift-chips")
    message(g.message)
    balanceRow
  }

  // MARK: - One emote

  @ViewBuilder private func emote(_ g: GiftView.Item) -> some View {
    let e = g.emote.flatMap { store.catalog?.emote($0) }
    if let e {
      GiftEmote(e: e, store: store)
        .aspectRatio(246 / 186, contentMode: .fit)
        .frame(maxWidth: 246)
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(Color.woodBaton, in: RoundedRectangle(cornerRadius: TW.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: TW.cardRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
        .modifier(PopIn())
        .accessibilityHidden(true)
    }
    Text(GiftWords.headline(g)).cardTitle().multilineTextAlignment(.center).accessibilityIdentifier("gift-title")
    HStack(spacing: 8) {
      Text(e?.displayName ?? "").font(displayFont(24, relativeTo: .title2)).accessibilityIdentifier("gift-emote")
      if let tier = GiftWords.tier(e) {
        Text(tier).labelStyle()
          .padding(.horizontal, 8).padding(.vertical, 2)
          .background(Color.woodBaton, in: RoundedRectangle(cornerRadius: TW.controlRadius))
          .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
      }
    }
    .accessibilityElement(children: .combine)
    if g.chips > 0 {
      Text(GiftWords.chips(g.chips)).font(displayFont(24, relativeTo: .title2)).modifier(PopIn(delay: 0.12))
    }
    message(g.message)
    if view.chips { balanceRow }
  }

  // MARK: - Several

  @ViewBuilder private var several: some View {
    Text(GiftWords.several).cardTitle().accessibilityIdentifier("gift-title")
    VStack(spacing: 0) {
      ForEach(Array(view.items.enumerated()), id: \.element.id) { i, g in
        if i > 0 { Rectangle().fill(Color.woodLine).frame(height: TW.hairline) }
        row(g)
      }
    }
    .background(Color.white, in: RoundedRectangle(cornerRadius: TW.controlRadius))
    .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
    if view.chips { balanceRow }
  }

  private func row(_ g: GiftView.Item) -> some View {
    let e = g.emote.flatMap { store.catalog?.emote($0) }
    let shape = e == nil ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: TW.controlRadius))
    return HStack(spacing: 12) {
      ZStack {
        shape.fill(Color.woodBaton)
        if let e {
          EmoteArt(url: e.still, store: store).frame(width: 54, height: 41)
        } else {
          ChipPicture(size: 36)
        }
        shape.stroke(Color.woodInk, lineWidth: TW.chipLine)
      }
      .frame(width: 56, height: 56).clipShape(shape)
      .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(e?.displayName ?? GiftWords.chips(g.chips)).font(displayFont(24, relativeTo: .title3))
          .fixedSize(horizontal: false, vertical: true)
        // an emote with chips says both, as the card of one gift does
        if e != nil, g.chips > 0 {
          Text(GiftWords.chips(g.chips)).font(displayFont(18, relativeTo: .headline))
            .fixedSize(horizontal: false, vertical: true)
        }
        let note = GiftWords.note(g)
        if !note.isEmpty {
          Text(note).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.onLightMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, 12).padding(.vertical, 10)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("gift-row-\(g.id)")
  }

  // MARK: - The parts

  @ViewBuilder private func message(_ text: String) -> some View {
    if !text.isEmpty {
      Text(text).font(bodyFont(17, relativeTo: .body)).lineSpacing(3)
        .frame(maxWidth: 300)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("gift-message")
    }
  }

  /// "YOUR CHIPS" and the balance, counting up from before the gifts as the end card's
  /// chips row does.
  @ViewBuilder private var balanceRow: some View {
    if let balance {
      let given = view.items.reduce(0) { $0 + $1.chips }
      HStack {
        Text(GiftWords.yourChips).labelStyle().foregroundStyle(Color.onLightMuted)
        Spacer(minLength: 8)
        CountingText(balance, from: max(0, balance - given), format: ChipsWords.number)
          .font(displayFont(24, relativeTo: .title2))
      }
      .padding(.horizontal, 14).padding(.vertical, 10)
      .frame(maxWidth: .infinity)
      .background(Color.woodBaton, in: RoundedRectangle(cornerRadius: TW.controlRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
      .padding(.top, 4)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(GiftWords.balanceSpoken(balance))
      .accessibilityIdentifier("gift-balance")
    }
  }

  /// LATER (quiet) and the go button (marigold, last); stacked at the accessibility sizes.
  private var buttons: some View {
    let layout =
      type.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
    return layout {
      QuietButton(GiftWords.later) { choose(.later) }
        .accessibilityIdentifier("gift-later")
      Button { choose(.go) } label: { Text(GiftWords.go(view.go)).frame(maxWidth: .infinity) }
        .buttonStyle(WoodButton(accent: true))
        .accessibilityIdentifier("gift-go")
    }
    .frame(maxWidth: .infinity)
  }
}

/// The one emote, played once as the card opens with no sound (nobody asked for one), its
/// still before and after; under Reduce Motion the still alone.
private struct GiftEmote: View {
  let e: Emote
  let store: EmoteStore
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var frame: CGImage?
  @State private var player = EmoteAnimation()

  var body: some View {
    ZStack {
      if let frame {
        Image(decorative: frame, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
      } else {
        EmoteArt(url: e.still, store: store)
      }
    }
    .task(id: e.id) { await play() }
    .onChange(of: reduced) { _, on in if on { still() } }
    .onDisappear { still() }
  }

  private func still() {
    player.stop()
    frame = nil
  }

  private func play() async {
    still()
    guard !reduced, let data = await store.animation(e), !Task.isCancelled, !UIAccessibility.isReduceMotionEnabled,
      player.play(data, frame: { frame = $0 })
    else { return }
    try? await Task.sleep(for: .milliseconds(e.ms > 0 ? e.ms : store.catalog?.playMs ?? 0))
    guard !Task.isCancelled else { return }
    still()
  }
}

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  /// The card as a review asks for it (GIFT_REVIEW `chips`, `emote`, `several`, or `held`:
  /// an emote gift with no catalog to show it from until the home asks a second time):
  /// gifts made up here, never asked of an api, and never marked seen.
  @MainActor enum GiftReview {
    static var on: Bool { ProcessInfo.processInfo.environment["GIFT_REVIEW"] != nil }
    private static var asks = 0
    /// The review's emote counts as known, so the card needs no site.
    static var known: ((String) -> Bool)? {
      ProcessInfo.processInfo.environment["GIFT_REVIEW"] == "held" && asks < 2 ? nil : { _ in true }
    }
    static func news() -> GiftNews? {
      asks += 1
      let chips = Gift(
        id: "review-chips", chips: 1000, title: "A gift for you", message: "A thousand chips from us. Pick yourself an emote.")
      let emote = Gift(id: "review-emote", chips: 100, emote: "popcorn-kubb", title: "Thank you", message: "Enjoy the show.")
      switch ProcessInfo.processInfo.environment["GIFT_REVIEW"] {
      case "chips": return GiftNews(gifts: [chips], balance: 1240)
      case "emote", "held": return GiftNews(gifts: [emote], balance: 1240)
      case "several": return GiftNews(gifts: [chips, emote], balance: 1240)
      default: return nil
      }
    }
  }
#endif
