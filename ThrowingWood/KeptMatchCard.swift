import KubbEngine
import KubbPitch
import KubbRenderer
import SwiftUI

/// A match against the computer still to finish, asked about before the Backyard opens (the
/// web's cards.js `resume`): RESUME, or NEW MATCH, which opens the lobby. The kept match
/// goes only when PLAY there starts another.
struct KeptMatchCard: View {
  let model: GameModel
  var body: some View {
    CardScreen(width: 420) {
      VStack(alignment: .leading, spacing: TW.rowGap) {
        Text(gameText("PLAY A BOT")).labelStyle()
        Text(gameText("Your match is waiting")).cardTitle()
        Text(words).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("resume-text")
      }
    } buttons: {
      VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 12) {
        Button(gameText("NEW MATCH")) { model.keptWaits = false }
          .buttonStyle(WoodButton()).accessibilityIdentifier("resume-new")
        Spacer(minLength: 0)
        Button(gameText("RESUME")) {
          model.solo()
        }
        .buttonStyle(WoodButton(accent: true)).accessibilityIdentifier("resume-go")
      }
      QuietButton(gameText("HOME"), action: model.home)
      }
    }
  }

  private var words: String {
    let snap = (try? model.save.read()).flatMap { try? JSONNode.parse($0) }
    let scene = snap?["opts"]?["scene"]?.string.map { SceneWords.info[$0] != nil ? SceneID.entry($0).name : $0 }
    let turn = snap?["save"]?["game"]?["turn"]?.int.map { gameText("turn \($0)") }
    let at = [scene, turn].compactMap { $0 }.joined(separator: ", ")
    let kept = gameText("A match against a bot is kept on this device")
    return gameText("\(kept)\(at.isEmpty ? "" : " (\(at))"). Carry on where you left off, or start a new one.")
  }
}
