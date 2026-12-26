import Foundation
import KubbRenderer

/// Your online games (`OnlineGames`, docs/ONLINE.md "Your online games"): a game this
/// device plays a side in is kept when it starts and given its result when it ends.
/// Kept on the device only, never sent.
extension GameModel {
  func keepOnlineGame() {
    guard let online, !online.observing, let n = online.controller.matchNumber,
      let side = online.controller.playingSide
    else { return }
    let sr = online.series()
    OnlineGames.started(
      code: online.link.code, n: n, side: side,
      names: ["A": online.sideName("A"), "B": online.sideName("B")],
      of: sr?.of ?? 1, game: sr?.game,
      shown: ["A": online.shownName("A"), "B": online.shownName("B")])
  }

  func endOnlineGame(winner: String) {
    guard let online, !online.observing, let n = online.controller.matchNumber,
      online.controller.playingSide != nil
    else { return }
    OnlineGames.ended(code: online.link.code, n: n, winner: winner)
  }
}
