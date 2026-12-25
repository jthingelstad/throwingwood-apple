import Network
import XCTest
// ci-screens: ModeLobby, DevelopmentGameView

/// A mode's shared pitch between games (the web's src/modes/lobby.js): the host's page and
/// each of its buttons, the friend who comes, the friend's own side of it, and a pitch that
/// could not be made. The api and the pitch are this test's own, on 127.0.0.1.
/// `TEST_RUNNER_TW_SHOTS_DIR=<folder>` on the xcodebuild line also saves the pictures.
@MainActor final class ModeLobbyTests: XCTestCase {
  /// One pitch and the few api answers it takes, enough to be joined, sat down on and
  /// written to. It starts no game.
  private final class Pitch: @unchecked Sendable {
    static let code = "cpfn6uwazzzz"
    let api: NWListener, socket: NWListener
    let variant: String, scene: String
    /// The other player is there before this one, and is the host.
    private let invited: Bool
    private let lock = NSLock()
    private var fails: Int
    private var doc: [String: Any]
    private var version = 1, stamp = 1
    private var you = "", me: Any = [String: Any](), line: NWConnection?
    private static let friend = "Friend_Member_01"
    var port: String { String(api.port!.rawValue) }
    var pitchPort: String { String(socket.port!.rawValue) }

    init(_ variant: String, scene: String, invited: Bool = false, fails: Int = 0) throws {
      (self.variant, self.scene, self.invited, self.fails) = (variant, scene, invited, fails)
      doc = ["variant": variant, "settings": ["scene": scene]]
      if invited { doc["teams"] = ["A": [Self.friend], "B": []] }
      func listener(_ web: Bool) throws -> NWListener {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        if web {
          let options = NWProtocolWebSocket.Options()
          options.autoReplyPing = true
          parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
        }
        return try NWListener(using: parameters)
      }
      api = try listener(false)
      socket = try listener(true)
      api.newConnectionHandler = { [weak self] in self?.answer($0) }
      socket.newConnectionHandler = { [weak self] connection in
        connection.start(queue: .global())
        self?.hear(connection)
      }
    }

    private func answer(_ connection: NWConnection) {
      connection.start(queue: .global())
      connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, _ in
        guard let self else { return connection.cancel() }
        let request = String(decoding: data ?? Data(), as: UTF8.self)
        let pitch = #"{"pitch":{"code":"\#(Self.code)","mode":"invite","variant":"\#(self.variant)","scene":"\#(self.scene)"}}"#
        var status = "200 OK", body = "{}"
        if request.hasPrefix("GET /api/account ") {
          body = #"{"account":{"id":"AAAAAAAAAAAAAAAA","email":"player@example.com","newsletter":false,"card":{"name":"Ada Birch","king":"snow"},"created":1}}"#
        } else if request.hasPrefix("POST /api/account/card-token") {
          body = #"{"card":"tw1.\#(Data(#"{"name":"Ada Birch"}"#.utf8).base64EncodedString()).invented","expires":\#(Int(Date().timeIntervalSince1970 * 1000) + 3_600_000)}"#
        } else if request.hasPrefix("GET /api/pitch/\(Self.code)") {
          body = pitch
        } else if request.hasPrefix("POST /api/pitches") {
          let refused = self.lock.withLock { self.fails > 0 ? { self.fails -= 1; return true }() : false }
          (status, body) = refused ? ("429 Too Many Requests", #"{"error":"slow-down"}"#) : (status, pitch)
        }
        let head = "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data((head + body).utf8), completion: .contentProcessed { _ in connection.cancel() })
      }
    }

    private func hear(_ connection: NWConnection) {
      connection.receiveMessage { [weak self] data, _, _, error in
        guard let self, error == nil else { return }
        if let data, !data.isEmpty { self.lock.withLock { self.handle(data, connection) } }
        self.hear(connection)
      }
    }

    private func send(_ frame: [String: Any], _ connection: NWConnection? = nil) {
      guard let to = connection ?? line, let data = try? JSONSerialization.data(withJSONObject: frame) else { return }
      send(data, to)
    }
    private func send(_ data: Data, _ to: NWConnection) {
      let context = NWConnection.ContentContext(identifier: "frame", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
      to.send(content: data, contentContext: context, completion: .idempotent)
    }
    private func member(_ id: String, _ name: String, _ king: String, joined: Int, me: Any) -> [String: Any] {
      ["id": id, "role": "player", "connected": true, "joined": joined, "since": joined, "me": me,
       "card": ["name": name, "king": king, "country": "US", "signedIn": true]]
    }
    /// On the same version of the game as this one.
    private var friend: [String: Any] {
      let same = (me as? [String: Any] ?? [:]).merging(["name": "Kelp Rider"]) { $1 }
      return member(Self.friend, "Kelp Rider", "beach", joined: invited ? 1 : 3, me: same)
    }

    private func handle(_ data: Data, _ connection: NWConnection) {
      if String(decoding: data, as: UTF8.self) == "ping" { return send(Data("pong".utf8), connection) }
      guard let frame = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let kind = frame["t"] as? String else { return }
      switch kind {
      case "join":
        you = frame["member"] as? String ?? ""
        me = frame["me"] ?? [String: Any]()
        line = connection
        let here = member(you, "Ada Birch", "snow", joined: 2, me: me)
        send(["t": "joined", "pitch": Self.code, "you": you, "role": "player", "host": invited ? Self.friend : you, "s": stamp, "ts": 1,
              "members": invited ? [friend, here] : [here], "v": version, "by": NSNull(), "doc": doc, "match": NSNull(), "rev": 3,
              "key": "KeyOfNativeMemberKeyOfNativeMembe", "card": ["taken": true]])
      case "set":
        guard frame["base"] as? Int == version, let next = frame["doc"] as? [String: Any] else {
          return send(["t": "no", "re": "set", "id": frame["id"] ?? "", "v": version, "by": NSNull(), "sid": NSNull(), "doc": doc])
        }
        doc = next
        version += 1
        stamp += 1
        send(["t": "ok", "re": "set", "id": frame["id"] ?? "", "v": version, "s": stamp, "ts": 1])
      case "start":
        send(["t": "error", "re": "start", "id": frame["id"] ?? "", "code": "busy", "message": "busy"])
      default: break
      }
    }

    /// The friend opens the link and takes the free side.
    func friendComes() {
      lock.withLock {
        var teams = doc["teams"] as? [String: Any] ?? ["A": [you]]
        teams["B"] = [Self.friend]
        doc["teams"] = teams
        version += 1
        send(["t": "member", "member": friend, "host": you, "s": stamp + 1, "ts": 1])
        send(["t": "doc", "v": version, "by": Self.friend, "doc": doc, "s": stamp + 2, "ts": 1])
        stamp += 2
      }
    }
  }

  private let app = XCUIApplication()
  private func control(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
  private func label(_ id: String) -> String { control(id).label }
  private func sees(_ id: String, _ words: String, within: TimeInterval = 12, line: UInt = #line) {
    let said = expectation(for: NSPredicate(format: "label == %@", words), evaluatedWith: control(id))
    XCTAssertEqual(XCTWaiter.wait(for: [said], timeout: within), .completed, "\(id): \(words)", line: line)
  }
  private func tap(_ id: String, line: UInt = #line) {
    XCTAssertTrue(control(id).waitForExistence(timeout: 12), id, line: line)
    for _ in 0..<4 where !control(id).isHittable { app.swipeUp(velocity: .slow) }
    control(id).tap()
  }
  private func picture(_ name: String) {
    Thread.sleep(forTimeInterval: 1)
    let shot = XCUIScreen.main.screenshot()
    let kept = XCTAttachment(screenshot: shot)
    kept.name = name
    kept.lifetime = .keepAlways
    add(kept)
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "phone"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).\(device).png"))
  }

  private func start(_ variant: String, scene: String, invited: Bool = false, fails: Int = 0) throws -> Pitch {
    continueAfterFailure = false
    let pitch = try Pitch(variant, scene: scene, invited: invited, fails: fails)
    for listener in [pitch.api, pitch.socket] {
      let ready = expectation(description: "a local server")
      listener.stateUpdateHandler = { state in if case .ready = state { ready.fulfill() } }
      listener.start(queue: .global())
    }
    waitForExpectations(timeout: 5)
    addTeardownBlock { pitch.api.cancel(); pitch.socket.cancel() }
    app.launchArguments = ["-pitch.finishedGame", "YES", "-pitch.handTaught", "YES", "-AppleLanguages", "(en)"]
    app.launchEnvironment = [
      "SOCIAL": "accounts,pitches", "HOME_MODE": variant, "REVIEW_SESSION": "AAAAAAAAAAAAAAAA.token",
      "MODE_SAVES_REVIEW": UUID().uuidString, "API_DEV_PORT": pitch.port, "PITCH_DEV_PORT": pitch.pitchPort, "REELS_DEV_PORT": "1",
    ]
    XCUIDevice.shared.orientation = UIDevice.current.userInterfaceIdiom == .pad ? .landscapeLeft : .portrait
    app.launch()
    HomeAccountChipTests.pastTheOpening(app)
    XCTAssertTrue(control("modes-now").waitForExistence(timeout: 16))
    return pitch
  }
  override func tearDown() async throws { XCUIDevice.shared.orientation = .portrait }

  func testTheHostsPageAndItsButtons() throws {
    let pitch = try start("baseball", scene: "ballpark")
    tap("mode-friend")
    sees("hand.lobby.title", "Send the link to a friend", within: 30)
    sees("hand.place.0", "Ada Birch (you)")
    sees("hand.place.1", "An open place")
    picture("lobby-baseball")

    tap("hand.innings.8")
    let picked = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: control("hand.innings.8"))
    wait(for: [picked], timeout: 8)

    tap("hand.share")
    sees("hand.share.title", "Ask a friend to play")
    let message = label("hand.share.message")
    XCTAssertTrue(message.contains("Come play Baseball Kubb with me."), message)
    XCTAssertTrue(message.contains("/p/\(Pitch.code)?variant=baseball"), message)
    XCTAssertTrue(control("hand.share.send").isHittable)
    picture("lobby-share")
    tap("hand.share.close")
    XCTAssertTrue(control("hand.share.title").waitForNonExistence(timeout: 5))

    tap("hand.other")
    for id in ["kubb", "power", "speed"] { XCTAssertTrue(control("hand.other." + id).waitForExistence(timeout: 5), id) }
    XCTAssertFalse(control("hand.other.baseball").exists)
    picture("lobby-other")
    tap("hand.other.back")

    if UIDevice.current.userInterfaceIdiom == .phone {
      XCUIDevice.shared.orientation = .landscapeLeft
      picture("lobby-baseball-sideways")
      XCUIDevice.shared.orientation = .portrait
    }

    // GAMES is Home's tab; the pitch still waits
    tap("hand.games")
    XCTAssertTrue(control("games-title").waitForExistence(timeout: 12))
    app.open(URL(string: "https://play.throwingwood.com/p/\(Pitch.code)?variant=baseball")!)
    sees("hand.lobby.title", "Send the link to a friend", within: 30)
    XCTAssertTrue(control("hand.innings.8").isSelected, "as it was left")

    pitch.friendComes()
    sees("hand.lobby.title", "Here we go")
    sees("hand.place.1", "Kelp Rider")
    XCTAssertFalse(control("hand.share").exists)
    XCTAssertFalse(control("hand.other").exists)
    // this pitch refuses every start
    XCTAssertTrue(control("hand.startGame").waitForExistence(timeout: 12))
    XCTAssertTrue(control("hand.lobby.note").exists)
    picture("lobby-ready")
    tap("hand.exit")
    XCTAssertTrue(control("modes-now").waitForExistence(timeout: 12))
  }

  /// The other side of it: a friend's link opens the pitch itself, and the friend has no
  /// innings to pick and nobody to send a link to.
  func testAFriendsLinkOpensThePitch() throws {
    _ = try start("baseball", scene: "ballpark", invited: true)
    app.open(URL(string: "https://play.throwingwood.com/p/\(Pitch.code)?variant=baseball")!)
    sees("hand.lobby.title", "Here we go", within: 30)
    sees("hand.place.0", "Kelp Rider")
    sees("hand.place.1", "Ada Birch (you)")
    sees("hand.innings.said", "6 innings")
    for id in ["hand.share", "hand.other", "hand.startGame", "hand.innings.7", "hand.code"] { XCTAssertFalse(control(id).exists, id) }
    picture("lobby-guest")
    tap("hand.exit")
    XCTAssertTrue(control("modes-now").waitForExistence(timeout: 12))
  }

  /// A pitch the api would not make says so, and TRY AGAIN makes it.
  func testAPitchThatWasNotMade() throws {
    _ = try start("power", scene: "forge", fails: 1)
    tap("mode-friend")
    sees("hand.notice", "That did not work", within: 30)
    sees("hand.notice.line", "You have made a lot of games just now. Try again in a while.")
    picture("lobby-not-made")
    tap("hand.again.open")
    sees("hand.lobby.title", "Send the link to a friend", within: 30)
    XCTAssertFalse(control("hand.innings.6").exists, "nothing to pick in this mode")
    picture("lobby-power")
  }

  func testARaceWaitsToo() throws {
    _ = try start("speed", scene: "speedway")
    tap("mode-friend")
    // which of Speed's two games comes first
    XCTAssertTrue(control("hand.game.many").waitForExistence(timeout: 12))
    tap("hand.game.kingrace")
    sees("hand.lobby.title", "Send the link to a friend", within: 30)
    picture("lobby-speed")
  }
}
