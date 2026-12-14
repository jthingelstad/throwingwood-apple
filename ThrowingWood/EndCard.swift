import KubbPitch
import KubbRenderer
import SwiftUI

// The end of a game (the 3.0 polish's MatchEnd board, Jamie, 2026-12-11: "one card in
// place of three"), the web's src/ui/end-card.js: one card at the foot of the pitch, which
// stays undimmed above it. The head is the pitch's name ("Quick Pitch · today only", the
// Backyard "Backyard") with a quiet FOLLOW for a signed-in player on a pitch they do not
// follow; then the result ("You win!", "Kai wins"), one sentence of how, the two sides'
// faces and names with "vs" (yours first), the badge levels this game earned in one row
// (a guest sees one wood strip that asks them to sign in instead), and the foot. Every
// face and name opens that player's sheet; a tap on a badge opens it. HOME and the score
// sheet are on MENU, which stays above the card.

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

  /// The header's width beside the card on a phone on its side.
  static func headerWidth(_ screen: ScreenGeometry) -> CGFloat {
    let room = screen.size.width - screen.safe.left - screen.safe.right - 12 - besideWidth - TW.cardSide * 2 - 8
    return min(420, max(240, room))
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
    let upright = !screen.wide
    let phone = UIDevice.current.userInterfaceIdiom == .phone
    let beside = EndPlace.beside(screen)
    VStack(spacing: 0) {
      // as tall as it is where it fits, scrolling in what room there is where it does not
      // (a phone on its side)
      FitHeight {
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            top.padding(TW.cardPadding)
            badges
          }
          .fixedSize(horizontal: false, vertical: true)
        }
        .scrollBounceBehavior(.basedOnSize)
        .modifier(MoreBelow(fades: true))
      }
      .layoutPriority(1)
      Rectangle().fill(Color.woodInk).frame(height: TW.line)
      foot()
        .padding(.horizontal, TW.cardPadding).padding(.vertical, 10)
    }
    .frame(maxWidth: upright && phone ? .infinity : beside ? EndPlace.besideWidth : 440, alignment: .leading)
    .clipShape(RoundedRectangle(cornerRadius: TW.cardRadius))
    .modifier(CardFace())
    .padding(.horizontal, TW.cardSide)
    .padding(.top, beside ? screen.safe.top + WideLayout.edge : (model.headerBottom ?? TW.cardTop) + 8)
    .padding(.bottom, max(TW.cardSide, screen.safe.bottom > 0 ? 4 : TW.cardSide))
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: screen.wide ? .bottomTrailing : .bottom)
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
    // a phone on its side has some 390 points: the card tightens to show the badge row
    let tight = EndPlace.beside(screen)
    return VStack(alignment: .leading, spacing: tight ? 6 : 10) {
      // the Emotes button at the head's end (Jamie, 2026-12-14: emotes "pretty much
      // anytime"): the match's own, between games too
      let emotes = model.emoteMay ? model.emotes : nil
      if head != nil || emotes != nil {
        HStack(alignment: .center, spacing: 8) {
          if let head {
            Text(head).font(bodyFont(16, .bold)).foregroundStyle(Color.woodMuted).lineLimit(1)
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
      Text(title).cardTitle(tight ? 34 : 44).lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("end-title")
      Text(sentence).font(bodyFont(17)).fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("end-how")
      HStack(alignment: .center, spacing: 8) {
        side(sides.order[0])
        Text(EndWords.vs).font(bodyFont(15)).foregroundStyle(Color.woodMuted)
        side(sides.order[1])
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("end-sides")
    }
  }

  private func side(_ s: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      ForEach(Array((sides.people[s] ?? []).enumerated()), id: \.offset) { i, p in
        Button { open(p) } label: {
          HStack(spacing: 8) {
            FacePicture(face: p.face, size: 40)
            Text(p.name).font(bodyFont(17, .bold)).foregroundStyle(Color.woodInk)
              .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
          }
          .frame(minHeight: TW.touch, alignment: .leading)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PlayerWords.openLabel(p.name))
        .accessibilityIdentifier("end-player-\(s)\(i + 1)")
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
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
        Text(EndWords.newLevels).font(bodyFont(16, .bold)).foregroundStyle(Color.woodMuted)
        Spacer()
        Text("\(b.changes.count)").font(bodyFont(16)).foregroundStyle(Color.woodMuted)
      }
      ScrollView(.horizontal) {
        HStack(alignment: .top, spacing: 12) {
          ForEach(b.changes) { c in
            Button { openBadge(c.id, b) } label: {
              VStack(spacing: 4) {
                BadgeIcon(badge: c.id, level: c.to, size: 60)
                Text(c.name).font(bodyFont(15, .bold)).multilineTextAlignment(.center)
                  .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(Badges.levelNames[c.to] ?? c.to).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
              }
              .frame(width: 76)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.woodInk)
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
    .padding(TW.cardPadding)
    .overlay(alignment: .top) { Rectangle().fill(Color.woodGold).frame(height: 1) }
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
        Text(said).font(bodyFont(16, .bold)).accessibilityAddTraits(.updatesFrequently)
      } else {
        Text(EndWords.guest).font(bodyFont(16, .bold)).fixedSize(horizontal: false, vertical: true)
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
    .padding(TW.cardPadding)
    .background(Color.woodGold.opacity(0.3))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("end-badges")
  }
}
