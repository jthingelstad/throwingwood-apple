import Foundation
import Testing

@testable import KubbRenderer

/// Every setting lives where its scope says (the owner's sheet, 2026-11-20): the
/// device's (name, sound, haptics, meter and its side, the app icon) together in Settings,
/// reached from home and from inside a match; the game's on the match options (the
/// solo options, the practice menu, the lobby) and nowhere else.
@MainActor struct SettingsScopesTests {
  private func defaults(_ values: [String: String]) -> UserDefaults {
    let name = "player-name-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    for (k, v) in values { d.set(v, forKey: k) }
    return d
  }

  // MARK: where each setting is presented (the app's screens)

  private var app: URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appending(path: "../../../ThrowingWood").standardized
  }
  private func file(_ name: String) throws -> String {
    try String(contentsOf: app.appending(path: name), encoding: .utf8)
  }
  private func body(_ name: String, _ view: String) throws -> String {
    let text = try file(name)
    let start = try #require(text.range(of: "struct \(view): View"), "\(view) in \(name)")
    let rest = text[start.upperBound...]
    let end = rest.range(of: "\nstruct ")?.lowerBound ?? rest.endIndex
    return String(rest[..<end])
  }

  /// The device's controls (feedback and the app icon) are made in one file only,
  /// and Settings has them all. The name is the device's too, picked in its name row in
  /// Settings and in the You row of a set-up screen (the solo card, the lobby), as on the
  /// web; nothing types it.
  @Test func theDevicesSettingsAreTogetherInSettings() throws {
    let controls = ["FeedbackSettings(", "AppIconSettings("]
    let files = try FileManager.default.contentsOfDirectory(atPath: app.path).filter { $0.hasSuffix(".swift") }
    for name in files where name != "Settings.swift" {
      let text = try file(name)
      for c in controls { #expect(!text.contains(c), "\(name) presents \(c) outside Settings") }
      #expect(!text.contains("$model.name"), "\(name) binds the name")
      #expect(!text.contains("model.nameRow"), "\(name) makes the device's name row outside Settings.swift")
    }
    // Settings' rows (web 3.0.8, the Settings board): a guest's "Your name for now" with
    // SHUFFLE (signed in, the profile names the player), then "This device"
    let settings = try body("Settings.swift", "DeviceRows")
    for c in controls + ["GuestNameRow(model: model)", "model.profileName == nil", "ThrowRow(model: model)"] {
      #expect(settings.contains(c), "Settings has \(c)")
    }
    // the card over a match draws the rows; the page over the tabs (3.1, the web's
    // settings.jsx) the same settings as rows that open a card of choices, then the account
    #expect(try body("Settings.swift", "SettingsCard").contains("DeviceRows(model: model"))
    let over = try body("Settings.swift", "SettingsOver")
    for c in [
      "model.profileName == nil", "model.feedback.sound", "model.feedback.haptics",
      "AppIconSettings(", "model.throwLevel", "model.account.setNewsletter", "confirmSignOutAll", "confirmDelete",
    ] {
      #expect(over.contains(c), "Settings over the tabs has \(c)")
    }
    // a Mac cannot play a haptic: both switches are behind the one check
    let feedback = try body("GameFeedback.swift", "FeedbackSettings")
    #expect(feedback.contains("#if targetEnvironment(macCatalyst)\n      false"))
    #expect(feedback.contains("if Self.offersHaptics {\n        FormRow(gameText(\"Haptics\"))"))
    #expect(over.contains("if FeedbackSettings.offersHaptics {\n        row(onOff(SettingsTabWords.haptics"))
    // You is a tab of its own, with nothing from Settings on it but the row that opens it
    let you = try body("YouTab.swift", "YouTab")
    #expect(you.contains("model.openSettings()") && !you.contains("DeviceRows(") && !you.contains("feedback."))
    for name in files where name != "Settings.swift" {
      // the player card's name is picked the same way (Account.swift: the web's card)
      // (read first: #expect's || takes its right side as a closure that cannot throw)
      let source = try file(name)
      #expect(
        name == "Account.swift" || !source.contains("NamePickerView("),
        "\(name) shows the whole name picker outside Settings")
      #expect(!source.contains("model.namePicker"), "\(name) uses the device's picker outside Settings")
    }
    // the Backyard shows your name on your seat, the name a match is played under
    #expect(try body("BackyardLobby.swift", "BackyardLobby").contains("name: model.playedName"))
    // the lobby's You row: the name played under, plain, never picked there (the Lobby board)
    let lobby = try body("PitchLobby.swift", "LobbyCard")
    #expect(lobby.contains("model.playedName") && !lobby.contains("GuestNameRow(") && !lobby.contains("shuffle"))
  }

  /// No name is typed anywhere but the one typed-name field (the owner, 2026-11-21; 3.0's
  /// typed names, behind `social.typedNames`, are `TypedNameField`, used by the player card
  /// and the making card alone): the only other text fields are the
  /// pitch code to join, Send feedback's answers, which go privately to the developer, the
  /// sign-in's address and code, Find by tag's tag (3.0), the four-number PIN (the host's in 2.1.2, the making
  /// card's in 3.0), the town searches
  /// (a city is picked from the api's list, never typed in as it is shown), and Sign-in
  /// methods' three (2026-12-20): the Steam code, the recovery email and its verification
  /// code. Each field by its first argument, a literal or not.
  @Test func noNameIsTyped() throws {
    let files = try FileManager.default.contentsOfDirectory(atPath: app.path).filter { $0.hasSuffix(".swift") }
    var fields: [String] = []
    for name in files {
      let text = try file(name)
      for m in text.matches(of: /TextField\(([^,]*),/) { fields.append(String(m.1)) }
      #expect(
        ["TypedNameField.swift", "Account.swift", "MakePitch.swift"].contains(name) || !text.contains("NameField"),
        "\(name) keeps a name field")
    }
    #expect(
      fields.sorted()
        == [
          // Sign-in methods (SignInMethods.swift): none of the three takes a name
          #"gameText("Recovery email")"#,  // an address to sign in without Apple, never shown to players
          #""STEAM-K7QM-3RXT""#,  // the pairing code the Steam game shows, typed to link it
          #"gameText("Verification code")"#,  // the six digits mailed to the recovery address
          #""""#, "AccountText.cityPrompt", "AccountText.code", "AccountText.email", "JoinWords.label",
          #""""#,  // the PIN's four boxes (MakePitch.swift)
          "PickWords.field", "PlaceWords.townPrompt",
          "TagWords.findPlaceholder", "placeholder ?? TypedWords.placeholder(model.kind)",
        ].sorted())
    #expect(try file("ThrowReport.swift").contains(#"TextField("", text: $value"#))
  }

  /// Settings is reached from home and from inside a match: the match and pitch
  /// menus and the practice menu.
  @Test func settingsIsReachedFromHomeAndEveryMatch() throws {
    // home: the gear in the top bar for every player (web 3.1's TopBar and WideBar),
    // pushing Settings as a page (3.0.9)
    let bars = try file("HomeShell.swift")
    #expect(try body("HomeShell.swift", "GearButton").contains("Button(action: model.openSettings)"))
    #expect(bars.contains(".accessibilityLabel(BarWords.settings)"))
    #expect(try body("HomeShell.swift", "TopBar").contains("GearButton(model: model"))
    #expect(try body("HomeShell.swift", "WideBar").contains("GearButton(model: model"))
    #expect(try file("PickAPitch.swift").contains("case .settings: SettingsOver(model: model)"))
    // the menus' plain rows (the web's 3.1 menu) hold Settings, in every menu
    #expect(try body("MatchCards.swift", "MenuRows").contains("SettingsButton(model: model)"))
    #expect(try body("MatchCards.swift", "MatchMenu").contains("MenuRows(model: model"))
    #expect(try body("OnlineCards.swift", "OnlineMenu").contains("MenuRows(model: model"))
    // the practice menu is a card of its own (stage 3: its pop-ups became segmented bars)
    #expect(try body("MatchCards.swift", "PracticeMenu").contains("MenuRows(model: model"))
    // practice's MENU, upright and on its side: the strip's round MENU (PracticeLook)
    #expect(try body("ScoreStrip.swift", "PracticeLook").contains("model.screen = .practiceMenu"))
  }

  /// The practice menu's own option, Scene, is the game's, from the engine's card: its
  /// plate with CHANGE opening the scene picker (2.1.2, the web's MENU), never a native
  /// pop-up (the 1.0 system's controls). A scene is its surface and set (engine 1.10.0):
  /// no Surface row.
  @Test func thePracticeMenusRowsAreSegmentedBars() throws {
    let menu = try body("MatchCards.swift", "PracticeMenu")
    let view = try file("GameView.swift")
    #expect(menu.contains("options.card(model.practiceScene)"))
    #expect(menu.contains("SceneChoice(") && !menu.contains("setPracticeSurface"))
    #expect(!menu.contains("Picker("))
    #expect(!view.contains("Picker("))
  }

  /// No game setting hides in Settings: the options rows, the scene, the surface and
  /// Raising are the game's.
  @Test func noGameSettingIsInSettings() throws {
    let settings = try body("Settings.swift", "DeviceRows")
    for game in ["selections", "optionRows", "Surface", "practiceScene", "RaisingSetting", "raiseAutomatically", "online.option"] {
      #expect(!settings.contains(game), "Settings holds \(game)")
    }
  }
}
