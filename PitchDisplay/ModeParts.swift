import KubbPitch
import KubbRenderer
import SwiftUI

// What the modes' Home is drawn with on every screen, the television's too (the web's
// src/ui/look/modes.jsx and modes.css). The colours are the day's, as Home's always are.

/// Where the web's own numbers differ from the app's design: the locked picture (`.lk-locked`),
/// the swipe in (`lk-mode-right`) and the float (`lk-float`).
enum ModeLook {
  static let slide = UnitCurve.bezier(startControlPoint: .init(x: 0.2, y: 0.8), endControlPoint: .init(x: 0.2, y: 1))
  static let slideTime = 0.4
  static let floatTime = 2.25
  static let float: CGFloat = -6
}

/// A mode's picture, 4:3, `width` wide; a locked one's faded.
struct ModeArt: View {
  let mode: HomeMode
  let width: CGFloat
  @Environment(\.displayScale) private var scale
  var body: some View {
    Group {
      if let image = HomeArt.mode(mode.id, pixels: Int((width * scale).rounded(.up))) {
        Image(decorative: image, scale: scale).resizable()
      }
    }
    .frame(width: width, height: width * 3 / 4)
    .grayscale(mode.locked ? 0.9 : 0)
    .opacity(mode.locked ? 0.8 : 1)
  }
}

/// The web's lock, 20 by 24.
struct LockMark: View {
  var body: some View {
    ZStack {
      Path(roundedRect: CGRect(x: 2, y: 10, width: 16, height: 12), cornerRadius: 2).fill(Color.displayInk)
      Path { p in
        p.move(to: CGPoint(x: 6, y: 10))
        p.addLine(to: CGPoint(x: 6, y: 7))
        p.addArc(center: CGPoint(x: 10, y: 7), radius: 4, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: 14, y: 10))
      }
      .stroke(Color.displayInk, lineWidth: 3)
    }
    .frame(width: 20, height: 24)
    .scaleEffect(1.3)
    .frame(width: 26, height: 31)
    .accessibilityHidden(true)
  }
}

/// The lock on its paper, over the foot of a locked mode's picture.
struct LockPlate: View {
  var body: some View {
    LockMark()
      .padding(.horizontal, 8).padding(.vertical, 6)
      .background(Color.displayPaper, in: RoundedRectangle(cornerRadius: 12))
      .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.displayInk, lineWidth: 3).padding(-3))
      .padding(3)
      .padding(.top, -52).padding(.bottom, 3)
  }
}

/// An arrow: its paper stroke on ink, with a hard ink shadow (the web's `Arrow`).
struct ArrowMark: View {
  let back: Bool
  let height: CGFloat
  var body: some View {
    Canvas { ctx, size in
      ctx.scaleBy(x: size.height / 74, y: size.height / 74)
      var path = Path()
      let (near, far): (CGFloat, CGFloat) = back ? (22, 8) : (10, 24)
      path.move(to: CGPoint(x: near, y: 8))
      path.addLine(to: CGPoint(x: far, y: 36))
      path.addLine(to: CGPoint(x: near, y: 64))
      func stroke(_ width: CGFloat, _ color: Color, _ path: Path) {
        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
      }
      stroke(13, .displayInk, path.offsetBy(dx: 2, dy: 2))
      stroke(13, .displayInk, path)
      stroke(7, .displayPaper, path)
    }
    .frame(width: height * 34 / 74, height: height)
    .accessibilityHidden(true)
  }
}

/// Words that read over any scenery: ink on a paper outline.
struct OutlinedLine: View {
  let text: String
  let font: Font
  var line: CGFloat = 2.5
  var body: some View {
    let face = Text(text).font(font).multilineTextAlignment(.center)
    ZStack {
      ForEach(0..<16, id: \.self) { i in
        let turn = Double(i) * .pi / 8
        face.foregroundStyle(Color.displayPaper).offset(x: line * cos(turn), y: line * sin(turn))
      }
      face.foregroundStyle(Color.displayInk)
    }
    .fixedSize(horizontal: false, vertical: true)
  }
}

extension HomeModePick {
  /// The app's own. The UI tests and the review pictures start where HOME_MODE says.
  static func launched() -> HomeModePick {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let id = ProcessInfo.processInfo.environment["HOME_MODE"] { return HomeModePick(starting: id) }
    #endif
    return HomeModePick()
  }
}
