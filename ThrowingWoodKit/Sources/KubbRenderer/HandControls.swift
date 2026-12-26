import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch

/// A finger or pointer that started on the pitch between throws.
enum PitchPress {
  case aim
  /// A kubb to be stood up. `shape` is the picked kubb when the press began on it,
  /// `picked` when this same press picked it.
  case raise(shape: RaiseTouch.Geometry?, from: CGPoint, picked: Bool)
  case place
  var aims: Bool { if case .aim = self { true } else { false } }
}

/// A finger that aims: where it pressed and where it was last.
struct AimTouch {
  let start: CGPoint
  var last: CGPoint
  var time: TimeInterval
  var moved = false, done = false
  /// The close look at the circle while a baton's is dragged.
  var lens: AimLens?
  init(at point: CGPoint, time: TimeInterval) {
    (start, last, self.time) = (point, point, time)
  }
}

extension HandGame {
  /// This player stands the next kubb up.
  var raising: Bool { active && replay == nil && !board.playing && !board.saying && board.acceptsInput && board.raiseIsOurs }
  /// This player puts a kubb down: a punishment kubb, or one Baseball asks for.
  var placing: Bool {
    active && replay == nil && !board.playing && !board.saying && board.acceptsInput && (board.need?.kind == "punish" || board.placeAsked != nil) && board.need?.cpu != true
  }

  /// The pitch takes a press as Kubb's own board does: a kubb is picked, then dragged or
  /// tapped onto an end; a punishment kubb goes where the finger is; anything else aims:
  /// a tap when it lifts, a drag from where the circle is (AimDrag).
  func press(_ point: CGPoint, size: CGSize, at time: TimeInterval = 0) throws -> PitchPress {
    if raising {
      if let picked = try board.pickLying(at: point, size: size) { return .raise(shape: picked, from: point, picked: true) }
      let shape = board.raiseGeometry(in: size)
      return .raise(shape: RaiseTouch.on(shape, point) ? shape : nil, from: point, picked: false)
    }
    if placing {
      try board.movePunishment(to: point, size: size)
      return .place
    }
    if mayAim, !swinging, lesson == nil { aimTouch = AimTouch(at: point, time: time) }
    return .aim
  }

  /// `far`: the finger has left the place it pressed, so this is a drag and not a tap.
  func drag(_ press: PitchPress, to point: CGPoint, size: CGSize, far: Bool, at time: TimeInterval = 0) throws {
    switch press {
    case .aim: try dragAim(to: point, at: time)
    case .place: if placing { try board.movePunishment(to: point, size: size) }
    case .raise(let shape, let from, _):
      if far, raising, let shape { try board.raiseDrag(shape, from: from, to: point) }
    }
  }

  func lift(_ press: PitchPress, at point: CGPoint, size: CGSize, far: Bool) throws {
    if case .aim = press {
      guard let touch = aimTouch else { return }
      aimTouch?.done = true
      if !touch.moved {
        aimTouch = nil
        try aim(point, size: size)
      } else if mayAim, !swinging {
        try board.settleAim()
      }
      return
    }
    guard case .raise(_, _, let picked) = press, raising else { return }
    if far { try board.raiseLetGo() }
    else if !picked, let end = board.raisePick(at: point, size: size) { try board.raiseTap(end) }
  }

  /// The circle goes by the finger's travel, as on Kubb's own board (BoardView). It is never
  /// put under a finger that is down: the camera turns after it, so the same place on the
  /// screen is new ground at every move, and a tap that shook ran off the pitch.
  private func dragAim(to point: CGPoint, at time: TimeInterval) throws {
    guard var touch = aimTouch, !touch.done, mayAim, !swinging, lesson == nil else { return }
    let far = hypot(point.x - touch.start.x, point.y - touch.start.y)
    let crossed = !touch.moved && far > AimDrag.slop
    if crossed { touch.moved = true }
    guard touch.moved, point != touch.last else { return }
    var d = CGVector(dx: point.x - touch.last.x, dy: point.y - touch.last.y)
    let travel = hypot(d.dx, d.dy), dt = max(0.001, time - touch.time)
    touch.last = point
    touch.time = time
    putHandAway()
    if board.throwsKubb {
      aimTouch = touch
      if !crossed { try board.nudgeAim(by: d) }
      return
    }
    if crossed {
      touch.lens = AimLens(camera: board.shownCamera)
      let part = max(0, 1 - AimDrag.slop / travel)
      d = CGVector(dx: d.dx * part, dy: d.dy * part)
    }
    aimTouch = touch
    if let lens = touch.lens { try board.nudgeAim(by: d, speed: travel / dt, lens: lens) }
  }

  var canWalk: Bool { mayAim && !swinging && lesson == nil }
  /// Two fingers walk the stance, by half of one finger's move `d`: the view's width is the
  /// whole line, its height the ground from the farthest back to the farthest forward.
  func walk(by d: CGVector, size: CGSize) throws {
    let span = board.standSpan
    try stand(dx: Double(d.dx / 2 / max(1, size.width)) * (span.x1 - span.x0),
              dy: Double(-d.dy / 2 / max(1, size.height)) * (span.yFront - span.yBack))
  }

  /// The one thing to do now that is not a throw, for a key or a controller's button:
  /// what Space does on Kubb's board. False when there is nothing.
  @discardableResult func proceed() throws -> Bool {
    guard active, replay == nil, lesson == nil else { return false }
    if moments.skip() { return true }
    if board.raiseShowing {
      if let online { try online.skipRaise() } else { try board.skipRaise() }
    } else if raising {
      try board.raise()
    } else if placing {
      try place()
    } else if online == nil, board.computerTurn {
      try board.skipComputer()
    } else {
      return false
    }
    return true
  }
}

/// Whose throw a mode's title names. On a pitch it is the pitch's own line, so a watcher
/// is never told that it is their throw.
enum TurnWords {
  static func of(room: String?, bot: Bool) -> String {
    guard let room else { return bot ? gameText("Bot throws") : gameText("Your throw") }
    return room.isEmpty ? gameText("Waiting for the others") : room
  }
}

/// What going back does while a mode is opening or waiting for the server.
enum BusyBack {
  case wait, cancel, close
  /// `room`: a pitch is open already, so its own work finishes. `link`: the mode was opened
  /// for one pitch and has nothing else to show.
  static func of(room: Bool, link: Bool) -> BusyBack { room ? .wait : link ? .close : .cancel }
  /// Whether Esc, B or Menu is heard: also while a pitch opens, when no other key is. A
  /// finished game has no menu to open.
  static func heard(busy: Bool, presenting: Bool, over: Bool) -> Bool { !presenting && (busy || !over) }
}

/// A mode's screen on a TV is read from the couch, so what is drawn at a phone's size
/// grows by half there.
enum HandScale {
  #if os(tvOS)
  static let of: CGFloat = 1.5
  #else
  static let of: CGFloat = 1
  #endif
  static let button = button(of)
  static func button(_ scale: CGFloat) -> ThrowHud.Button {
    var b = ThrowHud.button
    b.width *= scale
    b.height *= scale
    return b
  }
}

/// Moves between a card's buttons without a pointer. Live rectangles, so a resize or
/// larger text needs no second map.
enum FocusStep {
  /// Reading order: down the screen, and from the left in a row.
  static func before(_ a: CGRect, _ b: CGRect) -> Bool {
    abs(a.midY - b.midY) > min(a.height, b.height) / 2 ? a.midY < b.midY : a.minX < b.minX
  }
  /// The nearest rectangle that way, a common row or column first. With nothing chosen
  /// yet, the topmost. Nil when nothing lies that way.
  static func next(from current: CGRect?, in rects: [CGRect], dx: Int, dy: Int) -> Int? {
    guard let from = current else {
      return rects.indices.min { (rects[$0].midY, rects[$0].midX) < (rects[$1].midY, rects[$1].midX) }
    }
    func score(_ rect: CGRect) -> CGFloat {
      let x = rect.midX - from.midX, y = rect.midY - from.midY
      let ahead = dx != 0 ? CGFloat(dx) * x : CGFloat(dy) * y
      guard ahead > 2 else { return .infinity }
      let across = dx != 0 ? abs(y) : abs(x)
      let room = dx != 0 ? (rect.height + from.height) / 2 : (rect.width + from.width) / 2
      return ahead + across * 0.5 + max(0, across - room) * 4
    }
    guard let best = rects.indices.min(by: { score(rects[$0]) < score(rects[$1]) }), score(rects[best]).isFinite
    else { return nil }
    return best
  }
}
