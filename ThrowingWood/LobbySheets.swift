import KubbPitch
import KubbRenderer
import SwiftUI

/// This game's options (LOptions, the web's lobby.jsx `OptionsCard`), on the lobby's
/// centred card: the host's bars with their notes, or everyone else's words; a side of
/// several's team name ("Them plays as"). Sides is its first row: how many seats each
/// side shows, never fewer than a side already has.
struct LobbyOptions: View {
  let model: GameModel, online: OnlinePitch
  /// Each side's word (Us, Them; to a watcher, the team names).
  let words: [String: String]
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if !online.isRace { sides }
      ForEach(rows) { option in
        if option.id == "computer" {
          if let form = online.computerRow {
            ComputerRow(model: model, online: online, option: option, form: form)
              .accessibilityIdentifier("lobby-opt-computer")
          }
        } else {
          row(option)
        }
      }
      ForEach(online.newerRows, id: \.id) { row in
        VStack(alignment: .leading, spacing: 4) {
          HStack {
            Text(LobbyWords.rows[row.id] ?? row.label).font(bodyFont(16)).foregroundStyle(Color.woodInk)
            Spacer(minLength: 8)
            Text(LobbyWords.newerValue).font(bodyFont(16, .bold)).foregroundStyle(Color.woodMuted)
          }
          Text(LobbyWords.newerNote(online.newestMinor)).font(bodyFont(14, relativeTo: .footnote))
            .foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 32)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lobby-opt-\(row.id)")
      }
      ForEach(["A", "B"].filter { !online.isRace && online.players($0).count > 1 }, id: \.self) { side in
        VStack(alignment: .leading, spacing: 4) {
          Text(LobbyWords.teamName(words[side] ?? side)).labelStyle().foregroundStyle(Color.woodInk)
          if online.isHost, let row = online.teamRow(side) {
            NameRowView(row: row, size: 20)
          } else {
            Text(online.teamNames[side] ?? gameText("Team \(side)")).font(displayFont(20, relativeTo: .headline))
              .foregroundStyle(Color.woodInk)
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("team-\(side)-name-box")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("lobby-options")
  }

  /// Sides (the web's first `Row`): the host's bar, its parts smaller than a side already
  /// is off; everyone else reads "Sides  2 v 2".
  @ViewBuilder private var sides: some View {
    let choices = LobbyPlan.sidesChoices(
      ["A": online.players("A").map(\.id), "B": online.players("B").map(\.id)])
    if online.isHost {
      VStack(alignment: .leading, spacing: 6) {
        Text(LobbyWords.sides).labelStyle().foregroundStyle(Color.woodInk)
        Segmented(
          label: LobbyWords.sides, choices: choices.map { ($0.n, $0.text) },
          value: Binding(get: { online.sides }, set: { n in model.runOnline { try await online.sides(n) } }),
          full: true, off: choices.filter(\.off).map(\.n))
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("lobby-opt-sides")
    } else {
      HStack {
        Text(LobbyWords.sides).font(bodyFont(16)).foregroundStyle(Color.woodInk)
        Spacer(minLength: 8)
        Text(LobbyWords.sidesChoice(online.sides)).font(bodyFont(16, .bold)).foregroundStyle(Color.woodInk)
      }
      .frame(minHeight: 32)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("lobby-opt-sides")
    }
  }

  /// The engine's rows but the scene (the owner's Change scene), the set and Games, in the
  /// lobby's order. A house pitch's bots stay at its level: no empty-side row there.
  private var rows: [MatchOption] {
    online.optionRows
      .filter { !["scene", "set", "games"].contains($0.id) }
      .filter { $0.id != "computer" || online.houseLevel == nil }
      .sorted { (LobbyWords.order.firstIndex(of: $0.id) ?? 99) < (LobbyWords.order.firstIndex(of: $1.id) ?? 99) }
  }

  @ViewBuilder private func row(_ option: MatchOption) -> some View {
    let label = LobbyWords.rows[option.id] ?? option.label
    let value = online.options[option.id] ?? ""
    let words = option.choices.map { ($0[0], LobbyWords.values[option.id]?[$0[0]] ?? $0[1]) }
    if online.isHost {
      VStack(alignment: .leading, spacing: 6) {
        Text(label).labelStyle().foregroundStyle(Color.woodInk)
        if words.count <= 4 {
          Segmented(
            label: label, choices: words,
            value: Binding(get: { value }, set: { v in model.runOnline { try await online.option(option.id, v) } }),
            full: true)
        } else {
          ChoiceList(
            label: label, choices: words,
            value: Binding(get: { value }, set: { v in model.runOnline { try await online.option(option.id, v) } }))
        }
        if let note = LobbyWords.notes[option.id]?[value] {
          Text(note).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("lobby-opt-\(option.id)")
    } else {
      HStack {
        Text(label).font(bodyFont(16)).foregroundStyle(Color.woodInk)
        Spacer(minLength: 8)
        Text(words.first { $0.0 == value }?.1 ?? value).font(bodyFont(16, .bold)).foregroundStyle(Color.woodInk)
      }
      .frame(minHeight: 32)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("lobby-opt-\(option.id)")
    }
  }
}
