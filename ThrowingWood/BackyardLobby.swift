import KubbPitch
import KubbRenderer
import SwiftUI

/// The Backyard lobby (Throwing Wood 3.0 polish, the Backyard board; the web's
/// src/ui/backyard.js `openBackyard`): your own pitch on this device, you and bots only.
/// BACK, the scene's picture with "Backyard" and the scene's name, CHANGE SCENE (the 3 by 3
/// picker, DONE); Team A (you, with your throw for this game, then its bots) and Team B
/// (its bots), each bot with LEVEL, and "+ Add a bot" while a team has room; SIDES 1, 2,
/// 3, 6 (none checked while the teams are uneven); the game's line with OPTIONS; PLAY.
/// The options and the lineup are kept for next time; the throw is this game's alone.
struct BackyardLobby: View {
  @Bindable var model: GameModel
  @Environment(\.screenGeometry) private var screen
  /// This game's throw (nil until changed: the device's).
  @State private var throwNow: String?
  /// The level ADD A BOT ticks: the last one picked, Team B's first to start.
  @State private var lastPick: String?
  @State private var sheet: Sheet?
  @State private var picking: [String: String]?

  enum Sheet: Identifiable {
    case add, level(side: String, at: Int), yourThrow, options
    var id: String {
      switch self {
      case .add: "add"
      case .level(let side, let i): "level-\(side)\(i)"
      case .yourThrow: "throw"
      case .options: "options"
      }
    }
  }

  private var lineup: Backyard { model.lineup }
  private var throwShown: String { throwNow ?? model.throwLevel }
  private var takesThrow: Bool { model.pitch?.options.throwLevels.isEmpty == false }

  var body: some View {
    CardScreen(width: screen.columns ? 1040 : 440) {
      VStack(alignment: .leading, spacing: 12) {
        head
        Rectangle().fill(Color.woodInk).frame(height: TW.line).padding(.horizontal, -TW.cardPadding)
        if screen.columns {
          // the web's .by-wide: 1.3 to 1, 28 between, a line before the rules
          SharedColumns(first: 1.3 / 2.3, gap: 28) {
            teams
            VStack(alignment: .leading, spacing: 12) {
              sides
              thisGameOpen
            }
            .frame(maxWidth: .infinity)
            .padding(.leading, 26)
            .overlay(alignment: .leading) { Color.woodLine.frame(width: 2) }
          }
        } else {
          teams
          sides
          thisGame
        }
      }
    } buttons: {
      // across the card, or 260 wide at its right on a wide window (the web's .by-play)
      Button(action: play) {
        Text(BackyardWords.play.uppercased()).frame(maxWidth: screen.columns ? 232 : .infinity)
      }
        .buttonStyle(WoodButton(accent: true, big: true, size: 22))
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityIdentifier("start")
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("options")
    .sheet(item: $sheet) { s in sheetView(s) }
    .fullScreenCover(isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } })) {
      if let pitch = model.pitch, let row = sceneRow, let before = picking {
        PickAScene(
          scenery: pitch.scene.scenery, row: row, value: before["scene"] ?? "day", go: { _ in SceneWords.done },
          // a tile shows on the pitch behind at once; CANCEL puts the scene it opened on back
          preview: { pickScene($0) }
        ) { picked in
          if let picked { pickScene(picked) } else { model.selections = before }
          picking = nil
        }
      }
    }
    .onAppear {
      if lastPick == nil { lastPick = lineup.b.first }
      // the review pictures and the picker's UI tests open on the picker
      if model.sceneFirst {
        model.sceneFirst = false
        picking = model.selections
      }
    }
  }

  // MARK: the head

  private var sceneRow: MatchOption? {
    model.pitch?.options.cardRows(model.selections).first { $0.id == "scene" }
  }
  private var sceneID: String { model.selections["scene"] ?? sceneRow?.choices.first?[0] ?? "day" }
  private var sceneName: String { sceneRow?.choices.first { $0.first == sceneID }?.last ?? sceneID }

  private var head: some View {
    VStack(alignment: .leading, spacing: 8) {
      // BACK hides where this lobby is the first screen (Vision Pro, the Playdate)
      QuietButton(BackyardWords.back.uppercased(), action: model.home)
        .padding(.leading, -8)
        .accessibilityIdentifier("solo-home")
      HStack(spacing: 12) {
        if let pitch = model.pitch {
          ScenePostcard(scenery: pitch.scene.scenery, id: sceneID)
            .frame(width: 88, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
        }
        VStack(alignment: .leading, spacing: 0) {
          Text(BackyardWords.title).cardTitle()
          Text(sceneName).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
            .accessibilityIdentifier("solo-scene-name")
        }
        .accessibilityElement(children: .combine)
      }
      .accessibilityIdentifier("solo-scene")
      if sceneRow != nil {
        Button(BackyardWords.changeScene.uppercased()) { picking = model.selections }
          .buttonStyle(WoodButton())
          .accessibilityLabel(SceneWords.changeScene(sceneName))
          .accessibilityIdentifier("solo-scene-change")
      }
    }
  }

  /// A scene picked: its own ground and set come with it (the engine's card).
  private func pickScene(_ v: String) {
    guard let options = model.pitch?.options else { return }
    model.selections = options.choosing(scene: v, model.selections)
  }

  // MARK: the teams

  private var teams: some View {
    let names = lineup.displayNames
    let layout = screen.columns
      ? AnyLayout(HStackLayout(alignment: .top, spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
    return layout {
      TeamBox(side: "A", title: BackyardWords.teamA) {
        BackyardSeat(face: youFace, name: model.playedName, you: BackyardWords.you, first: true) {
          if takesThrow {
            SeatAct(ThrowChoice.name(throwShown)) { sheet = .yourThrow }
              .accessibilityLabel("\(BackyardWords.yourThrow), \(ThrowChoice.name(throwShown))")
              .accessibilityIdentifier("by-throw")
          }
        }
        .accessibilityIdentifier("by-you")
        ForEach(Array(lineup.a.enumerated()), id: \.offset) { i, v in botSeat("A", i, names.a[i], v) }
        if lineup.canAdd { addRow }
      }
      TeamBox(side: "B", title: BackyardWords.teamB) {
        ForEach(Array(lineup.b.enumerated()), id: \.offset) { i, v in botSeat("B", i, names.b[i], v, first: i == 0) }
      }
    }
  }

  private var youFace: PitchFace {
    if let king = model.account.account?.card?.king, model.profileName != nil { return .card(king: king) }
    return .guest
  }

  private func botSeat(_ side: String, _ i: Int, _ name: String, _ level: String, first: Bool = false) -> some View {
    BackyardSeat(face: .bot(level: level), name: name, first: first) {
      SeatAct(BackyardWords.level) { sheet = .level(side: side, at: i) }
        .accessibilityLabel("\(BackyardWords.level), \(name)")
        .accessibilityValue(Backyard.levelWord(level))
        .accessibilityIdentifier("by-level-\(side)\(i + 1)")
    }
    .accessibilityIdentifier("by-seat-\(side)\(i + 1)")
  }

  private var addRow: some View {
    VStack(spacing: 0) {
      Rectangle().fill(Color.woodLine).frame(height: TW.hairline)
      Button { sheet = .add } label: {
        HStack(spacing: 10) {
          Circle().strokeBorder(Color.woodInk, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
            .overlay(Text("+").font(bodyFont(18, .bold)).foregroundStyle(Color.woodInk))
            .frame(width: 32, height: 32)
          Text(BackyardWords.addBot).font(bodyFont(16, .bold)).underline().foregroundStyle(Color.woodInk)
          Spacer(minLength: 0)
        }
        .frame(minHeight: TW.touch)
        .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityLabel("\(BackyardWords.addBot), \(lineup.addSide == "A" ? BackyardWords.teamA : BackyardWords.teamB)")
      .accessibilityIdentifier("by-add")
    }
  }

  // MARK: sides and the game

  private var sides: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(BackyardWords.sides).labelStyle().foregroundStyle(Color.woodInk)
      Segmented<Int?>(
        label: BackyardWords.sides,
        choices: Backyard.sides.map { (Optional($0), BackyardWords.sidesChoice($0)) },
        value: Binding(get: { lineup.evenSides }, set: { if let n = $0 { model.lineup = lineup.withSides(n) } }),
        full: true)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("by-sides")
  }

  private var optionRows: [MatchOption] {
    let rows = model.pitch?.options.cardRows(model.selections) ?? []
    return BackyardWords.optionKeys.compactMap { key in rows.first { $0.id == key } }
  }
  private func word(_ key: String) -> String {
    let row = optionRows.first { $0.id == key }
    let v = model.selections[key] ?? row?.choices.first?[0] ?? ""
    return row?.choices.first { $0.first == v }?.last ?? v
  }
  /// "Standard · raise x · wind y" (the web's `drawLine`).
  private var gameLine: String {
    [word("opening"), BackyardWords.raise(word("raising")), BackyardWords.wind(word("wind"))].joined(separator: " · ")
  }

  private var thisGame: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(BackyardWords.thisGame).labelStyle().foregroundStyle(Color.woodInk)
      HStack(spacing: 8) {
        Text(gameLine).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("by-game-line")
        Spacer(minLength: 4)
        QuietButton(BackyardWords.options.uppercased()) { sheet = .options }
          .accessibilityIdentifier("by-options")
      }
    }
  }

  /// A wide window has the rows open (the web's `.by-wide`).
  private var thisGameOpen: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(BackyardWords.thisGame).labelStyle().foregroundStyle(Color.woodInk)
      OptionRows(model: model, rows: optionRows)
    }
  }

  // MARK: the sheets

  @ViewBuilder private func sheetView(_ s: Sheet) -> some View {
    switch s {
    case .add:
      PickSheet(
        kicker: lineup.addSide == "A" ? BackyardWords.teamA : BackyardWords.teamB, title: BackyardWords.addBot,
        quiet: BackyardWords.cancel, id: "by-add-pick"
      ) {
        BotRows(value: lastPick ?? lineup.computer, id: "by-add-pick") { v in
          lastPick = v
          model.lineup = lineup.addBot(v)
          sheet = nil
        }
      }
    case .level(let side, let i):
      let list = side == "A" ? lineup.a : lineup.b
      let names = side == "A" ? lineup.displayNames.a : lineup.displayNames.b
      if list.indices.contains(i) {
        PickSheet(
          kicker: side == "A" ? BackyardWords.teamA : BackyardWords.teamB, title: names[i],
          quiet: BackyardWords.cancel, id: "by-level"
        ) {
          BotRows(value: list[i], id: "by-level") { v in
            lastPick = v
            model.lineup = lineup.setBot(side: side, at: i, level: v)
            sheet = nil
          }
        }
      }
    case .yourThrow:
      PickSheet(kicker: model.playedName, title: BackyardWords.yourThrow, quiet: BackyardWords.cancel, id: "by-throw-sheet") {
        ChoiceRows(
          rows: ThrowChoice.choices.map { ChoiceRows.Row(value: $0.id, name: $0.name) }, value: throwShown,
          id: "by-throw-pick"
        ) { v in
          throwNow = v
          sheet = nil
        }
        Text(BackyardWords.throwNote).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
          .fixedSize(horizontal: false, vertical: true)
      }
    case .options:
      PickSheet(kicker: BackyardWords.title, title: BackyardWords.thisGame, quiet: BackyardWords.done, id: "by-options-sheet") {
        OptionRows(model: model, rows: optionRows)
      }
    }
  }

  private func play() {
    model.start(throw: throwNow)
  }
}

/// This game's rows (First turns, Raise kubbs, Wind, Throw for first), each a segmented
/// bar with the Pickers board's words and notes.
private struct OptionRows: View {
  @Bindable var model: GameModel
  let rows: [MatchOption]
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      ForEach(rows) { row in
        let label = BackyardWords.optionLabel[row.id] ?? row.label
        VStack(alignment: .leading, spacing: 6) {
          Text(label).labelStyle().foregroundStyle(Color.woodInk)
          Segmented(
            label: label, choices: row.choices.map { ($0[0], $0[1]) },
            value: Binding(
              get: { model.selections[row.id] ?? row.choices.first?[0] ?? "" },
              set: { v in
                var s = model.selections
                s[row.id] = v
                model.selections = model.pitch?.options.starting(s) ?? s
              }),
            full: true)
          if let note = BackyardWords.optionNote[row.id] {
            Text(note).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("solo-opt-\(row.id)")
      }
    }
  }
}

// MARK: - The lobby's parts (the Backyard and, next, every pitch's lobby)

/// A team as the lobby boards draw it: its name on the team's colour, then its seats on
/// paper, hairlines between them, in a 3 pt ink box.
struct TeamBox<Seats: View>: View {
  let side: String
  let title: String
  /// "6 of 6" at the band's right (a pitch's lobby).
  var count: String? = nil
  var id: String? = nil
  @ViewBuilder let seats: () -> Seats
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline) {
        Text(title).font(displayFont(20, relativeTo: .headline))
        Spacer(minLength: 4)
        if let count { Text(count).font(bodyFont(15, .bold, relativeTo: .subheadline)) }
      }
        .foregroundStyle(Color(side == "A" ? skin.onTeamA : skin.onTeamB))
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .background(Color(side == "A" ? skin.teamA : skin.teamB))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
      Rectangle().fill(Color.woodInk).frame(height: TW.line)
      VStack(alignment: .leading, spacing: 0) { seats() }
        .padding(.horizontal, 12).padding(.vertical, 2)
    }
    .background(Color.woodField)
    .clipShape(RoundedRectangle(cornerRadius: TW.controlRadius))
    .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(id ?? "by-team-\(side)")
  }
}

/// One seat: the face, the name, "You" on your own, and the seat's act at the right.
struct BackyardSeat<Act: View>: View {
  let face: PitchFace
  let name: String
  var you: String? = nil
  var first = false
  @ViewBuilder let act: () -> Act
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    VStack(spacing: 0) {
      if !first { Rectangle().fill(Color.woodLine).frame(height: TW.hairline) }
      // at the largest text sizes the name keeps the line and the rest goes under it
      if type.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 0) {
          who
          HStack(spacing: 10) {
            tag
            Spacer(minLength: 4)
            act()
          }
        }
        .padding(.vertical, 6)
      } else {
        HStack(spacing: 10) {
          who
          Spacer(minLength: 4)
          tag
          act()
        }
        .frame(minHeight: TW.touch)
      }
    }
    .accessibilityElement(children: .contain)
  }

  private var who: some View {
    HStack(spacing: 10) {
      FacePicture(face: face, size: 32)
      Text(name).font(bodyFont(16, .semibold)).foregroundStyle(Color.woodInk)
        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
    }
  }

  @ViewBuilder private var tag: some View {
    if let you {
      Text(you).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
    }
  }
}

/// A seat's quiet act ("Level", "Standard"): Inter bold, underlined, 48 pt to press.
struct SeatAct: View {
  let title: String
  let action: () -> Void
  init(_ title: String, action: @escaping () -> Void) {
    self.title = title
    self.action = action
  }
  var body: some View {
    Button(action: action) {
      Text(title).font(bodyFont(15, .bold, relativeTo: .subheadline)).underline().foregroundStyle(Color.woodInk)
        .lineLimit(1).padding(.horizontal, 4).frame(minWidth: TW.touch, minHeight: TW.touch).contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
  }
}

/// A sheet from the foot (the Pickers board; the web's `openPickSheet`): paper, a kicker
/// and a title, one quiet button at the top right that closes it.
struct PickSheet<Content: View>: View {
  let kicker: String
  let title: String
  let quiet: String
  let id: String
  @ViewBuilder let content: () -> Content
  @Environment(\.dismiss) private var dismiss
  /// What it holds, tall: the sheet is as tall as that, as the web's from the foot is.
  @State private var tall: CGFloat = 0
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        HStack(alignment: .firstTextBaseline) {
          Text(kicker).font(bodyFont(14, .bold, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
          Spacer(minLength: 8)
          QuietButton(quiet.uppercased()) { dismiss() }
            .accessibilityIdentifier("\(id)-close")
        }
        Text(title).cardTitle(28)
        content()
      }
      .padding(TW.cardPadding)
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
    }
    .scrollBounceBehavior(.basedOnSize)
    .presentationDetents(tall > 0 ? [.height(tall)] : [.medium])
    .presentationBackground(Color.woodPaper)
    .accessibilityIdentifier(id)
  }
}

/// A choice sheet's rows: a picture, the name and a line, a tick on the one chosen. One
/// tap picks.
struct ChoiceRows: View {
  struct Row {
    let value: String
    let name: String
    var line: String? = nil
    var face: PitchFace? = nil
  }
  let rows: [Row]
  let value: String
  let id: String
  let pick: (String) -> Void
  var body: some View {
    VStack(spacing: 0) {
      ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
        let on = r.value == value
        Button { pick(r.value) } label: {
          HStack(spacing: 12) {
            if let face = r.face { FacePicture(face: face, size: 40) }
            VStack(alignment: .leading, spacing: 2) {
              Text(r.name).font(displayFont(20, relativeTo: .headline)).foregroundStyle(Color.woodInk)
              if let line = r.line {
                Text(line).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
                  .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
              }
            }
            Spacer(minLength: 4)
            Text(on ? "✓" : "").font(bodyFont(20, .bold)).foregroundStyle(Color.woodInk).frame(width: 24)
              .accessibilityHidden(true)
          }
          .padding(.vertical, 8)
          .frame(maxWidth: .infinity, minHeight: TW.touch, alignment: .leading)
          // a line under each but the last (the web's .choice-row)
          .overlay(alignment: .bottom) { if i < rows.count - 1 { Color.woodLine.frame(height: 2) } }
          .contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel([r.name, r.line].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(SegmentWords.value(index: i, count: rows.count, selected: on))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("\(id)-\(r.value)")
      }
    }
  }
}

/// The three bots as the Add a bot and Level sheets list them.
struct BotRows: View {
  let value: String
  let id: String
  let pick: (String) -> Void
  var body: some View {
    ChoiceRows(
      rows: BackyardWords.bots.map { .init(value: $0.level, name: $0.name, line: $0.line, face: .bot(level: $0.level)) },
      value: value, id: id, pick: pick)
  }
}

/// Two columns sharing the width: the first takes `first` of what the gap leaves.
private struct SharedColumns: Layout {
  let first: CGFloat, gap: CGFloat

  private func widths(_ width: CGFloat) -> [CGFloat] {
    let room = max(0, width - gap), a = (room * first).rounded()
    return [a, room - a]
  }
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 1000
    let tall = zip(subviews, widths(width)).map { $0.sizeThatFits(.init(width: $1, height: nil)).height }
    return CGSize(width: width, height: tall.max() ?? 0)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX
    for (view, w) in zip(subviews, widths(bounds.width)) {
      view.place(at: CGPoint(x: x, y: bounds.minY), proposal: .init(width: w, height: nil))
      x += w + gap
    }
  }
}
