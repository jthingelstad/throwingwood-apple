import KubbPitch
import KubbRenderer
import SwiftUI

// Your pitches, the full list (the 3.0 polish's YourPitches board, Jamie, 2026-12-11; the
// web's src/ui/you.js `yourPitches`): "Your pitches", "33 pitches. The ones you made come
// first.", then three groups, Made by you, Played on and Following, each with its count
// on a label that sticks to the top while its group scrolls. A pitch is in one group only
// (`YouWords.group`). Each group shows 10, then SHOW n MORE. A made pitch near its 90
// days without a game says "Closes in 9 days" in ink. Rows carry no buttons: a row opens
// the pitch's card. Pushed from SEE ALL on your profile.

struct YourPitchesPage: View {
  let model: GameModel
  @State private var pitches: [PitchRecord] = []
  @State private var loaded = false
  @State private var opened: Set<YouWords.Group> = []

  var body: some View {
    let g = YouWords.group(pitches)
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
        VStack(alignment: .leading, spacing: 6) {
          Text(YouWords.yourTitle).cardTitle(30).accessibilityAddTraits(.isHeader)
          if loaded {
            Text(YouWords.yourLead(pitches.count)).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
              .accessibilityIdentifier("your-pitches-lead")
          }
        }
        .padding(.bottom, 10)
        // a line under every row but the page's last
        let end = (g.following.last ?? g.played.last ?? g.made.last)?.code
        group(.made, YouWords.madeByYou, g.made, end)
        group(.played, YouWords.playedOn, g.played, end)
        group(.following, YouWords.followingGroup, g.following, end)
      }
      .padding(.horizontal, PickLayout.side).padding(.vertical, 12)
      .frame(maxWidth: PickLayout.width, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .background(Color.woodPaper.ignoresSafeArea())
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("your-pitches")
    .task(id: AccountPitches.Load(model)) {
      pitches = await AccountPitches.load(model) { Task { pitches = await AccountPitches.load(model) } }
      loaded = true
    }
  }

  @ViewBuilder
  private func group(_ which: YouWords.Group, _ label: String, _ list: [PitchRecord], _ end: String?) -> some View {
    if !list.isEmpty {
      let shown = opened.contains(which) ? list : Array(list.prefix(YouWords.groupShows))
      Section {
        ForEach(shown, id: \.code) { p in
          let line = YouWords.yourLine(p, group: which, sceneName: sceneWord(p.scene))
          Button {
            model.push(.pitch(p.code))
          } label: {
            YouPitchRow(model: model, scene: p.scene, name: p.name, tag: p.tag, line: line.text, fades: line.fades)
          }
          .buttonStyle(.gamePlain)
          .accessibilityIdentifier("your-pitches-row")
          .hairlineRow(last: p.code == end)
        }
        if shown.count < list.count {
          Button(YouWords.showMore(list.count - shown.count)) { opened.insert(which) }
            .buttonStyle(WoodButton())
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .accessibilityIdentifier("your-pitches-more-\(which.rawValue)")
        }
      } header: {
        SectionHead(label, right: String(list.count), ink: true)
          .padding(.vertical, 8)
          .background(Color.woodPaper)
          .accessibilityIdentifier("your-pitches-group-\(which.rawValue)")
      }
      .padding(.bottom, 10)
    }
  }
}
