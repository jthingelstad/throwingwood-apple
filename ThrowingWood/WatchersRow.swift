import KubbPitch
import KubbRenderer
import SwiftUI

// Who is watching, over the pitch in a match (web 3.2.22, the web's
// src/ui/watchers-row.js; Jamie, 2026-12-19: "make sure that the players can see that
// there is an observer watching and they should see the observers icon, and be able to tap
// that icon to see their player card"). A row of faces under the header, at its left (the
// right has the minimap and the throw's steps), one for each watcher connected, the newest
// last: their card's king (a guest's mark), a tap opening their player card. Past four the
// last place says how many more and opens the first of them. Shown on every screen,
// players' and watchers', while a match is on the screen and nothing covers the pitch.

struct WatchersRow: View {
  let watchers: [PitchWatcher]
  let open: (PitchWatcher) -> Void

  /// A face's size, and the room a touch has around it.
  static let face: CGFloat = 36, touch: CGFloat = 44

  var body: some View {
    let shown = Array(watchers.prefix(PitchWatcher.most))
    let more = watchers.count - shown.count
    VStack(alignment: .leading, spacing: 3) {
      Text(LobbyWords.watching)
        .font(bodyFont(11, .heavy)).tracking(11 * 0.06).textCase(.uppercase)
        .foregroundStyle(Color.woodInk)
        .padding(.horizontal, 6).padding(.vertical, 1)
        .background(RoundedRectangle(cornerRadius: 3).fill(EmotePlaying.crowdPaper))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.woodInk, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
        .accessibilityHidden(true)
      HStack(spacing: 0) {
        ForEach(shown) { w in
          button(w, label: w.name, id: "watcher") { face(w) }
        }
        if more > 0, let first = watchers.dropFirst(shown.count).first {
          button(first, label: LobbyWords.more(more), id: "watcher-more") {
            Text("+\(more)").font(bodyFont(14, .heavy)).foregroundStyle(Color.woodInk)
              .frame(width: Self.face, height: Self.face)
              .background(Circle().fill(Color.white))
              .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: 2))
          }
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(LobbyWords.watching)
    .accessibilityIdentifier("watchers-row")
  }

  private func face(_ w: PitchWatcher) -> some View {
    FacePicture(face: w.face, size: Self.face - 6)
      .frame(width: Self.face, height: Self.face)
      .background(Circle().fill(Color.white))
      .clipShape(Circle())
      // this device, watching: a dashed ring (the web's `data-you`)
      .overlay(Circle().strokeBorder(Color.woodInk, style: StrokeStyle(lineWidth: 2, dash: w.you ? [4, 3] : [])))
  }

  private func button(_ w: PitchWatcher, label: String, id: String, @ViewBuilder _ content: () -> some View)
    -> some View
  {
    Button { open(w) } label: {
      content().frame(width: Self.touch, height: Self.touch).contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityLabel(label)
    .accessibilityIdentifier(id)
  }
}

extension PitchWatcher {
  /// Their player card: a signed-in watcher's from their card, a guest's with their name.
  var who: PlayerWho {
    card.map { .player(id: id, name: name, card: $0, team: nil) } ?? .guest(id: id, name: name, team: nil)
  }
}

/// The same row over a mode's shared pitch.
struct ModeWatchers: View {
  let model: GameModel
  let watchers: [PitchWatcher]
  @State private var card: PlayerWho?
  var body: some View {
    WatchersRow(watchers: watchers) { card = $0.who }
      .sheet(item: $card) { who in PlayerSheet(model: model, who: who) { card = nil } }
  }
}
