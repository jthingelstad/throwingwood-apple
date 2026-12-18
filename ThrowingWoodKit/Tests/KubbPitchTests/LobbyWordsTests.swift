import Foundation
import Testing

@testable import KubbPitch

/// The lobby's words and rules (3.1), the web's src/ui/lobby-words.js `headFacts`,
/// `gameLine`, `watchingLine`, `seatPlan`, `shuffled` and src/ui/lobby.js's seat lines and
/// `hintOf`, case for case.
struct LobbyWordsTests {
  @Test func thePillSaysThePitch() {
    let lasting = LobbyWords.headFacts(scene: "Beach", mode: .nearby, pin: true, quick: false, house: nil, tag: "#PK7MPQ2R")
    #expect(lasting.words == "Beach · Nearby" && lasting.pin && lasting.tag == "#PK7MPQ2R")
    let quick = LobbyWords.headFacts(scene: "Park", mode: .open, pin: true, quick: true, house: nil, tag: "#X")
    #expect(quick.words == "Park · today only" && !quick.pin && quick.tag == nil)
    let house = LobbyWords.headFacts(scene: "Park", mode: nil, pin: false, quick: false, house: "club")
    #expect(house.words == "Park · House · Club" && !house.pin)
    #expect(LobbyWords.headFacts(scene: "Snow", mode: .invite, pin: false, quick: false, house: nil).words == "Snow · Invite only")
    #expect(LobbyWords.modeWord(.open) == "Open pitch")
  }

  @Test func thePillIsReadAsOneLine() {
    let lasting = LobbyWords.headFacts(scene: "Camping", mode: .invite, pin: true, quick: false, house: nil, tag: "#PK7MPQ2R")
    #expect(LobbyWords.headSpoken(lasting) == "Camping · Invite only · PIN · #PK7MPQ2R")
    let plain = LobbyWords.headFacts(scene: "Park", mode: .open, pin: false, quick: false, house: nil)
    #expect(LobbyWords.headSpoken(plain, status: "Reconnecting…") == "Park · Open pitch · Reconnecting…")
  }

  @Test func thisGameIsOneLine() {
    let options = ["opening": "2-4-6", "raising": "hand", "wind": "off", "togo": "off"]
    #expect(LobbyWords.gameLine(options, wind: "Off") == "2-4-6 · wind off")
    let more = ["opening": "six", "raising": "auto", "wind": "light", "togo": "on"]
    #expect(LobbyWords.gameLine(more, wind: "Light") == "6 batons · raise auto · wind light · throw for first")
  }

  @Test func watchingNamesTwoThenCounts() {
    #expect(LobbyWords.watchingLine([]) == "Nobody")
    #expect(LobbyWords.watchingLine(["Lea Moss", "Tom Reyes"]) == "Lea Moss, Tom Reyes")
    #expect(
      LobbyWords.watchingLine(["Lea Moss", "Tom Reyes", "A", "B", "C", "D"]) == "Lea Moss, Tom Reyes and 4 more")
    // hidden when nobody watches; "You" when you are the only one (web 3.1.21)
    #expect(LobbyPlan.watchingLine([]) == nil)
    #expect(LobbyPlan.watchingLine([("Brave Birch", true)]) == "You")
    #expect(LobbyPlan.watchingLine([("Brave Birch", true), ("Lea Moss", false)]) == "Lea Moss")
  }

  @Test func theCardsWords() {
    #expect(LobbyWords.moveTo("Them") == "MOVE TO THEM" && LobbyWords.withSide("Us") == "with us")
    #expect(LobbyWords.withSide("Them") == "with Them")
    #expect(LobbyWords.shareLine("#PK7MPQ2R") == "Link and tag #PK7MPQ2R" && LobbyWords.shareLine(nil) == "The link")
    #expect(LobbyWords.optionsLine("2-4-6") == "For this game: 2-4-6")
    #expect(LobbyWords.botName("beginner") == "Beginner Bot" && LobbyWords.botName("pro") == "Pro Bot")
    #expect(SideWord.of("B") { "Team \($0)" } == ["A": "Them", "B": "Us"])
    #expect(SideWord.of(nil) { "Team \($0)" } == ["A": "Team A", "B": "Team B"])
  }

  @Test func seatLines() {
    #expect(LobbyPlan.personLine(you: true, host: true, away: false, throwLevel: "hard", guest: false) == "you · host")
    #expect(LobbyPlan.personLine(you: true, host: false, away: false, throwLevel: "hard", guest: false) == "you · Hard throw")
    #expect(LobbyPlan.personLine(you: false, host: false, away: true, throwLevel: "easy", guest: true) == "away")
    #expect(LobbyPlan.personLine(you: false, host: false, away: false, throwLevel: nil, guest: true) == "guest")
    #expect(LobbyPlan.personLine(you: false, host: false, away: false, throwLevel: "standard", guest: true) == "Standard throw")
    #expect(LobbyPlan.botLine(named: true, level: "pro", kid: false) == "bot")
    #expect(LobbyPlan.botLine(named: false, level: "club", kid: false) == "bot · Club")
    #expect(LobbyPlan.botLine(named: true, level: "club", kid: true) == "Kid")
  }

  @Test func seatsAsLaidOut() {
    // a side with nobody: one open seat, not counted (a bot plays it)
    let one = LobbyPlan.seats(["A": ["h"], "B": []], unseated: false)
    #expect(one.A == ["h"] && one.B == [nil] && one.open == 0 && one.empty == ["B"])
    // someone with no seat gets a seat to tap on each side with room
    let guest = LobbyPlan.seats(["A": ["h"], "B": ["b"]], unseated: true)
    #expect(guest.A == ["h", nil] && guest.B == ["b", nil] && guest.open == 0)
    // the host gets no extra seat: only the mode's, as the web shows them without Sides
    let host = LobbyPlan.seats(["A": ["h"], "B": ["b"]], unseated: false)
    #expect(host.A == ["h"] && host.B == ["b"])
    // a full side has no seat to tap, even for a viewer with none
    let full = ["a1", "a2", "a3", "a4", "a5", "a6"]
    let viewer = LobbyPlan.seats(["A": full, "B": ["b"]], unseated: true)
    #expect(viewer.A == full && viewer.B == ["b", nil])
    let seated = LobbyPlan.seats(["A": ["g"], "B": ["b"]], unseated: false)
    #expect(seated.A == ["g"] && seated.B == ["b"])
  }

  @Test func theHintOverPlay() {
    let words = ["A": "Us", "B": "Them"]
    let plan = LobbyPlan.seats(["A": ["h"], "B": []], unseated: false)
    #expect(
      LobbyPlan.hint(host: true, mySide: "A", hostName: "Brave Birch", players: 1, plan: plan, words: words, emptyBot: "Club Bot")
        == "Them: Club Bot plays")
    #expect(
      LobbyPlan.hint(host: true, mySide: nil, hostName: nil, players: 0, plan: plan, words: words, emptyBot: "Club Bot")
        == "Tap a seat to play")
    let both = LobbyPlan.seats(["A": ["h"], "B": ["b"]], unseated: false)
    #expect(LobbyPlan.hint(host: true, mySide: "A", hostName: nil, players: 2, plan: both, words: words, emptyBot: "") == nil)
    #expect(
      LobbyPlan.hint(host: false, mySide: "B", hostName: "Brave Birch", players: 2, plan: both, words: words, emptyBot: "")
        == "Brave Birch starts the game")
    #expect(LobbyPlan.hint(host: false, mySide: nil, hostName: nil, players: 2, plan: both, words: words, emptyBot: "") == "Tap a seat to play")
    #expect(LobbyWords.openSeats(1) == "1 seat open: tap it to fill" && LobbyWords.openSeats(3) == "3 seats open: tap to fill")
  }

  @Test func shuffleKeepsEachSidesSize() {
    let ids = ["A": ["a", "b", "c"], "B": ["d"]]
    // j = 0 every time: a rotation the web's Fisher-Yates makes too
    let dealt = LobbyPlan.shuffled(ids) { _ in 0 }
    #expect(dealt["A"]?.count == 3 && dealt["B"]?.count == 1)
    #expect(Set(dealt["A"]! + dealt["B"]!) == Set(["a", "b", "c", "d"]))
    #expect(dealt == ["A": ["b", "c", "d"], "B": ["a"]])
  }
}
