import Network
import XCTest
// ci-screens: Locker ProfileRows SignInMethods YouParts YouTab

/// The You and Badges tabs and Settings' account rows (3.1, the web's you.jsx, badges.jsx
/// and settings.jsx). The review stand-ins answer the loads (REVIEW_ACCOUNT, BADGES_REVIEW,
/// PITCH_CARD_REVIEW, CHIPS_REVIEW) and services use port 1 or a loopback fixture, so nothing leaves
/// the simulator. TW_SHOTS_DIR keeps a picture of each screen.
@MainActor final class ProfileRowsTests: XCTestCase {
  private func launch(_ social: String, chips: String? = nil, port: String = "1", backyard: Bool = false,
                      modeBadges: Bool = false, linked: String? = nil, more: [String: String] = [:],
                      arguments: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments += arguments
    app.launchEnvironment["SOCIAL"] = social
    app.launchEnvironment["REVIEW_ACCOUNT"] = "Pine Otter"
    app.launchEnvironment["BADGES_REVIEW"] = "1"
    app.launchEnvironment["PITCH_CARD_REVIEW"] = "many"
    if modeBadges { app.launchEnvironment["REVIEW_MODE_BADGES"] = "1" }
    if let linked { app.launchEnvironment["REVIEW_LINKED"] = linked }
    if let chips { app.launchEnvironment["CHIPS_REVIEW"] = chips }
    for service in ["PITCH_DEV_PORT", "API_DEV_PORT", "REELS_DEV_PORT"] {
      app.launchEnvironment[service] = service == "PITCH_DEV_PORT" ? "1" : port
    }
    if backyard { app.launchEnvironment["MATCH_REVIEW"] = "options" }
    app.launchEnvironment.merge(more) { $1 }
    app.launch()
    if !backyard { HomeAccountChipTests.pastTheOpening(app) }
    return app
  }

  private func save(_ name: String) {
    guard let dir = ProcessInfo.processInfo.environment["TW_SHOTS_DIR"], !dir.isEmpty else { return }
    let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device"
    let file = "\(dir)/\(device.replacingOccurrences(of: " ", with: "-"))-\(name).png"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: file))
  }

  func testYouShowsItsNumbersBadgesAndRows() {
    let app = launch("accounts,badges,pitches")
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    let you = app.buttons["home-account"]
    XCTAssertTrue(you.appears(within: 15), "signed in, the You tab")
    you.tap()
    XCTAssertTrue(any("profile-page").appears(within: 5), "the You tab opens")
    XCTAssertTrue(any("account-card").exists, "the face, the name and the tag")
    XCTAssertTrue(any("you-stats").appears(within: 5), "the three numbers")
    // the review badges: 9 played, 4 won
    XCTAssertEqual(any("you-games").label, "9 games")
    XCTAssertEqual(any("you-won").label, "44% won")
    XCTAssertTrue(any("you-badges").exists, "the badges' strip")
    XCTAssertTrue(any("account-pitches").appears(within: 5), "Your pitches")
    XCTAssertTrue(any("you-games-row").exists && any("you-settings-row").exists, "the other rows")
    XCTAssertFalse(any("settings-device").exists, "Settings is not on You")
    save("you")

    // Your pitches: three groups, ten made then SHOW 3 MORE
    any("account-pitches").tap()
    XCTAssertTrue(any("your-pitches").appears(within: 5), "the row opens Your pitches")
    XCTAssertTrue(any("your-pitches-group-made").exists, "Made by you")
    XCTAssertTrue(app.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS 'Fades in 9 days'")).count > 0, "a made pitch near fading says so")
    XCTAssertTrue(any("your-pitches-more-made").exists, "ten made, then SHOW n MORE")
    any("your-pitches-more-made").tap()
    XCTAssertFalse(any("your-pitches-more-made").exists, "SHOW MORE shows the rest")
    app.navigationBars.buttons.element(boundBy: 0).tap()

    // Settings and account: the account's rows and buttons
    XCTAssertTrue(any("you-settings-row").appears(within: 5))
    any("you-settings-row").tap()
    XCTAssertTrue(any("settings-account").appears(within: 5), "the Account section")
    XCTAssertTrue(any("account-email").exists && any("account-newsletter").exists && any("account-download").exists)
    save("settings")
    app.buttons["account-newsletter"].tap()
    XCTAssertTrue(any("account-newsletter-pick").appears(within: 5), "the newsletter's choices in a card")
    save("settings-newsletter")
    app.buttons["account-newsletter-pick-close"].tap()
    // SIGN OUT EVERYWHERE asks first; STAY SIGNED IN goes back to Settings
    let everywhere = app.buttons["account-signout-all"]
    // XCTest may call a partly exposed button hittable when its center
    // is still under the fixed tab bar. Bring the entire control above it.
    let bar = any("look-gamebar")
    let delete = app.buttons["account-delete"]
    func clearOfBar(_ button: XCUIElement) -> Bool {
      button.isHittable && (!bar.exists || button.frame.maxY <= bar.frame.minY)
    }
    for _ in 0..<6 where !clearOfBar(delete) { app.swipeUp() }
    XCTAssertTrue(clearOfBar(everywhere), "SIGN OUT EVERYWHERE is visible in Settings")
    XCTAssertTrue(clearOfBar(delete), "DELETE ACCOUNT is too")
    // the privacy policy is the last thing there, under About
    for _ in 0..<4 where !clearOfBar(any("settings-privacy")) { app.swipeUp() }
    XCTAssertTrue(clearOfBar(any("settings-privacy")), "the privacy policy is in the app")
    save("settings-foot")
    for _ in 0..<4 where !everywhere.isHittable { app.swipeDown() }
    everywhere.tap()
    XCTAssertTrue(app.buttons["signout-all-no"].appears(within: 5), "it asks first")
    app.buttons["signout-all-no"].tap()
    XCTAssertTrue(any("settings-account").appears(within: 5), "STAY SIGNED IN keeps Settings")
    XCTAssertFalse(any("profile-page").exists, "and opens nothing over it")
    app.buttons["settings-back"].tap()

    // the strip opens the Badges tab
    XCTAssertTrue(any("you-badges").appears(within: 5))
    any("you-badges").tap()
    XCTAssertTrue(any("badges-tab").appears(within: 5), "the strip opens Badges")
    XCTAssertTrue(any("badges-summary").exists, "n of all beside the title")
    XCTAssertTrue(any("badges-next").exists, "the Next card")
    save("badges")
    app.buttons["badges-item-double"].tap()
    XCTAssertTrue(any("badge-card").appears(within: 5), "a badge opens in a card")
    save("badge-card")
    app.buttons["badge-card-close"].tap()
    XCTAssertFalse(any("badge-card").waitForExistence(timeout: 1), "× closes it")
  }

  func testModeBadgesAndTurnNotices() throws {
    let listener = try fixture()
    defer { listener.cancel() }
    let port = try XCTUnwrap(listener.port).rawValue
    let app = launch("accounts,badges,pitches", port: String(port), modeBadges: true, arguments: ["-pitch.finishedGame", "YES"])
    let any = { (id: String) in app.descendants(matching: .any)[id] }
    let you = app.buttons["home-account"]
    guard you.appears(within: 15) else { return XCTFail("Signed-in player missing") }
    you.tap()
    any("you-settings-row").tap()
    let reminders = app.buttons["account-turn-notices"]
    XCTAssertTrue(reminders.appears(within: 5))
    XCTAssertTrue(app.bringClearOfBar(reminders), "the row can be brought clear of the tab bar")
    reminders.tap()
    XCTAssertTrue(any("account-turn-notices-pick").appears(within: 5))
    save("mode-reminders")
    app.buttons["account-turn-notices-pick-close"].tap()
    app.buttons["settings-back"].tap()
    any("you-badges").tap()
    let badge = app.buttons["badges-item-nothingWasted"]
    // clear of the tab bar, which takes the taps over it
    let bar = any("look-gamebar").frame
    for _ in 0..<10 where !badge.isHittable || badge.frame.maxY > bar.minY { app.swipeUp() }
    guard badge.isHittable else { return XCTFail("Mode badge missing from Badges") }
    XCTAssertTrue(any("mode-badges-kingrace").exists)
    save("mode-badges")
    badge.tap()
    XCTAssertTrue(any("badge-detail-nothingWasted").appears(within: 5))
    save("mode-badge-detail")
    app.buttons["badge-card-close"].tap()
    XCTAssertFalse(any("badge-card").waitForExistence(timeout: 1))
  }

  /// Linking open and recovery not: a linked Apple can still be managed (web #816).
  func testALinkedAppleIsManagedWithoutRecovery() {
    let app = launch("accounts,badges,appleLink", linked: "apple,steam")
    XCTAssertTrue(app.buttons["home-settings"].appears(within: 15))
    app.buttons["home-settings"].tap()
    let methods = app.descendants(matching: .any)["account-methods"]
    XCTAssertTrue(methods.appears(within: 5), "Sign-in methods is in Settings")
    methods.tap()
    XCTAssertTrue(app.buttons["manage-apple"].appears(within: 5), "Manage Apple")
    XCTAssertFalse(app.buttons["manage-steam"].exists, "Steam waits for recovery")
    XCTAssertFalse(app.buttons["recovery-add"].exists, "so does a recovery email")
    save("manage-apple")
  }

  /// Apple's hidden addresses are long: "Signed in as" was squeezed to a column of single
  /// letters beside one (Jamie, 2026-12-23).
  func testAHiddenAddressLeavesItsLabelReadable() {
    let app = launch("accounts", linked: "apple", more: ["REVIEW_EMAIL": "abcde12fgh@privaterelay.appleid.com"])
    XCTAssertTrue(app.buttons["home-settings"].appears(within: 15))
    app.buttons["home-settings"].tap()
    let row = app.descendants(matching: .any)["account-email"]
    XCTAssertTrue(row.appears(within: 5))
    for _ in 0..<6 where !row.isHittable { app.swipeUp() }
    save("hidden-address")
    XCTAssertLessThan(row.frame.height, 90, "the label is on one line")
  }

  /// The card is the web's: the name typed, the kings in one row to swipe, SAVE off until
  /// one is picked, and why once there is a name to save.
  func testANewProfileSaysWhySaveIsOff() {
    let app = launch("accounts,typedNames", more: ["REVIEW_CARD": "none"])
    XCTAssertTrue(app.buttons["home-make-card"].appears(within: 15))
    app.buttons["home-make-card"].tap()
    let make = app.buttons["MAKE YOUR PROFILE"]
    if make.appears(within: 3) { make.tap() }
    let field = app.textFields["card-name-typed-field"]
    XCTAssertTrue(field.appears(within: 5), "the name is typed")
    let needed = app.staticTexts["card-king-needed"]
    XCTAssertFalse(needed.exists, "nothing to save yet")
    XCTAssertFalse(app.buttons["card-save"].isEnabled)
    save("new-profile")
    field.tap()
    field.typeText("Ada Birch\n")
    XCTAssertTrue(needed.appears(within: 5), "it asks for a king")
    XCTAssertFalse(app.buttons["card-save"].isEnabled)
    let king = app.buttons["card-king-day-king"]
    for _ in 0..<8 where !king.isHittable {
      app.descendants(matching: .any)["card-kings"].firstMatch.swipeLeft()
    }
    king.tap()
    XCTAssertTrue(app.buttons["card-save"].isEnabled, "picked, SAVE is on")
    XCTAssertFalse(needed.exists)
    XCTAssertTrue(app.staticTexts["card-king-said"].label.contains("28"), app.staticTexts["card-king-said"].label)
    save("new-profile-ready")
  }

  /// EDIT opens on the player's own name and king, the king in sight in its row.
  func testTheProfileEditorOpensOnWhatIsSaved() {
    let app = launch("accounts,badges,typedNames")
    XCTAssertTrue(app.buttons["home-account"].appears(within: 15))
    app.buttons["home-account"].tap()
    let edit = app.buttons["account-card-edit"]
    XCTAssertTrue(edit.appears(within: 5))
    edit.tap()
    let field = app.textFields["card-name-typed-field"]
    XCTAssertTrue(field.appears(within: 5))
    XCTAssertFalse((field.value as? String ?? "").isEmpty, "the saved name")
    XCTAssertTrue(app.buttons["card-save"].isEnabled)
    save("edit-profile")
  }

  /// A mode's shared pitch takes a player by their profile, so one who has none is told so
  /// and brought to the card, not told to check the connection. LATER comes back to the mode.
  func testAModesPitchAsksForAProfileFirst() throws {
    let listener = try fixture()
    defer { listener.cancel() }
    let port = try XCTUnwrap(listener.port?.rawValue)
    // PITCH_CARD_REVIEW opens on Pitches; Home opens on PLAY, as for a player
    let app = launch("accounts,pitches", port: String(port), more: ["REVIEW_CARD": "none", "HOME_TAB": "play"], arguments: ["-pitch.finishedGame", "YES", "-AppleLanguages", "(en)"])
    let any = { (id: String) in app.descendants(matching: .any)[id].firstMatch }
    func ask(_ from: String) {
      XCTAssertTrue(any("hand.makeProfile").appears(within: 10), from)
      XCTAssertEqual(any("hand.notice").label, "Make your profile", from)
      XCTAssertEqual(any("hand.notice.line").label, "No profile yet. Make one so players see your name and king.", from)
      XCTAssertFalse(any("hand.join").exists, from)
      XCTAssertFalse(app.alerts.firstMatch.exists, from)
    }
    app.open(URL(string: "https://play.throwingwood.com/p/cpfn6uwazzzz")!)
    ask("a friend's link")
    save("mode-link-no-profile")
    any("hand.makeProfile").tap()
    XCTAssertTrue(app.staticTexts["card-king-said"].appears(within: 5), "the profile's card")
    app.buttons["LATER"].tap()
    ask("after LATER")
    any("hand.exit").tap()
    XCTAssertTrue(any("modes-now").appears(within: 10), "HOME is Home")
  }

  /// Chips (3.0) in the Locker: hidden while social.chips is off, shown when it is on, or
  /// with it off for an account the api marks `preview`.
  func testChipsShowWithTheSwitchOrAPreview() {
    for (social, review, shown) in [
      ("accounts,badges,emotes", "1", false), ("accounts,badges,chips,emotes", "1", true),
      ("accounts,badges", "preview", true),
    ] {
      let app = launch(social, chips: review)
      let any = { (id: String) in app.descendants(matching: .any)[id] }
      XCTAssertTrue(app.buttons["home-account"].appears(within: 15), "signed in")
      let locker = app.buttons["tab-locker"]
      if shown {
        XCTAssertTrue(locker.appears(within: 5), "the Locker (\(social), \(review))")
        locker.tap()
        XCTAssertTrue(any("account-chips").appears(within: 5), "chips show (\(social), \(review))")
        XCTAssertTrue(app.staticTexts["3 more matches earn chips today."].exists, "today's kubbs")
        XCTAssertEqual(any("chips-kubbs").label, "3 of 5 kubbs standing")
      } else {
        XCTAssertFalse(locker.waitForExistence(timeout: 2), "no Locker while chips are off")
        XCTAssertFalse(any("account-chips").exists, "no chips while the switch is off")
      }
      app.terminate()
    }
  }
  private func fixture(saved: XCTestExpectation? = nil, bought: XCTestExpectation? = nil,
                       posted: XCTestExpectation? = nil, receipt: DispatchSemaphore? = nil,
                       replied: XCTestExpectation? = nil) throws -> NWListener {
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let listener = try NWListener(using: parameters)
    let ready = expectation(description: "Locker fixture")
    listener.stateUpdateHandler = { state in if case .ready = state { ready.fulfill() } }
    listener.newConnectionHandler = { connection in
      connection.start(queue: .global())
      connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
        let request = String(decoding: data ?? Data(), as: UTF8.self)
        let body: String
        // every emote's picture: an orange disc
        if request.prefix(while: { $0 != "\r" }).contains(".png") {
          let disc = UIGraphicsImageRenderer(size: CGSize(width: 164, height: 120)).pngData { c in
            UIColor.orange.setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 32, y: 10, width: 100, height: 100))
          }
          let head = "HTTP/1.1 200 OK\r\nContent-Type: image/png\r\nContent-Length: \(disc.count)\r\nConnection: close\r\n\r\n"
          connection.send(content: Data(head.utf8) + disc, completion: .contentProcessed { _ in connection.cancel() })
          return
        }
        if request.hasPrefix("POST /api/game ") {
          posted?.fulfill()
          if let receipt, receipt.wait(timeout: .now() + 10) == .timedOut {
            connection.cancel()
            return
          }
          // A synthetic receipt exercises rendering independently of payout rules.
          body = #"{"ok":true,"reward":{"amount":42,"balance":321}}"#
        } else if request.hasPrefix("GET /api/account/badges?variant=any ") {
          body = """
            {"groups":[{"id":"kingrace","name":"King Race"}],"badges":[
              {"id":"nothingWasted","group":"kingrace","name":"Nothing wasted","best":true,
               "words":"Use fewer batons.","levels":{"beginner":20,"club":14,"pro":9},
               "count":12,"level":"club","earned":{"club":123}}]}
            """
        } else if request.hasPrefix("GET /api/pitch/cpfn6uwazzzz?") {
          body = #"{"pitch":{"code":"cpfn6uwazzzz","variant":"baseball","scene":"day"}}"#
        } else if request.hasPrefix("GET /api/account/badges ") {
          body = #"{"badges":[],"levels":0,"adornment":0}"#
        } else if request.hasPrefix("GET /art/emotes/catalog.json") {
          body = """
            {"schemaVersion":1,"catalogRevision":"aaaaaaaaaaaa","emotes":[
            {"id":"ready","n":1,"defaultAvailable":true,"asset":"r.png","still":"rs.png"},
            {"id":"crown-tip","n":2,"defaultAvailable":true,"asset":"c.png","still":"cs.png"},
            {"id":"new-wave","tier":"beginner","n":3,"asset":"n.png","still":"ns.png"}]}
            """
        } else if request.hasPrefix("GET /api/account/emotes ") {
          body = #"{"owned":["ready","crown-tip"],"fav":["ready"],"prices":{"beginner":250},"balance":500}"#
        } else if request.hasPrefix("PUT /api/account/emotes/fav ") {
          saved?.fulfill()
          body = #"{"fav":["ready","crown-tip"]}"#
        } else if request.hasPrefix("POST /api/account/emotes/buy ") {
          bought?.fulfill()
          body = #"{"owned":["ready","crown-tip","new-wave"],"fav":["ready"],"balance":250,"bought":true}"#
        } else {
          body = "{}"
        }
        let response = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        connection.send(content: Data(response.utf8), completion: .contentProcessed { error in
          if error == nil, request.hasPrefix("POST /api/game ") { replied?.fulfill() }
          connection.cancel()
        })
      }
    }
    listener.start(queue: .global())
    wait(for: [ready], timeout: 5)
    return listener
  }

  func testSoloReceiptReachesTheWinnerCard() throws {
    let posted = expectation(description: "Solo game posted once")
    let receipt = DispatchSemaphore(value: 0)
    let replied = expectation(description: "Receipt delivered during Replay")
    let listener = try fixture(posted: posted, receipt: receipt, replied: replied)
    defer { listener.cancel() }
    let port = try XCTUnwrap(listener.port).rawValue
    let app = launch("accounts,badges,chips", port: String(port), backyard: true)
    // With Throw for first enabled, a resignation waits for both opening throws.
    let options = app.buttons["by-options"]
    XCTAssertTrue(options.appears(within: 15))
    options.tap()
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'seg-Throw for first-' AND label ==[c] 'Off'")).firstMatch.tap()
    app.buttons["by-options-sheet-close"].tap()
    app.buttons["start"].tap()
    // A clean installation opens the guided hand before this match. Its
    // Menu is a different control and cannot resign the pending game.
    let skip = app.buttons["hand.skipLesson"]
    if skip.waitForExistence(timeout: 6) {
      skip.tap()
      XCTAssertTrue(skip.waitForNonExistence(timeout: 5))
    }
    let menu = app.buttons["Menu"]
    XCTAssertTrue(menu.appears(within: 12))
    menu.tap()
    app.buttons["RESIGN"].tap()
    app.buttons["resign-yes"].tap()
    wait(for: [posted], timeout: 15)
    // Hold the response until Replay owns the visible board. DONE must
    // restore the original match's card with the late reward, without reposting.
    app.buttons["winner-replay"].tap()
    let done = app.buttons["replay-close"]
    XCTAssertTrue(done.appears(within: 5))
    receipt.signal()
    wait(for: [replied], timeout: 5)
    done.tap()
    let chips = app.descendants(matching: .any)["end-chips"]
    XCTAssertTrue(chips.appears(within: 10))
    XCTAssertTrue(chips.label.contains("+42 chips"))
    XCTAssertFalse(app.buttons["end-signin"].exists)
  }

  func testLockerKeepsAFavoriteThroughAPurchase() throws {
    let saved = expectation(description: "Favorite saved")
    let bought = expectation(description: "Bought once")
    let listener = try fixture(saved: saved, bought: bought)
    defer { listener.cancel() }
    let port = try XCTUnwrap(listener.port).rawValue
    let app = launch("accounts,pitches,badges,chips,emotes", chips: "1", port: String(port))
    let locker = app.buttons["tab-locker"]
    XCTAssertTrue(locker.appears(within: 12))
    locker.tap()
    let favorite = app.buttons["emote-tile-crown-tip"]
    guard favorite.appears(within: 8) else { return XCTFail("Missing emote collection") }
    favorite.tap()
    wait(for: [saved], timeout: 5)
    let tile = app.buttons["emote-card-new-wave"]
    XCTAssertTrue(tile.appears(within: 5))
    tile.tap()
    app.buttons["emote-buy-yes"].tap()
    wait(for: [bought], timeout: 5)
    XCTAssertTrue(app.buttons["emote-tile-new-wave"].appears(within: 8))
    XCTAssertTrue(favorite.isSelected)
  }

  /// Bought in the Shop, the card closes by itself and the way back still works.
  func testABoughtEmoteLeavesTheShopsCard() throws {
    let bought = expectation(description: "Bought once")
    let listener = try fixture(bought: bought)
    defer { listener.cancel() }
    let port = try XCTUnwrap(listener.port).rawValue
    let app = launch("accounts,pitches,badges,chips,emotes", chips: "1", port: String(port))
    let locker = app.buttons["tab-locker"]
    XCTAssertTrue(locker.appears(within: 12))
    locker.tap()
    let shop = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'locker-shop'")).firstMatch
    XCTAssertTrue(shop.appears(within: 8))
    shop.tap()
    let tile = app.buttons["emote-card-new-wave"]
    XCTAssertTrue(tile.appears(within: 5))
    tile.tap()
    let buy = app.buttons["emote-buy-yes"]
    XCTAssertTrue(buy.appears(within: 5))
    buy.tap()
    wait(for: [bought], timeout: 5)
    XCTAssertTrue(app.buttons["emote-buy-close"].waitForNonExistence(timeout: 6))
    let back = app.buttons["locker-back"]
    XCTAssertTrue(back.isHittable)
    back.tap()
    XCTAssertTrue(app.buttons["emote-tile-new-wave"].appears(within: 8), "one press goes back")
  }
}
