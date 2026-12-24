import Foundation
import Testing

@testable import KubbEngine

/// What the calls the app still makes whole cost with the newest engine's physics (engine
/// 1.7.0's faithful pieces): every `kubbCall` of a golden match timed on the host's clock,
/// the longest per method. A measure, printed (docs/RENDER.md "Sliced throws"); run with
/// `KUBB_WHOLE_COST=1`.
@Suite struct WholeCostTests {
  static let shim = """
    local json = tw.web.json
    local real = kubbCall
    __cost = {}
    function kubbCall(method, arg)
      local t0 = __kubbClock()
      local r = real(method, arg)
      local ms = __kubbClock() - t0
      local c = __cost[method] or { n = 0, worst = 0, total = 0 }
      c.n, c.total = c.n + 1, c.total + ms
      if ms > c.worst then c.worst = ms end
      __cost[method] = c
      return r
    end
    function wholeCost(i)
      __cost = {}
      tw.golden.play(tw.golden.matches()[tonumber(i)])
      return json.encode(__cost)
    end
    """

  @Test(.enabled(if: ProcessInfo.processInfo.environment["KUBB_WHOLE_COST"] == "1", "a measurement, on request"), arguments: [0, 12, 21, 22, 23, 24, 27, 28])
  func theWholeCalls(_ index: Int) throws {
    let engine = try drivingEngine()
    try engine.run(Self.shim, name: "=cost")
    let text = try engine.callGlobal("wholeCost", String(index + 1))
    struct Cost: Decodable { let n: Int, worst: Double, total: Double }
    let cost = try JSONDecoder().decode([String: Cost].self, from: Data(text.utf8))
    let name = Corpus.shared.matches[index].name
    for (m, c) in cost.sorted(by: { $0.value.worst > $1.value.worst }).prefix(6) {
      print(String(format: "whole cost %@ %@: %d calls, worst %.1f ms, mean %.2f ms", name, m, c.n, c.worst, c.total / Double(c.n)))
    }
  }
}
