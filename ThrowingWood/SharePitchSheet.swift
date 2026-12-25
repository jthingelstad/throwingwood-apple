import KubbPitch
import KubbRenderer
import SwiftUI

/// Sharing a pitch (the 3.0 polish's Join board, "The owner shares"; the web's
/// src/ui/share-pitch.js): SHARE in the lobby opens one short sheet: "Share Kelp Cove",
/// the message that goes ("Come throw some wood on Kelp Cove." and the link), and for the
/// owner of a pitch with a PIN one question, "Let the link skip the PIN", on by default.
/// On, the PIN rides in the link's fragment (`#pin=4821`), which never reaches a server or
/// a link preview; the app or page that opens it joins with it. Anyone but the owner never
/// sees the box: their link asks for the PIN, and the sheet says who to ask. A pitch with
/// no PIN has no box. SHARE hands the message to the system's share sheet.
struct SharePitchSheet: View {
  let model: GameModel
  let online: OnlinePitch
  let close: () -> Void
  @State private var record: PitchRecord?
  @State private var read = false
  @State private var skip = true

  /// The owner: the record's maker, else (no record: a Quick Pitch, accounts off) the host.
  private var owner: Bool { record.map(\.mine) ?? online.isHost }
  private var hasPin: Bool { record?.pin == true || online.pinOn }
  /// The four digits the owner may put in the link.
  private var digits: String? {
    guard owner, let d = record?.pinCode ?? online.shownPinDigits, PinWords.isPin(d) else { return nil }
    return d
  }
  private var name: String? { record?.quick == true ? nil : online.pitchTitle }
  private var link: String { online.link.url.absoluteString }
  private var shared: String { SharePitch.link(link, pin: digits != nil && skip ? digits : nil) }
  private var words: HandWords { model.account.language.words }
  private var note: String? {
    if digits != nil { return words.skipNote(skip) }
    return hasPin ? words.askMaker(record?.maker?.name) : nil
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        Text(words.shareTitle(name)).cardTitle(26).lineLimit(2).minimumScaleFactor(0.7)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("share-title")
        Spacer(minLength: 8)
        QuietButton(words.close, action: close).accessibilityIdentifier("share-close")
      }
      // the message as it goes: the link with no scheme, never the digits (they ride unseen)
      VStack(alignment: .leading, spacing: 2) {
        Text(words.shareMessage(name))
        Text(link.replacingOccurrences(of: #"^https?://"#, with: "", options: .regularExpression)).underline()
          .textSelection(.enabled)
      }
      .font(bodyFont(15, relativeTo: .body)).foregroundStyle(Color.woodInk)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 14).padding(.vertical, 12)
      .background(RoundedRectangle(cornerRadius: 8).fill(.white))
      .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.woodInk, lineWidth: 2))
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("share-message")
      if digits != nil {
        Toggle(isOn: $skip) {
          Text(words.skipPin).font(bodyFont(17, relativeTo: .body)).foregroundStyle(Color.woodInk)
        }
        .toggleStyle(InkCheckbox())
        .accessibilityIdentifier("share-skip")
      }
      if let note {
        Text(note).font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodMuted)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("share-note")
      }
      ShareLink(item: URL(string: shared) ?? online.link.url, message: Text(words.shareMessage(name))) {
        Text(words.share).frame(maxWidth: .infinity)
      }
      .buttonStyle(WoodButton(accent: true, big: true))
      .disabled(!read)
      .accessibilityIdentifier("share-send")
    }
    .task(id: online.link.code) {
      // the record says who owns it and its PIN (signed in, accounts on); a moment's wait
      // keeps SHARE from going before the owner's box can show
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        if ProcessInfo.processInfo.environment["SHARE_REVIEW"] != nil {
          read = true
          return
        }
      #endif
      if model.socialOn(.pitches), online.houseLevel == nil {
        record = (try? await model.account.api.pitchRecord(code: online.link.code)) ?? nil
      }
      read = true
    }
  }
}

/// A checkbox in ink: a 3 pt box with a tick when on, the label beside it, 48 pt tall.
struct InkCheckbox: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      HStack(spacing: 12) {
        RoundedRectangle(cornerRadius: 4)
          .fill(configuration.isOn ? Color.woodInk : Color.clear)
          .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: TW.line))
          .overlay {
            if configuration.isOn {
              Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(Color.woodPaper)
            }
          }
          .frame(width: 26, height: 26)
        configuration.label
        Spacer(minLength: 0)
      }
      .frame(minHeight: TW.touch)
      .contentShape(Rectangle())
    }
    .buttonStyle(.gamePlain)
    .accessibilityAddTraits(configuration.isOn ? [.isSelected] : [])
  }
}
