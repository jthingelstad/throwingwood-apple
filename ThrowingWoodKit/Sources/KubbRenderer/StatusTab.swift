import KubbPitch
import SwiftUI

/// The pill beside the one that names the thrower: gold for WATCH, SLOW MOTION and your own
/// turn, paper with a face for somebody else's (the web's `.status`, `.mine`, `.theirs`).
public struct TurnTab: Equatable {
  public var text: String, face: PitchFace?, theirs: Bool
  public init(_ text: String, face: PitchFace? = nil, theirs: Bool = false) {
    (self.text, self.face, self.theirs) = (text, face, theirs)
  }

  /// Who acts in a replay, by the players' names (the web's replay/player.js `whoActs`).
  static func replayed(_ need: MatchNeed?) -> TurnTab? {
    guard let need, let side = need.side else { return nil }
    let team = need.team ?? need.teams?[side] ?? gameText("Team \(side)")
    let words: String? = switch need.kind {
    case "throw": SeatWords.throwing(SeatWords.shown(need.setup?.thrower?.name ?? team, level: need.setup?.thrower?.level))
    case "raise": "\(team) " + gameText("raises")
    case "punish": "\(team) " + gameText("places a kubb")
    default: nil
    }
    return words.map { TurnTab($0.uppercased(), theirs: true) }
  }
}

extension OnlinePitch {
  /// Whose turn it is on a shared pitch, while nothing plays (the web's pitch.js `who`).
  public var turnTab: TurnTab? {
    guard stage == .match, !board.playing, !board.raiseShowing, let need = board.need, need.kind != "over" else { return board.statusTab }
    if need.kind == "togo" {
      if board.togoToThrow, board.acceptsInput { return TurnTab(gameText("YOUR THROW TO GO")) }
      return board.togoWaitingFor.map { TurnTab(TogoWords.waiting(for: $0).uppercased(), theirs: true) } ?? board.statusTab
    }
    if need.kind == "variant" { return nil }
    guard !turnLabel.isEmpty else { return board.statusTab }
    return TurnTab(turnLabel.uppercased(), face: turnMine ? nil : turnFace, theirs: !turnMine)
  }
}

extension PitchSession {
  /// Somebody else throws now and this screen watches: the computer, or a player elsewhere.
  public var watchesThrow: Bool {
    !playing && !saying && handoff == nil && !raiseShowing && need?.aims == true && (need?.cpu == true || !acceptsInput)
  }

  /// The gold tab beside the pill that says whose turn it is (the web's status pill).
  public var statusTab: TurnTab? {
    slow && playing ? TurnTab(gameText("SLOW MOTION")) : watchesThrow ? TurnTab(gameText("WATCH")) : nil
  }

  /// A replay's: SLOW MOTION, else who acts.
  public var replayTab: TurnTab? { playing ? (slow ? statusTab : nil) : TurnTab.replayed(need) }
}

/// WATCH, SLOW MOTION or whose turn it is, beside the pill under the score (the web's `.status`).
public struct StatusTab: View {
  let tab: TurnTab, skin: SceneSkin
  @Environment(\.displayScale) private var scale
  public init(_ tab: TurnTab, skin: SceneSkin = .day) { (self.tab, self.skin) = (tab, skin) }
  private func fill(_ p: SkinPaint) -> Color { Color(.sRGB, red: p.r, green: p.g, blue: p.b, opacity: p.a) }
  public var body: some View {
    HStack(spacing: 5) {
      if let face = tab.face, let picture = Art.face(face, points: 20, scale: scale) {
        Image(decorative: picture, scale: 1).resizable().scaledToFit().frame(width: 20, height: 20)
          .grayscale(face == .guest ? 1 : 0).clipShape(Circle())
      }
      Text(tab.text).font(.custom("LondrinaSolid-Black", size: 15, relativeTo: .subheadline)).lineLimit(1)
    }
      .foregroundStyle(fill(tab.theirs ? skin.ink : skin.onAccent))
      .padding(.horizontal, 12).padding(.vertical, 4)
      .background(fill(tab.theirs ? skin.paper : skin.accent), in: RoundedRectangle(cornerRadius: 14))
      .accessibilityIdentifier("status-watch")
  }
}
