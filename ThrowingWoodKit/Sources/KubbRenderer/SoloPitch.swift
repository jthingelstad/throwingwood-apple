import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch

extension PitchSession {
  /// A new practice pitch in `scene` (the practice menu's Scene: the engine keeps it from
  /// the start and has no setter, so a new scene is a new practice, as on the web), on
  /// `surface` where the scene allows it, else the scene's own (engine 0.14: the scene
  /// decides). The scene is always sent (the engine's client guide); an id the engine
  /// does not list is Park.
  ///
  /// `throw` is the person's throw (Easy, Standard or Hard, engine 1.3, `ThrowChoice`): on
  /// an engine that knows it (`options.throwLevels`), and never Standard, the engine's own.
  public func practice(scene: String? = nil, surface: Surface = .grass, throw level: String? = nil) throws {
    // a throw still being computed lands first, its action kept as at any landing
    try finishFlight()
    try useEngine(minor: nil)  // practice is always on the newest
    resetPresentation()
    trail = ReportTrail()
    need = nil
    save = nil
    trailKept = false
    trailComplete = false
    practiceThrow = sentThrow(level)
    let look = options.takesScene ? (scene.flatMap { options.cards[$0] != nil ? $0 : nil } ?? "day") : nil
    try adopt(
      read(
        "new",
        #"{"mode":"practice","surface":"\#(surface.rawValue)""#
          + (look.map { #","scene":"\#($0)""# } ?? "")
          + (sentThrow(level).map { #","throw":"\#($0)""# } ?? "") + "}"))
  }

  /// The person's throw as an entry or a practice carries it: only on an engine that has
  /// throw levels, and never Standard (absent is the engine's Standard).
  func sentThrow(_ level: String?) -> String? {
    options.throwLevels.contains(level ?? "") ? ThrowChoice.sent(level) : nil
  }
  /// What a practice started now with `level` would carry (nil for Standard).
  public func sentThrowLevel(_ level: String?) -> String? { sentThrow(level) }

  /// `selections["computer"]` is the computer's level, the set-up's per-game choice: the
  /// match's `computer` option (on an engine before 0.9 it would go on the computer's
  /// player entry). The person's entry carries their throw (engine 1.3: Easy or Hard, the
  /// width of the meter's bars; Standard goes as nothing), `ThrowChoice`.
  /// `seed`: a test's fixed pitch (nil: a random one, as a player's match always has).
  /// `lineup`: the Backyard's teams (3.0 polish, the web's `matchTeams`): 1 v 1 (or nil)
  /// is the match against the computer as it always was; bigger sides seat each bot as a
  /// computer player on its team, you first on Team A, and leave the team names to the
  /// engine.
  public func startSolo(
    name: String, selections chosen: [String: String], throw level: String? = nil, save: MatchSave?,
    lineup: Backyard? = nil, seed: Int? = nil
  ) throws {
    // the set is the scene's (the card has no Kubbs row): never one kept from before
    let selections = options.starting(chosen)
    // the device's name, a generated one (PlayerName), or (3.0) a signed-in player's typed
    // profile name in the engine's shape (the web's playedName); anything else is never a name
    let typed = names.typed(.player, name)
    let player =
      names.valid(.player, name).ok || (typed.ok && typed.text == name)
      ? name : ((try? names.roll(.player))?.text ?? Names.playerDefault(1))
    let computer = lineup?.computer ?? selections["computer"] ?? options.defaults["computer"]!
    // the start on the device's clock with its UTC offset, which every stamp is on
    let start = try JSONSerialization.jsonObject(with: Data(MatchClock.start(clockNow()).ascii.utf8))
    var setup: [String: Any] = selections.filter { options.rows.map(\.id).contains($0.key) }
    var cpu: [String: Any] = ["name": "Computer"]
    var person: [String: Any] = ["name": player]
    if let t = sentThrow(level) { person["throw"] = t }
    if !options.takesComputer {
      setup["computer"] = nil
      cpu["level"] = computer
    } else {
      setup["computer"] = computer
    }
    var teams: [String: Any] = [
      "A": ["name": player, "players": [person]],
      "B": ["name": "Computer", "players": [cpu]],
    ]
    var side: String? = "B"
    if let lineup, !lineup.isOneOnOne {
      var you: [(String, JS)] = [("name", .string(player))]
      if let t = sentThrow(level) { you.append(("throw", .string(t))) }
      let made = lineup.teams(you: .object(you))
      teams = try JSONSerialization.jsonObject(with: Data(made.teams.json.text.utf8)) as? [String: Any] ?? teams
      side = made.cpu
    }
    setup.merge([
      "mode": "match", "first": "A", "seed": seed ?? Int.random(in: 0..<2_147_483_648),
      "teams": teams, "start": start,
    ]) { _, new in new }
    setup["cpu"] = side
    // Kubb Stacking (engine 3.3.0, kubb-engine docs/CLIENTS.md): `stacking: true` when the
    // card turned it on, nothing when off, so a match without it is the match it always was
    setup["stacking"] = setup["stacking"] as? String == "on" ? true : nil
    // both throw to go at once, on a count (engine 4.3, TogoCount.swift)
    if setup["togo"] as? String != "off" { setup["togoTogether"] = true }
    let data = try JSONSerialization.data(withJSONObject: setup)
    try useEngine(minor: nil)  // a new match is always on the newest
    try openMatch("new", json: String(decoding: data, as: UTF8.self), save: save)
    try checkpoint()
  }

  /// The Park menu can display a drill, a demonstration or another match.
  /// Decide whether to continue from the saved match itself.
  public func resumeOrStartSolo(name: String, selections: [String: String], save: MatchSave) throws {
    try finishFlight()
    if let snapshot = try save.read() {
      try restore(snapshot, save: save)
      if need?.kind != "over" { return }
    }
    try startSolo(name: name, selections: selections, save: save)
  }

  /// Puts a kept match back on the pitch, on its own engine. `engine` (a version, or its
  /// major.minor) wins when the caller knows it (a shared match's kept replay). Otherwise
  /// the engine the save's own files name (`MatchSave.engineNamed(for:)`: the kept
  /// trail's, then the finished-match file's, each only when it holds the save's hash).
  /// A match named on an engine this build does not carry is never guessed at: it throws
  /// `OldMatch`, changing nothing, and the caller says it can no longer be replayed
  /// (VersionWords.oldMatch; docs/ENGINES.md). A save nothing names (written
  /// before the trail) plays on the newest, as it always did. This is the plain door, for
  /// the device's own kept match (which may hold typed names from before generated names,
  /// seen only by its owner) and fixtures; a match someone else sent goes through
  /// `restoreFromOutside`.
  public func restore(_ snapshot: String, save: MatchSave?, engine: String? = nil) throws {
    let named = engine ?? save?.engineNamed(for: snapshot) ?? Self.engineOf(snapshot)
    let mm = Engine.majorMinor(named)
    if let mm, !catalog.carried.contains(mm) { throw OldMatch(engine: mm) }
    try useEngine(minor: mm)
    try openMatch("restore", json: snapshot, save: save)
  }

  /// The engine a snapshot nothing else names was made on (engine 1.5.0: a snapshot names
  /// its own, `engine.match`). One that names none was made by engine 1.4 or older, which
  /// no carried engine restores: "1.4", an old match (`OldMatch`). Nil when the snapshot is
  /// not JSON.
  /// Whether a kept snapshot is a Kid match (the session keeps `opts.rules = "kid"` in it
  /// only then). Kid mode is gone from the apps (Jamie, 2026-12-09: "remove kid mode from
  /// throwing wood entirely"), so the device's own kept Kid match, one a 2.0 app made on
  /// engine 1.13 or a 2.1.0 test build made, is never carried on: PLAY THE COMPUTER opens
  /// the options card and the next match replaces it.
  public nonisolated static func isKidMatch(_ snapshot: String) -> Bool {
    guard let snap = try? JSONNode.parse(snapshot), snap.kind == .object else { return false }
    return snap["opts"]?["rules"]?.string == "kid"
  }

  nonisolated static func engineOf(_ snapshot: String) -> String? {
    guard let snap = try? JSONNode.parse(snapshot), snap.kind == .object else { return nil }
    if let mm = snap["engine"]?["match"]?.string { return mm }
    // made by 1.4 or older: an old match
    return "1.4"
  }

  /// A match someone else sent (a sealed pitch's kept replay) put on the pitch, on its own
  /// engine, only when the engine allows every name and sentence in it: the whole kept
  /// replay through `names.check({ replay })` when it is at hand, and the snapshot through
  /// `restore`'s strict door either way, refused before anything changes. Throws
  /// `OldMatch` for an engine this build lacks and `BadNamesMatch` for a name the game did
  /// not make (NameWords.badMatch). The device's own kept match uses `restore`.
  public func restoreFromOutside(_ snapshot: String, replay: JSONText?, engine: String?) throws {
    let mm = Engine.majorMinor(engine ?? Self.engineOf(snapshot))
    if let mm, !catalog.carried.contains(mm) { throw OldMatch(engine: mm) }
    let selected = try matchEngine(mm ?? catalog.newest)
    if let refusal = SceneUnavailable.inSnapshot(snapshot, on: selected) { throw refusal }
    let matchNames = Names(engine: selected)
    if let replay, !matchNames.check(replay: replay).allowed { throw BadNamesMatch() }
    guard matchNames.check(snap: snapshot).allowed else { throw BadNamesMatch() }
    try useEngine(minor: mm)
    do {
      try openMatch("restore", json: Names.checkedRestore(snapshot, strict: true), save: nil)
    } catch EngineError.call(_, let message) where message.contains("names not allowed") {
      throw BadNamesMatch()
    }
  }

  func openMatch(_ method: String, json: String, save: MatchSave?) throws {
    try finishFlight()  // the match before keeps its last action
    let view: ViewOutput = try read(method, json)
    _ = try engine.call("setControl", json: #"{"sides":["A"],"cpu":true}"#)
    resetPresentation()
    autoRaise = AutoRaise()
    trail = ReportTrail(snapshot: try engine.call("snapshot"))
    self.save = save
    need = view.need
    keepTrail(resuming: method == "restore")
    if method == "restore", let save { restoreLocalDirectPlan(save) }
    try adopt(read("view"))
  }

  /// The replay trail on disk (SoloTrail.swift). A restore picks up the trail that lines
  /// up with the save; without one the match plays on, its trail starting here and
  /// marked incomplete. Nothing about the trail ever stops play.
  func keepTrail(resuming: Bool) {
    trailKept = false
    trailComplete = false
    guard let save, let start = trail.start, let hash = try? engine.hash() else { return }
    if resuming, let kept = save.resumeTrail(hash: hash, engine: engine.engineVersion) {
      trailKept = true
      trailComplete = kept.complete
      // killed between the last save and keeping the finished match
      if need?.kind == "over" { finishTrail() }
      return
    }
    // a finished match's save (the app closed on the winner card): its trail is kept
    guard need?.kind != "over" else { return }
    do {
      try save.beginTrail(start: start, hash: hash, engine: engine.engineVersion, complete: !resuming)
      trailKept = true
      trailComplete = !resuming
    } catch {}
  }

  func finishTrail() {
    guard trailKept, let save else { return }
    trailKept = false
    guard let n: MatchNeed = try? read("need"), n.kind == "over", let winner = n.winner?.winner
    else { return }
    try? save.finishTrail(winner: winner)
  }

  func checkpoint() throws {
    if let save {
      try save.write(engine.call("snapshot"))
      keepLocalDirectPlan(save)
    }
  }

  func committed(_ action: JSONText) throws {
    if let onlineAction {
      try onlineAction(action)
    } else {
      let snapshot = need != nil ? try engine.call("snapshot") : nil
      trail.append(action, snapshot: snapshot)
      if let save, let snapshot {
        // the trail first: a save it has not caught up with could never be replayed
        if trailKept {
          do {
            try save.appendTrail(action, hash: engine.hash())
          } catch { trailKept = false }
        }
        try save.write(snapshot)
        keepLocalDirectPlan(save)
        if trailKept, (try? JSONNode.parse(engine.call("need"))["kind"]?.string) == "over" {
          finishTrail()
        }
      }
    }
  }

  public func dismissHandoff() {
    handoff = nil
    cue = nil
    (passCue, settleCue) = (nil, nil)
    revision += 1
  }
  public func sheet() throws -> ScoreSheet { try read("sheet") }

  public func togglePlan() throws {
    guard canAim else { return }
    try cancelInput()
    plan.toggle()
    openPlate = plan ? .arc : nil
    revision += 1
  }

  /// A tap on a tray plate (TrayLayout.swift): opens it, closing any other (one at a
  /// time), or closes it if it is the one open. ARC open shows the side view until it
  /// closes; TILT and STAND open show their controls large. `nil` closes whatever is
  /// open (a tap outside it).
  public func tapPlate(_ p: TrayPlate?) throws {
    let next = p == openPlate ? nil : p
    if next != nil && !canAim { return }
    if next != nil { verdictAway() }
    if next == openPlate { return }
    // a slide that ended (a quick swipe on a closed plate lifts and closes it before the
    // next frame) still sends where the finger let go
    if openPlate == .tilt || openPlate == .arc, held == nil, pendingSlide != nil {
      _ = try applySlide()
    }
    if plan != (next == .arc) {
      try cancelInput()
      plan = next == .arc
    }
    if openPlate == .tilt || openPlate == .arc { cancelSlide() }
    if openPlate == .stand { stand(fx: 0, fy: 0, phase: .cancel) }
    openPlate = next
    revision += 1
  }

  public func beginDial() {
    plan = false
    openPlate = nil
    revision += 1
  }

  /// A local match that can be resumed from this device, including its winner card.
  public var hasSoloSave: Bool { save != nil }

  public func resign() throws {
    // a throw in flight completes first: the engine takes no action until it has
    try finishFlight()
    guard need != nil, need?.kind != "over" else { return }
    let action = JSONText(stamped(need?.variant == nil
      ? #"{"type":"resign","side":"A"}"#
      : #"{"type":"resign","side":"A","now":true}"#))
    let r: PlacementCheck = try read("apply", action.text)
    guard r.ok else { return }
    // against the computer the match ends now, whatever is playing (endResignation)
    if soloComputer {
      try committed(action)
      return try endResignation()
    }
    if !playing { try adopt(read("view")) }
    try committed(action)
  }

  public func stancePoint(in size: CGSize) -> CGPoint? {
    let p = scene.projection(size, shownCamera)
    return scene.thrower.flatMap { p.project(p.surfacePoint($0.point)) }
  }

  public func stance(at point: CGPoint, size: CGSize) throws {
    guard canAim, let g = scene.projection(size, shownCamera).ground(point) else { return }
    try replan("setStance", #"{"x":\#(g.x),"y":\#(g.y)}"#)
  }

  public func adjustPlan(arc: Bool, step: Int) throws {
    guard canAim else { return }
    try replan(arc ? "stepArc" : "stepSide", #"{"step":\#(step)}"#)
  }

  /// Raises the kubb on an end, or by the engine's choice. False when refused.
  @discardableResult public func raise(end: Int? = nil) throws -> Bool {
    guard acceptsInput, let n = raiseNeed, n.kind == "raise" else { return false }
    if let end {
      guard n.ends?.contains(where: { $0.which == end && $0.ok != false }) == true,
        let index = n.choices?.firstIndex(where: { $0.which == end })
      else { return false }
      if n.lying != nil, let id = n.kubb {
        // engine 1.4.0: the raise names its kubb and the end (`End.which`), any order
        if try applyPlacement(#"{"type":"raise","kubb":"\#(id)","which":\#(end)}"#) { return true }
        // a kubb a team-mate raised first: drawn again from the need as it is now
        if placement?.why == "not lying" {
          raisePicked = nil
          placement = nil
          try adopt(read("view"))
        }
        return false
      }
      return try applyPlacement(#"{"type":"raise","choice":\#(index+1)}"#)
    } else {
      return try applyPlacement(#"{"type":"raise"}"#)
    }
  }

  public func movePunishment(to point: CGPoint, size: CGSize) throws {
    guard let g = scene.projection(size, camera).ground(point) else { return }
    if let place = placeAsked { return try slide(to: place.onLine(g.x)) }
    try moveCursor(x: g.x, y: g.y)
  }

  /// The kubb a mode asks to be put down by hand, on the line it names.
  var placeAsked: ModePlace? {
    guard need?.kind == "variant", let place = need?.variant?.baseball?.place, !place.free.isEmpty else { return nil }
    return place
  }

  private func slide(to spot: ModePlace.Spot) throws {
    guard acceptsInput else { return }
    cursor = GroundMark(x: spot.x, y: spot.y)
    try settleScene()
    revision += 1
  }

  public func nudgePunishment(by delta: CGVector) throws {
    guard need?.kind == "punish" || placeAsked != nil, let cursor else { return }
    let d = AimDrag.groundDelta(delta, camera: camera)
    if let place = placeAsked {
      guard d.x != 0 else { return }
      return try slide(to: place.onLine(cursor.x + d.x, from: cursor.x))
    }
    try moveCursor(x: cursor.x + d.x, y: cursor.y + d.y)
  }

  private func moveCursor(x: Double, y: Double) throws {
    guard acceptsInput, let b = need?.bounds else { return }
    cursor = GroundMark(x: max(b.xMin, min(b.xMax, x)), y: max(b.yMin, min(b.yMax, y)))
    try settleScene()
    revision += 1
  }

  public func placePunishment() throws {
    guard acceptsInput, need?.kind == "punish", placement?.ok == true, let c = cursor else {
      return
    }
    let frame = need?.frame.map { #","frame":"\#($0)""# } ?? ""
    try applyPlacement(#"{"type":"punish","x":\#(c.x),"y":\#(c.y)\#(frame)}"#)
  }

  @discardableResult private func applyPlacement(_ unstamped: String) throws -> Bool {
    let json = stamped(unstamped)
    let response: PlacementCheck = try read("apply", json)
    guard response.ok else {
      placement = response
      revision += 1
      return false
    }
    try committed(JSONText(json))
    try adopt(read("view"))
    return true
  }
}
