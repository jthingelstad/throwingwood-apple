import Foundation
import Observation
import Synchronization
import Testing

@testable import KubbPitch
@testable import KubbRenderer

// ci-reads: ScreenWords TypedNames DesignWords Recording HowToThrow TVWords
@MainActor @Suite struct ScreenWordsTests {
  /// Observe the value a screen renders, including nested title and button
  /// arrays. Keep this preference local so concurrent English contracts run
  /// unchanged.
  @Test func switchingUpdatesVisibleCopyAcrossSurfaces() {
    let words = ScreenWords()
    ScreenWords.$shared.withValue(words) {
      let changed = Mutex(false)
      withObservationTracking {
        #expect(HowToThrow.steps.first?.title == "Throw")
        #expect(TVHomeWords.practice == "PRACTICE")
      } onChange: {
        changed.withLock { $0 = true }
      }
      words.use(.sv)
      #expect(changed.withLock { $0 })
      #expect(TVHomeWords.practice == "TRÄNA")
      #expect(HowToThrow.title == "Så kastar du")
      #expect(TimedThrow.idlePrompt == "KASTA")
      #expect(MeterWords.showsDistance(TimedThrow.idlePrompt))
      #expect(BadgeWords.title == "Märken")
      #expect(BadgeWords.count("double", 2) == "2 dubblar")
      words.use(.de)
      #expect(HowToThrow.title == "So wirfst du")
      #expect(TVHomeWords.settings == "EINSTELLUNGEN")
      #expect(BadgeWords.title == "Abzeichen")
      #expect(TypedWords.type == "NAME EINGEBEN")
      #expect(PitchCardWords.open == "ÖFFNEN")
      #expect(words.label("Open") == "Offen")
      #expect(words.label("Unlisted future scene") == "Unlisted future scene")
      words.use(.en)
      #expect(TVHomeWords.practice == "PRACTICE")
      #expect(HowToThrow.title == "How to throw")
    }
  }

  /// The throw's step, the hand and a computer's name in every language, never the engine's
  /// English. A person who happens to be called a bot's name is not one: only `cpu` lanes are.
  @Test func theThrowAndTheBotsAreSaidInThePlayersLanguage() throws {
    let words = ScreenWords()
    try ScreenWords.$shared.withValue(words) {
      let lanes = #"{"left":5,"batons":0,"clock":0,"known":0,"kingOpen":false,"#
      let bot = try JSONDecoder().decode(RaceScore.Lane.self, from: Data((lanes + #""name":"Beginner Bot","cpu":true}"#).utf8))
      let person = try JSONDecoder().decode(RaceScore.Lane.self, from: Data((lanes + #""name":"Club Bot","cpu":false}"#).utf8))
      let said: [(GameLanguage, [String], String, String, String)] = [
        (.en, ["Throw", "Power", "Release"], "Beginner Bot", "Club Bot 2", "Throwing hand."),
        (.sv, ["Kasta", "Kraft", "Släpp"], "Nybörjarbot", "Klubbot 2", "Kasthand."),
        (.de, ["Werfen", "Kraft", "Loslassen"], "Anfängerbot", "Vereinsbot 2", "Wurfhand."),
        (.es, ["Lanzar", "Potencia", "Soltar"], "Bot principiante", "Bot de club 2", "Mano de lanzamiento."),
      ]
      for (language, steps, beginner, club, hand) in said {
        words.use(language)
        #expect([nil, "power", "release"].map(MeterWords.spokenStep) == steps)
        #expect(bot.shownName == beginner)
        #expect(person.shownName == "Club Bot")
        #expect(SeatWords.seatLabel("Club Bot 2") == club)
        #expect(SeatWords.seatLabel("Mighty Maple") == "Mighty Maple")
        #expect(MeterWords.spokenMeter(watching: false, hand: true).hasPrefix(hand))
      }
    }
  }

  /// About, its credits, and an app told to update (the web says to reload), in every language.
  @Test func aboutAndTheUpdateLineAreInEveryLanguage() {
    let words = ScreenWords()
    ScreenWords.$shared.withValue(words) {
      let said: [(GameLanguage, String, String, String)] = [
        (.en, "About", "Baseball Kubb was created by Andy Terveer.", "Update the app"),
        (.sv, "Om", "Andy Terveer skapade Baseball Kubb.", "Uppdatera appen"),
        (.de, "Über", "Andy Terveer hat Baseball Kubb erfunden.", "Aktualisiere die App"),
        (.es, "Acerca de", "Andy Terveer creó Baseball Kubb.", "Actualiza la app"),
      ]
      for (language, title, credit, update) in said {
        words.use(language)
        #expect(AboutWords.title == title)
        #expect(AboutWords.blocks.contains { $0.plain.contains(credit) })
        #expect(RefusalWords.start(PitchError("options"))?.hasPrefix(update) == true)
      }
    }
  }

  /// The credits are the web's in every language the app speaks: as many blocks, the same links.
  @Test func aboutsCreditsAreInEveryLanguage() throws {
    let english = try #require(AboutBlock.languages["en"])
    let links = { (blocks: [AboutBlock]) in blocks.map { $0.parts.compactMap(\.href) } }
    #expect(english.first?.kind == .lede)
    #expect(links(english).joined().count > 20)
    for language in GameLanguage.allCases {
      let blocks = try #require(AboutBlock.languages[language.rawValue])
      #expect(blocks.map(\.kind) == english.map(\.kind))
      #expect(links(blocks) == links(english))
      #expect(blocks.contains { $0.plain.contains("Tom Keekley") })
    }
    #expect(AboutWords.sections.flatMap { $0 } == AboutWords.blocks)
    #expect(AboutWords.sections.dropFirst().allSatisfy { $0.first?.kind == .heading })
  }

  /// "Throw" over Easy, Standard and Hard is a noun; the step on the dial is a verb.
  @Test func throwIsANounOverTheLevelsAndAVerbOnTheDial() {
    let words = ScreenWords()
    ScreenWords.$shared.withValue(words) {
      let said: [(GameLanguage, String, String)] = [
        (.en, "Throw", "Throw"), (.sv, "Kast", "Kasta"), (.de, "Wurf", "Werfen"), (.es, "Lanzamiento", "Lanzar"),
      ]
      for (language, heading, step) in said {
        words.use(language)
        #expect(ThrowChoice.label == heading)
        #expect(SettingsTabWords.throw == heading)
        #expect(HowToThrow.steps.first?.title == step)
        // a line with no words of its own for the sense says the plain ones
        #expect(gameText("Settings", sense: "heading") == gameText("Settings"))
      }
    }
  }

  @Test func danishFrenchAndDutchAreOffered() {
    #expect(GameLanguage.allCases == [.en, .sv, .de, .es, .da, .fr, .nl])
    #expect(GameLanguage.preferred(["da-DK", "sv-SE"]) == .da)
    let words = ScreenWords()
    ScreenWords.$shared.withValue(words) {
      let said = [GameLanguage.da, .fr, .nl].map { language in
        words.use(language)
        return gameText("Settings")
      }
      #expect(said == ["Indstillinger", "Réglages", "Instellingen"])
    }
  }

  /// Feedback from Settings has no game: the text, the language, the build and the screen
  /// (the web's captureSettings, src/net/report.js).
  @Test func aWrongTranslationIsSentWithItsLanguageAndNoGame() throws {
    let size = CGSize(width: 390, height: 844)
    let sent = try JSONNode.parse(PitchReport.settings(
      "  Udkast → indkast \n", language: .da, version: "4.0.0", size: size, scale: 3).text)
    #expect(sent["mode"]?.string == "settings" && sent["kind"]?.string == "feedback")
    #expect(sent["language"]?.string == "da" && sent["text"]?.string == "Udkast → indkast")
    #expect(sent["build"]?["version"]?.string == "4.0.0" && sent["viewport"]?["w"]?.int == 390)
    #expect(Set(sent.members.map(\.key)) == ["mode", "client", "language", "at", "build", "viewport", "kind", "text"])
    #expect(throws: PitchError.self) {
      try PitchReport.settings(" \n", language: .da, version: "4.0.0", size: size, scale: 3)
    }
  }

  @Test func onlyTheTemplateIsTranslated() {
    let words = ScreenWords()
    ScreenWords.$shared.withValue(words) {
      let name = "Settings {1} 100% 🪵"
      words.use(.de)
      #expect(TagWords.won(name) == name + " hat gewonnen")
      #expect(gameText("\(name) vs \("Open")") == name + " gegen Open")
      #expect(gameText("\(3) of \(10)") == "3 von 10")
      #expect(Names.teamDefault("A") == "Team A")
      words.use(.sv)
      #expect(TagWords.won(name) == name + " vann")
      #expect(gameText("\(3) of \(10)") == "3 av 10")
      #expect(Names.teamDefault("A") == "Team A")
      #expect(Names.computer == "Computer")
    }
  }

  @Test func actionsBadgeStatesAndInflectedVerbsHaveContext() {
    let words = ScreenWords()
    ScreenWords.$shared.withValue(words) {
      #expect(LobbyWords.newerOff(["Wind"]) == "Wind is off for this game: not every player has the newest Throwing Wood.")
      #expect(LobbyWords.newerOff(["Wind", "Stacking"]).hasPrefix("Wind and Stacking are off"))
      #expect(BadgeWords.gotIt == "Got it")
      #expect(GiftWords.ok == "GOT IT")
      words.use(.de)
      #expect(Badges.levelNames["one"] == "Erhalten")
      #expect(ChipsWords.parts(.init(played: 10, won: 10)) == "10 fürs Spielen + 10 für den Sieg")
      #expect(BadgeWords.nth(12, words.label("double")) == "Zum 12. Mal: Doppeltreffer.")
      #expect(BadgeWords.gotIt == "Erhalten")
      #expect(GiftWords.ok == "VERSTANDEN")
      #expect(LobbyWords.newerOff(["Wind"]) == "Wind ist in diesem Spiel deaktiviert. Nicht alle haben die neueste Version von Throwing Wood.")
      #expect(LobbyWords.newerOff(["Wind", "Stapeln"]).hasPrefix("Wind und Stapeln sind in diesem Spiel deaktiviert."))
      #expect(VersionWords.hostLine(["Ada"]).hasPrefix("Ada muss Throwing Wood aktualisieren"))
      #expect(VersionWords.hostLine(["Ada", "Bo"]).hasPrefix("Ada und Bo müssen Throwing Wood aktualisieren"))
      #expect(VersionWords.newer(["Ada"]).hasPrefix("Ada hat eine neuere Version"))
      #expect(VersionWords.newer(["Ada", "Bo"]).hasPrefix("Ada und Bo haben eine neuere Version"))
      #expect(SeatWords.throwing("Open") == "Open wirft")
      #expect(HeaderWords.aimsAt("FIELD 1") == "1 Feldkubb")
      #expect(HeaderWords.line(turn: 3, n: 1, of: 2, projectile: "kubb", rethrow: true).contains("erneut werfen 1"))
      #expect(HeaderWords.aimsAt("FIELD 2") == "2 Feldkubbs")
      #expect(HandoffWords.line(batons: 6, kubbs: 1, at: nil) == "Wirf einen Kubb in die andere Hälfte.")
      #expect(HandoffWords.line(batons: 6, kubbs: 0, at: "FIELD 1") == "Sechs Wurfhölzer. Zuerst einen Feldkubb abräumen.")
      #expect(LobbyWords.throwLine("easy") == "Wurf: Leicht")
      words.use(.sv)
      #expect(Badges.levelNames["one"] == "Erhållet")
      #expect(ChipsWords.parts(.init(played: 10, won: 10)) == "10 för matchen + 10 för vinst")
      #expect(BadgeWords.nth(12, words.label("double")) == "För 12:e gången: dubbel.")
      #expect(BadgeWords.gotIt == "Erhållet")
      #expect(GiftWords.ok == "JAG FÖRSTÅR")
      #expect(LobbyWords.newerOff(["Vind"]).hasPrefix("Vind är inte med i det här spelet, "))
      #expect(LobbyWords.newerOff(["Vind", "Stapling"]).hasPrefix("Vind och Stapling är inte med i det här spelet, "))
      #expect(SeatWords.throwing("Open") == "Open kastar")
      #expect(HeaderWords.aimsAt("FIELD 2") == "2 fältkubbar")
      #expect(HandoffWords.line(batons: 6, kubbs: 2, at: nil) == "Kasta två kubbar på andra planhalvan.")
    }
  }

  @Test func spanishKeepsPlayerNamesAndDistinguishesActionsFromStates() {
    let words = ScreenWords()
    ScreenWords.$shared.withValue(words) {
      words.use(.es)
      #expect(TVHomeWords.settings == "AJUSTES" && TVHomeWords.practice == "PRÁCTICA")
      #expect(HowToThrow.title == "Cómo lanzar")
      #expect(HandWords.selected.button(.release) == "SOLTAR")
      #expect(PitchCardWords.open == "ABRIR" && words.label("Open") == "Abierto")
      #expect(LobbyWords.away == "ausente" && words.label("Away") == "Visitante")
      #expect(LobbyWords.throwLine("easy") == "Lanzamiento: Fácil")
      #expect(gameText("throws") == "lanza")
      #expect(SeatWords.throwing("Open {1}") == "Open {1} lanza")
      #expect(VersionWords.hostLine(["Ada", "Bo"]).hasPrefix("Ada y Bo necesitan actualizar Throwing Wood"))
      #expect(VersionWords.newer(["Ada"]).hasPrefix("Ada tiene una versión"))
      #expect(BadgeWords.gotIt == "Conseguida" && GiftWords.ok == "ENTENDIDO")
      #expect(BadgeWords.nth(12, "doble") == "Tu doble n.º 12.")
      #expect(BadgeWords.nth(3, "victoria") == "Tu victoria n.º 3.")
      #expect(PlayerWords.levels(1) == "1 nivel de insignias")
      #expect(PlayerWords.levels(2) == "2 niveles de insignias")
      #expect(ChipsWords.parts(.init(played: 10, won: 10)) == "10 por jugar + 10 por ganar")
      #expect(ChipsWords.lost("Open") == "Jugaste contra Open")
      #expect(PitchCardWords.stakesTitle("Cove") == "¿Desmontar el campo Cove?")
      #expect(HandoffWords.line(batons: 1, kubbs: 0, at: "FIELD 2") == "Un palo. Dos kubbs de campo por derribar primero.")
    }
  }

  @Test func guestAndBotWireNamesStayCanonicalAcrossLanguageChanges() {
    let yard = Backyard(sides: 2, a: ["pro"], b: ["beginner", "beginner"])
    let words = ScreenWords()
    let reference = yard.teams(you: .object([("name", .string("Open"))])).teams.json.text
    ScreenWords.$shared.withValue(words) {
      for language in GameLanguage.allCases {
        words.use(language)
        #expect(yard.teams(you: .object([("name", .string("Open"))])).teams.json.text == reference)
        #expect(yard.names.b == ["Beginner Bot", "Beginner Bot 2"])
        #expect((yard.displayNames.b == yard.names.b) == (language == .en))
      }
      words.use(.de)
      #expect(PickWords.noMatch("Open {0}") == "Kein Spielfeld mit dem Namen „Open {0}“.")
    }
  }

  @Test func distancesAndSpinKeepPrecisionWithoutReformattingNames() throws {
    let result = try JSONDecoder().decode(ThrowResult.self, from: Data("""
      {"togo":true,"togoTeams":{"A":"Test 2.4","B":"Open"},"A":{"gap":1.2},"B":{"mm":420}}
      """.utf8))
    let words = ScreenWords()
    ScreenWords.$shared.withValue(words) {
      #expect(result.shownRest == "Test 2.4 1.20 m · Open 0.42 m")
      #expect(StandPad.metres(-2.4) == "2.4 M")
      #expect(PlanScale.sideAmountText(-1.25, kubb: true) == "1.25 left")
      for (language, left) in [(GameLanguage.de, "links"), (.sv, "vänster"), (.es, "izquierda")] {
        words.use(language)
        #expect(result.shownRest == "Test 2.4 1,20 m · Open 0,42 m")
        #expect(StandPad.metres(-2.4) == "2,4 M")
        #expect(PlanScale.amount(0.001, kubb: true) == "<0,01")
        #expect(PlanScale.amount(1.25, kubb: true) == "1,25")
        #expect(PlanScale.sideAmountText(-1.25, kubb: true) == "1,25 " + left)
      }
    }
  }

  @Test func presentationDoesNotChangeEngineCodesOrReplays() throws {
    let single = try JSONDecoder().decode(ThrowResult.self, from: Data(#"{"flag":"1 DOWN"}"#.utf8))
    let row = try JSONDecoder().decode(MatchOption.self, from: Data(#"["wind","Wind",[["light","Light"]]]"#.utf8))
    let result = try JSONDecoder().decode(ThrowResult.self, from: Data("""
      {"flag":"2 DOWN","restText":"1.2 M AWAY","verdicts":{"power":"ON","steady":"SHAKY"}}
      """.utf8))
    let words = ScreenWords()
    ScreenWords.$shared.withValue(words) {
      #expect(row.choices == [["light", "Light"]])
      words.use(.de)
      #expect(row.id == "wind")
      #expect(row.choices == [["light", "Leicht"]])
      #expect(result.headline == "2 GEFALLEN")
      #expect(result.shownRest == "1,2 M ENTFERNT")
      #expect(result.restText == "1.2 M AWAY")
      #expect(result.words.map(\.displayed) == ["UNRUHIG", "KRAFT PASST"])
      #expect(result.words.map(\.offTarget) == [true, false])
      #expect(VerdictWords.arrow(result.words[0].text) == .wavy)
      #expect(result.flag == "2 DOWN")
      #expect(ShotReplay.notable(result))
      #expect(result.shownFlag == "2 DOWN")
      words.use(.es)
      #expect(single.headline == "1 DERRIBADO" && single.flag == "1 DOWN")
      #expect(result.headline == "2 DERRIBADOS")
      #expect(result.shownRest == "A 1,2 M")
      #expect(result.restText == "1.2 M AWAY" && result.flag == "2 DOWN")
      #expect(ShotReplay.notable(result))
    }
  }
}
