import Foundation
import KubbPitch
import Observation

/// The name where it is used (the web's src/ui/name-row.js `nameRow`; kubb-engine
/// docs/NAMES.md section 8; the owner, 2026-11-21: no typed name anywhere): the solo
/// card's and the lobby's You row, the host's team names in the lobby and the share card.
///
/// 2.1.2 (the canvas's Names board, option A): the name and CHANGE, which opens the
/// picker (`NamePickerModel`) over the card with CANCEL and SAVE. CANCEL keeps the name;
/// SAVE takes the picked one. The inline SHUFFLE is gone. The words VoiceOver reads are
/// here, so they are tested.
@MainActor @Observable public final class NameRowModel {
  public let kind: NameKind
  /// The row's name for VoiceOver: "Your name", "Name on the replay", "Team A's name".
  public let label: String
  public private(set) var text: String
  /// What VoiceOver announces after a change: "Your name: Mighty Maple".
  public private(set) var announcement: String?
  /// Called with the new name after SAVE (never after `set`).
  public var onChange: ((String) -> Void)?
  @ObservationIgnored private let names: Names

  public init(names: Names, kind: NameKind, text: String, label: String) {
    self.names = names
    self.kind = kind
    self.label = label
    if names.valid(kind, text).parts != nil {
      self.text = text
    } else if let r = names.spin(kind, surprise: true) {
      self.text = r.text
    } else {
      self.text = (try? names.roll(kind))?.text ?? text
    }
  }

  /// CHANGE: "Change your name", "Change Team A's name".
  public var changeLabel: String { gameText("Change ") + NamePickerModel.lower(label) }

  /// A picker for CHANGE's sheet, on the name as it is.
  public func picker() -> NamePickerModel {
    NamePickerModel(names: names, kind: kind, text: text, label: label)
  }

  /// SAVE on CHANGE's sheet: the picked name, announced and told (`onChange`).
  public func save(_ t: String) {
    guard t != text, names.valid(kind, t).parts != nil else { return }
    text = t
    announcement = NamePickerModel.yourName(label, t)
    onChange?(t)
  }

  /// Another name shown (a change made elsewhere, or by the room). Not announced, and
  /// `onChange` is not called.
  public func set(_ t: String) {
    guard t != text, names.valid(kind, t).parts != nil else { return }
    text = t
  }
}
