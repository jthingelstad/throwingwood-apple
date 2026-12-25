import CoreGraphics
import Foundation

/// What a throw with the hand teaches the next (the web's src/game/hand.js `handCue`,
/// `correction` and `handLine`, and game.js's `comparison`): the words over the pitch, and
/// the dot where the last throw first touched. Both last as long as the shot does: the same
/// piece at the same target from the same place.
public struct ThrowTeacher: Sendable {
  /// A `timedHand` word in the game's table.
  public enum Cue: String, CaseIterable, Sendable {
    case aim, white, gold
    /// Why the throw was let down (HandThrow.Miss).
    case start, soon, missedPower, missedRelease
    /// What to change after a throw that knocked nothing down.
    case short, long, left, right, aimAgain, blocked
    /// The two taps' own, while the hand moves.
    public var swinging: Bool { self == .white || self == .gold }
  }

  struct Line: Equatable, Sendable {
    struct Shot: Equatable, Sendable {
      let projectile, on: String?
      let x, y, standX, standY: Double
    }
    let shot: Shot
    /// The piece in the way of it.
    let blocker: String?

    init?(_ projectile: String?, _ marker: GroundMark?, from thrower: GroundMark?) {
      guard let marker, let thrower, marker.shown != false else { return nil }
      shot = Shot(projectile: projectile, on: marker.on, x: marker.x, y: marker.y, standX: thrower.x, standY: thrower.y)
      blocker = marker.blocker?.id
    }
    @MainActor init?(_ board: PitchSession) { self.init(board.projectile, board.scene.marker, from: board.scene.thrower) }
  }

  struct Comparison: Equatable, Sendable {
    let shot: Line.Shot
    let contact: CGPoint?
    var hint: Cue?
  }

  private var line: Line?
  private(set) var last: Comparison?
  private var landings: Int?

  public init() {}

  /// THROW was pressed: this is the shot, and the last one's words go.
  @MainActor public mutating func began(_ board: PitchSession) {
    line = Line(board)
    last = nil
  }

  /// Every frame, after the board has moved on.
  @MainActor public mutating func look(_ board: PitchSession, level: String) {
    if let landings, landings != board.landings {
      if let line, let result = board.result, board.playbackLocal, (result.down ?? 0) == 0, result.togo != true {
        last = Comparison(shot: line.shot, contact: result.contact, hint: Self.correction(line, result))
      } else {
        last = nil
      }
      line = nil
    }
    landings = board.landings
    // the shot is compared only while this player aims one
    guard last != nil, board.canAim, !board.playing, !board.wideOn else { return }
    let now = Line(board)
    if now?.shot != last?.shot { last = nil }
    else if level != "hard", now?.blocker != nil { last?.hint = .blocked }
  }

  static func correction(_ line: Line, _ result: ThrowResult) -> Cue? {
    guard result.verdicts != nil, (result.down ?? 0) == 0, result.togo != true, result.legal != false else { return nil }
    if let blocker = line.blocker, result.hit?.id == blocker { return .blocked }
    guard line.shot.on != nil else { return nil }
    return HandGame.correction(result).flatMap(Cue.init)
  }

  /// The words now. `practice` says what to do until its first throw. Hard says only why a
  /// throw was let down.
  public func cue(_ input: TimedThrowInput, at now: TimeInterval, level: String, practice: Bool) -> Cue? {
    let hard = level == "hard"
    if let hand = input.hand, hand.aimLocked { return hard ? nil : hand.step == .power ? .white : .gold }
    if let last = input.last, let miss = last.miss, now - last.at < ThrowHud.tune.words { return Cue(rawValue: miss.rawValue) }
    guard !hard else { return nil }
    return last?.hint ?? (practice && input.last == nil ? .aim : nil)
  }

  /// Where the last throw first touched, or the piece in the way of this one.
  @MainActor public func contact(_ board: PitchSession, in size: CGSize, level: String) -> CGPoint? {
    guard let last, level != "hard", board.canAim, !board.wideOn else { return nil }
    let blocker = board.scene.marker?.blocker.map { CGPoint(x: $0.x, y: $0.y) }
    guard let at = blocker ?? last.contact else { return nil }
    let view = board.scene.projection(size, board.shownCamera)
    return view.project(V3(at.x, at.y, view.height(at.x, at.y)))
  }

  /// The dot at `contact`, in points (the web's drawHandContact).
  public static func draw(in c: CGContext, at p: CGPoint) {
    guard let paint = HandPaint.read?.contact else { return }
    c.saveGState()
    c.setLineWidth(2)
    c.setFillColor(paint.fill.cg)
    c.setStrokeColor(paint.edge.cg)
    let dot = CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)
    c.fillEllipse(in: dot)
    c.strokeEllipse(in: dot)
    c.restoreGState()
  }
}

extension HandWords {
  public func teach(_ cue: ThrowTeacher.Cue) -> String { message("timedHand." + cue.rawValue) }
}

/// Where the words stand (the web's `.hand-cue` and hud.js `placeCue`), its CSS px as points:
/// at the top of the pitch, and 6 under whatever already stands there. Upright in Practice,
/// where its buttons are at the top, they stand over THROW until the hand moves (`foot`).
public enum CuePlace {
  private static func upright(_ size: CGSize) -> Bool { size.height >= size.width }
  private static func short(_ size: CGSize) -> Bool { size.height <= 520 }

  public static func font(_ size: CGSize) -> CGFloat { short(size) ? 14 : 16 }

  public static func foot(_ size: CGSize, practice: Bool, swinging: Bool) -> Bool { practice && !swinging && upright(size) }

  /// The plate is never wider than this.
  public static func most(_ size: CGSize, foot: Bool = false) -> CGFloat {
    foot ? size.width - 32 : short(size) ? size.width * 0.48 : upright(size) ? min(size.width * 0.58, 360) : min(size.width * 0.78, 390)
  }

  public static func frame(_ plate: CGSize, size: CGSize, safe: ScreenInsets, under: [CGRect], foot: Bool = false) -> CGRect {
    let x = size.width * (upright(size) && !foot ? 0.43 : 0.5) - plate.width / 2
    let y = foot ? size.height - safe.bottom - 92 - plate.height : safe.top + (short(size) ? 82 : upright(size) ? 130 : 116)
    var at = CGRect(origin: CGPoint(x: x, y: y), size: plate)
    for r in under.sorted(by: { $0.minY < $1.minY })
    where r.width > 0 && r.minX < at.maxX && r.maxX > at.minX && r.minY < at.maxY && r.maxY > at.minY {
      at.origin.y = r.maxY + 6
    }
    at.origin.y.round(.up)
    return at
  }
}
