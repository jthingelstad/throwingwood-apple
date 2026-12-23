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
      #expect(HeaderWords.aimsAt("FIELD 2") == "2 Feldkubbs")
      #expect(HandoffWords.line(batons: 6, kubbs: 1, at: nil) == "Wirf einen Kubb in die andere Hälfte.")
      #expect(HandoffWords.line(batons: 6, kubbs: 0, at: "FIELD 1") == "Sechs Wurfhölzer. Zuerst einen Feldkubb abräumen.")
      #expect(LobbyWords.throwLine("easy") == "Wurf: Leicht")
      words.use(.sv)
      #expect(Badges.levelNames["one"] == "Erhållet")
      #expect(BadgeWords.gotIt == "Erhållet")
      #expect(GiftWords.ok == "JAG FÖRSTÅR")
      #expect(LobbyWords.newerOff(["Vind"]).hasPrefix("Vind är inte med i det här spelet."))
      #expect(LobbyWords.newerOff(["Vind", "Stapling"]).hasPrefix("Vind och Stapling är inte med i det här spelet."))
      #expect(SeatWords.throwing("Open") == "Open kastar")
      #expect(HeaderWords.aimsAt("FIELD 2") == "2 fältkubbar")
      #expect(HandoffWords.line(batons: 6, kubbs: 2, at: nil) == "Kasta två kubbar på andra planhalvan.")
    }
  }

  @Test func guestAndBotWireNamesStayCanonicalAcrossLanguageChanges() {
    let yard = Backyard(sides: 2, a: ["pro"], b: ["beginner", "beginner"])
    let words = ScreenWords()
    let reference = yard.teams(you: .object([("name", .string("Open"))])).teams.json.text
    ScreenWords.$shared.withValue(words) {
      for language in [GameLanguage.sv, .de, .en] {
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
      for language in [GameLanguage.de, .sv] {
        words.use(language)
        #expect(result.shownRest == "Test 2.4 1,20 m · Open 0,42 m")
        #expect(StandPad.metres(-2.4) == "2,4 M")
        #expect(PlanScale.amount(0.001, kubb: true) == "<0,01")
        #expect(PlanScale.amount(1.25, kubb: true) == "1,25")
        #expect(PlanScale.sideAmountText(-1.25, kubb: true) == (language == .de ? "1,25 links" : "1,25 vänster"))
      }
    }
  }

  @Test func presentationDoesNotChangeEngineCodesOrReplays() throws {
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
    }
  }
}
