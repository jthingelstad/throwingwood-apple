import KubbPitch
import KubbRenderer
import SwiftUI
import UIKit

// Emotes over a pitch (3.0; the web's src/ui/emotes.js `EmotePlaces` and game.css
// ".emote-place"), shared by the iPhone and iPad app and the Apple TV: three places, each
// the catalog's 164 by 124 artboard with the bubble's shell under the emote, in the
// emote's tier's outline (Club marigold, Pro violet; Beginner and the flags plain). Far, the
// other side, centred at the top past the header; near, this view's side, low at the
// left; crowd, a watcher's, at the right. Each shows one emote at a time (a newer one
// replaces it). The still shows at once and the animation (APNG, ImageIO's player,
// `EmoteAnimation`) once it is in; under Reduce Motion the still stays for the same time.
// Its sound starts with the animation's first frame (or the still, under Reduce Motion)
// when SOUND is on and the sound is in already (`PitchEmotes.animated`); lists never sound.
// The art is the site's, fetched by the catalog's addresses and kept on the device
// (`EmoteStore`); nothing of it is bundled.

/// Any of the catalog's art (a still, a shell, the button, a chip icon), from the store:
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
  /// The far place's top (it is centred across).
  var farTop: CGFloat
  /// The near place's left edge, and its foot's distance from the screen's foot.
  var nearLeft: CGFloat
  var nearBottom: CGFloat
  /// The crowd's right edge from the screen's right, and its top.
  var crowdRight: CGFloat
  var crowdTop: CGFloat
  /// Every place drawn this much larger (the TV's 2).
  var scale: CGFloat = 1

  /// A phone's or an iPad's: far under the header (`headerBottom` upright, the web's
  /// below-rail + 96; on its side the safe top + 84), near at 18% from the foot, the crowd
  /// at 41% down.
  /// The TV's (and an iPad's pitch display): every place twice the phone's, far under the
  /// score bug (where the hollers stood), near above the thrower's lower third, the crowd at
  /// the right inside the broadcast's 80 pt margin.
  static let tv = EmoteSpots(farTop: 150, nearLeft: 80, nearBottom: 200, crowdRight: 80, crowdTop: 400, scale: 2)

  static func phone(size: CGSize, safe: ScreenInsets, upright: Bool, headerBottom: CGFloat?) -> EmoteSpots {
    EmoteSpots(
      farTop: upright ? (headerBottom ?? (safe.top + 66)) + 96 : safe.top + 84,
      nearLeft: safe.left + 6, nearBottom: safe.bottom + size.height * 0.18,
      crowdRight: safe.right + 4, crowdTop: size.height * 0.41)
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
              case .far: CGPoint(x: size.width / 2, y: spots.farTop + h * s / 2)
              case .near: CGPoint(x: spots.nearLeft + w * s / 2, y: size.height - spots.nearBottom - h * s / 2)
              case .crowd: CGPoint(x: size.width - spots.crowdRight - w * k / 2, y: spots.crowdTop + h * k / 2)
              }
            EmotePlaying(emotes: emotes, place: place, showing: showing)
              .id(showing.serial)
              .scaleEffect(k)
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

  /// The web's name tag: cream with an ink line.
  static let tagPaper = Color(red: 1, green: 0xf6 / 255, blue: 0xe0 / 255)
  static let ink = Color(red: 0x16 / 255, green: 0x13 / 255, blue: 0x0f / 255)

  var body: some View {
    let cat = emotes.store.catalog
    let emote = cat?.emote(showing.id)
    ZStack(alignment: .topLeading) {
      // the place's tail, in the emote's tier's outline (docs/EMOTES.md)
      EmoteArt(url: cat?.shell(place, for: emote), store: emotes.store).opacity(shell)
      if let frame {
        Image(decorative: frame, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
      } else {
        EmoteArt(url: emote?.still, store: emotes.store)
      }
      if let tag = showing.tag {
        Text(tag)
          .font(.custom("Inter", size: 14).weight(.heavy)).tracking(0.5)
          .lineLimit(1).truncationMode(.tail)
          .foregroundStyle(Self.ink)
          .padding(.horizontal, 4).padding(.vertical, 2)
          .background(RoundedRectangle(cornerRadius: 3).fill(Self.tagPaper))
          .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Self.ink, lineWidth: 1))
          .frame(maxWidth: 150, alignment: .leading)
          .fixedSize(horizontal: false, vertical: true)
          .offset(x: 5, y: -1)
          .dynamicTypeSize(.large)
      }
    }
    .frame(width: EmotePlacesView.board.width, height: EmotePlacesView.board.height, alignment: .topLeading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel([showing.tag, emote?.name].compactMap { $0 }.joined(separator: ", "))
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
