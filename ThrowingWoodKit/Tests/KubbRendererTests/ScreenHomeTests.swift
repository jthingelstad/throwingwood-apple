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
