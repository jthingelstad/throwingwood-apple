#if DEBUG && targetEnvironment(macCatalyst)
import GameController
import KubbEngine
import KubbPitch
import KubbRenderer
import UIKit

/// Driven by scripts/mac-smoke.py with a dedicated bundle ID and a loopback account service.
@MainActor enum MacSmoke {
  private static func board(_ view: UIView) -> BoardView? {
    if let board = view as? BoardView { return board }
    for child in view.subviews { if let found = board(child) { return found } }
    return nil
  }

  /// The App Store's Mac pictures (tools/store-mac.py): 2880 by 1800, the window's own
  /// contents with nothing of the desktop. The matches are the ones kept before the launch.
  private static func store(_ model: GameModel, to folder: String, named name: String) async throws {
    let env = ProcessInfo.processInfo.environment
    // a match between computers opens at launch and plays on: its first throw is the picture
    let running = name.hasPrefix("double-")
    try await Task.sleep(for: .seconds(running ? 0.8 : 4))
    guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
      let scene = window.windowScene else { throw Failure.window }
    var frame = scene.effectiveGeometry.systemFrame
    let points = 1440 / window.bounds.width * window.bounds.height
    frame.size = CGSize(width: 1440, height: frame.height * 1440 / frame.width + 900 - points)
    for _ in 0..<3 {
      scene.requestGeometryUpdate(.Mac(systemFrame: frame)) { _ in }
      try await Task.sleep(for: .seconds(running ? 0.3 : 1))
      let real = scene.effectiveGeometry.systemFrame, scale = real.width / window.bounds.width
      let short = 900 - window.bounds.height * scale
      if abs(real.width - 1440) < 1, abs(short) < 1 { break }
      frame.size = CGSize(width: 1440, height: real.height + short)
    }
    guard abs(window.bounds.width / window.bounds.height - 1.6) < 0.01 else { throw Failure.window }
    func take(_ label: String, _ count: Int = 1) async throws {
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      format.opaque = true
      let page = CGRect(x: 0, y: 0, width: 2880, height: 1800)
      for n in 0..<count {
        let data = UIGraphicsImageRenderer(bounds: page, format: format).pngData { _ in
          window.drawHierarchy(in: page, afterScreenUpdates: false)
        }
        let file = "mac-" + label + (count > 1 ? String(format: "-%02d", n) : "") + ".png"
        try data.write(to: URL(filePath: folder).appending(path: file))
        try await Task.sleep(for: .milliseconds(60))
      }
    }
    if let id = env["TW_MAC_STORE_CARD"] {
      model.showMode(id)
      try await Task.sleep(for: .seconds(2))
      return try await take(name, 60)
    }
    if name != "home" {
      // the match kept for this picture, as its card's RESUME opens it: never Home, nor a new one
      if model.screen != .match { model.solo() }
      if !running { try await Task.sleep(for: .seconds(2)) }
      guard model.screen == .match, board(window) != nil else { throw Failure.resume }
    }
    guard env["TW_MAC_STORE_THROW"] == "1" else { return try await take(name, name == "home" ? 1 : 60) }
    guard let view = board(window), let timing = view.pitch.dial.timing else { throw Failure.board }
    try await take(name + "-aim")
    let first = CACurrentMediaTime()
    guard view.desktopKey(.keyboardSpacebar, at: first) else { throw Failure.trigger }
    let power = first + timing.back / timing.descent
    let release = power + (timing.back + timing.stop) / timing.sweep
    try await Task.sleep(for: .seconds(max(0, power - 0.25 - CACurrentMediaTime())))
    try await take(name + "-power")
    guard view.desktopKey(.keyboardSpacebar, at: power) else { throw Failure.throwing }
    try await take(name + "-release")
    guard view.desktopKey(.keyboardSpacebar, at: release) else { throw Failure.throwing }
    try await take(name + "-flight", 14)
  }

  static func check(_ model: GameModel) async {
    guard Bundle.main.bundleIdentifier == "com.throwingwood.app.mac-check",
      let folder = ProcessInfo.processInfo.environment["TW_MAC_SMOKE"] else { return }
    do {
      if let name = ProcessInfo.processInfo.environment["TW_MAC_STORE"] {
        try await store(model, to: folder, named: name)
        exit(0)
      }
      guard [PitchEndpoints.api, PitchEndpoints.site, PitchEndpoints.server, PitchEndpoints.game]
        .allSatisfy({ $0.host == "127.0.0.1" }) else { throw Failure.endpoints }
      try await Task.sleep(for: .seconds(5))
      guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
        model.homeWho == .out, model.error == nil else { throw Failure.home }
      func capture(_ name: String) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = UIGraphicsImageRenderer(bounds: window.bounds, format: format).pngData { _ in
          window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try data.write(to: URL(filePath: folder).appending(path: name + ".png"))
      }
      try capture("home")
      // The unsigned-candidate check exercises the app through native
      // keyboard input, with no bundle plug-in or account service.
      if ProcessInfo.processInfo.environment["TW_MAC_HAND"] == "1" {
        model.showMode("speed")
        try await Task.sleep(for: .milliseconds(900))
        guard model.modeLaunch?.variant == "speed", !model.canMacCommand(.practice) else { throw Failure.menu }
        try capture("speed")
        model.modeLaunch = nil
        try await Task.sleep(for: .milliseconds(900))
        model.macCommand(.practice)
        try await Task.sleep(for: .milliseconds(900))
        guard let view = board(window), view.isFirstResponder, Engine.playsModes(view.pitch.engine.minor),
          let timing = view.pitch.dial.timing else { throw Failure.board }
        let first = CACurrentMediaTime()
        guard view.desktopKey(.keyboardRightArrow, at: first),
          view.desktopKey(.keyboardSpacebar, at: first), model.throwStep == "power" else { throw Failure.trigger }
        try await Task.sleep(for: .milliseconds(300))
        try capture("hand")
        let power = first + timing.back / timing.descent
        let release = power + (timing.back + timing.stop) / timing.sweep
        guard view.desktopKey(.keyboardSpacebar, at: power), model.throwStep == "release",
          view.desktopKey(.keyboardReturnOrEnter, at: release), model.throwStep == nil,
          view.pitch.playing, model.error == nil else { throw Failure.throwing }
        try await Task.sleep(for: .milliseconds(300))
        try capture("flight")
        exit(0)
      }
      guard let plugins = Bundle.main.builtInPlugInsURL,
        let helper = Bundle(url: plugins.appending(path: "MacMenuCheck.bundle")),
        let probe = helper.principalClass as? NSObject.Type else { throw Failure.window }
      let tester = probe.init()
      func probeFlag(_ name: String) -> Bool {
        (tester.perform(NSSelectorFromString(name))?.takeUnretainedValue() as? NSNumber)?.boolValue == true
      }
      let input = model.mac
      guard input.window === window, let scene = window.windowScene, scene.sizeRestrictions?.allowsFullScreen == true,
        !scene.isFullScreen, MacWindow.usable(scene.effectiveGeometry.systemFrame),
        probeFlag("checkShortcuts") else { throw Failure.window }
      let original = scene.effectiveGeometry.systemFrame
      let prefs = UserDefaults.standard
      let defaultsKey = "mac-check.original"
      if ProcessInfo.processInfo.environment["TW_MAC_MOVE"] == "1" {
        prefs.set(NSCoder.string(for: original), forKey: defaultsKey)
        let moved = original.insetBy(dx: 18, dy: 10)
        scene.requestGeometryUpdate(.Mac(systemFrame: moved)) { _ in }
        try await Task.sleep(for: .seconds(1))
        let frame = scene.effectiveGeometry.systemFrame
        guard frame.size != original.size, frame.origin != original.origin,
          prefs.string(forKey: MacWindow.frameKey) == NSCoder.string(for: frame) else { throw Failure.window }
        try NSCoder.string(for: frame).write(to: URL(filePath: folder).appending(path: "moved.txt"),
                                             atomically: true, encoding: .utf8)
        exit(0)
      }
      let saved = try String(contentsOf: URL(filePath: folder).appending(path: "moved.txt"), encoding: .utf8)
      guard original == NSCoder.cgRect(for: saved), let before = prefs.string(forKey: defaultsKey) else {
        throw Failure.restore
      }
      _ = tester.perform(NSSelectorFromString("activateGame"))
      scene.requestGeometryUpdate(.Mac(systemFrame: NSCoder.cgRect(for: before))) { _ in }
      try await Task.sleep(for: .seconds(1))
      if probeFlag("toggleIfActive") {
        try await Task.sleep(for: .seconds(2))
        guard scene.isFullScreen, prefs.string(forKey: MacWindow.frameKey) == before else { throw Failure.fullScreen }
        try capture("full")
        guard probeFlag("toggleIfActive") else { throw Failure.fullScreen }
        try await Task.sleep(for: .seconds(2))
        guard !scene.isFullScreen, scene.effectiveGeometry.systemFrame == NSCoder.cgRect(for: before)
        else { throw Failure.fullScreen }
      } else { print("Mac full-screen Space transition skipped on inactive desktop") }
      let gamepad = GCController.withExtendedGamepad()
      guard let pad = gamepad.extendedGamepad else { throw Failure.controller }
      input.controller.connect(model, devices: [gamepad])
      defer { input.controller.disconnect() }
      func press(_ button: GCControllerButtonInput) async throws {
        button.setValue(1)
        try await Task.sleep(for: .milliseconds(40))
        button.setValue(0)
        try await Task.sleep(for: .milliseconds(120))
      }
      guard input.targets.count >= 6 else { throw Failure.focus }
      try await press(pad.rightShoulder)
      guard model.shownTab == .pitches else { throw Failure.bumper }
      try await press(pad.leftShoulder)
      guard model.shownTab == .play else { throw Failure.bumper }
      try await Task.sleep(for: .milliseconds(400))
      // the modes on Home: the pad's Left and Right change them, round the end
      func pushRight() async throws {
        pad.dpad.setValueForXAxis(1, yAxis: 0)
        try await Task.sleep(for: .milliseconds(100))
        pad.dpad.setValueForXAxis(0, yAxis: 0)
        try await Task.sleep(for: .milliseconds(900))
      }
      let modes = HomeModes.list(access: model.modes, player: nil)
      model.homeMode.choose(modes[0])
      for next in modes.dropFirst() + modes.prefix(1) {
        try await pushRight()
        guard model.homeMode.shown(in: modes).id == next.id else { throw Failure.modes }
        try capture("home-" + next.id)
      }
      // and the keyboard's arrows
      for (by, id) in [(1, modes[1].id), (1, modes[2].id), (-1, modes[1].id)] {
        _ = tester.perform(NSSelectorFromString("arrow:"), with: NSNumber(value: by))
        try await Task.sleep(for: .milliseconds(300))
        guard model.homeMode.shown(in: modes).id == id else { throw Failure.modeKeys }
      }
      model.homeMode.choose(modes[0])
      _ = tester.perform(NSSelectorFromString("settings"))
      try await Task.sleep(for: .milliseconds(400))
      guard model.settingsOver else { throw Failure.settings }
      try await Task.sleep(for: .milliseconds(350))
      try await press(pad.buttonB)
      guard model.screen == .home, !model.settingsOver else { throw Failure.settings }
      model.macCommand(.controls)
      guard input.showControls else { throw Failure.controls }
      try await Task.sleep(for: .milliseconds(350))
      try capture("controls")
      try await press(pad.buttonA)
      guard input.timing != nil else { throw Failure.calibration }
      try await press(pad.buttonB)
      guard !input.showControls, input.timing == nil else { throw Failure.calibration }
      model.openAccount()
      try await Task.sleep(for: .milliseconds(650))
      guard case .signIn = model.accountSheet else { throw Failure.signIn }
      guard !model.canMacCommand(.practice), !model.canMacCommand(.settings) else { throw Failure.signIn }
      try capture("sign-in")
      let address = "player" + "@example.invalid"
      let api = model.account.api
      try await api.start(email: address, newsletter: false)
      let player = try await api.verify(email: address, code: "123456")
      model.account.signedIn(player)
      model.closeAccountSheet()
      await model.account.refresh()
      guard player.id == "fixture", model.account.account?.id == player.id, model.homeTabs.contains(.you),
        model.homeTabs.contains(.pitches), api.holdsSession else { throw Failure.account }
      model.showTab(.you)
      try await Task.sleep(for: .milliseconds(650))
      try capture("profile")
      model.showTab(.play)
      try await Task.sleep(for: .milliseconds(600))
      try capture("signed-in")
      try await model.account.signOut()
      guard model.homeWho == .out, !api.holdsSession else { throw Failure.signOut }
      // The first-throw lesson has its own keyboard and remote tests.
      HandMilestones.shared.lesson(skipped: true)
      model.macCommand(.practice)
      try await Task.sleep(for: .milliseconds(700))
      guard let view = board(window), view.isFirstResponder, model.pitch?.canAim == true else { throw Failure.board }
      try capture("practice")
      let line = view.pitch.standPoint.y
      let timeAtLine = CACurrentMediaTime()
      guard view.desktopKey(.keyboardS, at: timeAtLine), view.pitch.standPoint.y < line,
        view.desktopKey(.keyboardW, at: timeAtLine), abs(view.pitch.standPoint.y - line) < 0.001
      else { throw Failure.stance }
      func stick(_ y: Float) async throws {
        pad.rightThumbstick.setValueForXAxis(0, yAxis: y)
        try await Task.sleep(for: .milliseconds(60))
        pad.rightThumbstick.setValueForXAxis(0, yAxis: 0)
        try await Task.sleep(for: .milliseconds(60))
      }
      try await stick(-1)
      guard view.pitch.standPoint.y < line else { throw Failure.stance }
      try await stick(1)
      guard abs(view.pitch.standPoint.y - line) < 0.001 else { throw Failure.stance }
      // a sideways scroll walks the stance along the line as on the web (game.js `wheel`):
      // a trackpad's two fingers scrolling right, then shift and the wheel, step right; a
      // scroll up and down moves nothing
      func scroll(_ style: Int) async throws -> Double {
        let x = view.pitch.standPoint.x
        _ = tester.perform(NSSelectorFromString("scroll:"), with: NSNumber(value: style))
        try await Task.sleep(for: .milliseconds(250))
        return view.pitch.standPoint.x - x
      }
      guard try await scroll(2) == 0, try await scroll(0) > 0.05, try await scroll(1) > 0.05 else {
        throw Failure.scroll
      }
      guard !model.canMacCommand(.play), model.canMacCommand(.settings) else { throw Failure.board }
      try await press(pad.buttonMenu)
      guard model.screen == .practiceMenu else { throw Failure.menu }
      try await Task.sleep(for: .milliseconds(400))
      pad.dpad.setValueForXAxis(0, yAxis: -1)
      try await Task.sleep(for: .milliseconds(100))
      pad.dpad.setValueForXAxis(0, yAxis: 0)
      guard let focus = input.focused, focus.selected else { throw Failure.focus }
      try capture("focus")
      try await press(pad.buttonA)
      guard model.screen == .practice else { throw Failure.resume }
      try await Task.sleep(for: .milliseconds(200))
      pad.dpad.setValueForXAxis(0, yAxis: -1)
      try await Task.sleep(for: .milliseconds(100))
      pad.dpad.setValueForXAxis(0, yAxis: 0)
      guard !InputMarks.shared.arc else { throw Failure.controller }
      try await press(pad.rightTrigger)
      guard model.throwStep == "power" else { throw Failure.trigger }
      try await press(pad.buttonMenu)
      guard model.screen == .practiceMenu else { throw Failure.menu }
      try await press(pad.buttonB)
      guard model.screen == .practice, model.throwStep == nil else { throw Failure.resume }
      try await Task.sleep(for: .milliseconds(700))
      let time = CACurrentMediaTime()
      guard let timing = view.pitch.dial.timing else { throw Failure.board }
      let power = time + timing.back / timing.descent
      let release = power + (timing.back + timing.stop) / timing.sweep
      guard view.desktopKey(.keyboardRightArrow, at: time),
        view.desktopKey(.keyboardSpacebar, at: time), model.throwStep == "power",
        view.desktopKey(.keyboardSpacebar, at: power), model.throwStep == "release",
        view.desktopKey(.keyboardSpacebar, at: release), model.throwStep == nil,
        model.pitch?.playing == true, model.error == nil else { throw Failure.throwing }
      try await Task.sleep(for: .milliseconds(200))
      try capture("flight")
      if model.pitch?.playing == true { input.controller.send(.select, at: CACurrentMediaTime()) }
      try await Task.sleep(for: .milliseconds(300))
      guard model.pitch?.canAim == true else { throw Failure.throwing }
      pad.leftThumbstick.setValueForXAxis(1, yAxis: 0)
      try await Task.sleep(for: .milliseconds(100))
      pad.leftThumbstick.setValueForXAxis(0, yAxis: 0)
      guard input.usingPad, model.macUnobstructed, model.throwStep == nil, model.pitch?.canAim == true
      else { throw Failure.controller }
      try capture("pad")
      let start = CACurrentMediaTime()
      input.controller.send(.trigger, at: start)
      guard model.throwStep == "power" else { throw Failure.trigger }
      input.controller.send(.select, at: start + (power - time))
      guard model.throwStep == "release" else { throw Failure.trigger }
      input.controller.send(.trigger, at: start + (release - time))
      guard model.throwStep == nil, model.pitch?.playing == true, model.error == nil else { throw Failure.throwing }
      input.controller.connect(model, devices: [])
      guard !input.usingPad, pad.buttonA.pressedChangedHandler == nil else { throw Failure.controller }
      guard view.desktopKey(.keyboardEscape, at: CACurrentMediaTime()), model.screen == .practiceMenu
      else { throw Failure.menu }
      model.macCommand(.settings)
      guard model.screen == .settings else { throw Failure.settings }
      model.macCommand(.back)
      guard model.screen == .practiceMenu else { throw Failure.menu }
      // How to Throw is the hand's lesson. Its board takes the pad and clears it as it goes
      // (cleared here: it only takes a real one); ordinary Kubb has it back after.
      input.controller.devices = { [gamepad] }
      input.controller.connect(model)
      model.macCommand(.howTo)
      try await Task.sleep(for: .milliseconds(900))
      guard model.modeLaunch?.lesson == true, model.screen == .practiceMenu else { throw Failure.menu }
      pad.buttonA.pressedChangedHandler = nil
      pad.rightTrigger.pressedChangedHandler = nil
      pad.dpad.valueChangedHandler = nil
      model.modeLaunch = nil
      try await Task.sleep(for: .milliseconds(1200))
      guard pad.buttonA.pressedChangedHandler != nil, pad.rightTrigger.pressedChangedHandler != nil,
        pad.dpad.valueChangedHandler != nil else { throw Failure.controller }
      try await press(pad.buttonB)
      guard model.screen == .practice else { throw Failure.resume }
      exit(0)
    } catch {
      print("Mac check failed at \(error)")
      exit(1)
    }
  }

  private enum Failure: Error {
    case endpoints, home, signIn, account, signOut, board, throwing, menu
    case modes, modeKeys, stance, restore, fullScreen, window, controller, focus, bumper, settings, controls, calibration, resume, trigger, scroll
  }
}
#endif
