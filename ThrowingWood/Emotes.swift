import KubbPitch
import KubbRenderer
import SwiftUI

// Emotes (3.0; Jamie, 2026-12-14): the web's src/ui/emotes.js and
// src/net/pitch.js "emotes", docs/EMOTES.md. A signed-in player has the Emotes button
// nearly anytime (Jamie, 2026-12-14: "I should be able to send emotes
// pretty much anytime in the game"): through their own aim and throw, on a pitch through
// the match and its end card, and in a match on this device alone (solo against bots, a
// Backyard game, practice), where an emote plays here only. It opens the picker (the eight
// favorites, 4 by 2, in a small panel by the button), and a tap sends one. Every emote plays at its place
// over the pitch (EmotePlaces.swift, shared with the Apple TV). The Locker tab
// (Locker.swift) has your emotes, where the favorites are starred, and the Shop, bought
// with chips (eight free) and every profile and pitch card the three most used. Every emote in
// a list sits on the catalog's tail-free bubble in its tier's outline (`EmoteTileArt`),
// never bare. The catalog and its art are the site's, read at run time (`EmoteStore`):
// nothing is bundled, so a new emote needs no App Store build. Shown while
// `social.emotes` is on, or for an account the chips answer marks `preview`.

extension GameModel {
  /// Emotes are shown (the web's `emotesOn`): pitches and accounts on, and emotes'
  /// switch, or this account's preview.
  var emotesShown: Bool {
    socialOn(.pitches) && socialOn(.accounts) && (socialOn(.emotes) || emotesPreview)
  }

  /// The pitch's emotes, this device's own match's with no pitch, or the review
  /// pictures'. A shared match opened by its code (watched from its kept replay) has none.
  var emotes: PitchEmotes? {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let reviewEmotes { return reviewEmotes }
    #endif
    if let replay { return replay.emotes }
    if let online { return online.emotes }
    return sealed == nil ? localEmotes : nil
  }

  /// The Emotes button may show (the web's `mayEmote`; the review pictures' always).
  /// Never hidden for this device's own aim: a tap on it or in the picker is not a touch
  /// on the pitch, so it never starts, moves or lets go a throw.
  var emoteMay: Bool {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if reviewEmotes != nil { return true }
    #endif
    return replay == nil && emotes?.may == true
  }

  /// Where this device's own emotes play with no pitch: the near place while a solo
  /// match, a Backyard game or a practice is open (its menu and cards over it included);
  /// the crowd's while the bots are watched (the web's `place()`); none on a pitch, a
  /// shared match or away from a match, so what plays goes.
  func syncLocalEmotes() {
    let mine = replay == nil && online == nil && sealed == nil && (bots != nil || inMatch)
    let place: EmotePlace? = mine ? (bots != nil ? .crowd : .near) : nil
    if localEmotes.local != place { localEmotes.local = place }
    if !mine, localEmotes.on, online == nil { emoteOpen = false }
  }

  /// The local emotes read the account's emotes, play their sounds with SOUND and send
  /// nothing (made once, with the model).
  func wireLocalEmotes() {
    let emotes = localEmotes
    configurePlayerEmotes(emotes)
    wireBotEmotes(emotes)
    emotes.turn(emotesShown)
  }

  /// Where a replay's own emotes play again: seen and heard, never sent. The crowd's
  /// place holds it open, and the match's places are the replay's to give.
  func replayEmotes() -> PitchEmotes {
    let emotes = PitchEmotes()
    emotes.soundOn = { [weak self] in self?.feedback.emoteSound == true }
    emotes.soundOut = { [weak self] cue in self?.feedback.emote(cue) }
    emotes.local = .crowd
    emotes.turn(emotesShown)
    return emotes
  }

  private func configurePlayerEmotes(_ emotes: PitchEmotes) {
    emotes.loadMine = { [weak self] in
      guard let self, account.isOn, account.signedIn else { return nil }
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        if let review = EmoteReview.mine() { return review }
      #endif
      return try await EmotesCalls(send: account.api.sendCall).mine()
    }
    emotes.signedIn = { [weak self] in self.map { $0.account.isOn && $0.account.signedIn } ?? false }
    emotes.soundOn = { [weak self] in self?.feedback.emoteSound == true }
    emotes.soundOut = { [weak self] cue in self?.feedback.emote(cue) }
  }

  // MARK: The bots' emotes (engine 3.2.1 `banter`; docs/EMOTES.md "Bots")

  /// The board whose match a bot may emote in: the pitch's, or this device's own match
  /// while one is open; none in a replay or a shared match opened by its code.
  var banterBoard: PitchSession? {
    if replay != nil { return nil }
    if let online { return online.board }
    return sealed == nil && localEmotes.local == .near ? offline : nil
  }

  /// Each frame of the board: after a throw has come to rest, the engine says whether a
  /// bot reacts (once a landing), and its emote waits its delay.
  func botBanterFrame() {
    guard let emotes, emotes.on, let board = banterBoard, let e = botBanter.after(board) else { return }
    showBot(e, on: board, emotes)
  }

  /// A bot's emote after its delay, only on the board that asked (a match left or a new
  /// one begun drops it) and never while a throw plays there.
  private func showBot(_ e: BotEmote, on board: PitchSession, _ emotes: PitchEmotes) {
    emotes.botQuiet = { [weak self, weak board] in
      guard let self, let board, banterBoard === board else { return true }
      return board.playing
    }
    emotes.bot(e)
  }

  /// A person's emote may get a bot's answer; a throw in flight drops a waiting one.
  func wireBotEmotes(_ emotes: PitchEmotes) {
    emotes.onPersonEmote = { [weak self, weak emotes] id, side in
      guard let self, let emotes, let board = banterBoard,
        let e = botBanter.answer(board, emote: id, side: side, now: OnlinePitch.now())
      else { return }
      showBot(e, on: board, emotes)
    }
  }

  /// The switch, the preview or the pitch changed: the pitch's emotes on or off.
  func syncEmotes() {
    let on = emotesShown
    online?.emotes.turn(on)
    localEmotes.turn(on)
    replay?.emotes?.turn(on)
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
    wireBotEmotes(pitch.emotes)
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
  var emotesCalls: EmotesCalls { emotesCalls() }
  /// The same, its read kept (KeptAnswers): `onFresh` hears a newer answer is kept.
  func emotesCalls(onFresh: (@MainActor () -> Void)? = nil) -> EmotesCalls {
    EmotesCalls(send: account.api.keptSend(onFresh: onFresh))
  }

  /// Favorites saved in the shop: every picker takes them, the pitch's and this device's
  /// own, so leaving a pitch for solo or practice never shows the old ones (Codex on #287).
  func emotesFavSaved(_ mine: MyEmotes) {
    online?.emotes.favSaved(mine)
    localEmotes.favSaved(mine)
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      reviewEmotes?.favSaved(mine)
    #endif
  }

  /// A purchase: the pitch's card renewed with it, and this device's own picker reads the
  /// account again.
  func emotesBought() {
    online?.emotes.bought()
    localEmotes.bought()
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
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
      spots: .phone(size: screen.size, safe: screen.safe, upright: !screen.wide,
                    headerBottom: screen.wide ? model.headerBottom : model.cueBottom ?? model.headerBottom)
    )
    .accessibilitySortPriority(4)
    if open, model.emoteOpen, model.emoteMay {
      EmotePicker(model: model, emotes: emotes).accessibilitySortPriority(30)
    }
  }
}

// A mode has its own pitch or local board, independent of any Kubb
// session underneath its full-screen cover. Use the same picker and
// limiter. The bubble layer never consumes an aiming or throwing gesture.
extension GameModel {
  var modeEmotes: ModeEmoteDisplay {
    ModeEmoteDisplay(enabled: { [weak self] in self?.emotesShown == true }, configure: { [weak self] emotes in
      self?.configurePlayerEmotes(emotes)
    }, layer: { [weak self] emotes, swinging, place in
      guard let self else { return AnyView(EmptyView()) }
      return AnyView(ModeReactions(model: self, emotes: emotes, swinging: swinging, place: place))
    })
  }
}

private struct ModeReactions: View {
  let model: GameModel
  let emotes: PitchEmotes
  let swinging: Bool
  /// The button's frame in the screen's points (ModeFoot).
  let place: CGRect
  var body: some View {
    GeometryReader { geometry in
      let origin = geometry.frame(in: .global).origin
      let screen = ScreenGeometry(size: geometry.size)
      ZStack(alignment: .topLeading) {
        EmotePlacesView(emotes: emotes,
          spots: .phone(size: screen.size, safe: screen.safe, upright: !screen.wide, headerBottom: nil))
        if emotes.buttonShown {
          EmoteButton(model: model, emotes: emotes, round: true)
            .opacity(swinging ? EmoteTune.swingDim : 1)
            .frame(width: place.width, height: place.height)
            .offset(x: place.minX - origin.x, y: place.minY - origin.y)
          if model.emoteOpen {
            EmotePicker(model: model, emotes: emotes)
              .environment(\.screenGeometry, screen)
              .accessibilitySortPriority(30)
          }
        }
      }
    }
    .onAppear { model.feedback.onPitch = true }
    .onDisappear {
      model.emoteOpen = false
      model.feedback.onPitch = model.feelsPitch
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
  /// First at a tap (the throw tray closes its open plate).
  var tapped: () -> Void = {}
  /// Counted when a rest ends, so the button is drawn again then.
  @State private var rested = 0
  var body: some View {
    let _ = rested
    let resting = emotes.resting()
    Button {
      tapped()
      guard !emotes.resting() else { return }
      model.emoteOpen = true
    } label: {
      let art = EmoteArt(url: emotes.store.catalog?.button.url ?? PitchEndpoints.site.appending(path: "art/emotes/button.png"))
      if round {
        art.frame(width: 40, height: 36)
          .opacity(resting ? 0.45 : 1)
          .frame(width: 56, height: 56)
          .background(Circle().fill(Color.woodPaper))
          .overlay { if resting { EmoteRestRing(until: emotes.restUntil) } }
          .contentShape(Circle())
      } else {
        // the end card's head: a 48 ring of ink (the web's .end-head .emote-btn)
        art.frame(width: 32, height: 29)
          .opacity(resting ? 0.45 : 1)
          .frame(width: TW.touch, height: TW.touch)
          .background(Circle().fill(Color.woodPaper))
          .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: TW.line))
          .overlay { if resting { EmoteRestRing(until: emotes.restUntil) } }
          .contentShape(Circle())
      }
    }
    .buttonStyle(.gamePlain)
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

/// The rest's ring: 28% black round the disc's edge, running out over the 2 s (the web's
/// conic gradient under its mask).
private struct EmoteRestRing: View {
  let until: Int
  var body: some View {
    TimelineView(.animation) { _ in
      let left = Double(max(0, until - OnlinePitch.now())) / Double(EmoteTune.cooldownMs)
      Circle().strokeBorder(Color.black.opacity(0.28), lineWidth: 4.5)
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
  /// How much larger than its cell the artboard is drawn (the Shop's tiles: 1.6).
  var scale: CGFloat = EmoteLook.scale
  var body: some View {
    Color.clear
      .aspectRatio(EmoteLook.ratio, contentMode: .fit)
      .overlay {
        GeometryReader { g in
          let w = g.size.width, h = g.size.height, k = scale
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
struct EmotePress: GameButtonStyle {
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .offset(x: configuration.isPressed ? 1 : 0, y: configuration.isPressed ? 2 : 0)
  }
}

/// Rows of `across`, each cell the same width; a short last row keeps its cells' width.
struct EmoteRows<Cell: View>: View {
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
/// its left, or above it when there is no room below, kept on the screen. It opens on the
/// eight favorites, 4 by 2, then pages of eight with every other emote owned (web 3.2.22;
/// Jamie, 2026-12-19: "the favorite 8 are the first options I should see however I should
/// be able to swipe to see all the emotes I own and send any of them"): a sideways swipe,
/// or ‹ and › under the grid with a dot a page. One tap sends that emote and closes it; a
/// tap anywhere else closes it and goes no further (never a throw).
struct EmotePicker: View {
  let model: GameModel
  let emotes: PitchEmotes
  @Environment(\.screenGeometry) private var screen
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var page = 0
  /// A swipe is under way: the tap its release makes sends nothing.
  @State private var swiping = false

  /// A swipe this far sideways, and mostly sideways, turns the page (the web's swipePx).
  static let swipe: CGFloat = 36
  /// The ‹ › row under the grid: its height and its gap above.
  static let navHeight: CGFloat = 44, navGap: CGFloat = 6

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
    let pages = emotes.pickerPages
    let many = pages.count > 1
    let grid = Self.size(width: size.width - safe.left - safe.right, count: pages.map(\.count).max() ?? 0)
    let panel = CGSize(width: grid.width, height: grid.height + (many ? Self.navHeight + Self.navGap : 0))
    let inner = grid.width - 2 * Self.inset
    let shown = min(page, pages.count - 1)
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
        VStack(spacing: Self.navGap) {
          // the pages side by side on a track that slides; only the page shown is there
          // for touch and VoiceOver
          HStack(alignment: .top, spacing: 0) {
            ForEach(Array(pages.enumerated()), id: \.offset) { i, ids in
              EmoteRows(ids: ids, across: 4, hGap: Self.gap, vGap: Self.gap) { id in tile(id, cat) }
                .frame(width: inner, alignment: .top)
                .opacity(i == shown ? 1 : 0)
                .allowsHitTesting(i == shown)
                // Keep each tile addressable inside the named page.
                .accessibilityElement(children: .contain)
                .accessibilityHidden(i != shown)
                .accessibilityIdentifier(i == 0 ? "emote-quick" : "emote-page-\(i)")
            }
          }
          .offset(x: -CGFloat(shown) * inner)
          .frame(width: inner, alignment: .leading)
          .clipped()
          .contentShape(Rectangle())
          .simultaneousGesture(
            DragGesture(minimumDistance: 12)
              .onChanged { d in if abs(d.translation.width) >= 10, !swiping { swiping = true } }
              .onEnded { d in
              // only the release that ends it is the swipe's: the next tap sends
              DispatchQueue.main.async { swiping = false }
              let dx = d.translation.width, dy = d.translation.height
              guard abs(dx) >= Self.swipe, abs(dx) >= abs(dy) * 1.2 else { return }
              go(shown + (dx < 0 ? 1 : -1), of: pages.count)
            })
          if many { nav(shown, of: pages.count) }
        }
          .padding(Self.inset)
          .frame(width: panel.width, height: panel.height, alignment: .top)
          .background(EmoteLook.grass)
          .clipShape(RoundedRectangle(cornerRadius: 14))
          .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.woodInk, lineWidth: TW.line))
          .background(CardDrop(radius: 14, offset: TW.controlShadow))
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

  /// Page `i` shown (within the pages there are).
  private func go(_ i: Int, of n: Int) {
    guard i >= 0, i < n, i != page else { return }
    withAnimation(reduced ? nil : .easeOut(duration: 0.2)) { page = i }
  }

  /// ‹, a dot a page, ›: under the grid when there is more than the favorites' page.
  private func nav(_ shown: Int, of n: Int) -> some View {
    HStack(spacing: 8) {
      step("chevron.left", EmoteWords.pagePrevious, "emote-previous", enabled: shown > 0) { go(shown - 1, of: n) }
      HStack(spacing: 5) {
        ForEach(0..<n, id: \.self) { k in
          Circle().strokeBorder(Color.woodInk, lineWidth: 1.5)
            .background(Circle().fill(k == shown ? Color.woodInk : .clear))
            .frame(width: 7, height: 7)
        }
      }
      .frame(maxWidth: .infinity)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(EmoteWords.page(shown + 1, n))
      .accessibilityAdjustableAction { d in
        switch d {
        case .increment: go(shown + 1, of: n)
        case .decrement: go(shown - 1, of: n)
        @unknown default: break
        }
      }
      step("chevron.right", EmoteWords.pageNext, "emote-next", enabled: shown < n - 1) { go(shown + 1, of: n) }
    }
    .frame(height: Self.navHeight)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("emote-nav")
  }

  private func step(_ symbol: String, _ label: String, _ id: String, enabled: Bool, _ action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 15, weight: .heavy)).foregroundStyle(Color.woodInk)
        .frame(width: 44, height: 36)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.woodPaper))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: 2))
        .frame(width: 48, height: Self.navHeight)
        .contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .disabled(!enabled)
    .opacity(enabled ? 1 : 0.35)
    .accessibilityLabel(label)
    .accessibilityIdentifier(id)
    // a keyboard's Page Up and Page Down turn it too
    .keyboardShortcut(symbol == "chevron.left" ? .pageUp : .pageDown, modifiers: [])
  }

  private func tile(_ id: String, _ cat: EmoteCatalog?) -> some View {
    let e = cat?.emote(id)
    return Button {
      guard !swiping else { return }
      model.emoteOpen = false
      emotes.send(id)
    } label: {
      EmoteTileArt(emote: e, cat: cat, store: emotes.store).contentShape(Rectangle())
    }
    .buttonStyle(EmotePress())
    .accessibilityLabel(e?.displayName ?? id)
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
    .buttonStyle(.gamePlain)
    .accessibilityIdentifier("account-emotes-open")
    .task { await EmoteStore.shared.load() }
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
      Text(e?.displayName ?? x.id).font(bodyFont(14, .heavy, relativeTo: .footnote)).foregroundStyle(Color.woodInk)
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

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  /// The review pictures' emotes (simulator only, EMOTES_REVIEW with REVIEW_ACCOUNT): an
  /// invented account's, never a real one's. `EMOTES_REVIEW=full` has eight favorites;
  /// `EMOTE_PAGE` opens the Locker as a review asks (`LockerReview`).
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
  }
#endif
