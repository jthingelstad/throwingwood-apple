import KubbPitch
import Testing

@testable import KubbRenderer

/// The pitch display's words (docs/TVOS.md).
@Suite struct TVWordsTests {
  @Test func theStartSaysItsWords() {
    #expect(TVHomeWords.practice == "PRACTICE")
    #expect(TVHomeWords.checkRemote == "CHECK THE REMOTE")
    #expect(SceneWords.play("Snow") == "PLAY SNOW")
    #expect(TVHomeWords.startOn("Snow") == "START ON SNOW")
    #expect(TVHomeWords.practiceOn("Black & White") == "PRACTICE ON BLACK & WHITE")
  }

  @Test func theLobbySaysItsWords() {
    #expect(TVLobbyBoardWords.emptySideBot("club") == "Club Bot")
    #expect(TVLobbyBoardWords.emptySideBot(nil) == "Bot")
    #expect(TVLobbyBoardWords.openSeat == "Open seat")
    #expect(TVLobbyBoardWords.scan == "Scan to join with your phone")
  }
}
