#if DEBUG
import KubbPitch
import KubbRenderer
import SwiftUI
import UIKit

/// The games scripts/board-bench.py plays and measures (docs/RENDER.md "What the pitch
/// costs"). Each is the app itself on its own screen, with a fixed seed and a button that
/// presses itself (`TW_TEST_PLAYS`): no server, nothing kept, nobody at the controls.
@MainActor enum BenchRun {
  static func start(_ model: GameModel) async {
    guard let wanted = BoardBench.wanted else { return }
    let env = ProcessInfo.processInfo.environment
    let seconds = env["TW_BENCH_SECONDS"].flatMap(Double.init) ?? 20
    let look = env["TW_BENCH_SCENE"] ?? "day"
    if BoardBench.phone { await phoneWindow() }
    try? await Task.sleep(for: .seconds(2))
    if wanted == "many" {
      model.showMode("speed")
      try? await Task.sleep(for: .seconds(8))  // the count, and the first kubbs in the air
      await BoardBench.measure("many", seconds: seconds)
      exit(0)
    }
    guard let pitch = model.pitch else { exit(1) }
    do {
      model.selections = pitch.options.choosing(scene: look, model.selections)
      try pitch.startSolo(name: "Brave Birch", selections: model.selections, throw: "easy", save: nil, seed: 7)
      model.screen = .match
      model.refresh()
    } catch {
      print("BENCH-FAILED \(error)")
      exit(1)
    }
    // the bot's inkast and its first throws are over, and it is the player's turn
    for _ in 0..<600 where !pitch.canAim { try? await Task.sleep(for: .milliseconds(100)) }
    try? await Task.sleep(for: .seconds(1.5))
    switch wanted {
    case "still": await BoardBench.measure("still", seconds: seconds) { pitch.canAim }
    case "aim":
      // the aim swept slowly from side to side, as a finger does it
      let sweep = Task {
        var n = 0.0
        while !Task.isCancelled {
          if pitch.canAim { try? pitch.nudgeAim(by: CGVector(dx: sin(n / 40) * 2, dy: 0)) }
          model.refresh()
          n += 1
          try? await Task.sleep(for: .milliseconds(16))
        }
      }
      await BoardBench.measure("aim", seconds: seconds) { pitch.canAim }
      sweep.cancel()
    case "flight": await BoardBench.measure("flight", seconds: seconds) { pitch.playing }
    default: await BoardBench.measure("game", seconds: seconds)
    }
    exit(0)
  }

  /// A window the size of an iPhone's screen, upright.
  private static func phoneWindow() async {
    #if targetEnvironment(macCatalyst)
    for _ in 0..<4 {
      guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
      scene.sizeRestrictions?.minimumSize = CGSize(width: 402, height: 874)
      scene.requestGeometryUpdate(.Mac(systemFrame: CGRect(x: 200, y: 60, width: 402, height: 902))) { _ in }
      try? await Task.sleep(for: .milliseconds(500))
    }
    #endif
  }
}
#endif
