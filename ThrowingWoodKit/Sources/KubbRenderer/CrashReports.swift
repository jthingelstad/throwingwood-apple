import Foundation

#if (os(iOS) || os(visionOS)) && canImport(MetricKit)
  import MetricKit
#endif

/// A crash, told on the next launch: MetricKit's crash diagnostics (iPhone, iPad and
/// Vision Pro; the Apple TV has no MetricKit) go to `ErrorReporter` as one report each,
/// its message only: "Crash:" with the exception type, the signal and an Objective-C exception's class where there is one.
/// Never the call stack (its frames are addresses, which the api's `stack` must not
/// carry), the termination reason or the exception's own text. Only a crash of this very
/// build is reported, so the report's version and build are the crash's.
@MainActor public enum CrashReports {
  #if (os(iOS) || os(visionOS)) && canImport(MetricKit)
    private static var listener: Listener?

    /// Listens once, for the app's life.
    public static func start() {
      guard listener == nil else { return }
      let l = Listener()
      listener = l
      MXMetricManager.shared.add(l)
    }

    private final class Listener: NSObject, MXMetricManagerSubscriber {
      nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        let messages = payloads.flatMap { $0.crashDiagnostics ?? [] }
          .filter { $0.metaData.applicationBuildVersion == build }
          .map { crash -> String in
            var reason: String?
            if #available(iOS 17.0, *) { reason = crash.exceptionReason?.className }
            return CrashReports.message(
              exceptionType: crash.exceptionType?.intValue, signal: crash.signal?.intValue, exceptionClass: reason)
          }
        guard !messages.isEmpty else { return }
        Task { @MainActor in
          for m in messages { ErrorReporter.shared.report(message: m, stack: [], mode: .other) }
        }
      }
    }
  #else
    /// The Apple TV has no MetricKit.
    public static func start() {}
  #endif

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
