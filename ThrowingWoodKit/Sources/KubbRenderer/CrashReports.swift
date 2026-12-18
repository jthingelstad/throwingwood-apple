import Foundation

#if (os(iOS) || os(visionOS)) && canImport(MetricKit)
  import MetricKit
#endif

/// A crash, told on the next launch: MetricKit's crash diagnostics (iPhone, iPad and
/// Vision Pro; the Apple TV has no MetricKit) go to `ErrorReporter` as one report each,
/// its message: "Crash:" with the exception type, the signal and an Objective-C exception's
/// class where there is one, and its stack: the crashed thread's frames as `<binary>
/// +0x<offset>` (the address's offset into the binary's text segment, the web's API.md
/// "Symbolicating an app's stack"; never an address, never the binary's UUID, which the
/// build names). Never the termination reason or the exception's own text. Only a crash of
/// this very build is reported, so the report's version and build are the crash's, and its
/// dSYMs are that upload's (docs/DISTRIBUTION.md "Error reports"). No context or crumbs: the
/// moment was the last launch's.
@MainActor public enum CrashReports {
  #if (os(iOS) || os(visionOS)) && canImport(MetricKit)
    private static var listener: Listener?

    /// Listens once, for the app's life.
    public static func start() {
      ErrorContext.start()
      guard listener == nil else { return }
      let l = Listener()
      listener = l
      MXMetricManager.shared.add(l)
    }

    private final class Listener: NSObject, MXMetricManagerSubscriber {
      nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        let crashes = payloads.flatMap { $0.crashDiagnostics ?? [] }
          .filter { $0.metaData.applicationBuildVersion == build }
          .map { crash -> (String, [String]) in
            var reason: String?
            if #available(iOS 17.0, *) { reason = crash.exceptionReason?.className }
            let message = CrashReports.message(
              exceptionType: crash.exceptionType?.intValue, signal: crash.signal?.intValue, exceptionClass: reason)
            return (message, CrashReports.frames(callStackTree: crash.callStackTree.jsonRepresentation()))
          }
        guard !crashes.isEmpty else { return }
        Task { @MainActor in
          for (m, stack) in crashes {
            ErrorReporter.shared.report(message: m, stack: stack, mode: .other, withDetail: false)
          }
        }
      }
    }
  #else
    /// The Apple TV has no MetricKit: only the error reports' context and crumbs start.
    public static func start() { ErrorContext.start() }
  #endif

  /// The crashed thread's frames from MetricKit's call stack tree (its JSON), innermost
  /// first: `ThrowingWood +0x1a2b3c`, the binary's name and the offset into its text
  /// segment, always with `0x` (a word of hex digits alone could be taken for a pitch code
  /// by the scrub). The thread the crash is attributed to, else the first; at most `max`.
  public nonisolated static func frames(callStackTree json: Data, max: Int = ErrorReport.stackLines) -> [String] {
    guard let tree = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
      let stacks = tree["callStacks"] as? [[String: Any]], !stacks.isEmpty
    else { return [] }
    let stack = stacks.first { ($0["threadAttributed"] as? Bool) == true } ?? stacks[0]
    var frame = (stack["callStackRootFrames"] as? [[String: Any]])?.first
    var out: [String] = []
    while let f = frame, out.count < max {
      let name = (f["binaryName"] as? String).flatMap { $0.wholeMatch(of: /[A-Za-z0-9_.+\-]{1,64}/) != nil ? $0 : nil } ?? "?"
      if let offset = (f["offsetIntoBinaryTextSegment"] as? NSNumber)?.uint64Value {
        out.append("\(name) +0x\(String(offset, radix: 16))")
      }
      frame = (f["subFrames"] as? [[String: Any]])?.first
    }
    return out
  }

  /// A crash's message: `Crash: EXC_BAD_ACCESS SIGSEGV`, or the numbers where a name is
  /// not known, and an Objective-C exception's class name (a type, no text of its own).
  public nonisolated static func message(exceptionType: Int?, signal: Int?, exceptionClass: String?) -> String {
    let types = [1: "EXC_BAD_ACCESS", 2: "EXC_BAD_INSTRUCTION", 3: "EXC_ARITHMETIC", 5: "EXC_SOFTWARE", 6: "EXC_BREAKPOINT", 10: "EXC_CRASH", 11: "EXC_RESOURCE", 12: "EXC_GUARD"]
    let signals = [4: "SIGILL", 5: "SIGTRAP", 6: "SIGABRT", 8: "SIGFPE", 9: "SIGKILL", 10: "SIGBUS", 11: "SIGSEGV", 13: "SIGPIPE"]
    var parts = ["Crash:"]
    if let t = exceptionType { parts.append(types[t] ?? "exception \(t)") }
    if let s = signal { parts.append(signals[s] ?? "signal \(s)") }
    if let c = exceptionClass, c.wholeMatch(of: /[A-Za-z_][A-Za-z0-9_.]{0,80}/) != nil { parts.append(c) }
    if parts.count == 1 { parts.append("unknown") }
    return parts.joined(separator: " ")
  }
}
