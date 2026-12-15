import KubbEngine
import KubbPitch
import KubbRenderer
import SwiftUI

// The TV's profile (3.1; Jamie, 2026-12-15, "the 3.1 leftovers": no tab bar on the TV, Pick
// a pitch stays its home, and the signed-in name in the head opens this card): who the TV
// is signed in as, read only. The face, the name, the tag, the three numbers and the
// badges' strip, as the iPhone's You tab and the web's you.jsx show them; no Locker, no
// Shop, no EDIT or SHARE. docs/TVOS.md "Signing in".

/// The card over Pick a pitch, centred, closed by DONE or the remote's Menu.
struct TVProfileCard: View {
  let model: DisplayModel
  let close: () -> Void
  @State private var badges: MyBadges?
  @State private var pitches: [PitchRecord]?
  @FocusState private var doneFocused: Bool

  var body: some View {
    ZStack {
      Color.displayInk.opacity(0.5).ignoresSafeArea()
      DisplayPlate {
        VStack(alignment: .leading, spacing: 28) {
          head
          if let numbers = YouTabWords.numbers(board, pitches: pitches) { stats(numbers) }
          strip
          DisplayButton(title: SceneWords.done, go: true, action: close)
            .focused($doneFocused)
            .accessibilityIdentifier("tv-profile-done")
        }
        .frame(width: 1000, alignment: .leading)
      }
    }
    .onAppear { doneFocused = true }
    .onRemoteExit(close)
    .task { await load() }
    .accessibilityIdentifier("tv-profile-card")
  }

  // MARK: the parts

  private var account: Account? { model.account.account }

  private var head: some View {
    HStack(spacing: 28) {
      if let king = account?.card?.king { FacePicture(face: .card(king: king), size: 140) }
      VStack(alignment: .leading, spacing: 6) {
        Text(account?.card?.name ?? "").font(bigDisplay(64)).foregroundStyle(Color.displayInk)
          .lineLimit(1).minimumScaleFactor(0.6)
          .accessibilityAddTraits(.isHeader)
        if let tag = Tags.read(account?.tag) {
          Text(tag).font(bigText(28, .bold)).foregroundStyle(Color.displayInk.opacity(0.7))
            .accessibilityIdentifier("tv-profile-tag")
        }
      }
    }
    .accessibilityElement(children: .combine)
  }

  private func stats(_ n: YouTabWords.Numbers) -> some View {
    HStack(spacing: 56) {
      stat(n.games, YouTabWords.games)
      stat(n.won, YouTabWords.won)
      if let p = n.pitches { stat(p, YouTabWords.pitches) }
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("tv-profile-stats")
  }

  private func stat(_ value: String, _ label: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(value).font(bigDisplay(56)).foregroundStyle(Color.displayInk)
      Text(label).font(bigText(24)).foregroundStyle(Color.displayInk.opacity(0.7))
    }
  }

  /// The newest coins, as the You tab's strip (six at most), or the line for none yet.
  @ViewBuilder private var strip: some View {
    if let board {
      let newest = board.newest(YouTabWords.stripCoins)
      VStack(alignment: .leading, spacing: 14) {
        Text(board.had > 0 ? YouTabWords.badges(board.had) : YouTabWords.noBadges)
          .font(bigText(24, .bold)).foregroundStyle(Color.displayInk)
        if !newest.isEmpty {
          HStack(alignment: .top, spacing: 24) {
            ForEach(newest) { b in TVBadgeCoin(badge: b) }
          }
        }
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("tv-profile-badges")
    }
  }

  private var board: BadgeBoard? {
    guard model.socialOn(.badges), let badges, let list = Self.list else { return nil }
    return BadgeBoard(list: list, known: badges.known, earned: badges.earned)
  }

  /// Every badge, from the newest engine's `badges.list`, read once.
  private static let list: BadgeList? = (try? Engine(appVersion: DisplayModel.version)).flatMap { BadgeList.of($0) }

  private func load() async {
    let api = model.account.api
    if model.socialOn(.badges) {
      let send: WatchCalls.Send = { path, method, body in try await api.send(path, method: method, body: body) }
      badges = try? await BadgeCalls(send: send).mine(tries: 2)
    }
    if model.socialOn(.pitches) { pitches = try? await api.accountPitches() }
  }
}

/// A badge's coin at the level reached, with its name: the app's bundled art, nothing
/// when it has none (the iPhone's served icons are the phone's).
private struct TVBadgeCoin: View {
  let badge: BoardBadge
  @Environment(\.displayScale) private var scale
  var body: some View {
    let level = badge.steps[max(0, min(badge.steps.count, badge.level) - 1)]
    VStack(spacing: 8) {
      Group {
        if let image = Art.badge(badge.id, level: level, points: 96, scale: scale) {
          Image(decorative: image, scale: 1).resizable().interpolation(.high)
        } else {
          Circle().fill(Color.displayInk.opacity(0.15))
        }
      }
      .frame(width: 96, height: 96)
      Text(badge.name).font(bigText(22, .bold)).foregroundStyle(Color.displayInk)
        .multilineTextAlignment(.center).lineLimit(2).frame(width: 140)
    }
  }
}
