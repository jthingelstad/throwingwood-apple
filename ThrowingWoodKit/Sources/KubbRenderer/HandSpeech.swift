import CoreGraphics
import Foundation
import KubbPitch

/// What VoiceOver says on its own as a mode's game goes on: the count to GO, what a throw
/// did, whose turn it is and the score, and the result. The screen draws all of it, and a
/// drawn line is never read. Each thing is said once, when it changes.
struct HandSpeech {
  struct Moment {
    var title = "", detail: String?
    /// The throw's words, while they show.
    var result: ThrowResult?
    /// Seconds to GO; nil outside the countdown.
    var count: Int?
    /// A race's title holds a running clock, so only a changed score is said.
    var racing = false, cracks: Int?
    /// The hand moves: only the throw's own cues may speak.
    var swinging = false
    var over = false
  }

  struct Line: Equatable {
    let text: String
    /// Said over whatever is being said, and not cut off by the next cue.
    let now: Bool
  }

  private var last: Moment?

  /// Nil where nothing new happened. The first moment is silent: VoiceOver reads the
  /// screen it opens on.
  mutating func hear(_ moment: Moment) -> Line? {
    guard let before = last else { last = moment; return nil }
    // The turn can pass while a hand still moves (a race's rivals): keep it for after.
    if moment.swinging && !moment.over && moment.count == nil { return nil }
    last = moment
    if let count = moment.count {
      return count == before.count ? nil : Line(text: String(count), now: true)
    }
    var parts: [String] = []
    if before.count != nil && !moment.over { parts.append(gameText("GO")) }
    if let result = moment.result, result != before.result {
      let said = VerdictWords.spoken(flag: result.headline, words: result.words, rest: result.shownRest)
      if !said.isEmpty { parts.append(said) }
    }
    if moment.over {
      if !before.over || moment.title != before.title || moment.detail != before.detail {
        parts += [moment.title, moment.detail ?? ""]
      }
    } else if moment.racing {
      // Both lanes' scores change all the time. Say them with your own throw, or when a
      // rival has cracked your baseline.
      if moment.detail != before.detail, !parts.isEmpty && before.count == nil || moment.cracks != before.cracks {
        parts.append(moment.detail ?? "")
      }
    } else if moment.title != before.title {
      parts += [moment.title, moment.detail ?? ""]
    }
    let text = parts.filter { !$0.isEmpty }.map(Self.plain).joined(separator: " ")
    return text.isEmpty ? nil : Line(text: text, now: moment.over || before.count != nil)
  }

  /// A drawn line as words, ending a sentence: the signs have names of their own that mean
  /// nothing here ("high voltage", "white chess king").
  static func plain(_ line: String) -> String {
    var text = line
    for (sign, word) in [("⚡", gameText("Power")), ("♔", gameText("King")), ("–", ","), ("·", ","), ("\n", ". ")] {
      text = text.replacingOccurrences(of: sign, with: word)
    }
    text = text.replacingOccurrences(of: #"\s+,"#, with: ",", options: .regularExpression)
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespaces)
    return text.isEmpty || ".!?…".contains(text.last!) ? text : text + "."
  }

  /// Where the aim is after a step to the next kubb: "8 metres on the left."
  static func aim(metres: Double?, x: Double) -> String? {
    guard let far = MeterWords.spokenDistance(metres) else { return nil }
    return far + (abs(x) < 0.3 ? "" : x < 0 ? gameText(" on the left") : gameText(" on the right")) + "."
  }
}

extension HandGame {
  func moment(title: String, detail: String?) -> HandSpeech.Moment {
    let counting = race?.phase == "countdown"
    return .init(title: title, detail: detail, result: board.result,
                 count: counting ? max(1, (-clock.ms + 999) / 1000) : nil,
                 racing: race != nil, cracks: race.flatMap { $0.lanes[$0.lane ?? "A"]?.cracks },
                 swinging: swinging, over: !board.playing && board.need?.kind == "over")
  }

  var spokenAim: String? { board.spokenAim }
}

extension PitchSession {
  /// Said when VoiceOver has moved the aim: the picture shows it, and nothing else tells.
  public var spokenAim: String? {
    guard let m = scene.marker else { return HandSpeech.aim(metres: distance, x: 0) }
    // left and right as seen: the far side's thrower looks the other way down the pitch
    let p = scene.projection(CGSize(width: 100, height: 100), shownCamera)
    let here = p.project(V3(m.x, m.y, 0)), across = p.project(V3(m.x + 1, m.y, 0))
    let turned = if let here, let across { across.x < here.x } else { false }
    return HandSpeech.aim(metres: distance, x: turned ? -m.x : m.x)
  }
}

#if os(iOS) || os(tvOS)
import UIKit

extension HandSpeech {
  @MainActor static func post(_ line: Line) { post(line.text, priority: line.now ? .high : .default, queued: false) }

  /// The throw's own cue: at once while the hand moves, else after what is being said.
  @MainActor static func post(cue: String, swinging: Bool) {
    post(cue, priority: swinging ? .high : .low, queued: !swinging)
  }

  @MainActor private static func post(_ text: String, priority: UIAccessibilityPriority, queued: Bool) {
    guard UIAccessibility.isVoiceOverRunning else { return }
    UIAccessibility.post(notification: .announcement, argument: NSAttributedString(string: text, attributes: [
      .accessibilitySpeechAnnouncementPriority: priority.rawValue,
      .accessibilitySpeechQueueAnnouncement: queued,
    ]))
  }
}
#endif
