import KubbPitch
import KubbRenderer
import SwiftUI

// The end of a game (the MEnd and WEnd boards, web 3.1.8), the web's src/ui/end-card.js:
// one card in the middle of the pitch, no dim, the strip and its MENU live above it. The
// head is the pitch's name ("Quick Pitch · today only", the Backyard "Backyard") with a
// quiet FOLLOW for a signed-in player on a pitch they do not follow; then the result as a
// pop title ("YOU WIN!", "KAI WINS"), the winners' faces (both sides' with no winner)
// beside one sentence of how; the chips this match paid with the balance; the badge levels
// it earned in one row (a guest sees one wood strip that asks them to sign in instead);
// and the foot, PLAY AGAIN across with SHARE (and LOBBY) under it. Every face opens that
// player's sheet; a tap on a badge opens it. HOME is last in the foot (web 3.1.25); the
// score sheet is on MENU. The moments (Moments.swift): the chips row pops in and its
// balance counts from before the match to after; the badge levels pop in one by one.

/// FOLLOW by the pitch's name: hidden, offered, being sent, or done.
enum EndFollow: Equatable {
  case offered, sending, done
}

/// Where the end card stands.
enum EndPlace {
  /// A phone on its side: the card stands at the top right beside a narrower header
  /// (`headerWidth`), so it has the screen's whole height.
  static func beside(_ screen: ScreenGeometry) -> Bool {
    screen.wide && UIDevice.current.userInterfaceIdiom == .phone
  }
  static let besideWidth: CGFloat = 400
  /// The chips row's and a guest strip's wood (the web's #ecd09a).
  static let wood = Color(red: 0xEC / 255, green: 0xD0 / 255, blue: 0x9A / 255)

  /// The strip's width beside the card on a phone on its side: what the card (its
  /// shadow and margins, 22) leaves after the strip's own margin (12) and a gap (8).
  static func headerWidth(_ screen: ScreenGeometry) -> CGFloat {
    let room = screen.size.width - screen.safe.left - screen.safe.right - 12 - 8 - besideWidth - 22
    return min(MatchLook.tune.stripW, max(240, room))
  }

}

struct EndCard<Foot: View>: View {
  let model: GameModel
  let need: MatchNeed
  let sides: EndSides
  /// The head's words; nil hides the head.
  let head: String?
  var follow: EndFollow?
  var onFollow: () -> Void = {}
  /// A face or name was tapped.
  let open: (EndPerson) -> Void
  @ViewBuilder let foot: () -> Foot
  @Environment(\.screenGeometry) private var screen
  @State private var board: BadgesOpen?

  struct BadgesOpen: Identifiable {
    let board: BadgeBoard
    let start: String?
    var id: String { start ?? "" }
  }

  var body: some View {
    let beside = EndPlace.beside(screen)
    VStack(spacing: 0) {
      // as tall as it is where it fits, scrolling in what room there is where it does not
      // (a phone on its side); the foot stays in sight under it
      FitHeight {
        ScrollView {
          VStack(spacing: 12) {
            top
            chips
            badges
          }
          .padding([.horizontal, .top], 18).padding(.bottom, 12)
          .fixedSize(horizontal: false, vertical: true)
        }
        .scrollBounceBehavior(.basedOnSize)
        .modifier(MoreBelow(fades: true))
      }
      .layoutPriority(1)
      foot()
        .padding([.horizontal, .bottom], 18)
    }
    .frame(maxWidth: beside ? EndPlace.besideWidth : 440)
    .foregroundStyle(Color.woodInk)
    .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 14))
    .clipShape(RoundedRectangle(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(RoundedRectangle(cornerRadius: 14).fill(Color.woodDrop).offset(x: 6, y: 6))
    .padding(.trailing, 6).padding(.bottom, 6)  // the shadow
    .padding(.leading, 8 + screen.safe.left)
    .padding(.trailing, (beside ? 8 : 2) + screen.safe.right)
    // under the strip (MENU stays live above the card), in the middle of what is left
    .padding(.top, beside ? screen.safe.top + WideLayout.edge : (model.headerBottom ?? TW.cardTop) + 8)
    .padding(.bottom, screen.safe.bottom + 8)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: beside ? .trailing : .center)
    .ignoresSafeArea()  // the margins above count the safe area themselves
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("winner")
    .fullScreenCover(item: $board) { o in BadgesSheet(board: o.board, start: o.start) { board = nil } }
  }

  private var title: String {
    EndWords.title(winner: need.winner?.winner, me: sides.me, sides: sides.people, names: sides.names)
  }

  private var sentence: String {
    EndWords.sentence(
      winner: need.winner?.winner, turns: need.winner?.turns, how: need.how, standing: need.standing,
      names: sides.names.merging(singleNames) { $1 }, me: sides.me)
  }

  /// A side of one goes by its player's name in the sentence (the web's `names`).
  private var singleNames: [String: String] {
    var out: [String: String] = [:]
    for s in ["A", "B"] { if let ps = sides.people[s], ps.count == 1 { out[s] = ps[0].name } }
    return out
  }

  private var top: some View {
    VStack(spacing: 10) {
      // the Emotes button at the head's end (Jamie, 2026-12-14: emotes "pretty much
      // anytime"): the match's own, between games too
      let emotes = model.emoteMay ? model.emotes : nil
      if head != nil || emotes != nil {
        HStack(alignment: .center, spacing: 8) {
          if let head {
            Text(head).font(bodyFont(15, .bold)).foregroundStyle(Color.woodMuted).lineLimit(1)
              .minimumScaleFactor(0.8)
              .accessibilityIdentifier("end-head")
          }
          Spacer(minLength: 8)
          if let follow {
            QuietButton(follow == .done ? EndWords.following : EndWords.follow, action: onFollow)
              .disabled(follow != .offered)
              .accessibilityIdentifier("end-follow")
          }
          if let emotes { EmoteButton(model: model, emotes: emotes) }
        }
        .frame(minHeight: follow == nil && emotes == nil ? nil : TW.touch)
      }
      // the result as a pop title (the web's .end-title.lk-pop, 46 px, upper case)
      PopTitle(text: title.uppercased(), size: EndPlace.beside(screen) ? 38 : 46)
        .accessibilityIdentifier("end-title")
      // the winners' faces (both sides' with no winner) beside how it ended
      HStack(alignment: .center, spacing: 12) {
        faces
        Text(sentence).font(displayFont(19)).multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("end-how")
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("end-sides")
    }
    .frame(maxWidth: .infinity)
  }

  /// The winners' faces, 48 points in a marigold ring, each overlapping the last; each
  /// opens that player's sheet (the sentence says the name).
  private var faces: some View {
    let win = need.winner?.winner
    let shown = win == "A" || win == "B" ? [win ?? "A"] : sides.order
    let people: [(side: String, i: Int, who: EndPerson)] = shown.flatMap { s in
      (sides.people[s] ?? []).enumerated().map { (s, $0.offset, $0.element) }
    }
    return HStack(spacing: -12) {
      ForEach(Array(people.enumerated()), id: \.offset) { _, p in
        Button { open(p.who) } label: {
          FacePicture(face: p.who.face, size: 42)
            .padding(3)
            .overlay(Circle().strokeBorder(Color.woodGold, lineWidth: 3))
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(PlayerWords.openLabel(p.who.name))
        .accessibilityIdentifier("end-player-\(p.side)\(p.i + 1)")
      }
    }
    .fixedSize()
  }

  /// What this match paid in chips and the balance (the web's end-chips.jsx), once the
  /// api has answered with a payment for it.
  @ViewBuilder private var chips: some View {
    if let c = model.endChips {
      HStack(spacing: 10) {
        ChipArt(size: 40)
        Text(ChipsWords.paid(c.amount)).font(displayFont(21)).lineLimit(1).minimumScaleFactor(0.8)
          .modifier(PopIn(delay: 0.12))
          .frame(maxWidth: .infinity, alignment: .leading)
        CountingText(c.balance, from: c.balance - c.amount, format: ChipsWords.number).font(bodyFont(14, .bold))
      }
      .foregroundStyle(Color.onLightInk)
      .padding(.leading, 10).padding(.trailing, 14).padding(.vertical, 8)
      .background(EndPlace.wood, in: RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .modifier(PopIn())
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("end-chips")
    }
  }

  /// The badge levels this game earned you, in one row (sideways past four), or a
  /// guest's wood strip.
  @ViewBuilder private var badges: some View {
    if let b = model.endBadges {
      if b.guest {
        guestStrip(b)
      } else if !b.changes.isEmpty {
        badgeRow(b)
      }
    }
  }

  private func badgeRow(_ b: EndBadges) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(EndWords.newLevels).font(bodyFont(15, .bold)).foregroundStyle(Color.onLightMuted)
        Spacer()
        Text("\(b.changes.count)").font(bodyFont(14)).foregroundStyle(Color.onLightMuted)
      }
      ScrollView(.horizontal) {
        HStack(alignment: .top, spacing: 10) {
          ForEach(Array(b.changes.enumerated()), id: \.element.id) { i, c in
            Button { openBadge(c.id, b) } label: {
              VStack(spacing: 3) {
                BadgeIcon(badge: c.id, level: c.to, size: 60)
                Text(ScreenWords.shared.label(c.name)).font(bodyFont(14, .bold)).multilineTextAlignment(.center)
                  .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(Badges.levelNames[c.to] ?? c.to).font(bodyFont(14)).foregroundStyle(Color.onLightMuted)
              }
              // The web's 72 px tile lets a word run past its edge; SwiftUI breaks it
              // instead ("Comebac k"), so the tile is wide enough for the longest word.
              .frame(width: 80)
              .contentShape(Rectangle())
              .modifier(PopIn(delay: 0.5 + 0.16 * Double(min(i, 5))))
            }
            .buttonStyle(.gamePlain)
            .foregroundStyle(Color.onLightInk)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Badges.changeWords(c))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("end-badge")
          }
        }
      }
      .scrollIndicators(.hidden)
      .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }
    .padding(.horizontal, 14).padding(.vertical, 10)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("end-badges")
  }

  private func openBadge(_ id: String, _ b: EndBadges) {
    guard let list = BadgeDefs.current else { return }
    board = BadgesOpen(board: BadgeBoard(list: list, known: b.after), start: id)
  }

  private func guestStrip(_ b: EndBadges) -> some View {
    // on its side the words and SIGN IN share one line
    let layout = EndPlace.beside(screen)
      ? AnyLayout(HStackLayout(alignment: .center, spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
    return layout {
      if let said = b.said {
        Text(said).font(bodyFont(15, .bold)).accessibilityAddTraits(.updatesFrequently)
      } else {
        Text(EndWords.guest).font(bodyFont(15, .bold)).fixedSize(horizontal: false, vertical: true)
        Button {
          b.keeping = true
          Task {
            let words = await model.keepMomentMatch()
            b.keeping = false
            if let words { b.said = words }
          }
        } label: {
          Text(EndWords.signIn)
        }
        .buttonStyle(WoodButton()).fixedSize()
        .disabled(b.keeping)
        .accessibilityIdentifier("end-signin")
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .foregroundStyle(Color.onLightInk)
    .padding(.horizontal, 14).padding(.vertical, 10)
    .background(EndPlace.wood, in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("end-badges")
  }
}

/// What a mode's finished game paid (the web's modes/paid.js): Kubb's chips row without the
/// balance, its badge levels, or a guest's wood strip.
struct ModePaidView: View {
  let paid: ModePaid
  let signIn: () -> Void

  var body: some View {
    VStack(spacing: 10) {
      if paid.guest {
        VStack(alignment: .leading, spacing: 8) {
          Text(paid.words ?? "").font(bodyFont(15, .bold)).fixedSize(horizontal: false, vertical: true)
          Button(EndWords.signIn, action: signIn).buttonStyle(WoodButton()).fixedSize()
            .accessibilityIdentifier("hand.guestSignIn")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Strip(fill: EndPlace.wood))
      } else {
        HStack(spacing: 10) {
          if let words = paid.words {
            Text(words).font(bodyFont(15, .bold)).fixedSize(horizontal: false, vertical: true)
          } else {
            ChipArt(size: 40)
            Text(ChipsWords.paid(paid.chips)).font(displayFont(21)).lineLimit(1).minimumScaleFactor(0.8)
          }
        }
        .modifier(Strip(fill: EndPlace.wood))
        .modifier(PopIn()).id(paid.words ?? "chips")
        .accessibilityElement(children: .combine).accessibilityIdentifier("hand.paid")
      }
      if !paid.badges.isEmpty { levels }
    }
  }

  private var levels: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(EndWords.newLevels).font(bodyFont(15, .bold))
        Spacer(minLength: 10)
        Text(verbatim: "\(paid.badges.count)").font(bodyFont(14))
      }
      .foregroundStyle(Color.onLightMuted)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 10, alignment: .top)], spacing: 10) {
        ForEach(Array(paid.badges.enumerated()), id: \.element.id) { i, badge in
          VStack(spacing: 3) {
            BadgeIcon(badge: badge.id, level: badge.level, size: 60, modeBadge: true)
            Text(ScreenWords.shared.label(badge.name)).font(bodyFont(14, .bold)).multilineTextAlignment(.center)
              .fixedSize(horizontal: false, vertical: true)
            Text(Badges.levelNames[badge.level] ?? badge.level).font(bodyFont(14)).foregroundStyle(Color.onLightMuted)
          }
          .modifier(PopIn(delay: 0.5 + 0.16 * Double(min(i, 5))))
          .accessibilityElement(children: .combine)
        }
      }
      // the box is the page's width; a few badges stand in the middle of it
      .frame(maxWidth: CGFloat(paid.badges.count) * 92).frame(maxWidth: .infinity)
    }
    .frame(maxWidth: .infinity)
    .modifier(Strip(fill: .white))
    .accessibilityElement(children: .contain).accessibilityIdentifier("hand.badges")
  }

  private struct Strip: ViewModifier {
    let fill: Color
    func body(content: Content) -> some View {
      content.foregroundStyle(Color.onLightInk)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(fill, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: TW.line))
        .environment(\.colorScheme, .light)
    }
  }
}
