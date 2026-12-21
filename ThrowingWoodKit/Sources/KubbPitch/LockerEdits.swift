import Foundation

/// Only the favorite list belongs to a save. A purchase may change ownership
/// and the balance while that save is on the wire.
public struct LockerEdits {
  public private(set) var pending: [String]?
  private var confirmed: [String] = []

  public init() {}

  public mutating func choose(_ next: [String], from current: [String]) {
    if pending == nil { confirmed = current }
    pending = next
  }

  public mutating func saved(_ sent: [String], answer: [String]) -> [String] {
    confirmed = answer
    if pending == sent { pending = nil }
    return pending ?? answer
  }

  public mutating func failed(_ sent: [String]) -> [String]? {
    guard pending == sent else { return nil }
    pending = nil
    return confirmed
  }

  public func purchase(_ answer: MyEmotes, current: MyEmotes?) -> MyEmotes {
    var next = answer
    next.fav = pending ?? current?.fav ?? answer.fav
    return next
  }
}

/// A late download may warm the cache for replay but cannot start a voice
/// after the animation has begun.
@MainActor public func previewSound(
  wait: Duration = .milliseconds(1500), clock: any KitClock = SystemClock(),
  load: @escaping @MainActor @Sendable () async -> Data?
) async -> Data? {
  let (stream, result) = AsyncStream<Data>.makeStream()
  let fetch = Task {
    if let data = await load() { result.yield(data) }
    result.finish()
  }
  let timeout = Task {
    try? await clock.sleep(for: wait)
    result.finish()
  }
  defer { fetch.cancel(); timeout.cancel() }
  for await data in stream { return data }
  return nil
}
