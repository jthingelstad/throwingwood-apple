import KubbPitch
import KubbEngine
import KubbRenderer
import SwiftUI

/// REPLAY on the end card of a match against the bots (3.1): the kept match played again
/// on this device (SoloReplay), the web's replay bar (src/replay/player.js): REPLAY and the
/// count at the top, BACK, PAUSE or PLAY, NEXT THROW and the speed at the foot, DONE back
/// to the end card. At the end, REPLAY AGAIN.
extension GameModel {
  /// The finished match against the bots on this device, set out again from its start.
  /// One on an engine this build no longer carries says so in one sentence.
  func openReplay() {
    guard let offline, let match = save.finishedMatch(), match.complete else {
      notice = VersionWords.oldMatch
      return
    }
    do {
      feedback.silence()
      replay = try SoloReplay(match: match, appVersion: Self.version, catalog: offline.catalog)
      screen = .replay
      refresh()
    } catch is OldMatch {
      notice = VersionWords.oldMatch
    } catch {
      perform { throw error }
    }
  }

  /// DONE: back to the end card of the match as it was.
  func closeReplay() {
    replay?.close()
    replay = nil
    if screen == .replay { screen = .match }
    refresh()
  }

  /// A REPLAY control's action, any engine error reported as the app's others are.
  func replayRun(_ body: (SoloReplay) throws -> Void) {
    guard let replay else { return }
    perform { try body(replay) }
  }
}

struct SoloReplayBar: View {
  @Bindable var model: GameModel
  let replay: SoloReplay

  var body: some View {
    VStack(spacing: 0) {
      head
      Spacer(minLength: 0)
      foot
    }
    .padding(12)
  }

  private var head: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(gameText("REPLAY")).font(.caption.bold()).tracking(1.5)
        Text(replay.info.count).font(bodyFont(15, .semibold)).monospacedDigit()
          .accessibilityIdentifier("replay-count")
        if replay.info.differs {
          Text(SoloReplay.differs).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Button { model.closeReplay() } label: { Text(gameText("DONE")) }
        .buttonStyle(WoodButton(side: 12))
        .accessibilityIdentifier("replay-close")
    }
    .modifier(Plate(inset: 12))
    .frame(maxWidth: 560)
  }

  @ViewBuilder private var foot: some View {
    if replay.ended {
      Button { model.replayRun { try $0.load() } } label: {
        Text(gameText("REPLAY AGAIN")).font(displayFont(24)).frame(maxWidth: .infinity, minHeight: 60 - 2 * TW.line)
      }
      .buttonStyle(WoodButton(accent: true))
      .accessibilityIdentifier("replay-again")
      .frame(maxWidth: 560)
    } else {
      HStack(spacing: 8) {
        Button { model.replayRun { try $0.back() } } label: { Text(gameText("BACK")).frame(maxWidth: .infinity) }
          .buttonStyle(WoodButton(side: 8))
          .accessibilityIdentifier("replay-back")
          .accessibilityHint(gameText("The start of the previous turn"))
        Button { replay.setPlaying(!replay.playing) } label: {
          Text(replay.playing ? gameText("PAUSE") : gameText("PLAY")).frame(maxWidth: .infinity)
        }
        .buttonStyle(WoodButton(side: 8))
        .accessibilityIdentifier("replay-play")
        Button { model.replayRun { try $0.nextThrow() } } label: {
          Text(gameText("NEXT THROW")).fixedSize().frame(maxWidth: .infinity)
        }
        .buttonStyle(WoodButton(side: 8))
        .accessibilityIdentifier("replay-next")
        Button { replay.nextSpeed() } label: { Text("\(Int(replay.speed))x").frame(minWidth: 40) }
          .buttonStyle(WoodButton(side: 8))
          .accessibilityLabel(gameText("Speed \(Int(replay.speed)) times"))
          .accessibilityIdentifier("replay-speed")
      }
      .lineLimit(1).minimumScaleFactor(0.8)
      .frame(maxWidth: 560)
    }
  }
}
