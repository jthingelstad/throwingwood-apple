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
  /// The chosen tab, the coin and the pitch's kubbs (`--wood`).
  static let wood = Color(red: 0xEC / 255, green: 0xD0 / 255, blue: 0x9A / 255)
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

/// The Pitches tab's picture (the web's `PitchArt`): a pitch from above, its lines, ten
/// kubbs and the King.
struct PitchArt: View {
  let height: CGFloat
  var body: some View {
    Canvas { ctx, size in
      let k = size.height / 36
      func r(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
        CGRect(x: x * k, y: y * k, width: w * k, height: h * k)
      }
      let field = Path(roundedRect: r(0.75, 0.75, 23, 34.5), cornerRadius: 4 * k)
      ctx.fill(field, with: .color(Color(red: 0x4F / 255, green: 0x9A / 255, blue: 0x3B / 255)))
      ctx.stroke(field, with: .color(.displayInk), lineWidth: 1.5 * k)
      var lines = Path()
      for y in [4.7, 18, 31.3] {
        lines.move(to: CGPoint(x: 2.5 * k, y: y * k))
        lines.addLine(to: CGPoint(x: 22 * k, y: y * k))
      }
      ctx.stroke(lines, with: .color(.displayPaper), lineWidth: k)
      var pieces = Path()
      for i in 0..<5 {
        let x = 3.5 + Double(i) * 4.25
        pieces.addRect(r(x, 3, 2.6, 3.4))
        pieces.addRect(r(x, 29.6, 2.6, 3.4))
      }
      pieces.addRect(r(10.6, 15.4, 3.3, 5.2))
      ctx.fill(pieces, with: .color(ModeLook.wood))
      ctx.stroke(pieces, with: .color(.displayInk), lineWidth: 0.6 * k)
    }
    .frame(width: (height * 0.68).rounded(), height: height)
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
