import Foundation
import Testing

@testable import KubbEngine

/// The golden corpus played with every throw sliced (engine 1.7.0, kubb-engine
/// docs/SESSION.md "Sliced throws"): each call that computes a throw (`frame`, `apply`,
/// `applyFrom`, `cpuPlay`, `rebuild`) given `slice`, its job advanced to completion under a
/// hostile budget (one physics step a slice, or budgets drawn from a fixed seed on the
/// host's clock), and every hash after every action must still be the reference
/// platform's. Slicing decides when the work is done here, never what is computed.
@Suite struct SliceGoldenTests {
  /// The host's side of the engine's own tests/slices/drive.lua: `kubbCall` wrapped so the
  /// golden driver sees each sliced call's complete answer, as an unsliced call gives it.
  static let shim = """
    local json = tw.web.json
    local real = kubbCall
    local SLICED = { frame = true, apply = true, applyFrom = true, cpuPlay = true, rebuild = true }
    __slices = { mode = "one", jobs = 0, slices = 0 }
    local seed = 12345
    local function rnd(n)
      seed = (seed * 1103515245 + 12345) % 2147483648
      return seed % n
    end
    local function budget()
      if __slices.mode == "one" then return { steps = 1 } end
      if rnd(2) == 0 then return { steps = rnd(401) } end
      return { budgetMs = rnd(7) }
    end
    function kubbCall(method, arg)
      if not SLICED[method] then return real(method, arg) end
      local a = (arg and arg ~= "") and json.decode(arg) or {}
      local sent
      if method == "apply" then sent = { a = a, slice = budget() } else a.slice = budget(); sent = a end
      local r = json.decode(real(method, json.encode(sent)))
      if r.error then return json.encode(r) end
      local head = r
      if r.inFlight then __slices.jobs = __slices.jobs + 1 end
      while r.inFlight do
        -- in flight the match is between two states: no hash, no action
        local h = json.decode(real("hash", ""))
        if not h.error then error("hash taken in flight", 0) end
        r = json.decode(real("advance", json.encode(budget())))
        if r.error then return json.encode(r) end
        __slices.slices = __slices.slices + 1
      end
      for k, v in pairs(head) do if r[k] == nil then r[k] = v end end
      r.inFlight, r.flight = nil, nil
      return json.encode(r)
    end
    function slicedGolden(i, mode)
      __slices.mode = mode
      __slices.jobs, __slices.slices = 0, 0
      local m = tw.golden.matches()[tonumber(i)]
      local res = tw.golden.play(m)
      res.jobs, res.slices = __slices.jobs, __slices.slices
      return json.encode(res)
    end
    """

  struct Case: Sendable, CustomTestStringConvertible {
    let index: Int
    let mode: String
    var testDescription: String { "#\(index + 1) \(mode)" }
  }

  /// A computer match, a person's short batons, the throw to go with its tie, the
  /// computer's turn played on request with raising in any order, a speed and a
  /// resignation, the checked and rebuilt match, and the blind throw to go: one step a
  /// slice, and at random budgets.
  static let cases: [Case] = [0, 12, 21, 22, 23, 27, 28].flatMap { i in ["one", "random"].map { Case(index: i, mode: $0) } }

  @Test(arguments: cases) func slicedPlaysAsOnTheReference(_ c: Case) throws {
    let engine = try drivingEngine()
    #expect(engine.features.contains("slices"))
    try engine.run(Self.shim, name: "=slices")
    let want = Corpus.shared.matches[c.index]
    let text = try engine.callGlobal("slicedGolden", String(c.index + 1), c.mode)
    struct Played: Decodable {
      let name: String
      let start: String
      let actions: [Corpus.Action]
      let jobs: Int
      let slices: Int
    }
    let got = try JSONDecoder().decode(Played.self, from: Data(text.utf8))
    #expect(got.name == want.name)
    #expect(got.start == want.start)
    let agree = zip(got.actions, want.actions).prefix { $0 == $1 }.count
    if got.actions.count != want.actions.count || agree != want.actions.count {
      Issue.record("\(want.name) sliced (\(c.mode)) leaves the corpus at action \(agree + 1) of \(want.actions.count)")
    }
    #expect(got.jobs > 0 && got.slices > got.jobs)
    print("sliced golden \(want.name) \(c.mode): \(agree) of \(want.actions.count) actions match, \(got.jobs) jobs, \(got.slices) slices")
  }
}
