import KubbPitch
import Testing

@testable import KubbRenderer

/// The Apple TV's 2.1.2 words (the canvas's Devices board and the Pin board's frame 5):
/// the home, the lobby and the PIN under the QR code.
@Suite struct TVWordsTests {
  @Test func theHomeSaysTheBoardsWords() {
    #expect(TVHomeWords.practice == "PRACTICE")
    #expect(TVHomeWords.checkRemote == "CHECK THE REMOTE")
    #expect(TVHomeWords.newPitch == "NEW PITCH" && TVHomeWords.watch == "WATCH" && TVHomeWords.hostOwn == "HOST")
    #expect(TVHomeWords.codeLine.hasPrefix("The twelve letters"))
    #expect(SceneWords.play("Snow") == "PLAY SNOW")
    #expect(TVHomeWords.startOn("Snow") == "START ON SNOW")
    #expect(TVHomeWords.practiceOn("Black & White") == "PRACTICE ON BLACK & WHITE")
  }

  @Test func theLobbySaysTheBoardsWords() {
    #expect(TVLobbyBoardWords.addBot == "Add a bot")
    #expect(TVLobbyBoardWords.emptySideBot("club") == "Club Bot")
    #expect(TVLobbyBoardWords.emptySideBot(nil) == "Bot")
    #expect(TVLobbyBoardWords.openSeat == "Open seat")
    #expect(TVLobbyBoardWords.scan == "Scan to join with your phone")
    #expect(TVLobbyBoardWords.start == "START")
  }

  @Test func thePinShowsUnderTheCodeUntilHidden() {
    #expect(TVPinWords.kicker("Frosty Lantern") == "FROSTY LANTERN · JOIN ON YOUR PHONE")
    #expect(TVPinWords.kicker(nil) == "JOIN ON YOUR PHONE")
    var state = TVPinState()
    #expect(state.block(on: false, digits: "4827") == .none)
    #expect(state.block(on: true, digits: "4827") == .pin(big: "PIN 4827", line: "Scan the code, then type the PIN."))
    #expect(state.block(on: true, digits: nil) == .unknown(TVPinWords.notKnown))
    #expect(state.toggleTitle(on: true, digits: "4827") == "HIDE PIN")
    #expect(state.toggleTitle(on: true, digits: nil) == nil)
    #expect(state.toggleTitle(on: false, digits: "4827") == nil)
    state.toggle()
    #expect(state.block(on: true, digits: "4827") == .pin(big: "PIN · · · ·", line: TVPinWords.hiddenLine))
    #expect(state.toggleTitle(on: true, digits: "4827") == "SHOW PIN")
    state.toggle()
    #expect(state.shown)
  }

  @Test func aFreshPinIsFourNumbersNobodyGuesses() {
    #expect(TVPinState.guessable("1111"))
    #expect(TVPinState.guessable("1234"))
    #expect(TVPinState.guessable("9876"))
    #expect(!TVPinState.guessable("4827"))
    for _ in 0..<500 {
      let pin = TVPinState.fresh(not: "4827")
      #expect(PinWords.isPin(pin))
      #expect(pin != "4827")
      #expect(!TVPinState.guessable(pin))
    }
  }
}
