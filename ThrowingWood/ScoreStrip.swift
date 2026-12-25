import KubbPitch
import KubbRenderer
import SwiftUI

/// One side of the score strip: its face, its name ("Us" or "Them" for a side of several,
/// a bot "<Level> Bot"), its team ("A" marigold, "B" violet) and its kubbs standing.
struct StripSide: Equatable {
  var name: String
  var face: PitchFace
  var team: String
  var pips: Int?
  var advantage: String? = nil
}

/// The score strip of the new look (web 3.1.8, the GScore board; the web's look-parts.jsx
/// and game.css `.hud-rail`): one paper plate with your face, your name and your kubbs
/// standing as pips, "vs", the other side's, then MENU round beside it, and under them the
/// status pill, light on ink, with the thrower's face and name and the turn's line.
/// Practice shows the advantage line in place of pips. VoiceOver reads the counts as numbers (the
/// pips are the picture), then the pill, then Menu.
struct ScoreStrip: View {
  let us: StripSide
  let them: StripSide?
  /// The pill: whose throw (its face and name) and what it is ("TURN 1 · BATON 1 OF 2").
  var pillFace: PitchFace? = nil
  var pillName: String = ""
  var pillLine: String = ""
  /// The counts spoken ("Kubbs standing: Mighty Maple 5, Club Bot 5").
  var counts: String? = nil
  /// The pill before that one: WATCH, SLOW MOTION, whose turn it is (`TurnTab`).
  var tab: TurnTab? = nil
  /// Something is said beside the strip: the camera's key gives it the room.
  var said = false
  /// Nil: a mode's own menu button stands in its place.
  let menu: (() -> Void)?
  @Environment(\.screenGeometry) private var geometry

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        plate.frame(maxWidth: 312)
        if let menu {
          // over the strip's own room: MENU stays where it is when the marks come and go
          menuButton(menu).viewMark(geometry.size.width >= 1100 && !said)
        } else { Color.clear.frame(width: 48, height: 1) }
        Spacer(minLength: 0)
      }
      if !pillName.isEmpty || !pillLine.isEmpty {
        if let tab {
          // over the pill where the two are wider than the screen
          ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { StatusTab(tab, skin: skin); pill }
            VStack(alignment: .leading, spacing: 8) { StatusTab(tab, skin: skin); pill }
          }
        } else { pill }
      } else if let tab {
        StatusTab(tab, skin: skin)
      }
    }
    .dynamicTypeSize(.xSmall ... .accessibility1)
  }

  private func menuButton(_ menu: @escaping () -> Void) -> some View {
    Button(action: menu) {
      VStack(spacing: 3) {
        ForEach(0..<3, id: \.self) { _ in
          RoundedRectangle(cornerRadius: 2).fill(Color.woodInk).frame(width: 18, height: 3)
        }
      }
      .frame(width: 48, height: 48)
      .background(Circle().fill(Color.woodPaper))
      .overlay(Circle().strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(Circle().fill(Color.woodInk).offset(x: 3, y: 3))
      .frame(width: TW.touch, height: TW.touch)
      .contentShape(Circle())
      .menuMark()
    }
    .buttonStyle(.gamePlain)
    .accessibilityLabel(HeaderWords.menuLabel)
    .accessibilityIdentifier("menu")
  }

  private var plate: some View {
    HStack(spacing: 6) {
      face(us)
      side(us, trailing: false)
      if let them {
        Text(gameText("vs")).font(.custom("LondrinaSolid-Black", size: 15)).foregroundStyle(Color.woodMuted)
          .accessibilityHidden(true)
        side(them, trailing: true)
        face(them)
      }
    }
    .padding(.horizontal, 10)
    .frame(height: 64)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(RoundedRectangle(cornerRadius: 10).fill(Color.woodInk).offset(x: 3, y: 3))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(counts ?? ([us.name, them?.name].compactMap { $0 }.joined(separator: gameText(" versus "))))
    .accessibilityIdentifier("score-strip")
  }

  private func teamColor(_ team: String) -> Color { Color(team == "B" ? skin.teamB : skin.teamA) }

  private func face(_ s: StripSide) -> some View {
    FacePicture(face: s.face, size: 34)
      .frame(width: 40, height: 40)
      .background(Circle().fill(Color.woodPaper))
      .clipShape(Circle())
      .overlay(Circle().strokeBorder(teamColor(s.team), lineWidth: 3))
  }

  private func side(_ s: StripSide, trailing: Bool) -> some View {
    VStack(alignment: trailing ? .trailing : .leading, spacing: 4) {
      Text(s.name).font(.custom("LondrinaSolid-Black", size: 17)).foregroundStyle(Color.woodInk)
        // a long name ("Bot · Nybörjare") is set smaller before it is cut
        .lineLimit(1).minimumScaleFactor(menu == nil ? 0.5 : 0.7).truncationMode(.tail)
      if let advantage = s.advantage {
        Text(advantage).font(.system(size: 14, weight: .heavy)).foregroundStyle(Color.woodInk)
          .lineLimit(1).minimumScaleFactor(0.7)
      }
      if let n = s.pips, n >= 0 {
        let count = max(5, n), many = count > 5
        HStack(spacing: many ? 2 : 3) {
          ForEach(0..<count, id: \.self) { i in
            // the web's rendered pip: 10 square (7 wide when more than five), radius 2,
            // white where the kubb is down (game.css `.pip` with --pip and --field)
            RoundedRectangle(cornerRadius: 2)
              .fill(i < n ? teamColor(s.team) : Color.white)
              .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.woodInk, lineWidth: 2))
              .frame(width: many ? 7 : 10, height: 10)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
  }

  /// The name as it is written, then what is on in capitals, spaced (the web's .rail-what).
  private var pillText: AttributedString {
    var what = AttributedString(pillName.isEmpty || pillLine.isEmpty ? pillLine : " · " + pillLine)
    what.tracking = 15 * 0.04
    return AttributedString(pillName) + what
  }
  /// The ink pill under the strip (the web's .strip-pill): Londrina 15 on ink.
  private var pill: some View {
    HStack(spacing: 5) {
      if let pillFace { FacePicture(face: pillFace, size: 22) }
      Text(pillText)
        .lineLimit(2).minimumScaleFactor(0.8)
    }
    .font(.custom("LondrinaSolid-Black", size: 15, relativeTo: .subheadline))
    .foregroundStyle(Color.woodPaper)
    .padding(.horizontal, 12).padding(.vertical, 4)
    .background(Color.woodInk, in: RoundedRectangle(cornerRadius: 14))  // the scene's ink, as the web's var(--ink)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("status-pill")
  }
}

extension ScoreStrip {
  /// A mode's score, scored as Kubb is.
  init(_ s: ModeStrip) {
    func side(_ x: ModeStrip.Side) -> StripSide { StripSide(name: x.name, face: x.face, team: x.team, pips: x.pips) }
    self.init(us: side(s.us), them: s.them.map(side), pillFace: s.pillFace, pillName: s.pillName, pillLine: s.pillLine,
              counts: s.counts, tab: s.tab, menu: nil)
  }
}

/// The throw's steps (the web's LookSteps, the MReady and WPower boards): 1 THROW, 2 POWER,
/// 3 RELEASE as numbered chips in a column under the strip, the one now marigold and the
/// ones done ticked. `now`: "throw", "power" or "release".
struct ThrowSteps: View {
  let now: String
  /// In the rail (a wide screen): a row that wraps, the chips on their own dark ground
  /// (SceneSkin.lookPlate, the web's .look-steps.row).
  var row = false
  static var words: [String] { [gameText("THROW"), gameText("POWER"), gameText("RELEASE")] }
  private static let keys = ["throw", "power", "release"]
  var body: some View {
    let at = Self.keys.firstIndex(of: now) ?? 0
    Group {
      if row {
        // three chips wrap to two rows in the rail's width (the WPower board)
        WrapRow(spacing: 6) {
          ForEach(Array(Self.words.enumerated()), id: \.offset) { i, w in
            chip(i, w, done: i < at, current: i == at)
          }
        }
      } else {
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(Self.words.enumerated()), id: \.offset) { i, w in
            chip(i, w, done: i < at, current: i == at)
          }
        }
      }
    }
    .dynamicTypeSize(.xSmall ... .large)
    .allowsHitTesting(false)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(gameText("Step \(at + 1) of 3, \(Self.words[at].lowercased())"))
    .accessibilityIdentifier("look-steps")
  }

  private func chip(_ i: Int, _ word: String, done: Bool, current: Bool) -> some View {
    let ink = Color(red: 0x16 / 255, green: 0x13 / 255, blue: 0x0f / 255)
    // in the rail: a light outline and words on their own dark ground, the number light;
    // done is paper with ink words; now is marigold with an ink outline, as in the tray
    let light = row && !done && !current
    let numberInk = light
    let plateInk = Color(skin.lookPlateInk)
    let fill: Color =
      current
      ? Color(skin.stepNow) : done ? Color.woodPaper : row ? Color(skin.lookPlate) : Color.woodPaper.opacity(0.5)
    let edge: Color = light ? plateInk : row && done ? Color.woodPaper : Color.woodInk
    // the number's light: the day's paper on every scene (on the ink disc)
    let paper = Color(red: 0xf7 / 255, green: 0xf0 / 255, blue: 0xde / 255)
    return HStack(spacing: 6) {
      ZStack {
        Circle().fill(numberInk ? plateInk : ink)
        if done {
          Image(systemName: "checkmark").font(.system(size: 10, weight: .black))
        } else {
          Text("\(i + 1)").font(.custom("LondrinaSolid-Black", size: 12))
        }
      }
      .foregroundStyle(numberInk ? ink : paper)
      .frame(width: 20, height: 20)
      Text(word).font(.custom("LondrinaSolid-Black", size: 15))
        .foregroundStyle(light ? plateInk : current || (row && done) ? ink : Color.woodInk)
    }
    .padding(.leading, 4).padding(.trailing, 10)
    .frame(height: 30)
    .background(fill, in: RoundedRectangle(cornerRadius: 16))
    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(edge, lineWidth: 2))
  }
}

/// Its children left to right, wrapping to the next row where the width runs out (the
/// web's flex-wrap: wrap).
struct WrapRow: Layout {
  var spacing: CGFloat = 6
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = arrange(width: proposal.width ?? .infinity, subviews)
    let w = rows.map(\.width).max() ?? 0
    let h = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
    return CGSize(width: proposal.width ?? w, height: h)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY
    for row in arrange(width: bounds.width, subviews) {
      var x = bounds.minX
      for i in row.items {
        let s = subviews[i].sizeThatFits(.unspecified)
        subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
        x += s.width + spacing
      }
      y += row.height + spacing
    }
  }
  private func arrange(width: CGFloat, _ subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
    var rows: [(items: [Int], width: CGFloat, height: CGFloat)] = []
    var cur: (items: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
    for i in subviews.indices {
      let s = subviews[i].sizeThatFits(.unspecified)
      let next = cur.items.isEmpty ? s.width : cur.width + spacing + s.width
      if !cur.items.isEmpty && next > width {
        rows.append(cur)
        cur = ([i], s.width, s.height)
      } else {
        cur = (cur.items + [i], next, max(cur.height, s.height))
      }
    }
    if !cur.items.isEmpty { rows.append(cur) }
    return rows
  }
}

/// The practice pitch upright in the new look (the web's practice, web 3.1.8): the strip
/// with your face and "Practice" alone, the pill ("Practice · BATONS · 5 BASE KUBBS", or
/// KUBBS while drilling), the corner row under it at the left (BATONS | KUBBS and RESET,
/// CornerRow), the verdict under that, the minimap (BoardView), and in the throw tray
/// (BoardView draws its ground and the hint) ARC and TILT or SPIN and the emote button;
/// the steps under the corner row while the throw is aimed. On its side the corner row
/// stands at the pitch's top right, or under the strip where the rail leaves it no room
/// (MatchLook.wide's `corner`).
struct PracticeLook: View {
  let model: GameModel, pitch: PitchSession, revision: Int
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    let _ = revision
    if screen.wide { wide } else { tall }
  }

  private var strip: some View {
    let line = !screen.wide && pitch.canAim ? pitch.advantageText : nil
    return ScoreStrip(
      us: StripSide(name: gameText("Practice"), face: myFace, team: "A", pips: nil, advantage: line), them: nil,
      pillName: gameText("Practice"), pillLine: Self.line(railAt: pitch.railAt, drill: pitch.drilling),
      counts: line.map { gameText("Practice. \($0)") }
    ) { model.screen = .practiceMenu }
    .cueClear()
  }

  private var tall: some View {
    let t = MatchLook.tune
    // the corner row under the strip at the left (the web's cornerRow upright)
    let head = model.headerBottom ?? MatchLook.headerFoot(safe: screen.safe)
    let row = CGRect(x: screen.safe.left + t.plateEdge, y: head + t.mapGap, width: t.cornerW, height: t.cornerH)
    let look = MatchLook.tall(
      size: screen.size, safe: screen.safe, side: model.meter.side, headerBottom: model.headerBottom,
      cornerFoot: row.maxY)
    return ZStack(alignment: .topLeading) {
      VStack(spacing: 8) {
        strip
          .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: {
            if model.headerBottom != $0 { model.headerBottom = $0 }
          }
          .padding(.top, MatchLook.tune.railTop)
        // the verdict goes under the corner row (the web's verdictBox)
        Color.clear.frame(height: t.cornerH)
        if let result = model.result {
          Verdict(result: result)
            .cueClear()
            .frame(maxWidth: .infinity)
            .padding(.trailing, look.minimap.width + 8)
        }
        Spacer()
      }
      .padding(.horizontal, 12)
      parts(
        plates: look.plates, steps: look.steps.width >= 100 ? look.steps : nil, emote: look.emote, row: false,
        corner: row)
    }
    .overlay {
      if let emotes = model.emotes, emotes.on { EmoteLayer(model: model, emotes: emotes) }
    }
  }

  /// On its side (the web's practice beside the rail): the strip beside the minimap at
  /// the pitch's top left, the verdict beside it (at the pitch's foot on a phone), and in
  /// the rail the steps, ARC and TILT and the emote button (MatchLook.wide).
  private var wide: some View {
    let look = model.wideLook(size: screen.size, safe: screen.safe, corner: true)
    let verdict = look.verdict(size: screen.size)
    return ZStack(alignment: .topLeading) {
      Color.clear
      strip
        .frame(width: look.header.width)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
          if model.stripHeight != $0 { model.stripHeight = $0 }
        }
        .offset(x: look.header.minX, y: look.header.minY)
      if let result = model.result {
        Verdict(result: result, row: verdict.box.width >= 300)
          .cueClear()
          .frame(width: verdict.box.width, height: verdict.box.height, alignment: verdict.foot ? .bottom : .top)
          .offset(x: verdict.box.minX, y: verdict.box.minY)
      }
      parts(plates: look.plates, steps: look.steps, emote: look.emote, row: true, corner: look.corner)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .ignoresSafeArea()
    .overlay {
      if let emotes = model.emotes, emotes.on { EmoteLayer(model: model, emotes: emotes) }
    }
  }

  /// ARC and TILT (or SPIN) in the throw tray or the rail, as in a match (the web's
  /// practice), the steps and the emote button.
  @ViewBuilder private func parts(
    plates: TrayFrames, steps: CGRect?, emote: CGRect, row: Bool, corner: CGRect?
  ) -> some View {
    if pitch.canAim, !model.playing, !model.handMoves {
      TrayView(model: model, pitch: pitch, revision: revision, tray: plates).ignoresSafeArea()
    }
    ZStack(alignment: .topLeading) {
      Color.clear
      if pitch.showsSteps, pitch.canAim, !model.playing, model.result == nil, let steps {
        ThrowSteps(now: model.throwStep ?? "throw", row: row)
          .frame(width: row ? steps.width : nil, alignment: .topLeading)
          .offset(x: steps.minX, y: steps.minY)
      }
      if let emotes = model.emotes, model.emoteMay {
        EmoteButton(model: model, emotes: emotes, round: true)
          .frame(width: emote.width, height: emote.height)
          .offset(x: emote.minX, y: emote.minY)
      }
      // it gives its place to the words while the hand moves (the web's .look-swing .hand-tray)
      if let corner, !model.handMoves {
        CornerRow(model: model, pitch: pitch, revision: revision)
          .cueClear()
          .frame(width: corner.width, height: corner.height, alignment: .topLeading)
          .offset(x: corner.minX, y: corner.minY)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .ignoresSafeArea()
  }

  /// Your face: your profile's king signed in, else a guest's mark.
  private var myFace: PitchFace {
    model.account.account?.card.map { .card(king: $0.king) } ?? .guest
  }

  /// The pill's line in practice (the web's headerLine with "Batons", or "Kubbs" while
  /// drilling, and railCount): "BATONS · 5 BASE KUBBS", "BATONS · 2 FIELD KUBBS",
  /// "KUBBS · LANDING 2.3 M". It says the same word as the corner row's pressed button.
  static func line(railAt: String?, drill: Bool = false) -> String {
    var line = drill ? gameText("KUBBS") : gameText("BATONS")
    if let r = railAt, r.hasPrefix("BASE "), let n = Int(r.dropFirst(5)) {
      line += gameText(" · \(n) BASE \(n == 1 ? gameText("KUBB") : gameText("KUBBS"))")
    } else if let at = HeaderWords.aimsAt(railAt) {
      line += " · " + at.uppercased()
    } else if let r = railAt, r.hasSuffix(" M"), Double(r.dropLast(2)) != nil {
      // a drilled kubb: how far out it lands
      line += " · " + gameText("LANDING \(ScreenWords.shared.decimal(r))")
    }
    return line
  }
}

/// Practice's corner row (the web's startPractice tray, game.css .tray): what practice
/// throws, BATONS or KUBBS, both shown and joined, the one in use pressed (ink, paper
/// words), then RESET, which sets the pitch up again. Small buttons, the web's .btn.small:
/// display capitals at 17, 48 pt tall and 8 apart (CornerPlate). A press while a throw plays
/// skips it, then is made (PitchSession.practiceDrill, practiceReset).
struct CornerRow: View {
  let model: GameModel, pitch: PitchSession
  /// The session's revision: a press changes nothing else this view stores, so without it
  /// the switch stayed on the half it was made with.
  let revision: Int

  var body: some View {
    let on = pitch.drilling
    HStack(alignment: .top, spacing: 8) {
      HStack(spacing: -TW.line) {
        Button(gameText("BATONS")) { act { try pitch.practiceDrill(false) } }
          .buttonStyle(CornerPlate(pressedOn: !on, edge: .leading))
          .accessibilityAddTraits(!on ? .isSelected : [])
          .accessibilityIdentifier("batons")
        Button(gameText("KUBBS")) { act { try pitch.practiceDrill(true) } }
          .buttonStyle(CornerPlate(pressedOn: on, edge: .trailing))
          .accessibilityAddTraits(on ? .isSelected : [])
          .accessibilityIdentifier("drill")
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(gameText("Throw", sense: "heading"))
      Button(gameText("RESET")) { act { try pitch.practiceReset() } }
        .buttonStyle(CornerPlate(pressedOn: false, edge: nil))
        .accessibilityIdentifier("reset")
    }
  }

  /// The verdict goes with the press, as a press of the pitch takes it (the web's
  /// practiceDo clears the result).
  private func act(_ f: () throws -> Void) {
    try? f()
    model.refresh()
  }
}

/// A small corner button (the web's .btn.small): `pressedOn` ink with paper words (the
/// web's aria-pressed), `edge` the side it is joined on to its pair (nil: whole). 48 tall,
/// its line outside its 12 of room, as the web's.
struct CornerPlate: GameButtonStyle {
  let pressedOn: Bool
  let edge: HorizontalEdge?
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    let r = TW.controlRadius
    let shape = UnevenRoundedRectangle(
      topLeadingRadius: edge == .trailing ? 0 : r, bottomLeadingRadius: edge == .trailing ? 0 : r,
      bottomTrailingRadius: edge == .leading ? 0 : r, topTrailingRadius: edge == .leading ? 0 : r)
    let down = configuration.isPressed
    return configuration.label
      .font(.custom("LondrinaSolid-Black", size: 17, relativeTo: .headline)).tracking(17 * 0.02)
      .lineLimit(1).minimumScaleFactor(0.6)
      .foregroundStyle(pressedOn ? Color.woodPaper : Color.woodInk)
      .padding(.horizontal, 12 + TW.line)
      .frame(minWidth: 48, minHeight: 48)
      .background(pressedOn ? Color.woodInk : Color.woodPaper, in: shape)
      .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(shape.fill(Color.woodDrop).offset(x: down ? 0 : TW.controlShadow, y: down ? 0 : TW.controlShadow))
      .offset(x: down ? TW.controlShadow : 0, y: down ? TW.controlShadow : 0)
      .contentShape(Rectangle())
  }
}
