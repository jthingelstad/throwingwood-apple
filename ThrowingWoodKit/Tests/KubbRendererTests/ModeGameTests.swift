import Foundation
import KubbEngine
@testable import KubbPitch
import Testing
@testable import KubbRenderer

@Suite(.tags(.everyChange)) @MainActor struct ModeGameTests {
  private func temporary(_ body: (UserDefaults, URL) throws -> Void) throws {
    let id = UUID().uuidString
    let dir = FileManager.default.temporaryDirectory.appending(path: id)
    let defaults = try #require(UserDefaults(suiteName: id))
    defer {
      defaults.removePersistentDomain(forName: id)
      try? FileManager.default.removeItem(at: dir)
    }
    defaults.set(true, forKey: HandGame.learned)
    try body(defaults, dir)
  }

  private func stroke(_ game: HandGame, _ now: Double) throws {
    let dial = try #require(game.board.dial.timing)
    let p = now + dial.back / dial.descent
    for t in [now, p, p + (dial.back + dial.stop) / dial.sweep] {
      try game.down(.space, at: t)
      game.up(.space)
    }
  }

  /// A game kept by an older engine, or under older rules, cannot go on and never blocks a new one.
  @Test(arguments: [HandGame.Mode.kubb, .baseball, .power, .kingrace, .many])
  func aKeptGameOfOlderRulesGivesWay(_ mode: HandGame.Mode) throws {
    try temporary { defaults, dir in
      let first = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      #expect(first.kept(mode) == .none)
      try first.begin(.init(mode: mode, seed: 7))
      try first.close()
      #expect(first.kept(mode) == .resumable)
      #expect(throws: HandGame.Failure.self) { try first.begin(.init(mode: mode, seed: 8)) }
      let file = dir.appending(path: mode.rawValue + ".json")
      let text = try String(contentsOf: file, encoding: .utf8)
      func keep(_ change: (inout [String: Any]) -> Void) throws {
        var snap = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        change(&snap)
        try JSONSerialization.data(withJSONObject: snap).write(to: file)
      }
      func inside(_ snap: inout [String: Any], _ key: String, _ field: String, _ value: Any) {
        var part = snap[key] as? [String: Any] ?? [:]
        part[field] = value
        snap[key] = part
      }
      try keep { inside(&$0, "engine", "match", "4.0") }
      #expect(first.kept(mode) == .changed)
      if mode != .kubb {
        try keep { inside(&$0, "opts", "variantRev", 99) }
        #expect(first.kept(mode) == .changed)
      }
      try Data("{".utf8).write(to: file)
      #expect(first.kept(mode) == .unread)
      try keep { inside(&$0, "engine", "match", "4.0") }
      let next = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      try next.begin(.init(mode: mode, seed: 9))
      #expect(next.active)
      try next.close()
      #expect(next.kept(mode) == .resumable)
      try next.resume(mode)
      #expect(next.active)
    }
  }

  /// A game resumed keeps the setup it was made with, and so does the next one after it.
  /// Club is what the engine leaves out of its options.
  @Test(arguments: zip([HandGame.Mode.kubb, .baseball, .power, .kingrace, .many],
                       ["club", "beginner", "pro", "club", "beginner"]))
  func aRematchPlaysTheGameResumed(_ mode: HandGame.Mode, _ computer: String) throws {
    try temporary { defaults, dir in
      var game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      let name = try #require(game.board.names.roll(NameKind.player)?.text)
      let made = HandGame.Setup(
        mode: mode, name: name, level: mode.racing ? ThrowChoice.standard : "hard", computer: computer,
        innings: mode == .baseball ? 9 : 6, seed: 7)
      func same(_ setup: HandGame.Setup?) -> Bool {
        setup?.mode == mode && setup?.name == made.name && setup?.level == made.level
          && setup?.computer == made.computer && setup?.innings == made.innings
      }
      try game.begin(made)
      try game.close()
      game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      try game.resume(mode)
      #expect(same(game.current))
      if mode.racing { try game.clock.resign(game: game, side: "A") } else { try game.board.resign() }
      let again = try #require(game.current?.again)
      #expect(again.seed == nil && again.start == nil)
      try game.close()
      try game.begin(again, replacing: true)
      try game.close()
      // the options the new match was really made with
      let opts = try JSONNode.parse(#require(try game.save(mode).read()))["opts"]
      #expect(same(.init(mode: mode, saved: opts)))
      #expect(opts?["teams"]?["A"]?["players"]?.items.first?["name"]?.string == name)
      #expect(opts?["seed"]?.int != 7)
    }
  }

  @Test func aRaceNobodyWonIsADeadHeat() throws {
    func race(_ how: String) throws -> RaceScore {
      try JSONDecoder().decode(RaceScore.self, from: Data(
        #"{"game":"kingrace","phase":"over","how":"\#(how)","countdown":3000,"limit":300000,"kubbs":5,"lanes":{}}"#.utf8))
    }
    let level = try #require(race("dead heat").deadHeat(winner: nil))
    #expect(level.title == gameText("Dead heat") && level.detail == gameText("Level to the last thousandth"))
    #expect(try race("out").deadHeat(winner: nil)?.title == gameText("Dead heat"))
    #expect(try race("king").deadHeat(winner: "B") == nil)
  }

  @Test func waitingForAWeek() throws {
    let match = try JSONNode.parse(#"{"n":3,"seq":42,"claim":123000}"#)
    func claim(_ now: Int, own: String? = "A", observing: Bool = false,
               seq: Int = 42, kind: String = "throw", attacker: String = "B") -> PitchController.Recovery? {
      PitchController.Recovery.due(match, n: 3, seq: seq, now: now, own: own, watching: observing,
           kind: kind, turn: "B", attacker: attacker)
    }
    #expect(claim(122999) == nil)
    #expect(claim(123000, observing: true) == nil)
    #expect(claim(123000, own: "B") == nil)
    #expect(claim(123000, seq: 43) == nil)
    #expect(claim(123000, kind: "raise") == nil)
    #expect(claim(123000, attacker: "A") == nil)
    #expect(claim(123000) == .overdue(n: 3, seq: 42, side: "B"))
    #expect(claim(123001, kind: "variant") == .overdue(n: 3, seq: 42, side: "B"))
    // nobody attacks before the throw for first is decided
    #expect(claim(123000, kind: "togo", attacker: "A") == .overdue(n: 3, seq: 42, side: "B"))
    #expect(claim(122999, kind: "togo") == nil)
  }

  @Test func switchingRoomsKeepsOneCoverWithNewBoardIdentities() throws {
    try temporary { defaults, _ in
      let api = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "test",
                           session: MemoryAccountSession())
      let access = ModeAccess(api: api, defaults: defaults)
      let link = try #require(PitchLink("k7mpq2rstwxy"))
      var route: ModeLaunch?
      #expect(!route.presentsMode)
      var identities = Set<UUID>()
      for id in ["power", "speed", "baseball", "power"] {
        route = ModeLaunch(variant: id, name: "Mighty Maple", access: access, account: nil,
                           socket: URL(string: "ws://127.0.0.1:1")!, link: link) { _, _ in }
        #expect(route.presentsMode)
        let current = try #require(route)
        #expect(identities.insert(current.id).inserted)
        #expect(current.pitchCode == link.code)
      }
      route.presentsMode = false
      #expect(route == nil)
    }
  }

  @Test func setupAndResultsUseTheSelectedVenueWithoutChangingTheBoard() throws {
    try temporary { defaults, dir in
      let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir)
      let view = try game.board.engine.call("view")
      for mode in HandGame.Mode.allCases {
        let scene = game.picture(selected: mode, aiming: false)
        #expect(game.venue(selected: mode).darkVenue == (mode == .power))
        #expect((scene.forge != nil) == (mode == .power))
        #expect((scene.park != nil) == (mode == .baseball))
        #expect((scene.speedLane != nil) == mode.racing)
        #expect(scene.arc == nil && scene.marker == nil && scene.thrower == nil)
      }
      #expect(try game.board.engine.call("view") == view)
      #expect(game.board.scene.forge == nil)
      try game.begin(.init(mode: .power, seed: 7), guide: true)
      #expect(game.picture(selected: .power, aiming: true).forge == nil)
      #expect(!game.venue(selected: .power).darkVenue)
      try game.finishLesson()
      let power = try #require(game.power)
      let live = try #require(game.picture(selected: .baseball, aiming: true).forge)
      #expect(live.heat == Double(power.power[live.opponent] ?? 0) / Double(power.cap))
      try game.board.resign()
      #expect(game.board.need?.kind == "over")
      let end = game.picture(selected: .kingrace, aiming: true)
      #expect(end.forge != nil && end.speedLane == nil && end.arc == nil)
      #expect(game.venue(selected: .baseball).darkVenue)
      try game.close()
      let next = game.picture(selected: .baseball, aiming: false)
      #expect(next.park != nil && next.forge == nil)
      try game.begin(.init(mode: .baseball, seed: 7))
      try game.board.resign()
      #expect(game.picture(selected: .power, aiming: true).park != nil)
    }
  }

  @Test(arguments: ["baseball", "speed", "power"])
  func incomingRoomUsesItsOwnVenueBeforeAnyScore(_ variant: String) throws {
    try temporary { defaults, dir in
      let target = try #require(PitchLink("k7mpq2rstwxy"))
      let online = try OnlinePitch(
        url: URL(string: "ws://127.0.0.1:1")!, link: target.observing(true), create: false,
        name: "Mighty Maple", appVersion: "test", defaults: defaults,
        catalog: .development(), variant: variant)
      defer { online.close() }
      let game = try HandGame(appVersion: "test", defaults: defaults, directory: dir, online: online)
      #expect(game.board.need?.variant == nil)
      let scene = game.picture(selected: .kubb, aiming: true)
      #expect((scene.forge != nil) == (variant == "power"))
      #expect((scene.park != nil) == (variant == "baseball"))
      #expect((scene.speedLane != nil) == (variant == "speed"))
      #expect(scene.arc == nil && scene.marker == nil && scene.thrower == nil)
    }
  }

  @Test func modePaletteIsTheEmbeddedLook() {
    #expect(ModePaint.colors["neon.ground.floor"] == ModePaint.dark)
    #expect(ModePaint.colors["neon.team.B.dimDeep"] == ModePaint.ash)
    #expect(ModePaint.colors["mars.ground.line"] == ModePaint.beam)
  }

  /// A TV from before 4.0 kept no games: having thrown on it is what says it is no new one.
  @Test func aTVThatHasPlayedBeforeKeepsItsModes() throws {
    let api = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0",
                         session: MemoryAccountSession())
    for (played, taught, returning) in [(false, false, false), (true, true, false), (true, false, true)] {
      try temporary { defaults, _ in
        let access = ModeAccess(api: api, defaults: defaults)
        access.upgraded(played: played, taught: taught)
        #expect(access.returning == returning)
        // kept: the lesson taught since does not take it away
        let later = ModeAccess(api: api, defaults: defaults)
        later.upgraded(played: played, taught: true)
        #expect(later.returning == returning)
      }
    }
  }

  /// 4.0 measures the TV's lag before the lesson: somebody new who leaves the lesson then
  /// is still new at the next launch.
  @Test func aNewTVMeasuredBeforeItsLessonIsStillNew() throws {
    let api = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0",
                         session: MemoryAccountSession())
    try temporary { defaults, _ in
      ModeAccess(api: api, defaults: defaults).upgraded(played: false, taught: false)
      let next = ModeAccess(api: api, defaults: defaults)
      next.upgraded(played: true, taught: false)
      #expect(!next.returning)
    }
  }

  /// Every mode for everybody, but the ones the last good `GET modes` paused (the web's
  /// tests/game/modes-availability.test.mjs).
  @Test func everyModeIsOfferedUnlessPaused() throws {
    try temporary { defaults, _ in
      let api = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0",
                           session: MemoryAccountSession())
      for path in ["account", "account/card", "pitches"] {
        #expect(api.request(path).value(forHTTPHeaderField: "x-throwing-wood-modes") == "4.1")
      }
      let access = ModeAccess(api: api, defaults: defaults)
      let player = Account(id: "123", email: "local@test.invalid", newsletter: false, card: nil)
      // nothing heard yet
      #expect(ModeAccess.modes.allSatisfy(access.offers))
      #expect(!access.offers("kubb") && !access.offers("lesson"))
      // a brand-new player sees them locked, and a paused one not at all
      @MainActor func home() -> [ModeLaunch.Row] { ModeLaunch.home(access: access, player: player, defaults: defaults) }
      #expect(home() == ModeAccess.modes.map { .init(id: $0, locked: true) })
      access.update(Data(#"{"engine":"4.1","public":["speed"],"disabled":["speed"],"beta":[]}"#.utf8))
      #expect(home() == [.init(id: "baseball", locked: true), .init(id: "power", locked: true)])
      access.update(Data(#"{"engine":"4.1","public":["speed"],"disabled":[],"beta":[]}"#.utf8))
      #expect(ModeLaunch.choices(access: access, player: nil, defaults: defaults).isEmpty)
      #expect(ModeLaunch.choices(access: access, player: player, defaults: defaults).isEmpty)
      access.finished()
      #expect(home() == ModeAccess.modes.map { .init(id: $0, locked: false) })
      #expect(ModeLaunch.choices(access: access, player: nil, defaults: defaults) == ModeAccess.modes)
      #expect(ModeLaunch.choices(access: access, player: player, defaults: defaults) == ModeAccess.modes)
      // not in `public` hides nothing; `disabled` does, for a signed-in player too
      access.update(Data(#"{"engine":"4.1","public":["speed"],"disabled":[],"beta":["power"]}"#.utf8))
      #expect(ModeAccess.modes.allSatisfy(access.offers))
      access.update(Data(#"{"engine":"4.1","public":["speed","power"],"disabled":["power"],"beta":["power"]}"#.utf8))
      #expect(access.paused("power") && !access.offers("power"))
      #expect(ModeLaunch.choices(access: access, player: player, defaults: defaults) == ["baseball", "speed"])
      // a mode this app does not carry is left out, and the rest of the answer counts
      access.update(Data(#"{"engine":"4.1","public":["golf","speed"],"disabled":["golf","power"],"beta":["golf"],"new":1}"#.utf8))
      #expect(access.paused("power") && access.offers("speed") && access.offers("baseball") && !access.offers("golf"))
      #expect(access.list?.disabled == ["power"] && access.list?.beta == [])
      // the pause is kept on the device, through an answer that is no good
      let later = ModeAccess(api: api, defaults: defaults)
      for bad in [#"{"engine":"4.2","public":[],"disabled":[],"beta":[]}"#, #"{"error":"not-found"}"#, "<html>"] {
        later.update(Data(bad.utf8))
        #expect(later.paused("power"))
      }
      // the last pitch this player was on stays within reach while its mode is paused
      defaults.set("k7mpq2rstwxy", forKey: "com.throwingwood.modes.power.123")
      #expect(ModeLaunch.choices(access: later, player: player, defaults: defaults).contains("power"))
      #expect(!ModeLaunch.choices(access: later, player: nil, defaults: defaults).contains("power"))
      later.update(Data(#"{"engine":"4.1","public":["speed","power"],"disabled":[],"beta":["power"]}"#.utf8))
      #expect(later.offers("power"))
    }
  }

  /// A new player who opened a friend's link and left before throwing finds that game's mode
  /// on Home, open; the others stay locked.
  @Test func aFriendsGameKeepsItsModeInReach() throws {
    try temporary { defaults, _ in
      let api = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0",
                           session: MemoryAccountSession())
      let access = ModeAccess(api: api, defaults: defaults)
      let player = Account(id: "123", email: "local@test.invalid", newsletter: false, card: nil)
      defaults.set("k7mpq2rstwxy", forKey: "com.throwingwood.modes.baseball.123")
      #expect(ModeLaunch.choices(access: access, player: player, defaults: defaults) == ["baseball"])
      #expect(ModeLaunch.home(access: access, player: player, defaults: defaults)
        == [.init(id: "baseball", locked: false), .init(id: "power", locked: true), .init(id: "speed", locked: true)])
      #expect(ModeLaunch.choices(access: access, player: nil, defaults: defaults).isEmpty)
    }
  }

  /// A first run signed out with no network: nothing is kept and `GET modes` never answers.
  /// Every mode still opens (a link, or Home after the first match).
  @Test func aFirstRunOfflineOffersEveryMode() async throws {
    let suite = "mode-offline-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let api = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0",
                         session: MemoryAccountSession())
    let hand = HandMilestones(defaults: defaults) { _ in }
    let access = ModeAccess(api: api, defaults: defaults, before: { hand.played })
    await access.refresh()
    #expect(access.list == nil)
    for id in ModeAccess.modes {
      let launch = ModeLaunch(variant: id, name: "Mighty Maple", access: access, account: nil,
                              socket: URL(string: "ws://127.0.0.1:1")!) { _, _ in }
      #expect(launch.canStart, "\(id)")
    }
    _ = hand.released()
    #expect(ModeLaunch.choices(access: access, player: nil, defaults: defaults).isEmpty)
    hand.finished()
    #expect(ModeLaunch.choices(access: access, player: nil, defaults: defaults) == ModeAccess.modes)
  }

  @Test func onlyAFinishedMatchOpensTheModes() throws {
    let api = AccountAPI(base: URL(string: "http://127.0.0.1:1/api/")!, appVersion: "4.0.0",
                         session: MemoryAccountSession())
    let ways: [(String, @MainActor (HandMilestones, UserDefaults) -> Void, Bool)] = [
      ("nothing", { _, _ in }, false),
      ("a lesson skipped", { m, _ in m.lesson(skipped: true) }, false),
      ("a lesson finished", { m, _ in m.lesson(skipped: false) }, false),
      ("a throw", { m, _ in _ = m.released() }, false),
      ("a match", { m, _ in m.finished() }, true),
    ]
    for (name, play, shown) in ways {
      try temporary { defaults, _ in
        defaults.removeObject(forKey: HandGame.learned)
        let hand = HandMilestones(defaults: defaults) { _ in }
        let access = ModeAccess(api: api, defaults: defaults, before: { hand.played })
        #expect(!access.returning)
        play(hand, defaults)
        #expect(access.returning == shown, "\(name)")
        #expect(HandMilestones(defaults: defaults) { _ in }.played == shown, "\(name), kept")
        // a throw is no first visit any more, and still opens nothing
        #expect(hand.firstVisit == !["a throw", "a match"].contains(name), "\(name)")
      }
    }
    // thrown before 4.0
    try temporary { defaults, _ in
      let running = HandMilestones(defaults: defaults) { _ in }
      #expect(running.firstVisit)
      defaults.set(3, forKey: "pitch.throwsMade")
      #expect(!running.firstVisit, "throws on a 3.x pitch count before the app starts again")
      #expect(HandMilestones(defaults: defaults) { _ in }.played)
    }
  }

  @Test(arguments: ["3.3", "3.2"])
  func legacySavesResumeAndFinish(_ minor: String) throws {
    try temporary { _, dir in
      let catalog = try EngineCatalog.development()
      #expect(catalog.versions == ["4.1.6", "3.3.4", "3.2.2"])
      let old = try PitchSession(appVersion: "test", catalog: catalog)
      try old.useEngine(minor: minor)
      let save = MatchSave(file: dir.appending(path: "solo.json"))
      try old.openMatch("new", json: #"{"mode":"match","seed":4012,"first":"A","cpu":"B"}"#, save: save)
      try old.checkpoint()
      let current = try PitchSession(appVersion: "4.0.0", catalog: catalog)
      let snapshot = try #require(try save.read())
      try current.restore(snapshot, save: save)
      #expect(current.engine.minor == minor)
      #expect(!current.throwsHand)
      #expect(current.showsSteps)
      try current.resign()
      try current.finishFlight()
      #expect(current.need?.kind == "over")
      #expect(try !save.holdsUnfinished())
      try current.practice()
      #expect(current.engine.minor == "4.1")
      #expect(current.throwsHand)
      #expect(!current.showsSteps)
      #expect(current.dial.timing != nil)
    }
  }

  @Test func modeHistoryKeepsPendingSeparate() throws {
    let raw = try JSONNode.parse(#"{"variant":"speed","over":true,"at":1234,"chips":null,"game":"many","checked":null,"won":true}"#)
    #expect(ModeEntry(raw, variant: "baseball") == nil)
    let item = try #require(ModeEntry(raw, variant: "speed"))
    #expect(item.chips == nil)
    #expect(item.payment == gameText("Counting your chips…"))
    let player = Account(id: "a/../../", email: "", newsletter: false, card: nil)
    #expect(ModeLaunch.directory(player: player) != ModeLaunch.directory(player: nil))
    #expect(ModeLaunch.directory(player: player).lastPathComponent == "seat-612f2e2e2f2e2e2f")
  }

  @Test func onlyANewHandPitchOffersTheLesson() throws {
    try temporary { defaults, _ in
      defaults.removeObject(forKey: HandGame.learned)
      let counts = HandMilestones(defaults: defaults) { _ in }
      #expect(!counts.shouldGuidePitch(creating: false, minor: "4.1"))
      #expect(!counts.shouldGuidePitch(creating: true, minor: "3.3"))
      #expect(counts.shouldGuidePitch(creating: true, minor: "4.1"))
      counts.lesson(skipped: true)
      #expect(!counts.shouldGuidePitch(creating: true, minor: "4.1"))
    }
  }

  @Test func handAccounting() throws {
    try temporary { defaults, dir in
      let game = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      var events: [CountedAction] = []
      let counts = HandMilestones(defaults: defaults) { events.append($0) }
      game.board.handCounts = counts
      try game.begin(.init(mode: .practice), guide: true)
      try stroke(game, 1)
      try game.board.skipPlayback()
      #expect(events.isEmpty)
      try game.finishLesson()
      try game.down(.space, at: 11)
      game.up(.space)
      try game.interrupt()
      #expect(events.isEmpty)
      try stroke(game, 12)
      try game.board.skipPlayback()
      #expect(events.first == .handStarted)
      #expect(defaults.integer(forKey: "pitch.handBatons") > 0)
    }
  }

  @Test(arguments: [1, 2, 3, 4, 6, 7, 12, 13])
  func firstHit(_ first: Int) throws {
    try temporary { defaults, _ in
      defaults.removeObject(forKey: HandGame.learned)
      var events: [CountedAction] = []
      for i in 1...14 {
        let counts = HandMilestones(defaults: defaults) { events.append($0) }
        counts.lesson(skipped: i == 1)
        if let n = counts.released() {
          let result = try JSONDecoder().decode(ThrowResult.self, from: Data(#"{"down":1,"legal":\#(i >= first)}"#.utf8))
          counts.landed(n, result: result)
        }
        counts.finished()
      }
      var expected: [CountedAction] = [.handLessonSkip, .handStarted, .handGameFinished]
      if first <= 12 { expected.insert(first == 1 ? .handHit1 : first <= 3 ? .handHit3 : first <= 6 ? .handHit6 : .handHit12, at: first == 1 ? 2 : 3) }
      #expect(events == expected)
    }
  }

  @Test(arguments: [HandGame.Mode.kingrace, .many])
  func raceSavesAndFinishes(_ mode: HandGame.Mode) throws {
    try temporary { defaults, dir in
      var g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      try g.begin(.init(mode: mode, seed: 7))
      let r = try #require(g.race)
      #expect(r.lanes.count == (mode == .many ? 8 : 2))
      #expect(r.phase == "ready")
      try g.tick(dt: 0.016, at: 0)
      #expect(g.race?.phase == "countdown")
      #expect(!g.canThrow)
      try g.tick(dt: 0.016, at: 5)
      #expect(g.canThrow)
      try stroke(g, 5)
      try g.board.skipPlayback()
      #expect(g.race?.lanes["A"]?.batons == 1)
      let hash = try g.board.engine.hash()
      try g.close()
      g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      let snap = try #require(try g.save(mode).read())
      let node = try JSONNode.parse(snap)
      #expect(PitchSession.engineOf(snap) == "4.1")
      #expect(node["opts"]?["variant"]?.string == "speed")
      #expect(node["race"]?["game"]?.string == mode.rawValue)
      try g.resume(mode)
      #expect(try g.board.engine.hash() == hash)
      try g.tick(dt: 0.016, at: 0)
      try g.clock.resign(game: g, side: "A")
      if let race = g.race, race.many != nil {
        // out of it, and the computers play on: the end can show at once, your place final
        #expect(race.computersOnly == true && race.phase != "over")
        #expect(race.standings.last == "A" && race.standings.count == race.lanes.count)
        #expect(race.place("A") == race.lanes.count)
        #expect(race.outHeadline(me: "A").title == "You're out")
      }
      for i in 1...650 where g.race?.phase != "over" {
        try g.tick(dt: 0.016, at: Double(i))
      }
      #expect(g.race?.phase == "over")
      let end = g.picture(selected: .power, aiming: true)
      #expect(end.speedLane != nil && end.speedBoard?.lit == 0 && end.forge == nil)
      #expect(g.race?.order?.count == r.lanes.count)
      #expect(try !g.save(mode).holdsUnfinished())
      let finished = try #require(g.save(mode).finishedMatch())
      #expect(try finished.finalHash == g.board.engine.hash())
      let replay = try SoloReplay(match: finished, appVersion: "4.0.0", catalog: .development())
      for _ in 0..<1200 where !replay.ended { try replay.nextThrow(); try replay.tick(0.25) }
      #expect(replay.ended)
      #expect(try replay.board.engine.hash() == finished.finalHash)
      replay.close()
    }
  }

  /// While a race counts to GO the aim and ARC may be set, as on the web, and nothing is
  /// thrown; what was set is there at GO.
  @Test(arguments: [HandGame.Mode.kingrace, .many])
  func aimsBeforeGo(_ mode: HandGame.Mode) throws {
    try temporary { defaults, dir in
      let g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      try g.begin(.init(mode: mode, seed: 7))
      try g.tick(dt: 0.016, at: 0)
      #expect(g.race?.phase == "countdown")
      #expect(g.mayAim && !g.canThrow)
      let arc = try #require(g.board.arcDegrees), kubb = g.board.scene.marker?.x
      try g.board.tapPlate(.arc)
      #expect(g.board.openPlate == .arc)
      try g.board.adjustPlan(arc: true, step: 3)
      try g.board.tapPlate(nil)
      try g.step(-1, size: CGSize(width: 390, height: 844))
      try g.down(.space, at: 1)
      #expect(!g.swinging)
      let set = try #require(g.board.arcDegrees), next = g.board.scene.marker?.x
      #expect(set != arc)
      #expect(next != kubb)
      try g.tick(dt: 0.016, at: 5)
      #expect(g.canThrow && g.race?.lanes["A"]?.batons == 0)
      #expect(g.board.arcDegrees == set && g.board.scene.marker?.x == next)
      try g.close()
    }
  }

  /// Feedback from a mode names it, and which of its games; Kubb's names neither.
  @Test(arguments: [HandGame.Mode.kubb, .baseball, .power, .kingrace, .many])
  func feedbackNamesTheMode(_ mode: HandGame.Mode) throws {
    try temporary { defaults, dir in
      let g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      try g.begin(.init(mode: mode, seed: 7))
      if mode.racing {
        try g.tick(dt: 0.016, at: 0)
        try g.tick(dt: 0.016, at: 5)
      }
      if g.canThrow {
        try stroke(g, 5)
        try g.board.skipPlayback()
      }
      let report = try g.captureReport(size: CGSize(width: 390, height: 844), scale: 3)
      let sent = try JSONNode.parse(report.feedback("Good game"))
      #expect(sent["mode"]?.string == "solo" && sent["kind"]?.string == "feedback")
      #expect(sent["variant"]?.string == mode.variant)
      #expect(sent["game"]?.string == (mode.racing ? mode.rawValue : nil))
      #expect(sent["options"]?["variant"]?.string == mode.variant)
    }
  }

  @Test func powerTurnAndShop() throws {
    try temporary { defaults, dir in
      let g = try HandGame(appVersion: "4.0.0", defaults: defaults, directory: dir)
      try g.begin(.init(mode: .power, seed: 7))
      #expect(g.power?.moves.count ?? 0 > 0)
      for i in 1...900 {
        if g.canThrow {
          if let m = g.power?.moves.first(where: { $0.ok && $0.id == "bonus" }) {
            let before = g.power?.power["A"] ?? 0
            try g.buy(m.id)
            #expect(g.power?.power["A"] == before - m.cost)
            return
          }
          try stroke(g, Double(i) * 4)
        }
        try g.tick(dt: 0.05, at: Double(i) * 4 + 3)
        if g.board.playing { try g.board.skipPlayback() }
        if g.board.raiseShowing { try g.board.finishRaiseShows() }
        if g.board.raiseIsOurs { _ = try g.board.raise() }
      }
      Issue.record("No buy became available")
    }
  }
}
