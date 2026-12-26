import KubbPitch
import KubbRenderer
import SwiftUI

/// The PIN (2.1.2, the Pin board; the web's src/ui/pin.js and PROTOCOL.md 4c): the
/// host's row in the lobby, and the card someone new meets at a pitch with one. The
/// digits are kept in memory only (OnlinePitch, PinGate) and never counted or logged.

/// The head of a card someone arriving at a pitch meets (the Join board's PIN and
/// welcome phones): BACK, then the pitch, its scene's picture, its name and its line
/// ("Beach · PIN · Sam playing", the lock before PIN).
struct ArrivingHead: View {
  let model: GameModel
  let scene: String
  let name: String
  let line: String
  /// A game mode's pitch: the mode's own picture, not a scene's.
  var mode: String?
  let back: () -> Void
  @Environment(\.displayScale) private var scale
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      QuietButton(PinWords.back, action: back)
        .padding(.leading, -8)
        .accessibilityIdentifier("arriving-back")
      HStack(spacing: 12) {
        Group {
          if let mode {
            ZStack {
              if let place = HomeArt.mode(scenery: mode, points: 88, scale: scale) {
                Image(decorative: place, scale: scale).resizable().scaledToFill()
              }
              if let art = HomeArt.mode(mode, pixels: Int(88 * scale)) {
                Image(decorative: art, scale: scale).resizable().scaledToFit()
              }
            }
            .frame(width: 88, height: 56)
          } else if let scenery = model.pitch?.scene.scenery {
            ScenePostcard(scenery: scenery, id: scene).frame(width: 88, height: 56)
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
        VStack(alignment: .leading, spacing: 0) {
          Text(name).cardTitle().lineLimit(2).minimumScaleFactor(0.7)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("arriving-name")
          LockedLine(text: line)
            .accessibilityIdentifier("arriving-line")
        }
      }
    }
  }
}

/// A pitch's line with the lock before its "PIN" (the web's `withLock`).
struct LockedLine: View {
  let text: String
  var body: some View {
    let parts = text.components(separatedBy: " · ")
    parts.enumerated().reduce(Text("")) { out, p in
      let sep = p.offset == 0 ? Text("") : Text(" · ")
      let part = p.element == PinWords.label
        ? Text(Image(systemName: "lock.fill")).font(.system(size: 12, weight: .bold)) + Text(" " + p.element)
        : Text(p.element)
      return out + sep + part
    }
    .font(bodyFont(15, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityLabel(text)
  }
}

/// The card someone new meets at a pitch with a PIN (the 3.0 polish's Join board, "The
/// PIN, when the link has none"; the web's `pinGate`): BACK and the pitch, PIN over four
/// boxes, "Ask Sam for it.", the number pad, JOIN (lit with all four in) and JUST WATCH
/// (not for a watcher, who is asked too). A wrong PIN shakes the boxes: "That is not it."
/// It stands until the pitch takes a join; a later refusal (full, gone) closes it onto
/// that card.
struct PinGateCard: View {
  let model: GameModel
  let gate: PinGate
  /// JUST WATCH: someone joining to play may watch instead (asked for the PIN too).
  var watch: (() -> Void)?
  @Environment(\.accessibilityReduceMotion) private var still

  var body: some View {
    CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: 14) {
        ArrivingHead(model: model, scene: gate.scene, name: gate.title, line: gate.line, back: model.back)
        VStack(alignment: .leading, spacing: 8) {
          Text(PinWords.label).labelStyle().foregroundStyle(Color.woodInk)
          PinBoxes(digits: gate.digits, spoken: gate.spokenValue)
            .modifier(Shake(times: CGFloat(gate.wrongs)))
            .animation(still ? nil : .linear(duration: 0.4), value: gate.wrongs)
          Text(gate.said ?? gate.has)
            .font(bodyFont(15, gate.said == nil ? .regular : .bold))
            .foregroundStyle(gate.said == nil ? Color.woodMuted : Color.woodInk)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(gate.said == nil ? "pin-has" : "pin-said")
        }
        PinPad(press: gate.press)
        TimelineView(.periodic(from: .now, by: 1)) { context in
          Button { gate.join() } label: { Text(PinWords.join).frame(maxWidth: .infinity) }
            .buttonStyle(WoodButton(accent: true))
            .disabled(!gate.canJoin(now: context.date))
            .accessibilityIdentifier("pin-join")
        }
      }
    } buttons: {
      if let watch {
        ButtonRow {
          QuietButton(PinWords.watch, action: watch).accessibilityIdentifier("pin-watch")
        } trailing: {
          EmptyView()
        }
      }
    }
    .onChange(of: gate.said) { _, said in
      guard let said, UIAccessibility.isVoiceOverRunning else { return }
      AccessibilityNotification.Announcement(said).post()
    }
  }
}

/// The boxes' shake on a wrong PIN: three swings, once per wrong.
struct Shake: GeometryEffect {
  var times: CGFloat
  var animatableData: CGFloat {
    get { times }
    set { times = newValue }
  }
  func effectValue(size: CGSize) -> ProjectionTransform {
    ProjectionTransform(CGAffineTransform(translationX: 8 * sin(times * .pi * 6), y: 0))
  }
}

/// Four boxes, a number in each as typed; to VoiceOver one element, "PIN, four numbers",
/// with how many are typed (never the numbers).
struct PinBoxes: View {
  let digits: String
  let spoken: String
  var body: some View {
    let typed = Array(digits)
    HStack(spacing: 10) {
      ForEach(0..<4, id: \.self) { i in
        Text(i < typed.count ? String(typed[i]) : " ")
          .font(displayFont(28, relativeTo: .title))
          .frame(width: 50, height: 58)
          .background(alignment: .bottom) {
            // the box the next number goes in
            if i == typed.count { Color.woodGold.frame(height: 4).padding(TW.line) }
          }
          .background(Color.woodField, in: RoundedRectangle(cornerRadius: 6))
          .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.woodInk, lineWidth: TW.line))
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(PinWords.boxes)
    .accessibilityValue(spoken)
    .accessibilityIdentifier("pin-boxes")
  }
}

/// The number pad: 1 to 9, a blank, 0 and delete ("Delete" to VoiceOver). Always shown:
/// a phone is a touchscreen, and the boxes take no keyboard.
struct PinPad: View {
  let press: (PinGate.Key) -> Void
  private let rows: [[PinGate.Key?]] = [
    [.digit(1), .digit(2), .digit(3)],
    [.digit(4), .digit(5), .digit(6)],
    [.digit(7), .digit(8), .digit(9)],
    [nil, .digit(0), .delete],
  ]
  var body: some View {
    Grid(horizontalSpacing: 12, verticalSpacing: 12) {
      ForEach(0..<rows.count, id: \.self) { r in
        GridRow {
          ForEach(0..<3, id: \.self) { c in
            if let key = rows[r][c] {
              Button { press(key) } label: { label(key) }
                .buttonStyle(KeyStyle())
                .accessibilityLabel(key == .delete ? PinWords.delete : name(key))
            } else {
              Color.clear.frame(minHeight: TW.touch).accessibilityHidden(true)
            }
          }
        }
      }
    }
    .frame(maxWidth: .infinity)
    .accessibilityIdentifier("pin-pad")
  }
  @ViewBuilder private func label(_ key: PinGate.Key) -> some View {
    Group {
      if case .digit(let d) = key {
        Text(String(d)).font(displayFont(26, relativeTo: .title2))
      } else {
        Text(PinWords.deleteKey).font(displayFont(16, relativeTo: .body)).lineLimit(1).minimumScaleFactor(0.6)
      }
    }
    .frame(maxWidth: .infinity, minHeight: 56)
  }
  /// A key lies flat on the card, unlike the buttons that lead somewhere (the web's `.pin-key`).
  private struct KeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
      let shape = RoundedRectangle(cornerRadius: TW.controlRadius)
      configuration.label.foregroundStyle(Color.woodInk)
        .background(configuration.isPressed ? Color.woodInk.opacity(0.15) : Color.woodPaper, in: shape)
        .overlay(shape.strokeBorder(Color.woodInk, lineWidth: TW.line))
        .contentShape(shape)
    }
  }
  private func name(_ key: PinGate.Key) -> String {
    if case .digit(let d) = key { return String(d) }
    return PinWords.delete
  }
}
