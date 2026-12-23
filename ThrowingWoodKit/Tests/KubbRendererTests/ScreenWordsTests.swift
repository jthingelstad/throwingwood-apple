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
      #expect(result.shownRest == "1.2 M ENTFERNT")
      #expect(result.words.map(\.displayed) == ["UNRUHIG", "KRAFT PASST"])
      #expect(result.words.map(\.offTarget) == [true, false])
      #expect(VerdictWords.arrow(result.words[0].text) == .wavy)
      #expect(result.flag == "2 DOWN")
      #expect(ShotReplay.notable(result))
      #expect(result.shownFlag == "2 DOWN")
    }
  }
}
