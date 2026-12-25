#if os(iOS) || os(tvOS)
import KubbPitch
import SwiftUI

/// A mode's match on a room's display (`ModeLaunch.screen`): the mode's own score as the web
/// draws it on a computer's screen, and Kubb's score plate and lower third where the mode is
/// scored as Kubb is. Nothing here takes a press.
///
/// Laid out once for the web's wide page and scaled whole to the screen, so an Apple TV and
/// an iPad show the same.
struct ModeBroadcast: View {
  static let page = CGSize(width: 1280, height: 720)
  static func scale(_ size: CGSize) -> CGFloat {
    guard size.width > 0, size.height > 0 else { return 1 }
    return min(size.width / page.width, size.height / page.height)
  }

  var strip: ModeStrip?
  var power: PowerScore?
  /// The side whose turn it is.
  var throwing: String?
  var baseball: BaseballHeader?
  var race: RaceScore?
  var note: String?
  /// Kubb 99: whose pitch is shown, and what is called out over it.
  var play: ManyPlay?
  var away: Set<String> = []
  /// The last throw in a word or two, over the pitch.
  var flag: String?
  let link: PitchLink
  let clock: @MainActor () -> Int

  var body: some View {
    GeometryReader { area in
      let s = Self.scale(area.size)
      hud.environment(\.racePage, Self.page)
        .padding(.horizontal, 52).padding(.vertical, 36)
        .frame(width: area.size.width / s, height: area.size.height / s)
        .scaleEffect(s, anchor: .topLeading)
        .frame(width: area.size.width, height: area.size.height, alignment: .topLeading)
    }
    .dynamicTypeSize(.large)
    .ignoresSafeArea()
    .allowsHitTesting(false)
  }

  private var hud: some View {
    ZStack(alignment: .topLeading) {
      if let race {
        RaceHeader(race: race, me: nil, note: note, play: play, away: away, whole: true, clock: clock)
        RaceCount(race: race, low: false, clock: clock).frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if let baseball {
        baseball
      } else if let strip {
        plate(strip)
      }
      if let power {
        PowerMeters(power: power, me: "A", tall: 250, ready: false, quiet: true)
          .padding(.top, 104)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(gameText("Power") + " \(power.power["A"] ?? 0) – \(power.power["B"] ?? 0)")
          .accessibilityIdentifier("mode-power")
      }
      if race == nil, let note, baseball == nil {
        Text(note).font(.setup(17, .bold)).foregroundStyle(Color.setupInk)
          .padding(.horizontal, 16).padding(.vertical, 7)
          .background(plateShape.fill(Color.setupPaper)).overlay(plateShape.stroke(Color.setupInk, lineWidth: 2.5))
          .frame(maxWidth: .infinity)
          .padding(.top, 70)
      }
      if let flag {
        InkWord(text: flag, size: 58, edge: 4)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .accessibilityIdentifier("flag")
      }
      HStack(alignment: .bottom) {
        if let strip, !strip.pillName.isEmpty || !strip.pillLine.isEmpty { lowerThird(strip) }
        Spacer()
        InkWord(text: PitchEndpoints.shownLink(link.code), size: 19, edge: 2)
      }
      .frame(maxHeight: .infinity, alignment: .bottom)
    }
  }

  private var plateShape: RoundedRectangle { RoundedRectangle(cornerRadius: 7) }
  private func on(_ side: String) -> Color { side == "B" ? .setupPaper : .setupInk }

  /// Kubb's own on a TV (PitchDisplay's `scoreBug`): each side's name on its colour, its
  /// kubbs standing on paper, a line under the side that throws.
  private func plate(_ s: ModeStrip) -> some View {
    HStack(spacing: 0) {
      ForEach([s.us, s.them].compactMap { $0 }, id: \.team) { side in
        HStack(spacing: 11) {
          Text(side.name).font(.setupDisplay(23)).lineLimit(1)
          Text(side.pips.map(String.init) ?? "–").font(.setupDisplay(29)).foregroundStyle(Color.setupInk)
            .frame(minWidth: 38).padding(.horizontal, 7)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.setupPaper))
        }
        .foregroundStyle(on(side.team))
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(powerTeam(side.team))
        .overlay(alignment: .bottom) {
          if throwing == side.team { Rectangle().fill(on(side.team)).frame(height: 5) }
        }
      }
    }
    .clipShape(plateShape)
    .overlay(plateShape.stroke(Color.setupInk, lineWidth: 3))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(s.counts ?? "")
    .accessibilityIdentifier("score-bug")
  }

  private func lowerThird(_ s: ModeStrip) -> some View {
    let side = throwing ?? "A"
    return VStack(alignment: .leading, spacing: 2) {
      Text(s.pillLine).font(.setup(16, .bold))
      if !s.pillName.isEmpty { Text(s.pillName).font(.setupDisplay(35)) }
    }
    .foregroundStyle(on(side))
    .padding(.horizontal, 20).padding(.vertical, 9)
    .background(plateShape.fill(powerTeam(side)))
    .overlay(plateShape.stroke(Color.setupInk, lineWidth: 3))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("lower-third")
  }
}
#endif
