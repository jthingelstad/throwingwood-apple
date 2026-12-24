import KubbPitch
import KubbRenderer
import SwiftUI
import UIKit

// Emotes over a pitch (3.0; the web's src/ui/emotes.js `EmotePlaces` and game.css
// ".emote-place"), shared by the iPhone and iPad app and the Apple TV: three places, each
// the catalog's 164 by 124 artboard with the bubble's shell under the emote, in the
// emote's tier's outline (Club marigold, Pro violet; Beginner and the flags plain). Far, the
// other side, at the top past the header (centred, but at the left where the aimed kubb is
// in the middle); near, this view's side, low at the
// left; crowd, a watcher's, at the left or right edge (the watcher's `CrowdSide`; web
// 3.2.22), sliding in from it, its bubble's tail to that edge, on a dashed tag. Each
// shows one emote at a time (a newer one
// replaces it). The still shows at once and the animation (APNG, ImageIO's player,
// `EmoteAnimation`) once it is in; under Reduce Motion the still stays for the same time.
// Its sound starts with the animation's first frame (or the still, under Reduce Motion)
// when SOUND is on and the sound is in already (`PitchEmotes.animated`); lists never sound.
// The art is the site's, fetched by the catalog's addresses and kept on the device
// (`EmoteStore`); nothing of it is bundled.

/// Any of the catalog's art (a still, a shell, the button), from the store:
/// drawn at once when it is in memory, else once fetched or read from the device.
struct EmoteArt: View {
  let url: URL?
  var store: EmoteStore = .shared
  @State private var image: UIImage?
  @State private var shown: URL?

  var body: some View {
    Group {
      if let image, shown == url {
        Image(uiImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
      } else {
        Color.clear
      }
    }
    .accessibilityHidden(true)
    .task(id: url) {
      guard let url else {
        image = nil
        return
      }
      if let held = store.held(url), let i = UIImage(data: held) {
        (image, shown) = (i, url)
        return
      }
      guard let data = await store.art(url), !Task.isCancelled, let i = UIImage(data: data) else { return }
      (image, shown) = (i, url)
    }
  }
}

/// Where the three places stand on a screen, in its points (the web's game.css).
struct EmoteSpots: Equatable {
  /// The far place's top, and its left edge; no left edge: centred across.
  var farTop: CGFloat
  var farLeft: CGFloat?
  /// The near place's left edge, and its foot's distance from the screen's foot.
  var nearLeft: CGFloat
  var nearBottom: CGFloat
  /// The crowd's right edge from the screen's right, and its top; at the left, its left
  /// edge from the screen's left and its top there (the web's 27%, clear of the near place).
  var crowdRight: CGFloat
  var crowdTop: CGFloat
  var crowdLeft: CGFloat
  var crowdTopLeft: CGFloat
  /// Every place drawn this much larger (the TV's 2).
  var scale: CGFloat = 1

  /// A phone's or an iPad's: far under the header (`headerBottom` upright, the web's
  /// below-rail + 96; on its side the safe top + 84), near at 18% from the foot, the crowd
  /// at 41% down.
  /// The TV's (and an iPad's pitch display): every place twice the phone's, far under the
  /// score bug, near above the thrower's lower third, the crowd at
  /// the right inside the broadcast's 80 pt margin.
  static let tv = EmoteSpots(
    farTop: 150, nearLeft: 80, nearBottom: 200, crowdRight: 80, crowdTop: 400, crowdLeft: 80, crowdTopLeft: 300, scale: 2)

  /// From the middle of a phone on its side to the far place's left edge: the bubble (16 to
  /// 96 of its 164) ends 44 pt short of the middle.
  static let besideAim: CGFloat = 140

  static func phone(size: CGSize, safe: ScreenInsets, upright: Bool, headerBottom: CGFloat?) -> EmoteSpots {
    // The kubb aimed at stands in the middle of a phone's screen, so the far emote stands at
    // the left there (Jamie, 2026-12-24: it was "almost directly over the Kubb you are aiming
    // at"). A bigger screen on its side shows the whole pitch under it: centred.
    let phone = min(size.width, size.height) < 500
    return EmoteSpots(
      farTop: upright ? (headerBottom ?? (safe.top + 66)) + 96 : safe.top + 84,
      farLeft: upright ? safe.left : phone ? size.width / 2 - besideAim : nil,
      nearLeft: safe.left + 6, nearBottom: safe.bottom + size.height * 0.18,
      crowdRight: safe.right + 4, crowdTop: size.height * 0.41, crowdLeft: safe.left + 4,
      crowdTopLeft: size.height * 0.27)
  }
}

/// The three places over the pitch; nothing in them takes a touch.
struct EmotePlacesView: View {
  let emotes: PitchEmotes
  let spots: EmoteSpots

  static let board = CGSize(width: 164, height: 124)
  /// The crowd's place is drawn at seven eighths (the web's).
  static let crowdScale: CGFloat = 0.875

  var body: some View {
    GeometryReader { g in
      let size = g.size, s = spots.scale, w = Self.board.width, h = Self.board.height
      ZStack(alignment: .topLeading) {
        Color.clear
        ForEach(EmotePlace.allCases, id: \.self) { place in
          if let showing = emotes.places[place] {
            let k = place == .crowd ? s * Self.crowdScale : s
            let centre: CGPoint =
              switch place {
              case .far: CGPoint(x: spots.farLeft.map { $0 + w * s / 2 } ?? size.width / 2, y: spots.farTop + h * s / 2)
              case .near: CGPoint(x: spots.nearLeft + w * s / 2, y: size.height - spots.nearBottom - h * s / 2)
              case .crowd:
                showing.side == .left
                  ? CGPoint(x: spots.crowdLeft + w * k / 2, y: spots.crowdTopLeft + h * k / 2)
                  : CGPoint(x: size.width - spots.crowdRight - w * k / 2, y: spots.crowdTop + h * k / 2)
              }
            EmotePlaying(emotes: emotes, place: place, showing: showing)
              .scaleEffect(k)
              // a watcher's slides in from its side of the screen (none under Reduce Motion)
              .modifier(CrowdArrival(on: place == .crowd, side: showing.side, travel: w * k + 40 + (showing.side == .left ? spots.crowdLeft : spots.crowdRight)))
              .id(showing.serial)
              .position(centre)
          }
        }
      }
    }
    .ignoresSafeArea()
    .allowsHitTesting(false)
    // the catalog (asked at most once in five minutes): the places draw once it is in
    .task { await emotes.store.load() }
  }
}

/// One emote at its place: the shell, the emote (the still, then the animation), and the
/// sender's name over it.
struct EmotePlaying: View {
  let emotes: PitchEmotes
  let place: EmotePlace
  let showing: EmoteShowing
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var frame: CGImage?
  @State private var player = EmoteAnimation()
  /// The shell fades out between 91% and 98% of the emote's time, counted again from when
  /// its animation starts.
  @State private var shell: Double = 1
  @State private var began = 0

  /// The web's name tag: cream with an ink line; a watcher's pale blue, dashed.
  static let tagPaper = Color(red: 1, green: 0xf6 / 255, blue: 0xe0 / 255)
  static let crowdPaper = Color(red: 0xdd / 255, green: 0xe8 / 255, blue: 0xf4 / 255)
  /// On the left the bubble is turned round, its tail to the left edge, and the emote,
  /// never turned (a flag reads the right way), moves with it: the catalog's bubble (x 16,
  /// 80 wide in the 164 artboard) has its centre at 56, turned at 108.
  var leftCrowd: Bool { place == .crowd && showing.side == .left }
  static let turnedShift = 52.0 / 164 * EmotePlacesView.board.width
  static let ink = Color(red: 0x16 / 255, green: 0x13 / 255, blue: 0x0f / 255)

  var body: some View {
    let cat = emotes.store.catalog
    let emote = cat?.emote(showing.id)
    ZStack(alignment: .topLeading) {
      // the place's tail, in the emote's tier's outline (docs/EMOTES.md)
      EmoteArt(url: cat?.shell(place, for: emote), store: emotes.store).opacity(shell)
        .scaleEffect(x: leftCrowd ? -1 : 1, y: 1)
      Group {
        if let frame {
          Image(decorative: frame, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        } else {
          EmoteArt(url: emote?.still, store: emotes.store)
        }
      }
      .offset(x: leftCrowd ? Self.turnedShift : 0)
      if let tag = showing.tag {
        let crowd = place == .crowd
        // a watcher's at the right keeps its tag to the right, by the edge it came from
        let right = crowd && showing.side == .right
        Text(tag)
          .font(.custom("Inter", size: 14).weight(.heavy)).tracking(0.5)
          .lineLimit(1).truncationMode(.tail)
          .foregroundStyle(Self.ink)
          .padding(.horizontal, 4).padding(.vertical, 2)
          .background(RoundedRectangle(cornerRadius: 3).fill(crowd ? Self.crowdPaper : Self.tagPaper))
          .overlay(
            RoundedRectangle(cornerRadius: 3)
              .strokeBorder(Self.ink, style: StrokeStyle(lineWidth: 1, dash: crowd ? [3, 2] : [])))
          .frame(maxWidth: 150, alignment: right ? .trailing : .leading)
          .fixedSize(horizontal: false, vertical: true)
          .frame(width: EmotePlacesView.board.width - 10, alignment: right ? .trailing : .leading)
          .offset(x: 5, y: -1)
          .dynamicTypeSize(.large)
      }
    }
    .frame(width: EmotePlacesView.board.width, height: EmotePlacesView.board.height, alignment: .topLeading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel([showing.tag, emote?.displayName].compactMap { $0 }.joined(separator: ", "))
    .accessibilityIdentifier("emote-\(place.rawValue)")
    .task {
      let serial = showing.serial
      // under Reduce Motion the still is all there is: its sound (when in) starts now
      if reduced {
        emotes.stillShown(place, serial: serial)
        return
      }
      // the animation once it is in
      guard let emote, let data = await emotes.store.animation(emote), !Task.isCancelled else { return }
      if player.play(data, frame: { frame = $0 }) {
        // it plays its whole time from here, and its sound from frame zero (if in)
        emotes.animated(place, serial: serial)
        began += 1
      }
    }
    .task(id: began) {
      shell = 1
      guard !reduced else { return }
      let ms = Double(showing.ms)
      try? await Task.sleep(for: .milliseconds(Int(ms * 0.91)))
      guard !Task.isCancelled else { return }
      withAnimation(.linear(duration: ms * 0.07 / 1000)) { shell = 0 }
    }
    // a newer emote here, or none: this one's frames and its decoder go
    .onDisappear {
      player.stop()
      frame = nil
    }
  }
}

/// A watcher's emote comes in from its side of the screen: 0.42 s from past that edge,
/// turned 8° and righting itself (the web's crowd-in-left and crowd-in-right); none under
/// Reduce Motion, and none for a player's.
struct CrowdArrival: ViewModifier {
  let on: Bool
  let side: CrowdSide
  /// How far past the edge it starts (its width, 40 pt and the margin).
  let travel: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var arrived = false

  func body(content: Content) -> some View {
    let away = on && !reduced && !arrived
    let sign: CGFloat = side == .left ? -1 : 1
    content
      .offset(x: away ? sign * travel : 0)
      .rotationEffect(.degrees(away ? Double(sign) * 8 : 0))
      .onAppear {
        guard on, !reduced else { return }
        withAnimation(.timingCurve(0.2, 0.9, 0.3, 1.15, duration: 0.42)) { arrived = true }
      }
  }
}
