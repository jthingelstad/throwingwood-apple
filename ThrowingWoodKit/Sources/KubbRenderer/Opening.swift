import ImageIO
import KubbPitch
import SwiftUI

/// One presentation per app process. A restored game or a link uses up the
/// opportunity too, so going Home later never interrupts the player.
extension View {
  @MainActor public func throwingWoodOpening(onHome: Bool) -> some View {
    modifier(OpeningCover(onHome: onHome))
  }
}

// A NavigationStack hosts its pages separately. Let the root page also
// hide its own controls from accessibility until they can take input.
extension EnvironmentValues {
  @Entry public var showingOpening = false
}

private struct OpeningCover: ViewModifier {
  let onHome: Bool
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
  @Environment(\.scenePhase) private var phase
  @State private var showing = false
  @MainActor private static var offered = false

  private var eligible: Bool { onHome && !reduced && !voiceOver && phase != .background }

  func body(content: Content) -> some View {
    content
      // Keep the list in full colour through the fade. Only the TV needs
      // its remote focus held off the menu while the cover is up.
      #if os(tvOS)
        .disabled(showing)
      #else
        .allowsHitTesting(!showing)
      #endif
      .environment(\.showingOpening, showing)
      .accessibilityHidden(showing)
      .overlay {
        if showing {
          OpeningScreen { showing = false }
            .ignoresSafeArea()
        }
      }
      .onAppear {
        guard !Self.offered else { return }
        Self.offered = true
        showing = eligible
      }
      .onChange(of: eligible) { _, allowed in
        if !allowed { showing = false }
      }
      .onDisappear { showing = false }
  }
}

private struct OpeningScreen: View {
  let dismiss: () -> Void
  /// The emotes' ready set, coming in behind the opening (the iPhone and iPad's; the TV and
  /// Vision Pro start none, so their opening is the 2.65 s as before).
  private let preload = GamePreload.shared
  /// The longest the last frame waits on the ready set, past the 2.65 s (the web's `HOLD_MS`).
  static let hold: Duration = .seconds(6)
  @State private var start = Date()
  @State private var player = EmoteAnimation()
  @State private var frame: CGImage?
  // Present frame zero on the first draw, even while ImageIO schedules its player.
  private let first: CGImage? = OpeningPark.firstFrame()
  @State private var fading = false

  var body: some View {
    Button(action: dismiss) {
      TimelineView(.animation(minimumInterval: 1.0 / 30)) { tick in
        let t = max(0, tick.date.timeIntervalSince(start))
        GeometryReader { box in
          let size = box.size
          let wide = size.width > 0.9 * size.height
          let width = min(size.width * 0.94, size.height * (wide ? 0.86 : 0.83))
          let middle = size.height * (wide ? 0.498 : 0.492) - width * 0.215
          Canvas(opaque: true) { ctx, rect in
            ctx.withCGContext { cg in
              PitchRenderer.draw(
                in: cg, size: rect, camera: OpeningPark.camera(rect, elapsed: t),
                scene: OpeningPark.scene, time: 2.65 + t, scenery: true)
            }
          }
          if let frame = frame ?? first {
            Image(decorative: frame, scale: 1)
              .resizable().frame(width: width, height: width / 2)
              .scaleEffect(OpeningPark.arrival(t))
              .position(x: size.width / 2, y: middle)
          }
          Text(gameText("Setting out the pitch..."))
            .font(.custom("Inter", fixedSize: max(14, min(24, size.height * (wide ? 0.023 : 0.02)))).weight(.bold))
            .foregroundStyle(Color.black).lineLimit(1).minimumScaleFactor(0.7)
            .position(x: size.width / 2, y: size.height * 0.54)
          // a thin line under the words: how far the game's art is in (the web's `.opening i`)
          if preload.started {
            let track = min(size.width * 0.44, 220)
            ZStack(alignment: .leading) {
              Rectangle().fill(Color(red: 33 / 255, green: 26 / 255, blue: 18 / 255).opacity(0.16))
              Rectangle().fill(Color.black)
                .scaleEffect(x: preload.fraction, y: 1, anchor: .leading)
                .animation(.easeOut(duration: 0.2), value: preload.fraction)
            }
            .frame(width: track, height: 3)
            .position(x: size.width / 2, y: size.height * 0.54 + max(28, min(48, size.height * 0.046)))
            .accessibilityHidden(true)
          }
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(gameText("Skip intro"))
    .accessibilityAddTraits(.isModal)
    .accessibilityIdentifier("opening-skip")
    #if os(tvOS)
      .focusEffectDisabled()
      .onExitCommand(perform: dismiss)
      .onPlayPauseCommand(perform: dismiss)
    #endif
    .compositingGroup()
    .opacity(fading ? 0 : 1)
    .animation(.easeInOut(duration: 0.3), value: fading)
    .task {
      guard let data = OpeningPark.logo(), player.play(data, frame: { frame = $0 }) else {
        dismiss()
        return
      }
      start = Date()
      do {
        try await Task.sleep(for: .milliseconds(2650))
        // the last frame held until the ready set is in, or 6 s more
        let until = ContinuousClock.now + Self.hold
        while preload.started, !preload.finished, ContinuousClock.now < until {
          try await Task.sleep(for: .milliseconds(100))
        }
        fading = true
        try await Task.sleep(for: .milliseconds(300))
        dismiss()
      } catch { /* left early */ }
    }
    .onDisappear { player.stop() }
  }
}

// The same one-play art and camera as the web's opening. A display scene only,
// so the real list can load and a saved match's pieces are never moved.
enum OpeningPark {
  static func logo() -> Data? {
    guard let url = Bundle.module.url(forResource: "Opening", withExtension: "png") else { return nil }
    return try? Data(contentsOf: url, options: .mappedIfSafe)
  }

  static func firstFrame() -> CGImage? {
    guard let data = logo(), let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
  }

  static let scene: PitchScene = {
    var pieces = [AppIconArt.king]
    for (team, y) in [("A", 0.0), ("B", 8.0)] {
      for x in -2...2 {
        pieces.append(Piece(id: "\(team)\(x)", kind: "kubb", team: team, x: Double(x), y: y,
          z: 0.075, qw: 1, qx: 0, qy: 0, qz: 0))
      }
    }
    for x in [-2.5, 2.5] {
      for y in [0.0, 4.0, 8.0] {
        pieces.append(Piece(id: "pin\(x),\(y)", kind: "stake", team: nil, x: x, y: y,
          z: 0.075, qw: 1, qx: 0, qy: 0, qz: 0))
      }
    }
    return PitchScene(surface: .grass, set: "classic", items: pieces, look: "day", wideView: true)
  }()

  static func arrival(_ seconds: Double) -> Double {
    guard seconds < 0.4 else { return 1 }
    if seconds < 0.224 { return 1.024 - 0.134 * pow(1 - seconds / 0.224, 2) }
    return 1 + 0.024 * pow((0.4 - seconds) / 0.176, 2)
  }

  static func camera(_ size: CGSize, elapsed: Double) -> Camera {
    func smooth(_ x: Double) -> Double { x * x * (3 - 2 * x) }
    let phase = min(1, max(0, elapsed / 2.94))
    let arc = 0.66 * phase + 0.34 * smooth(phase)
    let width = max(1, size.width), height = max(1, size.height)
    let wide = smooth(max(0, min(1, (width / height - 0.55) / 0.254)))
    func fit(_ portrait: Double, _ landscape: Double) -> Double { portrait + (landscape - portrait) * wide }
    let angle = fit(-0.268, 0.02) + fit(0.27, 0.091) * arc
    let r = 1.082 - 0.158 * arc
    let distance = fit(0.717, 1.655) * r
    let x = -sin(angle) * distance + fit(0.032, 0.052) * (arc - 0.5)
    let y = 4 - cos(angle) * distance
    let z = fit(0.45, 0.437) * r
    let h = height / min(width / 400, height / 240)
    return FreeCam.lookAt(
      px: x, py: y, pz: z, tx: x + sin(angle), ty: y + cos(angle), tz: z,
      f: fit(0.301, 0.862) * h, cx: 200, cy: 120 + 0.207 * h)
  }
}

/// The Park at rest behind the PLAY tab (3.1; the web's `openingPark(canvas, { still:
/// true })`): the opening's scene where its camera settles, drawn again only when its size
/// changes.
public struct ParkStill: View {
  public init() {}
  /// s: where the opening's camera comes to rest (the web's OPENING_SETTLED).
  static let settled = 2.94

  public var body: some View {
    Canvas(opaque: true) { ctx, rect in
      ctx.withCGContext { cg in
        PitchRenderer.draw(
          in: cg, size: rect, camera: OpeningPark.camera(rect, elapsed: Self.settled),
          scene: OpeningPark.scene, time: 2.65 + Self.settled, scenery: true)
      }
    }
    .accessibilityHidden(true)
  }
}

/// The game's logo (the web's /art/opening.png, as an image shows it once played: its
/// last frame).
public enum ThrowingWoodLogo {
  @MainActor public static let image: CGImage? = {
    guard let data = OpeningPark.logo(), let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let n = CGImageSourceGetCount(source)
    return n > 0 ? CGImageSourceCreateImageAtIndex(source, n - 1, nil) : nil
  }()
}
