import CoreGraphics
import Foundation
import KubbEngine
import KubbPitch
import Testing

@testable import KubbRenderer

@MainActor struct DirectStrokeTests {
  private func sample(_ x: Double, _ y: Double, _ t: Double) -> MeterInput.Sample {
    .init(point: CGPoint(x: x, y: y), time: t)
  }

  private func stroke(finish: Double = -25.2, velocity: Double = 590, draw: Double = 120,
    lastX: (Double) -> Double = { _ in 0 }) throws -> DirectStroke.Delivery
  {
    var direct = DirectStroke(start: sample(0, 0, 1), travel: 120)
    direct.append(sample(0, draw, 1.3))
    direct.append(sample(0, draw, 1.8))
    for i in 1...14 {
      let fraction = Double(i) / 15
      direct.append(sample(lastX(fraction), draw - (draw - finish) * fraction, 1.8 + (draw - finish) * fraction / velocity))
    }
    let delivery = direct.finish(at: sample(lastX(1), finish, 1.8 + (draw - finish) / velocity))
    return try #require(delivery)
  }

  private func launch(_ d: DirectStroke.Delivery, drill: Bool = false) throws -> JSONNode {
    let pitch = try PracticePitch(appVersion: "test")
    if drill {
      try pitch.reviewDrill()
      try pitch.replan("setSpin", #"{"spin":0}"#)
    }
    let contact = try #require(pitch.beginMeterInput())
    #expect(try pitch.applyDirectStroke(d, contact: contact))
    #expect(!(try pitch.applyDirectStroke(d, contact: contact)))
    try pitch.finishFlight()
    let action = try #require(pitch.trail.actions.first)
    #expect(pitch.trail.actions.count == 1)
    return try JSONNode.parse(action.text)
  }

  @Test func tapWindingAndSlowReturnDoNotCommit() {
    var tap = DirectStroke(start: sample(0, 0, 1), travel: 120)
    let tapResult = tap.finish(at: sample(4, 4, 1.1))
    #expect(tapResult == nil)
    var pull = DirectStroke(start: sample(0, 0, 1), travel: 120)
    pull.append(sample(0, 100, 1.3))
    #expect(pull.armed)
    let pullResult = pull.finish(at: sample(0, 100, 1.4))
    #expect(pullResult == nil)
    var slow = DirectStroke(start: sample(0, 0, 1), travel: 120)
    slow.append(sample(0, 100, 1.3))
    let slowResult = slow.finish(at: sample(0, -23, 2.8))
    #expect(slowResult == nil)
  }

  @Test func coalescedReturnWithSharedTimesKeepsEveryForwardPointAndSameTimeLift() throws {
    var direct = DirectStroke(start: sample(347, 658, 1), travel: 120.9)
    direct.append(sample(347, 784, 1.65))
    let end = sample(347, 633, 1.83)
    let points = (0..<13).map { i in
      sample(347 + 2 * sin(Double(i) * .pi / 2), 784 - Double(i) * 151 / 13, end.time)
    }
    direct.append(coalesced: points, endingAt: end)
    let at = direct.append(coalesced: [end], endingAt: end)
    let stroke = direct.finish(at: at)
    let delivery = try #require(stroke)
    #expect(delivery.forward.count == 13)
    #expect(abs(delivery.finish) < 0.001)
    #expect(delivery.lean == 0)
    let action = try launch(delivery)
    #expect(action["verdicts"]?["powerV"]?.double == 0)
    #expect(action["verdicts"]?["releaseV"]?.double == 0)
  }

  @Test func sameTickAuthoritativeUpCanSupplyTheForwardEndpoint() throws {
    var direct = DirectStroke(start: sample(0, 0, 1), travel: 120)
    direct.append(sample(0, 126, 1.65))
    let mid = sample(0, -13, 1.83)
    direct.append(coalesced: [], endingAt: mid)
    let up = direct.append(coalesced: [], endingAt: sample(0, -25.2, mid.time))
    let result = direct.finish(at: up)
    let delivery = try #require(result)
    #expect(abs(delivery.finish) < 0.001)
  }

  /// Engine 3.2: ARC sets the launch angle and the release's timing never changes it
  /// (kubb-engine docs/SESSION.md "ARC and timed release"); an early finish pulls right, a
  /// late one left. Before 3.2 a later finish added loft.
  @Test func laterFinishKeepsTheLoftAndPullsLeftAtMatchedSpeedAndDeeperDrawAddsSpeed() throws {
    let early = try launch(stroke(finish: 2))
    let late = try launch(stroke(finish: -45))
    #expect(try #require(late["launch"]?["loft"]?.double) == #require(early["launch"]?["loft"]?.double))
    #expect(early["verdicts"]?["releaseV"]?.double == -1 && early["verdicts"]?["sideV"]?.double == 1)
    #expect(late["verdicts"]?["releaseV"]?.double == 1 && late["verdicts"]?["sideV"]?.double == -1)
    let speed = try #require(early["launch"]?["speed"]?.double)
    #expect(abs(try #require(late["launch"]?["speed"]?.double) - speed) < 0.2)
    let shallow = try launch(stroke(finish: 2, draw: 62))
    #expect(try #require(shallow["launch"]?["speed"]?.double) < speed)
  }

  @Test func baselineStrokeToleratesThreePointsOfLateralWobble() throws {
    let clean = try launch(stroke(velocity: 1007, draw: 126))
    let bench = try stroke(velocity: 1007, draw: 126) { 3 * sin($0 * .pi * 15 / 2) }
    #expect(bench.lean == 0 && bench.course == 0 && bench.bend == 0)
    let wobbled = try launch(bench)
    let reference = try #require(clean["launch"]?["speed"]?.double)
    let variant = try #require(wobbled["launch"]?["speed"]?.double)
    #expect(reference > 9 && reference < 11, "\(reference) m/s")
    #expect(abs(reference - variant) < 0.1)
    #expect(clean["verdicts"]?["powerV"]?.double == 0)
    #expect(wobbled["verdicts"]?["powerV"]?.double == 0)
    #expect(wobbled["verdicts"]?["releaseV"]?.double == 0)
  }

  @Test func finishingLeanChangesBatonTiltAndBendChangesDrillSpinOnce() throws {
    let right = try stroke { max(0, $0 - 0.87) * 160 }
    let left = try stroke { -max(0, $0 - 0.87) * 160 }
    #expect(right.course == 0)
    let baton = try launch(right)
    #expect(try #require(baton["launch"]?["tilt"]?.double) > 4)
    #expect(baton["swing"]?["cant"]?.double == 0)
    let rightKubb = try launch(right, drill: true)
    let leftKubb = try launch(left, drill: true)
    #expect(try #require(rightKubb["launch"]?["spin"]?.double) > #require(leftKubb["launch"]?["spin"]?.double))
    let diagonal = try stroke { $0 * 39 }
    #expect(abs(diagonal.bend) < 0.01)
    #expect(diagonal.course > 0)
  }

  @Test func offCenterDirectAimStaysUnderTheContactInTheFrozenView() throws {
    let pitch = try PracticePitch(appVersion: "test")
    let size = CGSize(width: 390, height: 844)
    let ring = try #require(pitch.marker(in: size))
    let touch = CGPoint(x: ring.x + 78, y: ring.y + 70)
    let view = pitch.directView()
    try pitch.directAim(at: touch, size: size)
    let scene = pitch.directScene(in: view)
    let marker = try #require(scene.marker)
    let projection = scene.projection(size, view.camera)
    let shown = try #require(projection.project(projection.surfacePoint(marker.point)))
    #expect(hypot(shown.x - touch.x, shown.y - touch.y) < 3)
  }

  @Test func steeringKeepsTheStanceAndTheNextPickupKeepsTheOriginalAim() throws {
    let pitch = try PracticePitch(appVersion: "test")
    let before = try JSONNode.parse(pitch.engine.call("aimState"))
    #expect(before["stanceSet"]?.bool == false)
    let d = try stroke { $0 * 39 }
    let contact = try #require(pitch.beginMeterInput())
    #expect(try pitch.applyDirectStroke(d, contact: contact))
    for _ in 0..<900 where pitch.playing { try pitch.tick(1 / 60) }
    let action = try JSONNode.parse(try #require(pitch.trail.actions.first).text)
    #expect(action["stance"]?["x"]?.double == before["x"]?.double)
    #expect(action["stance"]?["y"]?.double == before["y"]?.double)
    #expect(action["target"]?["x"]?.double != before["tx"]?.double)
    let next = try JSONNode.parse(pitch.engine.call("aimState"))
    #expect(next["stanceSet"]?.bool == false)
    #expect(next["tx"]?.double == before["tx"]?.double)
    #expect(next["ty"]?.double == before["ty"]?.double)
  }

  @Test(arguments: Engine.carried)
  func aDirectThrowPassesMatchValidationAndReplaysToTheSameHash(minor: String) throws {
    let board = try PracticePitch(appVersion: "test")
    try board.useEngine(minor: minor)
    try board.openMatch("new", json: #"{"mode":"match","seed":27,"first":"A","togo":false,"cpu":"B","wind":"off"}"#, save: nil)
    board.dismissHandoff()
    let peer = try Engine(minor: minor, appVersion: "test")
    _ = try peer.call("restore", json: board.engine.call("snapshot"))
    let contact = try #require(board.beginMeterInput())
    let delivery = try stroke { $0 * 28 + max(0, $0 - 0.88) * 130 }
    #expect(try board.applyDirectStroke(delivery, contact: contact))
    try board.finishFlight()
    let action = try #require(board.trail.actions.first)
    let checked = try JSONNode.parse(peer.call("checkThrow", json: action.text))
    #expect(checked["ok"]?.bool == true, "\(checked.raw.text)")
    let applied = try JSONNode.parse(peer.call("apply", json: action.text))
    #expect(applied["ok"]?.bool == true)
    #expect(try peer.call("hash") == board.engine.call("hash"))
  }

  @Test func reopenedInkastKeepsItsNeutralSpinAcrossTheSavedDirectDelivery() throws {
    let fixture = try #require(Bundle.module.url(forResource: "inkast", withExtension: "json", subdirectory: "Fixtures/solo"))
    let state = try String(contentsOf: fixture, encoding: .utf8)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let save = MatchSave(file: directory.appendingPathComponent("solo.json"))
    let actor = try PracticePitch(appVersion: "test")
    try actor.restore(state, save: save)
    actor.dismissHandoff()
    try actor.replan("setSpin", #"{"spin":0.5}"#)
    let contact = try #require(actor.beginMeterInput())
    let bend = try stroke { max(0, $0 - 0.87) * 160 }
    #expect(try actor.applyDirectStroke(bend, contact: contact))
    try actor.finishFlight()
    let snapshot = try #require(try save.read())
    let reopened = try PracticePitch(appVersion: "test")
    try reopened.restore(snapshot, save: save)
    reopened.dismissHandoff()
    try reopened.tick(1 / 60)
    #expect(reopened.throwsKubb)
    #expect(reopened.sideStep == 0.5)
  }

  @Test func cancelDiscardsContactAndInkastReturnsToNeutralPlan() throws {
    let pitch = try PracticePitch(appVersion: "test")
    try pitch.reviewDrill()
    try pitch.replan("setSpin", #"{"spin":0.5}"#)
    let bend = try stroke { max(0, $0 - 0.87) * 160 }
    let stale = try #require(pitch.beginMeterInput())
    try pitch.cancelInput()
    #expect(!(try pitch.applyDirectStroke(bend, contact: stale)))
    let contact = try #require(pitch.beginMeterInput())
    #expect(try pitch.applyDirectStroke(bend, contact: contact))
    for _ in 0..<900 where pitch.playing { try pitch.tick(1 / 60) }
    #expect(pitch.canAim)
    #expect(pitch.sideStep == 0.5)
  }
}
