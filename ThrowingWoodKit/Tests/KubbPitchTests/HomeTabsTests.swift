import Foundation
import Testing

@testable import KubbPitch

/// The home's tabs and PLAY (3.1; the web's src/ui/look/shell.jsx `tabsFor`, `tabsNow`,
/// `chipLine` and `chipsWords`, and its words, case for case).
@Suite struct HomeTabsTests {
  @Test func signedOutHasPitchesAndPlay() {
    #expect(HomeTabs.tabs(.out) == [.pitches, .play])
    #expect(HomeTabs.tabs(.unknown) == [.pitches, .play])
  }

  @Test func signedInHasAllFiveInTheBarsOrder() {
    #expect(HomeTabs.tabs(.signedIn) == [.pitches, .locker, .play, .badges, .you])
    #expect(HomeTabs.tabs(.noCard) == [.pitches, .locker, .play, .badges, .you])
  }

  @Test func theSwitchesKeepTabsOff() {
    // badges off: no Badges and no Locker (the Locker's chips need badges)
    #expect(HomeTabs.tabs(.signedIn, badges: false) == [.pitches, .play, .you])
    // the chips or emotes not shown: no Locker
    #expect(HomeTabs.tabs(.signedIn, locker: false) == [.pitches, .play, .badges, .you])
  }

  @Test func aTabNoLongerThereShowsPlay() {
    #expect(HomeTabs.shown(.you, in: HomeTabs.tabs(.out)) == .play)
    #expect(HomeTabs.shown(.pitches, in: HomeTabs.tabs(.out)) == .pitches)
    #expect(HomeTabs.shown(.locker, in: HomeTabs.tabs(.signedIn, locker: false)) == .play)
  }

  /// In a game mode its Games stand where Pitches do, and either name leads there.
  @Test func gamesStandInPitchesPlace() {
    #expect(HomeTabs.tabs(.out, games: true) == [.games, .play])
    #expect(HomeTabs.tabs(.signedIn, games: true) == [.games, .locker, .play, .badges, .you])
    #expect(HomeTabs.shown(.pitches, in: HomeTabs.tabs(.out, games: true)) == .games)
    #expect(HomeTabs.shown(.games, in: HomeTabs.tabs(.out)) == .pitches)
    #expect(HomeTabs.shown(.games, in: HomeTabs.tabs(.signedIn, games: true)) == .games)
  }

  @Test func theChipLine() {
    #expect(HomeTabs.chipLine(.out, paid: nil, of: nil) == "Sign in to earn chips and badges")
    #expect(HomeTabs.chipLine(.unknown, paid: nil, of: nil) == nil)
    #expect(HomeTabs.chipLine(.signedIn, paid: nil, of: nil) == nil)
    #expect(HomeTabs.chipLine(.signedIn, paid: 2, of: 5) == "3 more chip games today")
    #expect(HomeTabs.chipLine(.signedIn, paid: 4, of: 5) == "1 more chip game today")
    #expect(HomeTabs.chipLine(.signedIn, paid: 5, of: 5) == "No more chip games today")
    #expect(HomeTabs.chipLine(.noCard, paid: 7, of: 5) == "No more chip games today")
  }

  @Test func chipsAreSaidWithCommas() {
    #expect(HomeTabs.chipsWords(0) == "0")
    #expect(HomeTabs.chipsWords(96) == "96")
    #expect(HomeTabs.chipsWords(1_240) == "1,240")
    #expect(BarWords.chips(1_240) == "1,240 chips. Open the Locker")
  }

  @Test func wideIsTheWebsWideQuery() {
    #expect(HomeTabs.wide(width: 1100, height: 600))
    #expect(!HomeTabs.wide(width: 1099, height: 800))
    #expect(!HomeTabs.wide(width: 1366, height: 599))
    // an iPad 13-inch in landscape is wide; in portrait, or an iPhone, it is not
    #expect(HomeTabs.wide(width: 1376, height: 1032))
    #expect(!HomeTabs.wide(width: 1032, height: 1376))
    #expect(!HomeTabs.wide(width: 956, height: 440))
  }

  @Test func theWordsAreTheWebs() {
    #expect(HomeTab.allCases.map(BarWords.tab) == ["Pitches", "Locker", "PLAY", "Badges", "You", "Games"])
    #expect(PlayWords.hello("Brave Stick") == "Back for more, Brave Stick?")
    #expect(PlayWords.hello(nil) == "Hej! Want a game?")
    #expect(PlayWords.hello("") == "Hej! Want a game?")
    #expect(PickWords.title == "Pitches")
    #expect(PickWords.field == "Name, code or #tag")
  }
}
