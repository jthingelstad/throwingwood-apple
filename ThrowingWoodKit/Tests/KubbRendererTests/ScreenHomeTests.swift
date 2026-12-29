import Foundation
import Testing

@testable import KubbRenderer

/// The pitch a TV belongs to (ScreenHome.swift).
struct ScreenHomeTests {
  private let code = "k7mpq2rstwxy"

  @Test func aNewScreenAsks() {
    let home = ScreenHome()
    #expect(!home.chosen)
    #expect(!home.makes)
  }

  @Test func aWatchedPitchIsKeptThroughAnythingButItsEnd() {
    var home = ScreenHome()
    home.watch(ScreenPitch(code: code, name: "Lakeside Lawn"))
    let asked = home.ended(.away)
    #expect(!asked)
    #expect(home.pitch?.code == code)
    let again = home.ended(.gone)
    #expect(again)
    #expect(!home.chosen)
  }

  @Test func itsOwnPitchIsMadeAgain() {
    var home = ScreenHome()
    home.makeOwn()
    #expect(home.makes)
    home.made(ScreenPitch(code: code, tag: "#ABCDEFGH"))
    #expect(!home.makes)
    let asked = home.ended(.gone)
    #expect(!asked)
    #expect(home.makes)
  }

  @Test func aPitchTheApiWasStillMakingNeverReplacesAChosenOne() {
    var home = ScreenHome()
    home.watch(ScreenPitch(code: code))
    home.made(ScreenPitch(code: "zzzzzzzzzzzz"))
    #expect(home.pitch?.code == code)
  }

  @Test func aMistakenPickLeavesAWayBack() {
    let cabin = ScreenPitch(code: code, name: "Magic Pines", pin: "4821")
    var home = ScreenHome()
    home.watch(cabin)
    #expect(home.before == nil)
    home.reached()
    // two wrong picks in a row, neither of them ever on the screen
    home.watch(ScreenPitch(code: "zzzzzzzzzzzz"))
    home.watch(ScreenPitch(code: "yyyyyyyyyyyy"))
    #expect(home.before?.pitch == cabin)
    // the last one is over: the screen asks, and still knows the way
    let asked = home.ended(.gone)
    #expect(asked && home.before?.pitch == cabin)
    // the list's row for it has no PIN, and the kept one is not lost
    home.watch(ScreenPitch(code: code, name: "Magic Pines"))
    #expect(home.pitch == cabin && !home.own && home.before == nil)
  }

  @Test func theWayBackToItsOwnPitchKeepsItItsOwn() {
    let own = ScreenPitch(code: code, tag: "#ABCDEFGH")
    var home = ScreenHome()
    home.makeOwn()
    home.made(own)
    home.reached()
    let other = ScreenPitch(code: "zzzzzzzzzzzz", name: "Lakeside Lawn")
    home.watch(other)
    home.reached()
    #expect(!home.own && home.before?.own == true)
    home.watch(own)
    #expect(home.own && home.pitch == own)
    #expect(home.before?.pitch == other)
  }

  @Test func aTypedPinIsKept() {
    var home = ScreenHome()
    home.watch(ScreenPitch(code: code, pin: "1111"))
    home.reached(pin: "4821")
    #expect(home.pitch?.pin == "4821")
    // found by its code again, without the PIN
    home.watch(ScreenPitch(code: code))
    home.reached()
    #expect(home.pitch?.pin == "4821")
  }

  /// What a screen kept before it kept a way back (4.3.4).
  @Test func anOlderScreensPitchIsAWayBack() throws {
    let kept = Data(#"{"own":false,"pitch":{"code":"k7mpq2rstwxy","name":"Magic Pines"}}"#.utf8)
    var home = try JSONDecoder().decode(ScreenHome.self, from: kept)
    home.watch(ScreenPitch(code: "zzzzzzzzzzzz"))
    #expect(home.before?.pitch.name == "Magic Pines")
  }

  @Test func itIsRememberedAndForgotten() throws {
    let name = "ScreenHomeTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    var home = ScreenHome()
    home.watch(ScreenPitch(code: code, name: "Lakeside Lawn", pin: "4821"))
    home.save(defaults)
    #expect(ScreenHome.load(defaults) == home)
    _ = home.ended(.gone)
    home.save(defaults)
    #expect(ScreenHome.load(defaults) == ScreenHome())
    defaults.set(Data("nonsense".utf8), forKey: ScreenHome.key)
    #expect(ScreenHome.load(defaults) == ScreenHome())
  }

  @Test func thePitchComesBackByItself() {
    var step = ScreenStep()
    var shown = step.shows(people: 0, faded: false)
    #expect(!shown)
    shown = step.shows(people: 2, faded: false)
    #expect(shown)
    // Menu: the buttons, for as long as somebody uses them
    step.stepAside()
    shown = step.shows(people: 2, faded: false)
    #expect(!shown)
    shown = step.shows(people: 2, faded: true)
    #expect(shown)
    // everybody left meanwhile: the next to come are shown
    step.stepAside()
    _ = step.shows(people: 0, faded: false)
    shown = step.shows(people: 1, faded: false)
    #expect(shown)
  }
}
