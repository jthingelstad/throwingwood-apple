#if DEBUG
import Foundation
import QuartzCore
import os

/// What drawing the pitch costs while the app is really played (scripts/board-bench.py; a
/// Release build with DEBUG defined, never a shipped one). The board views say when they
/// woke and when they drew; everything else is the kernel's own count for this process, so
/// the same numbers come from the Mac app and from a phone.
@MainActor public enum BoardBench {
  /// `TW_BENCH`: what is played (BenchRun.swift).
  public static let wanted = ProcessInfo.processInfo.environment["TW_BENCH"]
  /// `TW_BENCH_PHONE=1`: drawn the way a phone draws, on the main thread, in a phone's window.
  public static let phone = wanted != nil && ProcessInfo.processInfo.environment["TW_BENCH_PHONE"] == "1"

  private static var wakes = 0, draws = 0, same = 0, refused = 0
  private static var drawing = 0.0, pixels = 0.0
  /// A display link's callback on a board.
  public static func woke() { wakes += 1 }
  /// One picture of the pitch, `seconds` of it in the renderer's own calls.
  public static func drew(_ seconds: Double, pixels: Double) {
    draws += 1
    drawing += seconds
    self.pixels = pixels
  }

  /// A picture painted and not sent: it was the one on the screen, or the screen had no room.
  public static func skipped(refused no: Bool) { if no { refused += 1 } else { same += 1 } }

  /// Seconds the GPU spent on the pitch: Metal says so of each picture as it finishes, from a
  /// thread of its own (the kernel's count for a process stays at nothing here).
  nonisolated private static let shading = OSAllocatedUnfairLock(initialState: 0.0)
  nonisolated public static func shaded(_ seconds: Double) { shading.withLock { $0 += seconds } }

  /// The process's counts at one moment.
  struct Reading {
    var at = CACurrentMediaTime()
    var process = 0.0, main = 0.0, gpu = 0.0, energy = 0.0
    var wakes = 0, draws = 0, same = 0, refused = 0
    var drawing = 0.0
    static func - (a: Reading, b: Reading) -> Reading {
      Reading(at: a.at - b.at, process: a.process - b.process, main: a.main - b.main, gpu: a.gpu - b.gpu,
              energy: a.energy - b.energy, wakes: a.wakes - b.wakes, draws: a.draws - b.draws,
              same: a.same - b.same, refused: a.refused - b.refused,
              drawing: a.drawing - b.drawing)
    }
    static func + (a: Reading, b: Reading) -> Reading {
      Reading(at: a.at + b.at, process: a.process + b.process, main: a.main + b.main, gpu: a.gpu + b.gpu,
              energy: a.energy + b.energy, wakes: a.wakes + b.wakes, draws: a.draws + b.draws,
              same: a.same + b.same, refused: a.refused + b.refused,
              drawing: a.drawing + b.drawing)
    }
    static let zero = Reading(at: 0)
  }

  private static func ask<T>(_ value: inout T, _ call: (UnsafeMutablePointer<integer_t>, inout mach_msg_type_number_t) -> kern_return_t) -> Bool {
    var count = mach_msg_type_number_t(MemoryLayout<T>.size / MemoryLayout<natural_t>.size)
    return withUnsafeMutablePointer(to: &value) { p in
      p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { call($0, &count) }
    } == KERN_SUCCESS
  }
  private static let mainThread = pthread_mach_thread_np(pthread_self())

  static func read() -> Reading {
    var r = Reading()
    (r.wakes, r.draws, r.same, r.refused, r.drawing) = (wakes, draws, same, refused, drawing)
    r.gpu = shading.withLock { $0 }
    var use = rusage()
    getrusage(RUSAGE_SELF, &use)
    func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1e6 }
    r.process = seconds(use.ru_utime) + seconds(use.ru_stime)
    var thread = thread_basic_info()
    if ask(&thread, { thread_info(mainThread, thread_flavor_t(THREAD_BASIC_INFO), $0, &$1) }) {
      r.main = Double(thread.user_time.seconds + thread.system_time.seconds)
        + Double(thread.user_time.microseconds + thread.system_time.microseconds) / 1e6
    }
    var power = task_power_info_v2()
    if ask(&power, { task_info(mach_task_self_, task_flavor_t(TASK_POWER_INFO_V2), $0, &$1) }) {
      #if arch(arm64)
      r.energy = Double(power.task_energy) / 1e9 // only Apple's chips count it
      #endif
    }
    return r
  }

  static func footprint() -> Double {
    var vm = task_vm_info_data_t()
    guard ask(&vm, { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &$1) }) else { return 0 }
    return Double(vm.phys_footprint) / 1_048_576
  }

  /// Watches for `seconds` of the time `counted` holds, and says what it cost as one line of
  /// JSON. A stretch is counted from the moment it starts to the moment it ends.
  public static func measure(_ name: String, seconds: Double, counted: () -> Bool = { true }) async {
    var total = Reading.zero, from: Reading?
    let limit = CACurrentMediaTime() + seconds * 12
    while total.at + (from.map { CACurrentMediaTime() - $0.at } ?? 0) < seconds, CACurrentMediaTime() < limit {
      let on = counted()
      if on, from == nil { from = read() }
      if !on, let was = from {
        total = total + (read() - was)
        from = nil
      }
      try? await Task.sleep(for: .milliseconds(8))
    }
    if let was = from { total = total + (read() - was) }
    let s = max(total.at, 0.001), n = Double(max(total.draws, 1))
    let out: [String: Any] = [
      "name": name, "seconds": total.at,
      "draws": Double(total.draws) / s, "wakes": Double(total.wakes) / s,
      "same": Double(total.same) / s, "refused": Double(total.refused) / s,
      "cpu": total.process / s * 1000, "main": total.main / s * 1000,
      "cpuFrame": total.process / n * 1000, "mainFrame": total.main / n * 1000,
      "drawFrame": total.drawing / n * 1000, "gpu": total.gpu / s * 1000,
      "watts": total.energy / s, "memory": footprint(), "megapixels": pixels / 1e6,
    ]
    guard let data = try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]) else { return }
    FileHandle.standardOutput.write(Data("BENCH ".utf8) + data + Data("\n".utf8))
  }
}
#endif
