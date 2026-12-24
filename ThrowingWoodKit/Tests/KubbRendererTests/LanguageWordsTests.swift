import Foundation
import KubbPitch
import Testing

@testable import KubbRenderer

// ci-reads: HandWords
@MainActor @Suite struct LanguageWordsTests {
  @Test func pickerHandScoreAndInvitationFollowTheSamePreference() {
    let suite = "LanguageWordsTests." + UUID().uuidString
    defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
    let api = AccountAPI(base: URL(string: "http://127.0.0.1:8798/api/")!, appVersion: "test",
      session: MemoryAccountSession()) { _ in throw URLError(.notConnectedToInternet) }
    let language = LanguageSettings(api: api, defaults: UserDefaults(suiteName: suite)!, languages: ["it", "sv-FI"])
    #expect(language.words.languageTitle == "Språk")
    #expect(GameLanguage.choices.map(language.words.languageName) == ["Automatiskt", "English", "Svenska", "Deutsch", "Español", "Dansk", "Français", "Nederlands"])
    #expect(language.words.button(.release) == "SLÄPP")
    #expect(language.words.finalScore(a: 2, b: 3) == "Slutresultat, 2 mot 3")
    #expect(language.words.shareMessage(nil) == "Kom och spela kubb med mig.")
    language.select(.de)
    #expect(language.words.languageTitle == "Sprache")
    #expect(language.words.shareTitle("Birke 50%") == "Birke 50% teilen")
    #expect(language.words.shareMessage("Kelp Cove") == "Spiel mit mir Kubb auf Kelp Cove.")
    #expect(language.words.askMaker("Ulf") == "Andere brauchen die PIN von Ulf.")
    #expect(language.words.button(.release) == "LOSLASSEN")
    var account = Account(id: "A", email: "guest@example.test", newsletter: false, card: nil)
    account.language = .en
    language.replaceSession(account, report: false)
    #expect(language.languageStatus == "Saved to your account.")
    #expect(language.words.invite == "INVITE BY LINK")
    #expect(language.words.shareMessage(nil) == SharePitch.message(nil))
    #expect(language.words.shareTitle("Cove") == SharePitch.title("Cove"))
    #expect(language.words.skipNote(true) == SharePitch.skipOn)
    language.replaceSession(nil)
    #expect(language.effective == .de)
    language.select(nil)
    #expect(language.words.button(.release) == "SLÄPP")
    language.select(.es)
    #expect(language.words.languageTitle == "Idioma")
    #expect(language.words.languageName(nil) == "Automático")
    #expect(language.languageStatus == "Se guarda en este dispositivo.")
    #expect(language.words.shareTitle("Open 50% {1}") == "Compartir Open 50% {1}")
    #expect(language.words.shareMessage("Kelp Cove") == "Ven a jugar al kubb conmigo en Kelp Cove.")
    #expect(language.words.button(.power) == "POTENCIA")
    #expect(language.words.finalScore(a: 2, b: 3) == "Resultado final, 2 a 3")
  }
}
