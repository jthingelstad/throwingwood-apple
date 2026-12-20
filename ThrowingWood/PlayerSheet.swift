import KubbPitch
import KubbRenderer
import SwiftUI

// Another player (Throwing Wood 2.1.2, the design's Player board; the web's
// src/ui/player-sheet.js): tap a name in the lobby, see who it is. A short sheet from the
// bottom: their avatar, name, the avatar's name and the place on their profile (the city
// they picked, else the country; never where they are now), their team and badge levels,
// their five highest badges, CLOSE and VIEW PROFILE, which opens their whole profile
// (every badge, no progress bars: those are your own). A guest's sheet says there is no
// profile yet; a bot's says how it plays. TAKE OFF is never here (it stays on the lobby
// row, so looking at someone is never one tap from removing them).

/// Whose sheet: a member with a card, a guest, or a bot seat; `team` their side.
enum PlayerWho: Identifiable, Equatable {
  case player(id: String, name: String, card: MemberCard, team: String?)
  case guest(id: String, name: String, team: String?)
  case bot(id: String, level: String, team: String?)

  var id: String {
    switch self {
    case .player(let id, _, _, _), .guest(let id, _, _), .bot(let id, _, _): id
    }
  }

  #if targetEnvironment(simulator)
    /// The review pictures' players (PLAYER_REVIEW player, profile, guest or bot).
    static func review(_ kind: String) -> PlayerWho {
      switch kind {
      case "guest": return .guest(id: "g", name: "Jolly Pine", team: "A")
      case "bot": return .bot(id: "cpu:1", level: "club", team: "B")
      default:
        let card = MemberCard(
          name: "Salty Moss", king: "beach-king", country: "Sweden", city: "Göteborg",
          badges: [
            "double": BadgeCount(21, 2), "played": BadgeCount(40, 2), "winner": BadgeCount(12, 2),
            "triple": BadgeCount(2, 1), "winStreak": BadgeCount(3, 1), "kingHit": BadgeCount(1, 1),
          ], tag: "#M4RS8BTQ")
        return .player(id: "p", name: "Salty Moss", card: card, team: "B")
      }
    }
  #endif

  static func of(_ m: PitchMember) -> PlayerWho {
    if let card = m.card { return .player(id: m.id, name: m.name, card: card, team: m.side) }
    return .guest(id: m.id, name: m.name, team: m.side)
  }
}

/// A name in the lobby as a button opening its sheet (the web's `nameEl`), underlined.
struct PlayerNameButton<Label: View>: View {
  let name: String
  let open: () -> Void
  @ViewBuilder let label: () -> Label
  var body: some View {
    // the row's own height is not enough: a full 48 pt target (TW.touch)
    Button(action: open) {
      label().underline()
        .frame(minHeight: TW.touch, alignment: .leading)
        .contentShape(Rectangle())
    }
      .buttonStyle(.gamePlain)
      .foregroundStyle(Color.woodInk)
      .accessibilityLabel(PlayerWords.openLabel(name))
      .accessibilityHint(PlayerWords.view)
      .accessibilityIdentifier("player-name")
  }
}

/// MUTE HOLLERS on a person's sheet (the Hollers board; the web's player-sheet.js `mute`):
/// whether they are muted now, and the switch. This device's alone, for this visit.
struct MuteHollers {
  let on: Bool
  let set: (Bool) -> Void
}

struct PlayerSheet: View {
  /// For VIEW PROFILE: the player's page, asking their tag.
  let model: GameModel
  let who: PlayerWho
  /// nil: no MUTE HOLLERS (a bot's, your own, or hollers off).
  var mute: MuteHollers? = nil
  /// Open on the whole profile (a tag's page, 3.0).
  var opensFull = false
  let close: () -> Void
  @State private var muted: Bool?
  @State private var full = false
  /// The short sheet's height, measured: it is as tall as what it holds.
  @State private var height: CGFloat = 220

  var body: some View {
    Group {
      if full, case .player(_, _, let card, _) = who {
        PlayerPage(model: model, tag: card.tag, given: card, opensPitches: false, close: close)
      } else {
        sheet
      }
    }
    .background(Color.woodPaper)
    .presentationDetents(full ? [.large] : [.height(height)])
    .presentationDragIndicator(full ? .hidden : .visible)
    .presentationCornerRadius(20)
    .accessibilityIdentifier("player-sheet")
    .onAppear {
      if opensFull { full = true }
      #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["PLAYER_REVIEW"] == "profile" { full = true }
      #endif
    }
  }

  private var board: BadgeBoard? {
    guard case .player(_, _, let card, _) = who, let list = BadgeDefs.current else { return nil }
    return BadgeBoard(list: list, known: card.badges ?? [:])
  }

  // MARK: the sheet

  @ViewBuilder private var sheet: some View {
    VStack(alignment: .leading, spacing: 14) {
      switch who {
      case .guest(_, let name, _):
        who(name: name, lines: [(PlayerWords.guest, true)]) {
          AvatarPicture(king: "day-king", size: 40).grayscale(1).opacity(0.5)
            .overlay(Circle().strokeBorder(Color.woodInk, style: StrokeStyle(lineWidth: 2, dash: [4, 3])).padding(-3))
        }
        foot(more: false)
      case .bot(_, let level, _):
        who(name: SeatWords.botName(level), lines: [(PlayerWords.plays[level] ?? "", true)]) {
          Text("BOT").font(displayFont(14)).foregroundStyle(Color.woodOnGold)
            .frame(width: 40, height: 40)
            .background(Color.woodGold, in: Circle())
            .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: 3))
        }
        foot(more: false)
      case .player(_, let name, let card, let team):
        let board = board
        who(
          name: name,
          lines: [
            (PlayerWords.cardLine(avatar: Art.avatarName(card.king), card: card), false),
            (PlayerWords.teamLine(side: team, levels: board?.levels), true),
          ],
          tag: card.tag
        ) { AvatarPicture(king: card.king.isEmpty ? "day" : card.king, size: 52) }
        let top = PlayerWords.top(board)
        if !top.isEmpty {
          HStack(spacing: 10) {
            ForEach(top) { b in
              VStack(spacing: 3) {
                BadgeCoin(badge: b.id, level: b.level, size: 48, steps: b.steps)
                BadgePips(level: b.level, size: 8, count: b.steps.count)
              }
              .frame(width: 56)
              .accessibilityElement(children: .ignore)
              .accessibilityLabel(BadgeWords.title(b.name, BadgeWords.level(b)))
              if b.id != top.last?.id { Spacer(minLength: 0) }
            }
          }
          .accessibilityElement(children: .contain)
        }
        foot(more: true)
      }
    }
    .padding(.horizontal, 18).padding(.top, 24).padding(.bottom, 12)
    .frame(maxWidth: 480)
    .fixedSize(horizontal: false, vertical: true)
    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
    .frame(maxHeight: .infinity, alignment: .top)
  }

  private func who<Picture: View>(
    name: String, lines: [(String, Bool)], tag: String? = nil, @ViewBuilder picture: () -> Picture
  ) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      whoLines(name: name, lines: lines, picture: picture)
      // their tag (3.0: the card's), with COPY, under the words and out of their element
      TagLine(tag: tag, id: "player-tag").padding(.leading, 66)
    }
  }

  private func whoLines<Picture: View>(
    name: String, lines: [(String, Bool)], @ViewBuilder picture: () -> Picture
  ) -> some View {
    HStack(spacing: 14) {
      picture().accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(name).font(displayFont(28, relativeTo: .title)).foregroundStyle(Color.woodInk)
          .lineLimit(1).minimumScaleFactor(0.6)
          .accessibilityAddTraits(.isHeader)
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
          if !line.0.isEmpty {
            Text(line.0).font(bodyFont(line.1 ? 14 : 15))
              .foregroundStyle(line.1 ? Color.woodMuted : Color.woodInk)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }

  /// CLOSE, MUTE HOLLERS (a person's) and VIEW PROFILE (a card's), the note under them
  /// when muted; MUTE HOLLERS takes a row of its own where the three do not fit.
  private func foot(more: Bool) -> some View {
    let isMuted = muted ?? mute?.on ?? false
    return VStack(alignment: .leading, spacing: 6) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          closeButton
          Spacer(minLength: 0)
          muteButton(isMuted)
          if more { viewButton }
        }
        VStack(alignment: .leading, spacing: 6) {
          HStack {
            closeButton
            Spacer(minLength: 0)
            if more { viewButton }
          }
          muteButton(isMuted)
        }
      }
      if mute != nil, isMuted {
        Text(PlayerWords.muted).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("player-muted")
      }
    }
  }
  private var closeButton: some View {
    QuietButton(PlayerWords.close, action: close).accessibilityIdentifier("player-close")
  }
  private var viewButton: some View {
    Button(PlayerWords.view) { full = true }.buttonStyle(WoodButton())
      .fixedSize()
      .accessibilityIdentifier("player-view")
  }
  @ViewBuilder private func muteButton(_ on: Bool) -> some View {
    if let mute {
      QuietButton(on ? PlayerWords.unmute : PlayerWords.mute) {
        mute.set(!on)
        muted = !on
      }
      .fixedSize()
      .accessibilityAddTraits(on ? .isSelected : [])
      .accessibilityIdentifier("player-mute")
    }
  }
}
