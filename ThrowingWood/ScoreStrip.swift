import KubbRenderer
import SwiftUI

/// One side of the score strip: its face, its name ("Us" or "Them" for a side of several,
/// a bot "<Level> Bot"), its team ("A" marigold, "B" violet) and its kubbs standing.
struct StripSide: Equatable {
  var name: String
  var face: PitchFace
  var team: String
  var pips: Int?
}

/// The score strip of the new look (web 3.1.8, the GScore board; the web's look-parts.jsx
/// and game.css `.hud-rail`): one paper plate with your face, your name and your kubbs
/// standing as pips, "vs", the other side's, then MENU round beside it, and under them the
/// status pill, light on ink, with the thrower's face and name and the turn's line.
/// Practice: your face and "Practice" alone. VoiceOver reads the counts as numbers (the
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
  let menu: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        plate.frame(maxWidth: 312)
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
        }
        .buttonStyle(.plain)
        .accessibilityLabel(HeaderWords.menuLabel)
        .accessibilityIdentifier("menu")
        Spacer(minLength: 0)
      }
      if !pillName.isEmpty || !pillLine.isEmpty {
        pill
      }
    }
    .dynamicTypeSize(.xSmall ... .accessibility1)
  }

  private var plate: some View {
    HStack(spacing: 6) {
      face(us)
      side(us, trailing: false)
      if let them {
        Text("vs").font(.custom("LondrinaSolid-Black", size: 15)).foregroundStyle(Color.woodMuted)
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
    .accessibilityLabel(counts ?? ([us.name, them?.name].compactMap { $0 }.joined(separator: " versus ")))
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
        .lineLimit(1).truncationMode(.tail)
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

  /// The ink pill under the strip (the web's .strip-pill): Londrina 15 on ink.
  private var pill: some View {
    HStack(spacing: 5) {
      if let pillFace { FacePicture(face: pillFace, size: 22) }
      Text(pillName.isEmpty ? pillLine : pillLine.isEmpty ? pillName : "\(pillName) · \(pillLine)")
        .lineLimit(2).minimumScaleFactor(0.8)
    }
    .font(.custom("LondrinaSolid-Black", size: 15, relativeTo: .subheadline))
    .foregroundStyle(Color.woodPaper)
    .padding(.horizontal, 12).padding(.vertical, 4)
    .background(Color(red: 0x16 / 255, green: 0x13 / 255, blue: 0x0f / 255), in: RoundedRectangle(cornerRadius: 14))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("status-pill")
  }
}

/// The throw's steps (the web's LookSteps, the MReady and WPower boards): 1 THROW, 2 POWER,
/// 3 RELEASE as numbered chips in a column under the strip, the one now marigold and the
/// ones done ticked. `now`: "throw", "power" or "release".
struct ThrowSteps: View {
  let now: String
  static let words = ["THROW", "POWER", "RELEASE"]
  private static let keys = ["throw", "power", "release"]
  var body: some View {
    let at = Self.keys.firstIndex(of: now) ?? 0
    VStack(alignment: .leading, spacing: 6) {
      ForEach(Array(Self.words.enumerated()), id: \.offset) { i, w in
        chip(i, w, done: i < at, current: i == at)
      }
    }
    .dynamicTypeSize(.xSmall ... .large)
    .allowsHitTesting(false)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Step \(at + 1) of 3, \(Self.words[at].lowercased())")
    .accessibilityIdentifier("look-steps")
  }

  private func chip(_ i: Int, _ word: String, done: Bool, current: Bool) -> some View {
    let ink = Color(red: 0x16 / 255, green: 0x13 / 255, blue: 0x0f / 255)
    return HStack(spacing: 6) {
      ZStack {
        Circle().fill(ink)
        if done {
          Image(systemName: "checkmark").font(.system(size: 10, weight: .black))
        } else {
          Text("\(i + 1)").font(.custom("LondrinaSolid-Black", size: 12))
        }
      }
      .foregroundStyle(Color.woodPaper)
      .frame(width: 20, height: 20)
      Text(word).font(.custom("LondrinaSolid-Black", size: 15)).foregroundStyle(ink)
    }
    .padding(.leading, 4).padding(.trailing, 10)
    .frame(height: 30)
    .background(
      current ? Color(skin.accent) : done ? Color.woodPaper : Color.woodPaper.opacity(0.5),
      in: RoundedRectangle(cornerRadius: 16))
    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ink, lineWidth: 2))
  }
}

/// The practice pitch upright in the new look (the web's practice, web 3.1.8): the strip
/// with your face and "Practice" alone, the pill ("Practice · BATONS · 5 BASE KUBBS"),
/// the verdict under it, the minimap (BoardView), and in the throw tray (BoardView draws
/// its ground and the hint) ARC and TILT or SPIN and the emote button; the steps under the
/// strip while the throw is aimed.
struct PracticeLook: View {
  let model: GameModel, pitch: PitchSession, revision: Int
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    let _ = revision
    let look = MatchLook.tall(
      size: screen.size, safe: screen.safe, side: model.meter.side, headerBottom: model.headerBottom)
    ZStack(alignment: .topLeading) {
      VStack(spacing: 8) {
        ScoreStrip(
          us: StripSide(name: "Practice", face: myFace, team: "A", pips: nil), them: nil,
          pillName: "Practice", pillLine: Self.line(railAt: pitch.railAt)
        ) { model.screen = .practiceMenu }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: {
          if model.headerBottom != $0 { model.headerBottom = $0 }
        }
        .padding(.top, MatchLook.tune.railTop)
        if let result = model.result {
          Verdict(result: result)
            .frame(maxWidth: .infinity)
            .padding(.trailing, look.minimap.width + 8)
        }
        Spacer()
      }
      .padding(.horizontal, 12)
      // ARC and TILT (or SPIN) in the throw tray, as in a match (the web's practice)
      if pitch.canAim, !model.playing {
        TrayView(model: model, pitch: pitch, revision: revision, tray: look.plates).ignoresSafeArea()
      }
      ZStack(alignment: .topLeading) {
        Color.clear
        if pitch.canAim, !model.playing, model.result == nil, look.steps.width >= 100 {
          ThrowSteps(now: model.throwStep ?? "throw").offset(x: look.steps.minX, y: look.steps.minY)
        }
        if let emotes = model.emotes, model.emoteMay {
          EmoteButton(model: model, emotes: emotes, round: true)
            .frame(width: look.emote.width, height: look.emote.height)
            .offset(x: look.emote.minX, y: look.emote.minY)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .ignoresSafeArea()
    }
    .overlay {
      if let emotes = model.emotes, emotes.on { EmoteLayer(model: model, emotes: emotes) }
    }
  }

  /// Your face: your profile's king signed in, else a guest's mark.
  private var myFace: PitchFace {
    model.account.account?.card.map { .card(king: $0.king) } ?? .guest
  }

  /// The pill's line in practice (the web's headerLine with "Batons" and railCount):
  /// "BATONS · 5 BASE KUBBS", "BATONS · 2 FIELD KUBBS", "BATONS · AT THE KING".
  static func line(railAt: String?) -> String {
    var line = "BATONS"
    if let r = railAt, r.hasPrefix("BASE "), let n = Int(r.dropFirst(5)) {
      line += " · \(n) BASE \(n == 1 ? "KUBB" : "KUBBS")"
    } else if let at = HeaderWords.aimsAt(railAt) {
      line += " · " + at.uppercased()
    }
    return line
  }
}
