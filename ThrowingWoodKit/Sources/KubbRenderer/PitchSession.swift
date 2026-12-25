import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch

public struct DialState: Decodable, Equatable, Sendable {
  public let phase: String
  public let arm, crank, back, deadDeg, overDeg: Double
  public internal(set) var timedStopMax: Double?
  /// Only a 4.x dial supplies the hand. Older releases keep their existing input.
  public internal(set) var timing: HandTiming?
  public let powerLo, powerHi, releaseLo, releaseHi, lastBack, lastStop: Double?
  public struct Crossing: Decodable, Equatable, Sendable {
    public let band, edge: String
  }
  public let crossings: [Crossing]?
  public let prompt: String?
}

/// A control gets samples in dial-local units and returns a session frame on demand.
/// Unit (0,0) is the centre. Lifting during a flick sends the engine a frame without an arm.
public protocol ThrowInput {
  mutating func sample(_ point: CGPoint?)
  mutating func frame(after dt: Double) -> String?
  mutating func reset()
  func feedback(crossings: [DialState.Crossing], released: Bool) -> [PitchFeedback]
}

extension ThrowInput {
  public func feedback(crossings: [DialState.Crossing], released: Bool) -> [PitchFeedback] {
    var events = crossings.map { _ in PitchFeedback(haptic: .band) }
    if released { events.append(PitchFeedback(haptic: .release)) }
    return events
  }
}

public struct PointerDial: ThrowInput {
  private struct Contact {
    var arm: Double, fresh = true, lifted = false
  }
  // Coalesce motion within one contact, preserve up/down boundaries across display ticks.
  private var contacts: [Contact] = []
  private var elapsed = 0.0
  public init() {}
  public mutating func sample(_ point: CGPoint?) {
    if let point {
      let arm = atan2(point.x, point.y) * 180 / .pi
      if contacts.last?.lifted == false {
        contacts[contacts.count - 1].arm = arm
        contacts[contacts.count - 1].fresh = true
      } else {
        contacts.append(Contact(arm: arm))
      }
    } else if !contacts.isEmpty {
      contacts[contacts.count - 1].lifted = true
    }
  }
  public mutating func frame(after dt: Double) -> String? {
    guard let contact = contacts.first else { return nil }
    elapsed += dt
    if !contact.fresh && contact.lifted {
      contacts.removeFirst()
      elapsed = 0
      return #"{"dt":\#(dt)}"#
    }
    guard contact.fresh || elapsed >= 1.0 / 30 - 0.002 else { return nil }
    contacts[0].fresh = false
    defer { elapsed = 0 }
    return #"{"dt":\#(elapsed),"arm":\#(contact.arm)}"#
  }
  public mutating func reset() { self = Self() }
}

struct Aim: Decodable {
  // tilt and spin are any value on 0.9 (whole steps before it)
  struct Plan: Decodable {
    let loft, release, tilt, spin, dist, back: Double?
    let flatBaton: Bool?
  }
  /// The engine's rail (session.lua aimView): r1 "FIELD 2", "BASE 5", "KING" or a
  /// drilled kubb's "2.3 M"; in a match, which of the turn's projectiles is in hand
  /// (`n`, 1 the first).
  struct Rail: Decodable {
    let r1, r2: String?
    let n: Int?
  }
  /// The sliders' numbers (since 0.9; absent on an older engine).
  struct Controls: Decodable { let arc, tilt, spin: PlanControl? }
  struct Wind: Decodable { let text: String; let x, y: Double? }
  let wind: Wind?, advText: String?
  let plan: Plan?, mix: Double?, projectile: String?
  let controls: Controls?
  let marker, thrower: GroundMark?
  /// The marker is where a drilled kubb first touches the ground (kubb-engine 3.3.0's
  /// `aim.landing`); absent from 3.2, whose drill marker is the rest it aims at.
  let landing: Bool?
  let arc: [WorldPoint]?, advY: Double?
  /// The Kid line in a Kid match (engine 0.15), the view frame's y; nil in any other.
  let kidY: Double?
  let lineY, forwardY, halfWidth, backMax: Double?
  let rail: Rail?
  /// The line from the stance to the circle, as aimed now, passes within the king's
  /// reach on its way to a field kubb, a person's baton in a match (engine 1.13.0,
  /// kubb-engine docs/SESSION.md "The king out of the line"); absent otherwise.
  let kingInLine: Bool?
}
struct AimOutput: Decodable {
  let aim: Aim, camera: Camera
  let dial: DialState?, recording: Recording?, event: String?
}
struct ViewOutput: Decodable {
  let need: MatchNeed
  let aim: Aim, camera: Camera, items: [Piece], surface: Surface, set: String, dial: DialState
  /// The match's scene (0.9 on; absent before), carried untouched.
  let scene: String?
}
private struct Shown: Decodable {
  let camera: Camera, speed: Double, done: Bool, dial: DialState
  /// The pieces at that moment, un-turned into the world frame while the wide view is on.
  let items: [Piece]?
  let projectileIds: [String]?
}
/// The engine's `setWide` answer: the wide camera and its smallest base kubb (frame px).
struct WideOutput: Decodable {
  let camera: Camera, kind: String, farPx: Double
}

public struct HitBurst {
  public let kind: String, age: Double
  let anchor: V3, focusX: Double?
  /// Drawn in the watcher's wide view (the letterbox fit).
  var wide = false
  /// The far baseline's frame y the pitch is fitted by (PitchScene.farFrameY).
  var anchorY: Double? = nil
  /// The room beside the rail the frame is fitted in (PitchScene.railRoom).
  var room: ClosedRange<Double>? = nil
  /// The foot of the scoreboard the frame stands under (PitchScene.underBoard).
  var board: Double? = nil
  public func point(size: CGSize, camera: Camera) -> CGPoint? {
    PitchProjection(
      size: size, camera: camera, focusX: focusX ?? 200, letterbox: wide || camera.fitted, anchorY: anchorY,
      room: wide ? nil : room, board: wide ? nil : board
    ).project(anchor)
  }
}

public typealias PracticePitch = PitchSession

@MainActor
public final class PitchSession {
  let appVersion: String
  var trail = ReportTrail() {
    // the match's clock is its start's (MatchClock), read again only for another match
    didSet { if trail.start != oldValue.start { clockStart = MatchClock.Start(snapshot: trail.start) } }
  }
  /// The match's first snapshot (its `opts.teams` and `opts.cpu`: who plays on each side),
  /// nil before a match. The strip reads its roster from it (`EndSides.solo`).
  public var matchStart: String? { trail.start }
  /// The match's start as its clock reads it (its snapshot's `opts.start`, with the
  /// starting host's `utcOffset`), nil outside a match or for a start with no fields.
  private(set) var clockStart: MatchClock.Start?
  /// The device's clock, which a test may set.
  var clockNow: () -> Date = Date.init
  var actionClock: (MatchClock.Start?, Date) -> JS? = { MatchClock.stamp(on: $0, now: $1) }
  /// An action's `at` now on the match's clock (engine 0.18.0, docs/MATCH.md "A match's
  /// length"): nil outside a match and for a start with no offset.
  func stamp() -> JS? { need == nil ? nil : actionClock(clockStart, clockNow()) }
  /// An action this device makes (a raise, a punishment kubb, a resignation), or a `frame`
  /// call's input, with the match's stamp: every one goes through here.
  func stamped(_ json: String) -> String { MatchClock.adding(stamp(), to: json) }
  /// The engine this session runs on now: the newest, or the one a match belongs to
  /// (`useEngine(minor:)`).
  public private(set) var engine: Engine
  /// This pitch throws with the hand (4.1), not the older engines' ring: what is drawn while
  /// a throw flies and what VoiceOver says of the control follow it.
  public var throwsHand: Bool { engine.minor == "4.1" }
  /// The chips 1 THROW, 2 POWER, 3 RELEASE stand by the older throw alone: the hand's own
  /// marks say them (the web's hud.js, `!st.throwHand`).
  public var showsSteps: Bool { !throwsHand }
  /// The newest engine's full version (its `engineVersion`), whatever this session runs now.
  public let newestVersion: String
  /// One Lua state per major.minor this session has run, made the first time.
  private var engines: [String: Engine] = [:]
  /// The engines this session can run (`EngineCatalog.bundled`, or a test's).
  public let catalog: EngineCatalog
  /// The engine's `names.*` door, on the newest engine (names are the newest's words).
  public private(set) lazy var names = Names(engine: engines[catalog.newest] ?? engine)
  /// The `names.*` door of the engine the match on the pitch plays (a kept match on the
  /// older engine judges names its own way: a typed name is its made stand-in there).
  public var matchNames: Names {
    if engine === engines[catalog.newest] { return names }
    if let kept = olderNames, kept.engine === engine { return kept.names }
    let n = Names(engine: engine)
    olderNames = (engine, n)
    return n
  }
  private var olderNames: (engine: Engine, names: Names)?
  private let decoder = JSONDecoder()
  var input: any ThrowInput
  private var meterGeneration: UInt64 = 0
  private var meterContact: UInt64?
  private var meterNeedsDisarm = false
  private(set) var playback: Playback? {
    didSet { if playback == nil, powered != nil { powered = nil } }
  }
  /// The move the baton in the air carries, and its trail.
  private var powered: PowerFlight? { didSet { scene.flight = powered } }
  /// A throw the engine is computing a slice a frame (engine 1.7.0, Flight.swift): played
  /// from its pending recording until it is complete.
  private(set) var flight: Flight?
  /// The flight that just landed, while its job's own `done` runs: a playback begun then
  /// carries on from the picture already shown.
  private var landing: Flight?
  /// The engine computes each throw a slice a frame where it can (engine 1.7.0's `slices`).
  /// Off, every throw is computed whole at its call, as before (tests compare the two).
  public var slicing = true
  /// This session's calls are sliced now (every carried engine slices).
  public var slices: Bool { slicing }
  /// The engine's milliseconds a frame for a throw in flight (`Engine.sliceBudgetMs`; a
  /// test may make it smaller, so a throw is surely in flight on a fast machine).
  public var sliceBudgetMs = Engine.sliceBudgetMs
  /// A job is in flight: the match is between two states (no snapshot, hash or action
  /// until it is complete).
  public var inFlight: Bool { flight != nil }
  /// The engine's figures for the last job that completed (its longest slice), for the
  /// tests and the frame-time measure.
  public private(set) var lastFlight: FlightFigures?
  public internal(set) var scene: PitchScene, camera: Camera, dial: DialState
  public internal(set) var result: ThrowResult?, bursts: [HitBurst] = []
  /// Throws that came to rest on this board, each counted once as it landed (or was
  /// skipped to its end).
  public private(set) var landings = 0
  /// Actions that settled on this board: each landing, and each turn the computer played
  /// out at once (SKIP, `cpuPlay`), whose throws never land here. The bots' emotes ask the
  /// engine once each (BotBanter).
  public private(set) var settled = 0
  /// Kings toppled on this board's playback, each counted as its burst is reached (a
  /// burst of the engine's own not taken back, never on a throw to go): a board on the
  /// screen plays KingMoment for each new one.
  public private(set) var kingMoments = 0
  private var resultAge = 0.0
  /// The coach line's slow flick (Coach.swift): this player's own last throw was SLOW.
  public internal(set) var coachSlow = false
  /// ... and this player's own last throw was a drive that fell SHORT (Coach.swift).
  public internal(set) var coachShort = false
  private(set) var playbackLocal = false
  /// The recording playing is the computer's, in a solo match (watched at `cpuSpeed`).
  private(set) var playbackCpu = false
  /// The engine's raises being watched are the computer's turn's (watched at `cpuSpeed`).
  var stoodFast = false
  /// The throw playing was planned as a drive (engine 0.16, ARC under its knee).
  private var playbackDrive = false
  /// The shown scene's effects (`useLook`): fed by the playback, drawn after the pieces.
  public private(set) var effects: SceneEffects?
  /// Seconds since this session began, for the night's twinkling stars.
  public private(set) var lookTime = 0.0
  public let options: SoloOptions
  public internal(set) var need: MatchNeed? {
    didSet { if let t = need?.throwers, need?.kind == "togo" { togoThrowers = t } }
  }
  public internal(set) var handoff: MatchNeed.Handoff?, placement: PlacementCheck?
  /// The last throw to go's throwers by side, kept past the need for its verdict.
  private var togoThrowers: [String: MatchNeed.Setup.Player] = [:]
  /// The hand-off as a status cue (the web's `Cards.cue`, web 1.33.0; the owner,
  /// 2026-12-04: no tap-to-continue cards in play): with `handoffCues` on, a turn's card
  /// is `cue`, never `handoff`, so nothing waits on it. It goes after `Pacing.cueShown`
  /// or at the player's first press of the throw.
  public var handoffCues = false
  public internal(set) var cue: MatchNeed.Handoff?
  var cueAge = 0.0
  /// "Over to X": the web's cue when the baton passes inside a team, up as long as `cue`.
  public internal(set) var passCue: MatchNeed.Pass?
  /// The same cue before a raise or a punishment kubb by hand, between two people.
  public internal(set) var settleCue: MatchNeed.Settle?
  /// One of the three is up. A cue stands where the verdict does, so while the last throw's
  /// verdict is up it waits for that to go (the web's showCard), and its time does not run.
  public var cueShows: Bool { result == nil && (cue != nil || passCue != nil || settleCue != nil || togoCue) }
  /// The throw to go's own cue (the web's togoCard; the engine has no card for it): before
  /// this device's baton at the king, once a round a side.
  public internal(set) var togoCue = false
  private var togoSaid: String?
  public internal(set) var revision = 0
  public internal(set) var plan = false
  /// The loft (ARC's words) and the side: a baton's tilt in degrees or a kubb's spin
  /// in taps, any value on 0.9.
  public private(set) var arcDegrees: Int?, sideStep: Double?
  /// The planned launch loft in degrees, as the engine gives it (under 0 for a drive that
  /// leaves the hand going down, engine 0.16).
  public private(set) var loft: Double?
  /// Only the engine knows when the baton stays level throughout the throw.
  private(set) var flatBaton: Bool?
  private var plannedBack: Double?
  /// The engine's numbers for ARC and for TILT or SPIN (`aim.controls`, since 0.9);
  /// nil on an older engine, whose sliders keep their fixed scale and steps.
  public private(set) var arcControl: PlanControl?, sideControl: PlanControl?
  /// The planned release on the clock (degrees) and the side in the engine's steps.
  public private(set) var release: Double?, sideSteps = 0, projectile: String?
  /// The plan slider a finger holds, where it is (0...1), and the place not yet sent.
  public internal(set) var held: PlanSlider?, heldFraction: Double?
  var pendingSlide: (PlanSlider, Double)?
  /// A slider let go by `cancelHeld` (the screen turned under the finger): the
  /// rest of that drag is ignored until the finger lifts or presses again.
  var slideLetGo = false
  var peekLeft = 0.0
  /// STAND held (StandPad.swift), and its caption's second after it is let go.
  var standDrag: StandDrag?
  var standPeekLeft = 0.0
  public internal(set) var standAim = StandAim()
  var autoRaise = AutoRaise()
  /// A watched raise of the need on the screen (AutoRaise.swift), and the kubbs the engine
  /// stood up with the last throw being watched before the next view.
  var raiseShow: RaiseShow?
  var stoodShow: StoodShow?
  /// Reduce Motion (the app sets it): a watched raise stands each kubb with no tip, and the
  /// other side's throws keep the end camera (no `watch`, `sideView`).
  public var reduceMotion = false {
    didSet { if reduceMotion != oldValue { carrySideView() } }
  }
  /// The watch camera for the other side's throws in the side view (engine 1.13.2
  /// `setView`'s `watch`): "tv", a director that cuts once a throw between the near, side
  /// and target angles, is the iPhone's, iPad's and Apple TV's (the owner, 2026-12-04: "TV
  /// is great! iPhone and TV for sure should get it"). nil keeps the end camera: the Vision
  /// Pro's ("I think in there your view is just where you are"). Never sent under Reduce
  /// Motion.
  public var watchCamera: String? = "tv" {
    didSet { if watchCamera != oldValue { carrySideView() } }
  }
  /// A line for VoiceOver to say once (a watched raise's summary), numbered so the same
  /// words twice are said twice.
  public internal(set) var raiseNews: (id: Int, text: String)?
  var raiseNewsCount = 0
  /// The turn and side whose automatic raising has begun (its first kubb lay a moment and
  /// its one line was said).
  var raiseRun: String?
  /// Actions waiting behind a watched raise (OnlinePitch.actionsWaiting).
  var raiseCatchUp = 0
  /// The raise screen's touch (RaiseTouch.swift): the kubb being tipped up, the end lit
  /// past half way, and the allowed end lit (for `left` seconds) after a refused one.
  public internal(set) var raiseDragging: RaiseTouch.Drag?
  public internal(set) var raiseFromThrower = false
  var raiseSelected: Int?
  /// The lying kubb picked to raise next (engine 1.4.0: any order); nil is the engine's
  /// first. A kubb no longer lying (a team-mate raised it) falls back to the first.
  public internal(set) var raisePicked: String?
  /// The raise need for the picked kubb (`MatchNeed.picking`).
  var raiseNeed: MatchNeed? { need?.picking(raisePicked) }
  var raiseHint: (i: Int, left: Double)?
  /// On a phone on its side, the raise and punishment bar's top in pt above the
  /// screen's foot, as the app measured it; nil while no bar shows. The scene
  /// moves up only if its lowest point would come within 8 pt of it.
  /// On a wide screen while the rail is drawn (aim and flight), the xs the frame is
  /// fitted in beside it (`MatchLook.fitRoom`, the web's railFit); nil elsewhere.
  public var railRoom: ClosedRange<Double>? {
    didSet {
      guard railRoom != oldValue else { return }
      scene.railRoom = railRoom
      fitWhole()
      revision += 1
    }
  }
  /// The foot of Baseball's scoreboard and its lines, pt down, as the page measured it: on a
  /// phone on its side the far kubbs stand under it (PitchScene.underBoard).
  public var underBoard: Double? {
    didSet {
      guard underBoard != oldValue else { return }
      scene.underBoard = underBoard
      revision += 1
    }
  }
  public var stillFloor: Double? {
    didSet {
      guard stillFloor != oldValue else { return }
      scene.stillFloor = stillFloor
      // the engine's held raise camera is fitted again over the bar (SideView.box)
      carrySideView()
      scene.stillFloor = stillFloor
      revision += 1
    }
  }
  var mix = 0.0
  var save: MatchSave?
  /// This solo match's actions are being kept on disk (SoloTrail.swift).
  var trailKept = false
  /// The kept trail begins at this match's first snapshot, so it could be replayed.
  public internal(set) var trailComplete = false
  /// The computer's turn against the computer watched at 1x, 2x or 4x (`CpuSpeed`, the
  /// device's choice; the app sets it).
  public var cpuSpeed = 1
  /// The person's throw the practice was started with (`ThrowChoice`; nil for Standard).
  public internal(set) var practiceThrow: String?
  var cursor: GroundMark?
  var onlineAction: ((JSONText) throws -> Void)?
  /// A blind throw to go's baton sealed (engine 1.5.0, a pitch match started `togoBlind`):
  /// its commitment, already applied here, to send, and its reveal, to keep until every
  /// side has committed (kubb-engine docs/SESSION.md "The blind throw to go").
  var onlineSealed: ((_ commit: JSONText, _ reveal: JSONText) throws -> Void)?
  public internal(set) var acceptsInput = true {
    didSet {
      if !acceptsInput { invalidateMeterContact() }
      // the tray, the steps and the readers show while this device may act: drawn again
      // when only that changes (a connection back mid-turn)
      if acceptsInput != oldValue { revision += 1 }
    }
  }
  var runsComputer = true
  /// A replay (SoloReplay): the computer's think and swing run in the engine's frame, which
  /// holds it at its release (`cpuhold`) until `replayStep` throws it, as the web's replay
  /// keeps calling `frame`.
  var swingsReplay = false
  var playerSide: () -> String? = { "A" } // solo seat; online asks pitch.playingSide at the win
  public var onFeedback: ((PitchFeedback) -> Void)?
  /// s of display time since this board's own last knock (the neighbours keep quiet round
  /// it, NeighbourSounds.ownGap).
  var knockAge = Double.infinity
  public var cancelFeedback: (() -> Void)?
  public var canAim: Bool {
    !saying && acceptsInput && !playing && handoff == nil && !raiseShowing
      && (need == nil || (need?.kind == "throw" && need?.cpu == false) || togoToThrow)
  }
  /// A baton to go this device throws now (engine 1.4.0): the need names the side whose
  /// baton is set up here; nil while this device's is in and the other team's is not.
  public var togoToThrow: Bool { need?.kind == "togo" && need?.side != nil && need?.cpu != true }
  /// Waiting for the other team's baton to go: this device's is in (nothing of it shows).
  public var togoWaiting: Bool { need?.kind == "togo" && need?.side == nil }
  /// The names of the teams the throw to go waits for ("Waiting for Bold Birch"): every
  /// team that owes its baton, as the web's togoWaiting.
  public var togoWaitingFor: [String]? {
    guard togoWaiting, let n = need else { return nil }
    let owe = n.owe ?? [n.thrown?["A"] == true ? "B" : "A"]
    guard !owe.isEmpty else { return nil }
    let names = shownTogo(n.teams ?? [:])
    return owe.map { names[$0] ?? gameText("Team \($0)") }
  }
  /// The throw to go's sides as a screen shows them: the match's "Computer" is its level's
  /// bot ("CLUB BOT GOES FIRST", "Mighty Maple 0.42 m · Club Bot 1.03 m"; 2.1's "bot" for
  /// "computer", SeatWords.shown), every other name itself.
  private func shownTogo(_ names: [String: String]) -> [String: String] {
    var out = names
    for (side, name) in names {
      let level = togoThrowers[side]?.level ?? need?.throwers?[side]?.level
      // a mode names its computer's side by its seat ("Beginner Bot"), Kubb "Computer"
      out[side] = SeatWords.seatLabel(SeatWords.shown(name, level: level))
    }
    return out
  }
  public private(set) var windText: String?, advantageText: String?, slow = false
  /// The engine's `aim.kingInLine` as last read (engine 1.13.0): the line as aimed now
  /// meets the king on its way to a field kubb. Every aim the engine gives sets it, so it
  /// follows the stance and the circle as they move.
  public private(set) var kingInLine = false
  /// "The king is in the way" shows now (KingWords): the engine says the line meets the
  /// king, and the throw is this device's own to aim (a person's, not the computer's, a
  /// watched remote one's or one in flight).
  public var kingWarning: Bool { kingInLine && canAim && need?.kind == "throw" }
  /// The advantage line's chip ("ADVANTAGE LINE 3.2 M") while a throw is aimed, this
  /// device's or one it watches from behind the thrower (the web's hud.js `adv`).
  public var advantageLine: String? {
    guard need?.kind == "throw", !playing, !wideOn, !raiseShowing, let raw = advantageText else { return nil }
    let at = raw.split(separator: " ")
    guard at.count == 4, at[0] == "ADVANTAGE", at[3] == "M" else { return raw }
    return gameText("ADVANTAGE LINE \(ScreenWords.shared.decimal(String(at[2]))) M")
  }
  /// What the thrower aims at, the engine's rail (`rail.r1`: "FIELD 2", "BASE 5", "KING").
  public private(set) var railAt: String?
  /// Which of the turn's batons (or kubbs) is in hand, 1 the first (the engine's `rail.n`,
  /// a match only; nil in practice).
  public private(set) var railN: Int?
  /// The throw's distance in m, stance to target (the engine's plan `dist`), for the
  /// meter's distance tab.
  public private(set) var distance: Double?
  /// The set-up tray's open plate (TrayLayout.swift), one at a time; nil: all closed.
  /// ARC open shows the side view (`plan`).
  public internal(set) var openPlate: TrayPlate?
  /// A throw plays, or one is in flight (being computed, drawn as far as it goes).
  public var playing: Bool { playback != nil || flight != nil }
  /// A mode says something over the pitch and the game stands still for it (BaseballMoments):
  /// no aim, no computer, no raise, and what comes in from others waits.
  var holds: (() -> Bool)?
  var saying: Bool { holds?() == true }
  /// How far the throw playing is through its recording, 0 to 1 (nil: none plays). The
  /// review tools' frozen moments of a watched throw.
  public var playbackProgress: Double? {
    playback.map { $0.recording.duration > 0 ? min(1, $0.nextTime / $0.recording.duration) : 1 }
  }
  /// Runs once the throw playing has played out (or been skipped), on the next turn of the
  /// main queue; at once when none plays (the web's afterPlay: a practice's throw level
  /// changed in the menu waits for the throw to finish).
  public func whenPlayedOut(_ f: @escaping @MainActor () -> Void) {
    if !playing { f() } else { afterPlay = f }
  }
  private var afterPlay: (@MainActor () -> Void)?
  private func playedOut() {
    scene.projectileIds = nil
    guard let f = afterPlay else { return }
    afterPlay = nil
    DispatchQueue.main.async { MainActor.assumeIsolated { f() } }
  }
  /// The watcher's free camera (FreeCamera.swift), its lens the wide camera while the
  /// wide view is on.
  public let freeCamera = FreeCamera()
  /// The `setWide` box this session's engine has (nil: the wide view is off), re-sent
  /// to another engine's Lua state when the match moves to it.
  private var wideBox: String?
  /// What each engine's Lua state was last told by `setView` (it outlasts `new`), and the
  /// screen it was for.
  private var sideArgs: [String: String] = [:]
  /// The engine this match is on has the player's side view on (`setView` with a side).
  var sideViewOn: Bool { (sideArgs[engine.minor] ?? "{}") != "{}" }
  /// What this match's engine was last told by `setView` (tests).
  var sentSideView: String? { sideArgs[engine.minor] }
  private var sideScreen: (size: CGSize, safe: ScreenInsets)?
  private var placingFrom: String?
  /// The watcher's wide view is on (`watchWide`).
  public var wideOn: Bool { scene.wide }
  /// The free camera takes the pitch: the wide view, and not a raise or punishment
  /// scene (those keep their own close look, as the thrower's view does).
  /// (A watcher's wide camera on a tall screen is of kind "end" too, framed from the end:
  /// only the held raise camera keeps the free camera off.)
  public var freeOn: Bool { scene.wide && scene.stillZoom == nil && camera.kind != "raise" && freeCamera.lens != nil }
  /// The camera the pitch is drawn through, and every touch on it read through: the whole
  /// pitch's in the thrower's own view on a Mac and an iPad, the free camera's in the wide view.
  public var shownCamera: Camera {
    standingIn ?? (freeOn ? freeCamera.camera(camera) : camera)
  }
  /// The whole pitch, drawn in place of the thrower's own cameras while it is set, on every
  /// screen (Power's aimed move, WholePitch.swift). Drawing only: the engine is not told.
  var whole: Camera? { didSet { revision += 1 } }
  /// The same for this screen's own aim and throw (`wholePitch`); nil on a phone.
  var fittedWhole: Camera?
  var wholeScreen: (size: CGSize, safe: ScreenInsets)?
  /// How far the whole pitch has swung out to the side view (0 to 1, before its ease).
  var sideSwing = 0.0
  /// This board shows a match it has no side in (OnlinePitch sets it): it watches, in
  /// the watcher's wide view where the screen allows (`watchWide`).
  public var watching = false

  /// A move of the free camera from the app's gestures. The screen's RESET VIEW
  /// follows `freeCamera.moved` through `revision`.
  public func moveFree(_ body: (FreeCamera) -> Void) {
    guard freeOn else { return }
    let was = freeCamera.moved
    body(freeCamera)
    if was != freeCamera.moved { revision += 1 }
  }

  /// RESET VIEW: back to the wide view's own camera, eased over 0.45 s or at once with
  /// Reduce Motion.
  public func resetView(reduced: Bool) {
    guard freeCamera.moved else { return }
    freeCamera.reset(reduced: reduced)
    revision += 1
  }

  public init(appVersion: String, input: any ThrowInput = PointerDial(), catalog: EngineCatalog = .bundled) throws {
    self.appVersion = appVersion
    self.input = input
    self.catalog = catalog
    engine = try Engine(minor: nil, appVersion: appVersion, catalog: catalog)
    Self.askForImpacts(engine)
    newestVersion = engine.engineVersion
    engines[engine.minor] = engine
    options = try SoloOptions(engine: engine)
    let v = try decoder.decode(
      ViewOutput.self,
      from: Data(
        engine.call(
          "new",
          json:
            #"{"mode":"practice","drill":false,"surface":"grass"}"#
        ).utf8))
    scene = PitchScene(surface: v.surface, set: v.set, items: v.items, look: v.scene)
    scene.railRoom = railRoom
    scene.underBoard = underBoard
    scene.kubbChamfer = engine.kubbChamfer
    scene.geometry = engine.geometry
    scene.terrain = try engine.pitchGround()
    scene.farFrameY = PitchProjection.farFrame(v.camera)
    camera = v.camera
    dial = v.dial
    adoptAim(v)
  }

  /// Run on the engine of major.minor `minor` (nil: the newest) from the next call on:
  /// a match plays, replays and is checked only on its own engine (kubb-engine
  /// docs/VERSIONING.md "Playing together"). Its Lua state is made the first time and
  /// kept. The caller then restores or starts a match on it. Throws
  /// `EngineError.notCarried` for a minor this build does not carry, changing nothing.
  public func useEngine(minor: String?) throws {
    let mm = minor ?? catalog.newest
    if engine.minor == mm { return }
    // a job is bound to its own Lua state: completed there before this session moves
    try finishFlight()
    defer {
      try? carryWide()
      carrySideView()
    }
    engine = try matchEngine(mm)
  }

  /// Load the match's engine for validation while the current board stays on its own.
  func matchEngine(_ minor: String) throws -> Engine {
    if let existing = engines[minor] { return existing }
    let loaded = try Engine(minor: minor, appVersion: appVersion, catalog: catalog)
    Self.askForImpacts(loaded)
    engines[minor] = loaded
    return loaded
  }

  /// The review tools' spin picture: the practice pitch drilling a kubb (`setDrill`) at
  /// SPIN's most (`setSpin`, the engine's `controls.spin.max`). Review only.
  public func reviewDrill() throws {
    _ = try engine.call("setDrill", json: #"{"on":true}"#)
    try adopt(read("view"))
    let most = sideControl?.max ?? 1
    let a: AimOutput = try read("setSpin", #"{"spin":\#(most)}"#)
    aim(a.aim, camera: a.camera)
    struct DialView: Decodable { let dial: DialState }
    dial = (try read("view") as DialView).dial
    revision += 1
  }
  /// The review tools' and tests' close throw (engine 0.16's drive; the web's tests'
  /// standAt): the thrower stands `d` m short of the nearest of the throw's targets (a far
  /// standing base kubb from 7.5 m), aimed at it, as far forward as the rules let them.
  /// Review only.
  public func reviewStand(short d: Double) throws {
    struct V: Decodable {
      struct N: Decodable {
        struct S: Decodable { let targets: [String]? }
        let setup: S?
      }
      struct A: Decodable { let forwardY: Double? }
      let need: N, aim: A, items: [Piece]
    }
    let v: V = try read("view")
    let target: Piece? =
      d >= 7.5
      ? v.items.first { $0.kind == "kubb" && $0.y > 7.5 && $0.standingForAim }
      : (v.need.setup?.targets ?? []).compactMap { id in v.items.first { $0.id == id } }.min { $0.y < $1.y }
    guard let t = target else { return }
    let y = max(0, min(v.aim.forwardY ?? 0, t.y - d))
    try replan("setStance", #"{"x":\#(t.x),"y":\#(y)}"#)
    try replan("setTarget", #"{"x":\#(t.x),"y":\#(t.y),"snap":true}"#)
  }

  /// The seed the Tournament's neighbours open with (TournamentNeighbours): the match's
  /// own (its snapshot's `opts.seed`, so two phones in one match can show the same
  /// tournament), or for a practice one of this session's, kept while it lasts.
  public var neighbourSeed: Int {
    guard need != nil, let start = trail.start else { return practiceSeed }
    if let c = seedCache, c.start == start { return c.seed }
    struct Snap: Decodable {
      struct Opts: Decodable { let seed: Int? }
      let opts: Opts?
    }
    let seed = (try? decoder.decode(Snap.self, from: Data(start.utf8)))?.opts?.seed ?? 1
    seedCache = (start, seed)
    return seed
  }
  private var seedCache: (start: String, seed: Int)?
  private let practiceSeed = Int.random(in: 1..<2_147_483_648)

  /// The Kid line's distance in front of the thrower's own line (m), in a Kid match.
  public var kidLineOut: Double? { scene.kidY.map { $0 - standAim.lineY } }
  /// The live rings' ages (s), for the review tools' ring picture.
  public var ringAges: [Double] { effects?.impacts?.live.map(\.age) ?? [] }
  /// A piece is drawn as a spin this frame (Spin.swift), most of the way.
  public var spinsFast: Bool { scene.spins?.values.contains { $0.u > 0.8 } == true }

  /// Ground impacts on (`setImpacts`, engine 0.14), once per Lua state: each recording's
  /// `timeline.impacts` from the next throw, for the scenes that ring or puff
  /// (Impacts.swift). Presentation only, in no snapshot, action or hash; an engine before
  /// 0.14 answers an unknown call, which changes nothing.
  static func askForImpacts(_ e: Engine) {
    _ = try? e.call("setImpacts", json: #"{"on":true}"#)
  }

  /// The watcher's wide view on a screen of `size` (WatchView): the engine frames the
  /// whole pitch in the box and gives everything in the world frame. True when it is
  /// on; off (false) when the smallest base kubb would be under 2 pt. The view is read
  /// again at once unless a throw is playing (its next moment brings the camera).
  @discardableResult public func watchWide(size: CGSize, safe: ScreenInsets) throws -> Bool {
    guard size.width > 0, size.height > 0 else { return false }
    let b = WatchView.box(size: size, safe: safe)
    let box = JS.object([
      ("box", .object([("left", .number(b.left)), ("top", .number(b.top)), ("right", .number(b.right)), ("bottom", .number(b.bottom))]))
    ]).ascii
    let k = WatchView.scale(size)
    freeCamera.k = k
    if box == wideBox, scene.wide { return true }
    let out: WideOutput = try read("setWide", box)
    guard out.farPx * k >= WatchView.observeMinPx else {
      // the engine took the box to answer: put its thrower's view back, whatever this
      // session was showing (a first look that does not fit has no wide view to end)
      freeCamera.setLens(nil)
      try clearWide()
      return false
    }
    wideBox = box
    freeCamera.setLens(out.camera)
    scene.wide = true
    revision += 1
    try reread()
    return true
  }

  /// The view from the player's own side (engine 1.4.0 `setView`; the owner's brief: "stay on
  /// the player's side"): in a match this device plays (solo, and a pitch where it has a
  /// seat), every output is in its side's frame, whoever throws, but for a throw this
  /// device aims for the other side (standing in), seen from that thrower's end. Its own throws keep the
  /// thrower's camera; the other side's throws, inkasts and raises come from the camera at
  /// its own end (kind "end"), fitted to the box `SideView.box` gives, clear of the header
  /// and the meter. With `watchCamera` (engine 1.13.2, not under Reduce Motion) the other
  /// side's recordings come from the watch camera instead (kind "watch"). Off in practice and for a watcher (who keeps the wide view, which wins
  /// over it in the engine too). Sent again only when the side or the box changes, never
  /// mid-throw.
  public func sideView(size: CGSize, safe: ScreenInsets) {
    sideScreen = (size, safe)
    wholePitch(size: size, safe: safe)
    guard size.width > 0, size.height > 0, !playing, stoodShow == nil, raiseShow == nil else { return }
    var side = need != nil && !watching ? playerSide() : nil
    // aiming for the other side (a host standing in for a player who left): the aim calls
    // take the thrower's frame, so that throw is seen from the thrower's end, and the view
    // goes back to the player's own after it (the web's applySideView)
    // (engine 1.4.1) a raise by hand it makes for the other side likewise, so the held raise
    // camera stands over that side's kubbs from the raiser's own side, not from this end
    // and a kubb Baseball asks for: its camera stands over that side's baseline
    if let own = side, let n = need,
      let s = ["throw", "togo", "raise"].contains(n.kind) ? n.side : placeAsked?.side,
      s == "A" || s == "B", s != own, n.cpu != true, acceptsInput
    {
      side = s
    }
    if raiseFromThrower, let n = need, n.kind == "raise", n.kid != true, let raiser = n.side, acceptsInput {
      side = raiser == "A" ? "B" : "A"
    }
    let args: String
    if let side, side == "A" || side == "B" {
      // a raise or punishment bar measured on a short wide screen keeps the box over it
      let b = SideView.box(size: size, safe: safe, floor: stillFloor)
      args = JS.object([
        ("side", .string(side)),
        ("box", .object([("left", .number(b.left)), ("top", .number(b.top)), ("right", .number(b.right)), ("bottom", .number(b.bottom))])),
      ] + watchArg).ascii
    } else {
      args = "{}"
    }
    guard args != sideArgs[engine.minor] else { return }
    guard (try? engine.call("setView", json: args)) != nil else { return }
    sideArgs[engine.minor] = args
    // only the camera moved: the card already put away stays away, and a punishment
    // kubb's cursor stays where the player left it
    try? reread(keep: true)
  }

  /// `setView`'s `watch` (engine 1.13.2): the watch camera, unless Reduce Motion is on.
  var watchArg: [(String, JS)] {
    guard let w = watchCamera, !reduceMotion else { return [] }
    return [("watch", .string(w))]
  }

  /// The side view on the engine a match moved to (`useEngine`), as this screen has it.
  func carrySideView() {
    guard let s = sideScreen else { return }
    sideView(size: s.size, safe: s.safe)
  }

  /// The wide view off: the thrower's view again, the free camera let go.
  public func endWide() throws {
    freeCamera.setLens(nil)
    guard wideBox != nil || scene.wide else { return }
    try clearWide()
  }

  /// The engine's wide view off and this session's with it.
  private func clearWide() throws {
    wideBox = nil
    scene.wide = false
    revision += 1
    _ = try engine.call("setWide", json: "{}")
    try reread()
  }

  /// The current engine's Lua state has the wide view this session shows (after
  /// `useEngine` moved it to another).
  func carryWide() throws {
    guard let box = wideBox else { return }
    let out: WideOutput = try read("setWide", box)
    freeCamera.setLens(out.camera)
  }

  /// The need read again after a change of control (`setControl`), the camera and the
  /// cards left as they are: online, the throw to go's baton passes to whoever the
  /// control now names.
  public func controlChanged() throws { try reread(keep: true) }

  private func reread(keep: Bool = false) throws {
    guard !playing, need != nil else { return }
    try adopt(read("view"), keep: keep)
  }

  /// The major.minors this session has a Lua state for (a test sees the lazy one).
  public var loadedEngines: [String] { catalog.carried.filter { engines[$0] != nil } }

  func read<T: Decodable>(_ method: String, _ args: String = "") throws -> T {
    try decoder.decode(T.self, from: Data(engine.call(method, json: args).utf8))
  }

  // The first view is already a practice pitch. Opening it with the same
  // scene and level won't issue another "new" before KUBBS or RESET.
  private func adoptAim(_ v: ViewOutput) {
    practicing = v.need.practice == true
    drilling = practicing && v.need.drill == true
    aim(v.aim, camera: v.camera)
  }

  func aim(_ a: Aim, camera c: Camera) {
    windText = a.wind?.text
    advantageText = a.advText
    kingInLine = a.kingInLine == true
    railAt = a.rail?.r1
    railN = a.rail?.n
    distance = a.plan?.dist
    camera = c
    mix = a.mix ?? 0
    loft = a.plan?.loft
    flatBaton = a.plan?.flatBaton
    plannedBack = a.plan?.back
    arcDegrees = a.plan?.loft.map { PlanScale.whole($0) }
    sideStep = a.projectile == "kubb" ? a.plan?.spin : a.plan?.tilt
    release = a.plan?.release
    projectile = a.projectile
    arcControl = a.controls?.arc
    sideControl = a.projectile == "kubb" ? a.controls?.spin : a.controls?.tilt
    standAim = StandAim(
      projectile: a.projectile, lineY: a.lineY ?? 0, forwardY: a.forwardY,
      halfWidth: a.halfWidth ?? 2.5, backMax: a.backMax ?? 3, kidY: a.kidY)
    sideSteps = PlanScale.steps(of: sideStep ?? 0, kubb: a.projectile == "kubb")
    scene.advantageY = a.advY
    scene.kidY = a.kidY
    scene.marker = a.marker
    scene.landing = a.landing == true
    var reference = PitchProjection(size: CGSize(width: 400, height: 240), camera: c)
    reference.terrain = scene.terrain
    reference.turned = scene.neighboursTurned
    if let marker = a.marker, marker.shown != false, let p = reference.project(reference.surfacePoint(marker.point)) {
      scene.focusX = Double(p.x)
    } else {
      scene.focusX = nil
    }
    scene.thrower = a.thrower
    let facing = a.thrower?.facing == -1 ? -1.0 : 1.0
    scene.weatherWind = a.wind.map { V2(($0.x ?? 0) * facing, ($0.y ?? 0) * facing) }
    scene.arc = a.arc?.map(\.vector)
    if scene.wide {
      // the wide view draws no aim: the marker, the arc and the thrower's spot are the
      // thrower's (the web's wide view leaves them out)
      scene.marker = nil
      scene.arc = nil
      if !watching || need?.variant != nil { scene.thrower = nil }  // a watched thrower keeps its ring, as on the web
      scene.focusX = nil
    }
  }
  /// The side whose view frame the board draws now, decided here and nowhere else (the
  /// live neighbours turn with it, `PitchScene.neighboursTurned`): the need's side while it
  /// has one (the thrower's for an aim and its throw, the defender's for a raise or a
  /// punishment kubb, whose poses the engine gives in that side's frame); otherwise (a
  /// finished match, live, resumed or reopened, or a match adopted from a pitch) the frame
  /// the engine holds the match's pitch in, the session's `frameSide`, which is the
  /// snapshot's `side` (session.restore sets it from there, and a live session's is the
  /// last throw's, the same side). A practice has no side: Team A's. A throw's recording
  /// plays in the frame of the need it was thrown under, which stays until the next adopt.
  /// In every view: the engine's wide view re-frames the items and the playback but never
  /// a need, so a watcher's raise or punishment scene is the defender's frame too
  /// (`PitchScene.neighboursTurned` leaves the rest of the wide view unturned).
  func viewFrame(of n: MatchNeed) -> String? {
    // engine 1.4.0 names the frame its poses are in (the viewer's with `setView`)
    if let f = n.frame ?? n.variant?.baseball?.place.flatMap({ _ in n.variant?.baseball?.frame }) { return f }
    if ["throw", "raise", "punish", "togo"].contains(n.kind), let side = n.side { return side }
    struct Snap: Decodable { let side: String? }
    guard let text = try? engine.call("snapshot") else { return nil }
    return (try? decoder.decode(Snap.self, from: Data(text.utf8)))?.side
  }

  /// A game played from the thrower's end (`HandGame`, which asks for no side view) keeps the
  /// last thrower's frame between throws, and a kubb Baseball asks for is put down by the other
  /// side. While this player places it the engine is asked for their end, where the camera is.
  private func placingView(_ v: ViewOutput) throws -> ViewOutput {
    guard sideScreen == nil else { return v }
    let place = v.need.kind == "variant" && v.need.cpu != true && acceptsInput ? v.need.variant?.baseball?.place : nil
    guard place?.side != placingFrom else { return v }
    placingFrom = place?.side
    _ = try engine.call("setView", json: place.map { #"{"side":"\#($0.side)"}"# } ?? "{}")
    return try read("view")
  }

  /// `keep`: the same need seen again from another camera (`sideView`), whose hand-off
  /// card, if put away, stays away, with no second haptic, and whose punishment cursor
  /// stays.
  func adopt(_ given: ViewOutput, keep: Bool = false) throws {
    let v = try placingView(given)
    let wide = scene.wide, far = scene.farFrameY
    scene = PitchScene(surface: v.surface, set: v.set, items: v.items, look: v.scene)
    scene.railRoom = railRoom
    scene.underBoard = underBoard
    scene.kubbChamfer = engine.kubbChamfer
    scene.geometry = engine.geometry
    scene.terrain = try engine.pitchGround()
    scene.wide = wide
    // a throw's aim camera fits the tall screen by its far baseline until the next throw
    scene.farFrameY =
      (v.need.kind == "throw" || v.need.kind == "togo") ? (PitchProjection.farFrame(v.camera) ?? far) : far
    scene.frameSide = viewFrame(of: v.need)
    scene.park = v.need.variant?.baseball.map { ParkBoard($0) }
    scene.speedLane = v.need.variant?.race?.lane ?? (v.need.variant?.id == "speed" ? "A" : nil)
    scene.forge = v.need.variant?.power.map(PitchScene.Furnace.init)
    if scene.forge == nil { blasts.clear() }
    scene.blasts = blasts.list.isEmpty ? nil : blasts.list
    marks = PowerMarks(v.need.variant?.power, turn: v.need.turn, was: marks, first: !marked)
    marked = scene.forge != nil
    scene.marks = marks
    dial = v.dial
    adoptAim(v)
    if need != nil {
      let previous = need
      if previous?.kind != v.need.kind || previous?.side != v.need.side || previous?.n != v.need.n {
        invalidateMeterContact()
      }
      let previousHandoff = handoff
      need = v.need
      if v.need.kind != "raise" { raiseFromThrower = false }
      // A resignation can retain the preceding informative card in the engine view.
      handoff = v.need.kind == "throw" ? v.need.card?.handoff : nil
      if keep, previous?.kind == v.need.kind, previous?.side == v.need.side, previous?.n == v.need.n {
        handoff = previousHandoff
      }
      if !keep, let handoff, handoff.turn != previousHandoff?.turn || handoff.toName != previousHandoff?.toName {
        onFeedback?(PitchFeedback(haptic: .handoff))
      }
      if handoffCues, let card = handoff {
        // said, not asked: the cue shows it, nothing waits on it
        if !keep || cue == nil { cue = card; cueAge = 0 }
        (passCue, settleCue) = (nil, nil)
        handoff = nil
      } else if handoffCues, !keep, v.need.kind == "throw", let pass = v.need.card?.pass {
        (passCue, settleCue, cue, cueAge) = (pass, nil, nil, 0)
      } else if handoffCues, !keep, v.need.kind == "raise" || v.need.kind == "punish", let settle = v.need.card?.settle {
        (settleCue, passCue, cue, cueAge) = (settle, nil, nil, 0)
      }
      if v.need.kind != "togo" { (togoCue, togoSaid) = (false, nil) }
      else if handoffCues, togoToThrow, let side = v.need.side {
        let now = "\(v.need.round ?? 1)-\(side)"
        if now != togoSaid { (togoSaid, togoCue, cueAge) = (now, true, 0) }
      } else {
        togoCue = false  // this device's baton is in: "Your turn" is not said while the other's is awaited
      }
      if v.need.kind == "over", previous?.kind != "over",
        let winner = v.need.winner?.winner, winner == playerSide() {
        onFeedback?(PitchFeedback(haptic: .win))
      }
      let keepCursor = keep && cursor != nil
        // (not across a turn of the view: the spot is in the frame it was given in)
        && ((previous?.kind == "punish" && v.need.kind == "punish" && previous?.frame == v.need.frame)
          || (placeAsked != nil && previous?.variant?.baseball?.place == placeAsked))
      if !keepCursor {
        placement = nil
        cursor = v.need.cursor ?? placeAsked.map { GroundMark(x: $0.at.x, y: $0.at.y) }
      }
      if previous?.kind != v.need.kind || previous?.kubb != v.need.kubb || previous?.n != v.need.n {
        resetRaiseTouch()
      }
      // the picked kubb stays picked while it is still lying (a team-mate's raise of
      // another changes the need's first), and goes once it is up
      if v.need.kind != "raise" || !(v.need.lying ?? []).contains(where: { $0.id == raisePicked }) {
        raisePicked = nil
      }
      try settleScene()
      revision += 1
    }
    try restoreDirectPlan()
  }

  /// This board's own knock sounded within `half` s, or is due within `half` s of the
  /// recording's clock (the web's ownKnockNear): the neighbours keep quiet round it.
  public func ownKnockNear(_ half: Double) -> Bool {
    if knockAge < half { return true }
    guard let p = playback, !p.finished else { return false }
    let next = p.feedback[p.nextCue...].first { $0.cue.sound != nil }
    return next.map { $0.time - p.nextTime < half } ?? false
  }

  /// The verdict goes the moment the player starts to aim (a press on the pitch, the
  /// target, the stance, a tray plate or the meter): it is never in the way of the next
  /// throw (the owner, 2026-11-22: "the display stays on the screen for a while keeping the
  /// player from being able to aim at times"). VoiceOver has said it once already.
  public func verdictAway() {
    guard result != nil, !playing else { return cueAway() }
    // the turn's cue waited for it, and is said now
    result = nil
    revision += 1
  }

  /// The hand-off's cue goes at once (the player's first press of the throw).
  public func cueAway() {
    guard cue != nil || passCue != nil || settleCue != nil || togoCue else { return }
    cue = nil
    togoCue = false
    (passCue, settleCue) = (nil, nil)
    revision += 1
  }

  func resetPresentation() {
    trackingHand = nil
    raiseFromThrower = false
    cancelFeedback?()
    // what replaces the match takes its job with it (`new`, `restore`): nothing to land
    flight = nil
    raiseShow = nil
    stoodShow = nil
    raiseCatchUp = 0
    resetContact()
    directPlan.removeAll()
    resetRaiseTouch()
    playback = nil
    result = nil
    bursts = []
    plan = false
    openPlate = nil
    endSlide()
    endStand()
    mix = 0
    slow = false
    handoff = nil
    cue = nil
    (togoCue, togoSaid) = (false, nil)
    (passCue, settleCue) = (nil, nil)
    placement = nil
    cursor = nil
    revision += 1
  }

  /// The practice pitch is up (its view's need says `practice`; practice keeps no
  /// `need`), and whether it throws a kubb to drill (KUBBS pressed in the corner row)
  /// rather than batons: both from every view adopted.
  public private(set) var practicing = false, drilling = false
  /// Practice's corner row (the web's startPractice tray and practiceDo): BATONS or
  /// KUBBS (`setDrill`), and RESET (`reset`, the pitch set up again). Each is an op in the
  /// report's trail; the verdict goes. A press while a throw plays skips the throw to its
  /// end, then is made (the web's whilePlaying): never dropped unseen.
  public func practiceDrill(_ on: Bool) throws {
    guard drilling != on else { return }
    try practiceDo("setDrill", #"{"on":\#(on)}"#, op: [("type", .string("drill")), ("on", .bool(on))])
  }
  public func practiceReset() throws {
    try practiceDo("reset", op: [("type", .string("reset"))])
  }
  private func practiceDo(_ method: String, _ args: String = "", op: [(String, JS)]) throws {
    guard practicing else { return }
    if playing {
      whenPlayedOut { [weak self] in try? self?.practiceDo(method, args, op: op) }
      try skipPlayback()
      return
    }
    guard need == nil else { return }
    // a timed throw under way (THROW pressed, the ring dropping) is let down first: its
    // contact goes, so the board drops it and no POWER or RELEASE lands on the changed
    // pitch (Codex on #297)
    try cancelInput()
    try adopt(read(method, args))
    trail.append(JS.object(op).json)
    try aimAtEnd()
    result = nil
    bursts = []
    revision += 1
  }

  public func surface(_ s: Surface) throws {
    guard !playing else { return }
    try adopt(read("setSurface", #"{"surface":"\#(s.rawValue)"}"#))
    trail.append(JS.object([("type", .string("surface")), ("surface", .string(s.rawValue))]).json)
  }
  public func marker(in size: CGSize) -> CGPoint? {
    guard let m = scene.marker, m.shown != false else { return nil }
    let p = scene.projection(size, shownCamera)
    return p.project(p.surfacePoint(m.point))
  }
  // Aim commands return the camera and plan. Only the session can supply the
  // corresponding dial ranges and prompt. A stationary board may get no more frames.
  func replan(_ method: String, _ args: String) throws {
    struct DialView: Decodable { let dial: DialState }
    let previousArc = arcDegrees
    let previousSide = sideStep
    let previousRelease = release
    let previousControl = arcControl
    let previousFlat = flatBaton
    let a: AimOutput = try read(method, args)
    aim(a.aim, camera: a.camera)
    let view: DialView = try read("view")
    dial = view.dial
    // ARC's range moves with the circle and the stance (engine 0.16: its floor), so the
    // open slider is drawn again when it does, whatever the plan
    if arcDegrees != previousArc || sideStep != previousSide || release != previousRelease
      || arcControl != previousControl || flatBaton != previousFlat
    {
      revision += 1
    }
  }

  public func target(_ point: CGPoint, size: CGSize, snap: Bool, tap: Bool = false) throws {
    guard canAim, let g = scene.projection(size, shownCamera).ground(point), !tap || g.y > 0.5 else {
      return
    }
    try replan("setTarget", #"{"x":\#(g.x),"y":\#(g.y),"snap":\#(snap)}"#)
  }
  /// Practice's batons start at the end kubb, not the middle one behind the King: as it
  /// opens, in another scene, at RESET and back from KUBBS (the web's Game.aimAtEnd).
  public func aimAtEnd() throws {
    guard practicing, canAim, !drilling else { return }
    try replan("setTarget", #"{"x":2,"y":8,"snap":true}"#)
  }
  public func sample(_ point: CGPoint?) { if canAim && !showsSide { input.sample(point) } }

  func resetContact() {
    input.reset()
    invalidateMeterContact()
  }

  private struct DirectPlan: Codable {
    let projectile: String?
    let turn: Int?
    let value, trimmed: Double
    let restoreTarget: String?
    let freeStance: Bool
  }
  private var directPlan: [String: DirectPlan] = [:]

  private func invalidateMeterContact() {
    if meterContact != nil { meterNeedsDisarm = true }
    meterContact = nil
  }

  public func beginMeterInput() -> UInt64? {
    // THROW dismisses the half-second side view after a slide. A finger
    // still on the slider or a value waiting for the engine keeps priority.
    guard canAim, meterContact == nil, held == nil, pendingSlide == nil else { return nil }
    cueAway()
    beginDial()
    peekLeft = 0
    input.reset()
    meterGeneration &+= 1
    meterContact = meterGeneration
    return meterGeneration
  }

  public func isMeterContact(_ contact: UInt64) -> Bool {
    meterContact == contact && canAim && !showsSide
  }

  /// A spatial gesture projected onto the engine's touch pendulum. The host reports
  /// displacement in short-edge units and seconds since the contact began.
  @discardableResult public func applyStroke(_ phase: StrokePhase, offset: CGPoint, time: Double, contact: UInt64) throws -> Bool {
    guard isMeterContact(contact), time.isFinite, offset.x.isFinite, offset.y.isFinite else { return false }
    if meterNeedsDisarm { try disarmInput() }
    let args = #"{"dt":0,"touch":[{"phase":"\#(phase.rawValue)","x":\#(offset.x),"y":\#(offset.y),"t":\#(time)}]}"#
    let event = try applyAimFrame(args, inputFrame: true)
    if event != nil || phase == .up || phase == .cancel { meterContact = nil }
    return event == "release"
  }

  /// The timed throw's tap (TimedThrow.swift): the throw as the touch samples of a clean
  /// flick from `back` to `stop`, in one frame. True means the engine released it.
  @discardableResult public func applyTimedThrow(back: Double, stop: Double, contact: UInt64) throws -> Bool {
    guard isMeterContact(contact), back.isFinite, stop.isFinite else { return false }
    if meterNeedsDisarm { try disarmInput() }
    defer { meterContact = nil }
    return try applyAimFrame(TimedThrow.frame(back: back, stop: stop), inputFrame: true) == "release"
  }

  /// A measured 4.x hand is one engine input. Legacy throws continue to
  /// supply touch samples. Both use the same flight, recording and save path.
  @discardableResult public func applyHand(_ hand: HandThrow.Hand, contact: UInt64, lesson: Bool = false) throws -> Bool {
    guard dial.timing != nil, isMeterContact(contact), hand.back.isFinite, hand.stop.isFinite else { return false }
    defer { meterContact = nil }
    let json = #"{"dt":0.016666666666666666,"hand":{"back":\#(hand.back),"stop":\#(hand.stop)}}"#
    // The next aim may already be on screen when frame returns.
    let live = !lesson && engine.minor == "4.1" && !watching && !swingsReplay &&
      projectile == "baton" && need?.kid != true && need?.kind != "togo" &&
      need?.cpu != true && need?.variant?.race == nil
    let released = try applyAimFrame(json, inputFrame: true) == "release"
    if live && released { trackingHand = handCounts?.released() }
    return released
  }

  /// The displayed aim frame before a Direct contact can move the auto stance.
  public struct DirectView {
    public let camera: Camera
    let focusX, farFrameY: Double?
  }

  public func directView() -> DirectView {
    DirectView(camera: shownCamera, focusX: scene.focusX, farFrameY: scene.farFrameY)
  }

  public func directScene(in view: DirectView?) -> PitchScene {
    var shown = scene
    if let view {
      shown.focusX = view.focusX
      shown.farFrameY = view.farFrameY
    }
    shown.arc = nil
    return shown
  }

  /// Resolve the pitch under the first contact. A baton can address a drawn
  /// piece, while inkast leaves a patch of open grass selectable beside it.
  public func directAim(at point: CGPoint, size: CGSize) throws {
    guard canAim else { return }
    if !throwsKubb, let piece = standingTarget(near: point, size: size, reach: 10) {
      try replan("setTarget", #"{"x":\#(piece.x),"y":\#(piece.y),"snap":true}"#)
    } else {
      try target(point, size: size, snap: false, tap: true)
    }
  }

  /// Project the session's planned arc with a carry and loft estimate for the
  /// stroke in progress. No landing simulation is done while a finger is down.
  public func directGuide(in size: CGSize, draw: Double, finish: Double, course: Double, view: DirectView? = nil) -> [CGPoint] {
    let p = directScene(in: view).projection(size, view?.camera ?? shownCamera)
    return directGuide(draw: draw, finish: finish, course: course).compactMap(p.project)
  }

  /// The pitch as the thrower sees it, without the arc where their throw level hides it.
  /// A watched aim and an older engine's throw keep theirs. `device`: the level kept here.
  public func aimed(_ scene: PitchScene, device: String, swinging: Bool) -> PitchScene {
    guard scene.arc != nil, dial.timing != nil, canAim || swinging,
      !ThrowChoice.showsArc(level: ThrowChoice.timed(for: need, device: device), swinging: swinging) else { return scene }
    var shown = scene
    shown.arc = nil
    return shown
  }

  public var directPlannedDraw: Double { (plannedBack ?? DirectStroke.drawDegrees) / DirectStroke.drawDegrees }

  public func directGuide(draw: Double, finish: Double, course: Double) -> [SIMD3<Double>] {
    guard let arc = scene.arc, let hand = arc.first, let end = arc.last else { return [] }
    // The same reference arm reach that underlies the engine's planned draw.
    // This scales a drawn flight guide and does not participate in launch.
    func reach(_ draw: Double) -> Double {
      let armedDegrees = max(0, draw * DirectStroke.drawDegrees - 30)
      return armedDegrees / 45 + armedDegrees * armedDegrees / 1350
    }
    let carry = min(1.45, reach(draw) / max(0.25, reach(directPlannedDraw)))
    return arc.enumerated().map { index, point in
      let f = Double(index) / Double(max(1, arc.count - 1))
      let delta = point - hand
      let offset = DirectStroke.rotate(x: delta.x, y: delta.y, course: togoToThrow ? 0 : course)
      let baseline = (end.z - hand.z) * f
      let rise = (delta.z - baseline) * carry
      let trim = sin(.pi * f) * finish * 0.55
      return hand + V3(offset.x * carry, offset.y * carry, baseline + rise + trim)
    }
  }

  public func directSide(lean: Double, bend: Double) -> Double {
    let kubb = throwsKubb
    let range = sideControl
    let trim = kubb ? bend * 3 / 35 : lean
    return max(range?.min ?? (kubb ? -3 : -20), min(range?.max ?? (kubb ? 3 : 20), (sideStep ?? 0) + trim))
  }

  @discardableResult public func applyDirectStroke(_ stroke: DirectStroke.Delivery, contact: UInt64) throws -> Bool {
    guard isMeterContact(contact), let release, openPlate == nil else { return false }
    if meterNeedsDisarm { try disarmInput() }
    defer { meterContact = nil }
    let neutral = sideStep ?? 0
    let side = directSide(lean: stroke.lean, bend: stroke.bend)
    var freeStance = false
    var restoreTarget: String?
    var pinned: String?
    var steered: String?
    if !togoToThrow, stroke.course != 0, let thrower = scene.thrower, let marker = scene.marker {
      struct Before: Decodable { let stanceSet: Bool; let on: String? }
      let before: Before = try read("aimState")
      freeStance = !before.stanceSet
      let snap = before.on != nil
      restoreTarget = #"{"x":\#(marker.x),"y":\#(marker.y),"snap":\#(snap)}"#
      if freeStance { pinned = #"{"x":\#(thrower.x),"y":\#(thrower.y)}"# }
      let d = DirectStroke.rotate(x: marker.x - thrower.x, y: marker.y - thrower.y, course: stroke.course)
      steered = #"{"x":\#(thrower.x + d.x),"y":\#(thrower.y + d.y),"snap":false}"#
    }
    if side != neutral || restoreTarget != nil {
      directPlan[need?.side ?? ""] = DirectPlan(
        projectile: projectile, turn: need?.turn, value: neutral, trimmed: side,
        restoreTarget: restoreTarget, freeStance: freeStance)
    }
    do {
      if let pinned { try replan("setStance", pinned) }
      if let steered { try replan("setTarget", steered) }
      if side != neutral { try setDirectSide(side, kubb: throwsKubb) }
      let frames = stroke.frames(
        release: self.release ?? release, minimum: arcControl?.min ?? 0, maximum: arcControl?.max ?? 150)
      let event = try applyAimFrame(frames, inputFrame: true)
      if event != "release" { try restoreDirectPlan(didThrow: false) }
      return event == "release"
    } catch {
      // If launch already entered flight, restoration waits for the next aim.
      if canAim {
        try? disarmInput()
        try? restoreDirectPlan(didThrow: false)
      }
      throw error
    }
  }

  private func setDirectSide(_ value: Double, kubb: Bool) throws {
    try replan(kubb ? "setSpin" : "setTilt", kubb ? #"{"spin":\#(value)}"# : #"{"deg":\#(value)}"#)
  }

  private func restoreDirectPlan(didThrow: Bool = true) throws {
    let key = need?.side ?? ""
    guard let p = directPlan[key], canAim else { return }
    directPlan[key] = nil
    guard p.projectile == projectile, p.turn == need?.turn else { return }
    if let target = p.restoreTarget, !didThrow || need == nil || throwsKubb {
      try replan("setTarget", target)
    }
    if p.freeStance { try replan("setStance", "{}") }
    if let sideStep, p.value != p.trimmed, abs(sideStep - p.trimmed) < 0.0001 {
      try setDirectSide(p.value, kubb: throwsKubb)
    }
  }

  // The local save carries the canonical hash and action. Keep the actor's
  // input setting in a device-only sidecar tied to that exact saved position.
  private struct KeptDirectPlan: Codable {
    let hash: String
    let plans: [String: DirectPlan]
  }

  func restoreLocalDirectPlan(_ save: MatchSave) {
    guard let data = try? Data(contentsOf: save.directPlanFile),
      let local = try? decoder.decode(KeptDirectPlan.self, from: data),
      local.hash == (try? engine.hash())
    else { return }
    directPlan = local.plans
  }

  func keepLocalDirectPlan(_ save: MatchSave) {
    if directPlan.isEmpty {
      try? FileManager.default.removeItem(at: save.directPlanFile)
    } else if let hash = try? engine.hash(),
      let data = try? JSONEncoder().encode(KeptDirectPlan(hash: hash, plans: directPlan))
    {
      try? data.write(to: save.directPlanFile, options: .atomic)
    }
  }

  public enum StrokePhase: String { case down, move, up, cancel }

  public func cancelInput() throws {
    resetContact()
    guard canAim else { return }
    try disarmInput()
  }

  private func disarmInput() throws {
    meterNeedsDisarm = false
    // The session's plan-held frame disarms even a forward swing. Ease immediately back to aim.
    // Before a race's GO the engine answers without an aim: no swing to let down.
    struct Held: Decodable { let aim: Aim? }
    let held: Held = try read("frame", stamped(#"{"plan":true,"dt":0.001}"#))
    guard held.aim != nil else { return }
    let a: AimOutput = try read("frame", stamped(#"{"dt":0.016666666666666666}"#))
    aim(a.aim, camera: a.camera)
    if let d = a.dial { dial = d }
  }

  /// One display tick. Returns true only when the screen needs repainting.
  /// `budgetMs`: the engine's milliseconds for a throw in flight this frame
  /// (`Engine.sliceBudgetMs`; less where the frame's budget is shared, OnlinePitch).
  @discardableResult public func tick(_ delta: Double, budgetMs: Double? = nil) throws -> Bool {
    try restoreDirectPlan()
    let dt = min(max(delta, 0.00001), 0.05)
    lookTime += dt
    knockAge += dt
    var eased = false
    if cueShows {
      cueAge += dt
      if cueAge >= Pacing.cueShown { cue = nil; passCue = nil; settleCue = nil; togoCue = false; revision += 1; eased = true }
    }
    if freeCamera.easing {
      let was = freeCamera.moved
      eased = freeCamera.tick(dt)
      if was != freeCamera.moved { revision += 1 }
    }
    if flight != nil {
      // a throw being computed (engine 1.7.0): its next slice, then the picture so far; a
      // resignation waiting takes it once it has landed
      try playFlight(playbackCpu ? dt * Double(fastFactor) : dt, budgetMs: budgetMs ?? sliceBudgetMs)
      return true
    }
    if resignationWaits {
      try endResignation()
      return true
    }
    if playback != nil {
      // the computer's throw, against the computer, at the speed button's pace
      try play(playbackCpu ? dt * Double(fastFactor) : dt)
      return true
    }
    // the dust of the last throw settles while the next is aimed
    var settling = effects?.active == true
    if settling { effects?.tick(dt) }
    if burn(dt) { settling = true }
    let changed = try tickAim(dt)
    return changed || settling || eased
  }

  /// The Bomb Batons' fires and scorches, by real time.
  private var blasts = PowerBlasts()
  func clearBlasts() { blasts.clear() }
  private func burn(_ dt: Double) -> Bool {
    let burning = blasts.tick(dt)
    if dt > 0 { powered?.tick(dt) }
    scene.blasts = blasts.list.isEmpty ? nil : blasts.list
    let falling = marks?.tick(dt) == true
    if falling { scene.marks = marks }
    return burning || falling
  }
  /// Power's shields and boulder; `marked`: a Power view has been seen, so a boulder that
  /// appears now comes down.
  private var marks: PowerMarks?
  private var marked = false

  private func ageResult(_ dt: Double) -> Bool {
    guard result != nil else { return false }
    resultAge += dt
    guard resultAge >= Pacing.verdictShown else { return false }
    result = nil
    return true
  }

  /// Between two throws of a race. The race's own frame moves the aim, so only ARC's and
  /// TILT's slide is sent here; the last throw's words still go in their time, as in Kubb.
  func tickRace(_ dt: Double) throws {
    if ageResult(dt) { revision += 1 }
    _ = try applySlide()
  }

  private func tickAim(_ dt: Double) throws -> Bool {
    // the verdict's time runs on behind a mode's own words, as on the web
    let aged = ageResult(dt)
    if saying { return aged }
    var changed = try applySlide() || aged
    if swingSide(dt) { changed = true }
    if try applyStand() { changed = true }
    if held == nil && peekLeft > 0 { peekLeft = max(0, peekLeft - dt) }
    if standDrag == nil && standPeekLeft > 0 {
      standPeekLeft = max(0, standPeekLeft - dt)
      if standPeekLeft == 0 {
        revision += 1
        changed = true
      }
    }
    if try raiseHintTick(dt) { changed = true }
    // a watched raise: nothing else moves until it ends
    if try raiseShowTick(dt) || stoodShowTick(stoodFast ? dt * Double(fastFactor) : dt) { return true }
    if try autoRaiseTick(dt) { return true }
    guard acceptsInput || (need?.cpu == true && (runsComputer || swingsReplay)) else { return changed }
    guard handoff == nil, need == nil || need?.kind == "throw" || togoToThrow else { return changed }
    // Touch callbacks own this contact. Even a camera-easing frame without an arm
    // would be interpreted as a lift while the finger is still down.
    guard meterContact == nil else { return changed }
    let args: String
    var inputFrame = false
    let side = showsSide
    if !side, let sample = input.frame(after: dt) {
      args = sample
      inputFrame = canAim
    } else if (side && mix < 1) || (!side && mix > 0) || need?.cpu == true {
      // the computer's think and swing at 2x or 4x (engine 1.4.0; it throws the same)
      let fast = need?.cpu == true && fastFactor > 1 ? #","speed":\#(fastFactor)"# : ""
      args = #"{"dt":\#(dt),"plan":\#(side)\#(fast)}"#
    } else {
      return changed
    }
    _ = try applyAimFrame(args, inputFrame: inputFrame)
    return true
  }

  private func applyAimFrame(_ args: String, inputFrame: Bool) throws -> String? {
    // the computer's throws come through here too: only the player's own
    // carry verdicts and may change what the coach says next
    let own = need?.cpu != true
    // (engine 1.7.0) every frame may release: sliced, a release comes back at once with its
    // action, and the throw is computed a slice a frame from the next (Flight.swift)
    let text = try engine.call("frame", json: slices ? Engine.slicing(stamped(args), ms: sliceBudgetMs) : stamped(args))
    let railBefore = railAt
    // read before the answer's aim is taken: a release's answer already carries the next
    // throw's aim, and the coach judges the throw that was made
    let wasDrive = isDrive
    if let node = try? JSONNode.parse(text), node["inFlight"]?.bool == true, let action = node["action"] {
      struct Released: Decodable { let dial: DialState?, event: String? }
      let r = try decoder.decode(Released.self, from: Data(text.utf8))
      if let d = r.dial { dial = d }
      if inputFrame, let onFeedback {
        for cue in input.feedback(crossings: r.dial?.crossings ?? [], released: r.event == "release") { onFeedback(cue) }
      }
      try beginFlight(action.raw, own: own, drive: own && wasDrive, rail: railBefore)
      return r.event
    }
    let a = try decoder.decode(AimOutput.self, from: Data(text.utf8))
    aim(a.aim, camera: a.camera)
    // the release's aim already counts what the throw will fell: the header keeps the
    // count it had until the throw has played (the web's does)
    if a.recording != nil { railAt = railBefore }
    if let d = a.dial { dial = d }
    if inputFrame, let onFeedback {
      for cue in input.feedback(crossings: a.dial?.crossings ?? [], released: a.event == "release") {
        onFeedback(cue)
      }
    }
    if let recording = a.recording {
      try beginPlayback(recording, local: own, drive: own && wasDrive)
      if let action = try JSONNode.parse(text)["action"] { try committed(action.raw) }
    } else if need?.kind == "togo", let action = try JSONNode.parse(text)["action"]
    {
      // a baton to go with the other team's still to come (engine 1.4.0): sent at once,
      // and nothing of it shows; the recording comes with the second baton
      resetContact()
      try committed(action.raw)
      try adopt(read("view"))
    } else if need?.kind == "togo", let sealed = onlineSealed,
      let held = try JSONNode.parse(text)["held"], held.kind == .object
    {
      // a blind baton to go (engine 1.5.0): the release holds it; sealed with a fresh salt
      // from the system's secure random source, its commitment goes now and its reveal
      // once every side has committed. Nothing of it shows, as before.
      resetContact()
      let out = try JSONNode.parse(
        engine.call("togoSeal", json: JS.object([("salt", .string(try TogoSalt.fresh()))]).ascii))
      guard out["ok"]?.bool == true, let commit = out["action"], let reveal = out["reveal"] else {
        throw PitchError("seal", out["why"]?.string ?? "")
      }
      try sealed(commit.raw, reveal.raw)
      try adopt(read("view"))
    }
    return a.event
  }

  /// `local`: the throw was made on this device (its verdicts are the player's). `drive`:
  /// it was a drive, read by the caller before the release's answer replaced the aim (a
  /// drive's SHORT verdict is coached).
  func beginPlayback(_ recording: Recording, local: Bool = false, drive: Bool = false) throws {
    playbackLocal = local
    playbackCpu = !local && need?.cpu == true && soloComputer
    playbackDrive = drive
    plan = false
    openPlate = nil
    endSlide()
    endStand()
    resetContact()
    var p = Playback(recording, rings: effects?.rings == true, floor: scene.surface)
    if let f = landing, f.shows {
      // the throw was drawn while it was computed: its playback goes on from there (a knock
      // or a burst whose moment has already been shown starts now)
      p.nextTime = min(f.t, recording.duration)
      p.realTime = f.realTime
      p.lastShown = f.lastShown
      p.heldEnd = f.heldEnd
      landing = nil
    }
    playback = p
    effects?.watch(recording)
    blasts.watch(recording)
    if powered == nil { powered = need?.variant?.power?.armed.map { PowerFlight(move: $0, ids: recording.projectileIds) } }
    result = nil
    scene.arc = nil
    scene.marker = nil
    scene.thrower = nil
    try play(0)
  }

  public func skipPlayback() throws {
    // a throw still being computed is completed first, then skipped as a playback is
    try finishFlight()
    guard let p = playback else { return }
    cancelFeedback?()
    // a throw already at rest was counted as it landed
    if !p.finished || result == nil { land(p.recording) }
    // a bomb skipped over still goes off
    if let blast = p.recording.result.blast {
      blasts.observe(scene.wide ? scene.items : p.pieces(at: blast.t), blast.t, turned: scene.neighboursTurned)
    }
    bursts = []
    playback = nil
    playedOut()
    effects?.clear()
    // the engine's own raises before the next throw are still watched (the web's skip
    // runs on to its endPlayback)
    let view: ViewOutput = try read("view")
    stoodFast = soloComputer && (playbackCpu || view.need.cpu == true)
    if !beginStoodShow(view: view) { try adopt(view) }
  }

  /// Show the scene `id` (SceneID.shown: an unknown one is the day): its effects
  /// are made again when the scene or Reduce Motion changes, so a throw never
  /// carries the last scene's dust.
  public func useLook(_ id: String, reduced: Bool) {
    reduceMotion = reduced
    let shown = SceneID.shown(id)
    if effects?.look == shown && effects?.reduced == reduced { return }
    if effects == nil && shown == "day" { return }
    effects = SceneEffects(look: shown, reduced: reduced)
  }

  /// A throw come to rest: its verdict shown, and counted once (`landings`).
  public var handCounts: HandMilestones?
  /// The lane whose throw a race's replay is playing (SoloReplay).
  @ObservationIgnored var replayLane: String?
  private var trackingHand: Int?

  private func land(_ recording: Recording) {
    result = shownResult(recording.result)
    result?.thrownHere = playbackLocal
    result?.contact = recording.timeline.firstContact.map { CGPoint(x: $0.x, y: $0.y) }
    resultAge = 0
    noteOwnResult()
    if let trackingHand, playbackLocal { handCounts?.landed(trackingHand, result: recording.result) }
    trackingHand = nil
    landings += 1
    settled += 1
  }

  /// A recording's verdict as this board shows it: a throw to go's carries the teams'
  /// names and the viewer's side (TogoWords: "YOU THROW FIRST").
  func shownResult(_ r: ThrowResult?) -> ThrowResult? {
    guard var r, r.togo == true else { return r }
    // each side's thrower by their own name, not their team's (a team of several throws
    // one baton to go each round): "Mighty Maple 0.42 m · Lucky Larch 1.00 m"
    var names = need?.teams ?? [:]
    for (side, p) in togoThrowers where !p.name.isEmpty { names[side] = p.name }
    r.togoTeams = names.isEmpty ? nil : shownTogo(names)
    r.togoViewer = watching ? nil : playerSide()
    return r
  }

  private func noteOwnResult() {
    guard playbackLocal else { return }
    coachSlow = result?.slowFlick ?? false
    coachShort = Coach.shortDrive(power: result?.verdicts?.power, drive: playbackDrive)
  }

  /// A replayed race's throw is drawn in the lane that made it: without a lane the engine shows
  /// the player's own (its docs/CLIENTS.md, 4.0.3).
  private func shownArgs(_ t: Double) -> String {
    guard let lane = replayLane else { return #"{"t":\#(t)}"# }
    return JS.object([("t", .number(t)), ("lane", .string(lane))]).ascii
  }

  private func play(_ dt: Double) throws {
    guard var p = playback else { return }
    // your own throw in a race: no slow motion and no rest (Pacing.raceRate)
    let race = playbackLocal && replayLane == nil && need?.variant?.race != nil
    // a throw is never watched from the side view
    sideSwing = 0
    if !p.finished {
      let t = min(p.nextTime, p.recording.duration)
      let shown: Shown = try read("showAt", shownArgs(t))
      // the wide view's pieces come un-turned from the engine, and the side view's turned
      // into the player's frame; the recording's own are in the thrower's frame
      scene.items = scene.wide || sideViewOn ? (shown.items ?? p.pieces(at: t)) : p.pieces(at: t)
      // a piece turning faster than the frames can show is drawn as a spin (Spin.swift),
      // from its pose the frame before
      scene.projectileIds = shown.projectileIds ?? p.recording.projectileIds
      scene.spins = SpinTune.spins(from: p.lastShown, to: scene.items)
      p.lastShown = Dictionary(scene.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
      effects?.observe(scene.items, t)
      blasts.observe(scene.items, t, turned: scene.neighboursTurned)
      // (a bomb gone off has spent its fuse)
      if let blast = p.recording.result.blast, t >= blast.t { powered = nil }
      powered?.observe(scene.items)
      slow = !race && shown.speed < 0.99
      // the other side's throw from the player's end (engine 1.4.1) follows the projectile;
      // Reduce Motion holds its first frame's camera, which frames the whole throw
      if reduceMotion, shown.camera.kind == "end" {
        if p.heldEnd == nil { p.heldEnd = shown.camera }
        camera = p.heldEnd ?? shown.camera
      } else {
        camera = shown.camera
      }
      dial = shown.dial
      while p.nextCue < p.feedback.count && p.feedback[p.nextCue].time <= t {
        if p.feedback[p.nextCue].cue.sound != nil { knockAge = 0 }
        onFeedback?(p.feedback[p.nextCue].cue)
        p.nextCue += 1
      }
      for i in p.starts.indices
      where p.starts[i] == nil && t >= p.recording.timeline.bursts[i].start {
        p.starts[i] = p.realTime
        let b = p.recording.timeline.bursts[i]
        if b.kind == "king", b.takenBack != true, p.recording.result.togo != true { kingMoments += 1 }
      }
      if shown.done {
        p.finished = true
        land(p.recording)
      }
      let rate = race ? Pacing.raceRate(t, contact: p.recording.timeline.firstContact?.t) : shown.speed
      p.nextTime = min(p.recording.duration, t + dt * rate)
    } else {
      p.rest += dt
      // the verdict's time runs from the throw coming to rest (Pacing.verdictShown)
      resultAge += dt
      effects?.tick(dt)
      // between throws nothing spins
      if scene.spins != nil { scene.spins = nil }
    }
    bursts = p.starts.enumerated().compactMap { i, start in
      guard let start else { return nil }
      let b = p.recording.timeline.bursts[i]
      let age = p.realTime - start
      guard age < (b.kind == "double" ? 0.7 : 0.6) else { return nil }
      return HitBurst(
        kind: b.kind, age: age, anchor: b.anchor.vector, focusX: scene.focusX, wide: scene.wide, anchorY: scene.farFrameY,
        room: scene.railRoom, board: scene.park == nil ? nil : scene.underBoard)
    }
    p.realTime += dt
    _ = burn(dt)
    if race ? p.finished : p.rest >= Pacing.restAfterThrow && bursts.isEmpty {
      playback = nil
      playedOut()
      // kubbs the engine stood up and placed after this throw (the computer's raises, a
      // match raising automatically, a punishment kubb) are watched first, from the
      // engine's own list (AutoRaise.swift, engine 0.16.0's `setup.settled`)
      let view: ViewOutput = try read("view")
      stoodFast = soloComputer && (playbackCpu || view.need.cpu == true)
      if !beginStoodShow(view: view) { try adopt(view) }
    } else {
      playback = p
    }
  }
}

// MARK: - Sliced throws (engine 1.7.0, Flight.swift)

extension PitchSession {
  /// This board's release, sliced: the throw plays from its pending recording while it is
  /// computed (a baton to go shows nothing, as before); its action is held until it is
  /// complete, then committed as an unsliced release's is at once.
  func beginFlight(_ action: JSONText, own: Bool, drive: Bool, rail: String?) throws {
    let togo = need?.kind == "togo"
    playbackLocal = own
    playbackCpu = !own && need?.cpu == true && soloComputer
    playbackDrive = drive
    plan = false
    openPlate = nil
    endSlide()
    endStand()
    resetContact()
    result = nil
    try startFlight(.release(action: action, own: own, drive: drive, rail: rail), shows: !togo)
  }

  /// A job begun on this session's engine (its first slice already run by the call that
  /// made it): drawn from the next frame on, or waited for when it shows nothing.
  func startFlight(_ job: Flight.Job, shows: Bool) throws {
    flight = Flight(job: job, shows: shows)
    // the aim's marks go, as at a playback's start
    scene.arc = nil
    scene.marker = nil
    scene.thrower = nil
    if shows { try drawFlight(0) }
    revision += 1
  }

  /// One frame of the job in flight: its next slice, then the picture so far; or, once
  /// the answer is complete, the throw landed.
  func playFlight(_ dt: Double, budgetMs: Double) throws {
    guard flight != nil else { return }
    let text = try engine.call("advance", json: Engine.budget(budgetMs))
    let node = try JSONNode.parse(text)
    if node["inFlight"]?.bool == true {
      try drawFlight(dt)
    } else {
      try land(text, node)
    }
  }

  /// The job in flight completed now, with no budget, as its last slice would: the app
  /// going to the background, the match closing or moving, a skip or a resignation. Its
  /// action is committed (and the match saved) as at any landing. Nothing in flight: nothing.
  public func finishFlight() throws {
    // a landing may start the next job (a resignation's next computer turn): each to its end
    for _ in 0..<200 where flight != nil {
      let text = try engine.call("finish")
      try land(text, JSONNode.parse(text))
    }
  }

  /// The job in flight let go without landing, where what comes next replaces the match
  /// anyway (OnlinePitch's restore to the pitch's state): completed in the engine, so its
  /// Lua state takes calls again, and nothing of it shown or committed here.
  public func dropFlight() {
    guard flight != nil else { return }
    _ = try? engine.call("finish")
    flight = nil
    landing = nil
    powered = nil
  }

  /// The complete answer of the job in flight: what the unsliced call would have returned.
  private func land(_ text: String, _ node: JSONNode) throws {
    guard let f = flight else { return }
    flight = nil
    if let figures = node["flight"], let fig = try? decoder.decode(FlightFigures.self, from: Data(figures.raw.text.utf8)) {
      lastFlight = fig
    }
    // the job went with its session (a restore elsewhere): nothing to land
    guard node["idle"]?.bool != true else { return }
    landing = f
    defer { landing = nil }
    switch f.job {
    case .release(let action, let own, let drive, let rail):
      let a = try decoder.decode(AimOutput.self, from: Data(text.utf8))
      aim(a.aim, camera: a.camera)
      if let d = a.dial { dial = d }
      if let recording = a.recording {
        // the header keeps the count it had until the throw has played (as at a release)
        railAt = rail
        try beginPlayback(recording, local: own, drive: drive)
        try committed(action)
      } else {
        // a baton to go with the other team's still to come: in now, nothing of it shows
        try committed(action)
        try adopt(read("view"))
      }
    case .cpuPlay:
      try cpuPlayed(text)
      try adopt(read("view"))
    case .resign:
      // the computer's turn made: the resignation goes on, or (none made) it ends here
      if try cpuPlayed(text) { try resignOn() } else { try adopt(read("view")) }
    case .apply(let done):
      try done(text)
    }
  }

  /// The pending recording drawn at the flight's shown time, which moves on by `dt` at the
  /// throw's own pace but never past what the engine has computed (it holds there, or
  /// keeps the last picture while nothing is drawable).
  private func drawFlight(_ dt: Double) throws {
    guard var f = flight, f.shows else { return }
    sideSwing = 0
    let shown: FlightShown = try read("showAt", shownArgs(f.t))
    if shown.pending != true, let items = shown.items {
      scene.items = items
      scene.projectileIds = shown.projectileIds
      scene.spins = SpinTune.spins(from: f.lastShown, to: items)
      f.lastShown = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
      if powered == nil, let move = need?.variant?.power?.armed, let ids = shown.projectileIds {
        powered = PowerFlight(move: move, ids: ids)
      }
      powered?.observe(items)
      if let c = shown.camera {
        // Reduce Motion holds the first frame's end camera, as a playback does
        if reduceMotion, c.kind == "end" {
          if f.heldEnd == nil { f.heldEnd = c }
          camera = f.heldEnd ?? c
        } else {
          camera = c
        }
      }
      if let d = shown.dial { dial = d }
      let speed = shown.speed ?? 1
      slow = speed < 0.99
      let at = shown.t ?? f.t
      f.t = min(shown.computed ?? at, at + dt * speed)
    }
    f.realTime += dt
    flight = f
  }

  /// `cpuPlay`'s complete answer: every action it made into the trail and the save. False
  /// when it made none.
  @discardableResult func cpuPlayed(_ text: String) throws -> Bool {
    let steps = try JSONNode.parse(text)["steps"]?.items ?? []
    var made: [(action: JSONText, hash: String?)] = []
    for st in steps { if let a = st["a"] { made.append((a.raw, st["h"]?.string)) } }
    try committedSteps(made)
    // the turn's actions settled at once, never landing here: the bots' emotes ask about them
    if !made.isEmpty { settled += 1 }
    return !made.isEmpty
  }
}

extension PitchSession {
  /// Skips the rest of the computer's turn (the engine's `cpuPlay`): every throw it still
  /// has, and the raises between them, made at once and kept as the watched ones would be
  /// (each action into the trail and the save, with the hash after it), then the person's
  /// need. A throw already playing ends where it rests.
  public func skipComputer() throws {
    // a SKIP already being computed takes no second; a throw in flight is completed first
    if let f = flight {
      switch f.job {
      case .cpuPlay, .resign: return
      default: break
      }
    }
    try finishFlight()
    guard computerTurn else { return }
    cancelFeedback?()
    resetContact()
    bursts = []
    playback = nil
    playbackCpu = false
    stoodShow = nil
    stoodFast = false
    effects?.clear()
    result = nil
    let now: MatchNeed = try read("need")
    if now.kind == "throw" && now.cpu == true {
      // (engine 1.7.0) the rest of the turn computed a slice a frame; the pitch stands
      // where it is until it is all made (Flight.swift)
      let args = stamped(#"{"recordings":false}"#)
      let text = try engine.call("cpuPlay", json: slices ? Engine.slicing(args, ms: sliceBudgetMs) : args)
      if (try? JSONNode.parse(text))?["inFlight"]?.bool == true {
        return try startFlight(.cpuPlay, shows: false)
      }
      try cpuPlayed(text)
    }
    try adopt(read("view"))
  }

  /// A resignation against the computer that is still to take (the engine takes one only on
  /// the side's own turn, session.lua `resignPending`) with something between it and that
  /// turn the person would otherwise watch or make: a throw playing, a raise watched, the
  /// computer to throw, or this side's own raise or punishment kubb.
  var resignationWaits: Bool {
    guard soloComputer, let n = need, n.kind != "over", n.resignPending != nil else { return false }
    return playing || raiseShowing || n.kind == "raise" || n.kind == "punish" || (n.kind == "throw" && n.cpu == true)
  }

  /// RESIGN in a match against the computer ends it at once (the owner, 2026-11-27: "they
  /// should not have to watch the computer play out its turn"). Nothing more is watched or
  /// heard: the throw playing, a watched raise and the verdict go. The engine holds a
  /// resignation until the side is attacking again, so what stands between is made now
  /// with no frames, every action into the trail and the save with the hash after it, as a
  /// watched turn would make them: the computer's throws as SKIP makes them (`cpuPlay`),
  /// this side's raises by the engine's advice (AUTO's `raise`) and a punishment kubb on
  /// the engine's own spot (the need's `cursor`). Then the winner card.
  func endResignation() throws {
    // a throw in flight completes first (its action is the match's before the resignation)
    try finishFlight()
    cancelFeedback?()
    resetContact()
    bursts = []
    playback = nil
    playbackCpu = false
    playedOut()
    raiseShow = nil
    raiseCatchUp = 0
    stoodShow = nil
    stoodFast = false
    effects?.clear()
    result = nil
    plan = false
    openPlate = nil
    endSlide()
    endStand()
    resetRaiseTouch()
    try resignOn()
  }

  /// The rest of a resignation against the computer from where the match stands: each
  /// computer turn (engine 1.7.0: computed a slice a frame, `Flight.Job.resign`, the pitch
  /// standing still meanwhile; its landing comes back here), each of this side's raises and
  /// punishment kubbs, until the engine takes the resignation; then the winner card.
  func resignOn() throws {
    // each pass makes at least one action or stops; a match has far fewer than this
    for _ in 0..<200 {
      let n: MatchNeed = try read("need")
      guard n.kind != "over", n.resignPending != nil else { break }
      if n.kind == "throw" && n.cpu == true {
        let args = stamped(#"{"recordings":false}"#)
        let text = try engine.call("cpuPlay", json: slices ? Engine.slicing(args, ms: sliceBudgetMs) : args)
        if (try? JSONNode.parse(text))?["inFlight"]?.bool == true {
          return try startFlight(.resign, shows: false)
        }
        guard try cpuPlayed(text) else { break }
      } else if n.kind == "raise" || n.kind == "punish" {
        let action: String
        if n.kind == "raise" {
          action = stamped(#"{"type":"raise"}"#)
        } else {
          guard let c = n.cursor else { break }
          let frame = n.frame.map { #","frame":"\#($0)""# } ?? ""
          action = stamped(#"{"type":"punish","x":\#(c.x),"y":\#(c.y)\#(frame)}"#)
        }
        let r: PlacementCheck = try read("apply", action)
        guard r.ok else { break }
        try committed(JSONText(action))
      } else {
        break
      }
    }
    try adopt(read("view"))
  }
}
