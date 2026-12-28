#if canImport(UIKit)
import KubbPitch
import SwiftUI

/// A race on a large screen: every player's pitch at once, side by side, and beside them
/// the clock and the code to join by. Eight are two rows of four, twelve three of four.
struct RaceWall: View {
  /// The column beside the pitches, of a page 1280 wide (`ModeBroadcast.page`).
  static let column: CGFloat = 176, gap: CGFloat = 4
  let race: RaceScore
  var note: String?
  var away: Set<String> = []
  let link: PitchLink
  let clock: @MainActor () -> Int

  /// Each lane's place, in the lanes' own order: nobody's pitch moves during a race.
  static func places(_ race: RaceScore, in size: CGSize) -> [(id: String, rect: CGRect)] {
    let s = ModeBroadcast.scale(size), ids = race.lanes.keys.sorted()
    let room = CGSize(width: size.width - column * s, height: size.height)
    return Array(zip(ids, PitchLane.grid(ids.count, in: room, gap: gap * s))).map { (id: $0, rect: $1) }
  }

  var body: some View {
    GeometryReader { area in
      let s = ModeBroadcast.scale(area.size)
      ZStack(alignment: .topLeading) {
        ForEach(Self.places(race, in: area.size), id: \.id) { place in
          RaceTile(race: race, id: place.id, away: away.contains(place.id), scale: s)
            .frame(width: place.rect.width, height: place.rect.height)
            .offset(x: place.rect.minX, y: place.rect.minY)
        }
        beside(s)
          .frame(width: Self.column * s, height: area.size.height)
          .background(Color.setupInk)
          .offset(x: area.size.width - Self.column * s)
        RaceCount(race: race, low: false, clock: clock)
          .frame(width: area.size.width - Self.column * s, height: area.size.height)
      }
    }
    .dynamicTypeSize(.large)
    .ignoresSafeArea()
    .allowsHitTesting(false)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("race-wall")
  }

  private func beside(_ s: CGFloat) -> some View {
    VStack(spacing: 12 * s) {
      InkWord(text: race.game == "many" ? "Kubb 99" : "King Race", size: 26 * s, edge: 2)
      TimelineView(.periodic(from: .now, by: 0.1)) { _ in
        InkWord(text: RaceWords.clock(max(0, clock()), digits: race.phase == "over" ? 1 : 0), size: 54 * s, edge: 3)
          .accessibilityIdentifier("race-wall-clock")
      }
      if let note {
        Text(note).font(.setup(15 * s, .bold)).foregroundStyle(Color.setupPaper).multilineTextAlignment(.center)
      }
      Spacer(minLength: 0)
      RoomCode(link: link, scale: 0.9 * s)
      // read across a room, and typed in the app or on the website
      Text(RoomCode.spaced(link.code)).font(.system(size: 17 * s, weight: .bold, design: .monospaced))
        .foregroundStyle(Color.setupPaper).lineLimit(1).minimumScaleFactor(0.7)
    }
    .padding(.horizontal, 8 * s).padding(.vertical, 40 * s)
  }
}

/// One player's pitch: whose it is and how they stand, over the wood.
private struct RaceTile: View {
  let race: RaceScore, id: String, away: Bool, scale: CGFloat
  private var lane: RaceScore.Lane? { race.lanes[id] }
  var body: some View {
    if let lane {
      let colour = Color(red: channel(16), green: channel(8), blue: channel(0))
      VStack(spacing: 0) {
        HStack(spacing: 8 * scale) {
          Rectangle().fill(colour).frame(width: 10 * scale)
          Text(race.name(id, me: nil)).font(.setupDisplay(20 * scale)).lineLimit(1).minimumScaleFactor(0.6)
          Spacer(minLength: 0)
          score(lane)
        }
        .foregroundStyle(Color.setupPaper)
        .padding(.trailing, 8 * scale)
        .frame(height: 32 * scale)
        .background(Color.setupInk)
        Spacer(minLength: 0)
      }
      .background(Color.black.opacity(lane.out != nil ? 0.5 : 0))
      .overlay {
        if let word = word(lane) { InkWord(text: word, size: 40 * scale, edge: 3, wraps: true).padding(.horizontal, 8 * scale) }
      }
      .overlay {
        Rectangle().strokeBorder(race.phase != "over" && race.danger(id) > 0 ? raceBehind : .clear, lineWidth: 5 * scale)
      }
      .opacity(away && !lane.done ? 0.6 : 1)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(race.many.map { RaceWords.manyLane(race.name(id, me: nil), lane, cracksOut: $0.cracksOut) }
        ?? RaceWords.lane(race.name(id, me: nil), lane))
      .accessibilityIdentifier("race-tile-" + id)
    }
  }
  private func channel(_ shift: Int) -> Double { Double(race.tone(id, me: nil) >> shift & 255) / 255 }

  @ViewBuilder private func score(_ lane: RaceScore.Lane) -> some View {
    if let many = race.many {
      Cracks(n: lane.cracks ?? 0, of: many.cracksOut, size: 11 * scale)
    } else {
      Pips(lane: lane, down: min(RaceWords.kubbs, lane.progress), height: 19 * scale, color: .setupPaper)
    }
  }
  /// How this pitch ended, across it.
  private func word(_ lane: RaceScore.Lane) -> String? {
    if let time = lane.time { return RaceWords.finish(time) }
    if lane.out == "left" { return RaceWords.left }
    if lane.out == "early" { return gameText("Early king") }
    if lane.out != nil { return gameText("Out") }
    return race.phase == "over" && race.winner == id ? gameText("Last one standing") : nil
  }
}

extension RaceClock {
  /// Its player's view of the half thrown at, in the middle of a tile and under its name.
  func wallCamera(for tile: CGSize, at scale: CGFloat, _ scene: PitchScene) -> Camera? {
    if let kept = wallEye, kept.size == tile { return kept.camera }
    let plain = PitchScene(surface: scene.surface, set: scene.set, items: [])
    let camera = WholePitch.tile(size: tile, head: 32 * scale, scene: plain)
    wallEye = camera.map { (tile, $0) }
    return camera
  }
}

extension HandGame {
  /// Every lane of a race in its own place on a large screen, one picture.
  func lanes(_ race: RaceScore, _ scene: PitchScene, in size: CGSize) -> [PitchLane] {
    let places = RaceWall.places(race, in: size)
    let camera = places.first.flatMap { clock.wallCamera(for: $0.rect.size, at: ModeBroadcast.scale(size), scene) } ?? board.shownCamera
    return places.map { place in
      var pitch = scene
      pitch.items = (clock.wall[place.id] ?? SpeedwayHall.still(turned: scene.neighboursTurned)).filter { $0.kind != "stake" }
        + SpeedwayHall.stakes
      (pitch.sidePitches, pitch.speedField, pitch.speedBoard) = (nil, nil, nil)
      (pitch.arc, pitch.marker, pitch.thrower) = (nil, nil, nil)
      return PitchLane(place.rect, camera: camera, scene: pitch, time: board.lookTime)
    }
  }
}
#endif
