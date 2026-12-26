import KubbRenderer
import KubbPitch
import SwiftUI

extension EnvironmentValues {
  @Entry var reportViewport: CGSize = .zero
}

/// SEND FEEDBACK (the practice menu), or FEEDBACK in a match menu's grid (the 1.0
/// design's word there), filling its cell.
struct ReportButton: View {
  let model: GameModel
  var title = gameText("SEND FEEDBACK")
  @Environment(\.reportViewport) private var size
  @Environment(\.displayScale) private var scale

  var body: some View {
    Button {
      model.perform {
        guard let board = model.pitch else { return }
        model.report =
          try model.online?.captureReport(size: size, scale: scale)
          ?? board.captureReport(size: size, scale: scale)
        model.reportReturn = model.screen == .practice || model.screen == .practiceMenu ? .practice : .match
        model.screen = .report
      }
    } label: {
      Text(title)
    }
  }
}

/// The feedback card (the web's src/ui/report.js): "A throw looked wrong" (two answers) or
/// "Something else" (one box), either with a picture of the pitch to paint on where there
/// is one (PaintPicture), sent with the game as it stood when the card opened
/// (PitchReport).
struct ReportCard: View {
  enum Kind: String, CaseIterable, Identifiable {
    case `throw`, feedback
    var id: String { rawValue }
    var label: String { self == .throw ? gameText("A throw looked wrong") : gameText("Something else") }
  }

  static var throwNote: String {
    gameText("This sends what you typed with this game as it stands (its options, names and throws), so the throw can be played again and tested. It is kept privately and not published.")
  }
  static var feedbackNote: String {
    gameText("This sends what you typed with this game as it stands (its options, names and throws). It is kept privately and not published.")
  }
  static var failures: [String: String] {
    [
      "too-many": gameText("Too many sent at once. Try again in a moment."),
      "too-big": gameText("That is too long to send."),
      "timeout": gameText("The server did not answer."),
      "uncertain": gameText("The server did not answer."),
      "closed": gameText("The server could not be reached."),
      "unavailable": gameText("Feedback cannot be sent from here."),
    ]
  }

  let model: GameModel, report: PitchReport
  /// Closes the card where a game mode shows it, over its own screens.
  var done: (@MainActor () -> Void)?
  @State private var kind: Kind
  @State private var happened = ""
  @State private var should = ""
  @State private var text = ""
  @State private var paint = ReportPaint(brush: 0)
  @State private var sending = false
  @State private var sent = false
  @State private var status = ""
  @FocusState private var typing: String?

  init(model: GameModel, report: PitchReport, kind: Kind? = nil, done: (@MainActor () -> Void)? = nil) {
    self.model = model
    self.done = done
    self.report = report
    _kind = State(initialValue: kind ?? (report.hasLastThrow ? .throw : .feedback))
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      // the "painted" review: a stroke over the near kubbs and a dab at the far ones
      if ProcessInfo.processInfo.environment["MATCH_REVIEW"] == "painted" {
        _paint = State(
          initialValue: ReportPaint(
            brush: 0.25,
            strokes: [
              (0..<12).map { CGPoint(x: -1.8 + Double($0) * 0.3, y: 0.2 + sin(Double($0) / 2) * 0.3) },
              [CGPoint(x: 0.4, y: 7.6)],
            ]))
      }
    #endif
  }

  private var ready: Bool {
    let blank = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    return kind == .throw ? !(blank(happened) && blank(should)) : !blank(text)
  }

  var body: some View {
    // an iPad's: the web's .report, min(560px, 100%), centred; a phone keeps its whole
    // width, as before. SEND and CANCEL are the card's pinned button row, so on a phone
    // on its side (about 390 pt tall) they stay in view while the rows above them scroll
    CardScreen(width: UIDevice.current.largeScreen ? 560 : 760) {
      VStack(alignment: .leading, spacing: 12) {
        Text(gameText("Send feedback")).cardTitle()
        if sent {
          Text(gameText("Sent, thank you."))
        } else {
          Segmented(
            label: gameText("What is it about?"), choices: Kind.allCases.map { ($0, $0.label) }, value: $kind, full: true
          ).disabled(sending)
            .onChange(of: kind) { status = "" }
          if kind == .throw {
            field(gameText("What happened?"), $happened, limit: PitchReport.answerChars, lines: 2...5)
            field(gameText("What should have happened?"), $should, limit: PitchReport.answerChars, lines: 2...5)
          } else {
            field(
              gameText("What would you like to tell us?"), $text, limit: PitchReport.feedbackChars,
              lines: 4...8,
              hint: gameText("A problem, an idea, something you liked or did not. Anything."))
          }
          if !report.candidates.isEmpty {
            PaintPicture(pieces: report.candidates, paint: $paint, disabled: sending)
          }
          Text(kind == .throw ? Self.throwNote : Self.feedbackNote).font(bodyFont(14, relativeTo: .footnote))
        }
      }
    } buttons: {
      if sent {
        Button(gameText("BACK TO THE PITCH"), action: close).buttonStyle(WoodButton())
      } else {
        VStack(alignment: .leading, spacing: 10) {
          // over the buttons, where it is seen: the card scrolls, and its foot is under
          // the painted pitch
          if !status.isEmpty {
            Text(status).font(bodyFont(15, .bold)).fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("report-status")
          }
          HStack {
            Button(sending ? gameText("SENDING…") : gameText("SEND"), action: send).disabled(sending || !ready)
              .buttonStyle(WoodButton(accent: true))
            Button(gameText("CANCEL"), action: close).disabled(sending)
          }.buttonStyle(WoodButton())
        }
      }
    }
    // the keyboard goes with a drag down the rows, or DONE over it
    .scrollDismissesKeyboard(.interactively)
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button(gameText("Done")) { typing = nil }.font(bodyFont(17, .bold))
      }
    }
  }

  private func send() {
    sending = true
    let kind = kind
    Task {
      defer { sending = false }
      do {
        let message =
          kind == .throw
          ? try report.message(happened: happened, should: should, paint: paint)
          : try report.feedback(text, paint: paint)
        // the same call online or not: no member id goes with a report
        try await PitchConfiguration.client.report(message)
        sent = true
        model.count(.feedbackSent)
      } catch {
        let why = (error as? PitchError).flatMap { Self.failures[$0.code] } ?? gameText("Try again in a moment.")
        status = gameText("\(kind == .throw ? gameText("The report") : gameText("Your feedback")) was not sent. \(why)")
      }
    }
  }

  private func close() {
    if let done { return done() }
    model.report = nil
    model.screen = model.reportReturn
  }

  private func field(
    _ label: String, _ value: Binding<String>, limit: Int, lines: ClosedRange<Int>,
    hint: String? = nil
  ) -> some View {
    ReportField(
      label: label, value: value, limit: limit, lines: lines, hint: hint, typing: $typing, sending: sending)
  }
}

/// The feedback card over a game mode's board, which is a screen of its own: the room and
/// colours GameView gives the card over Kubb.
struct ModeFeedback: View {
  let model: GameModel, report: PitchReport
  let done: @MainActor () -> Void

  var body: some View {
    GeometryReader { g in
      let i = g.safeAreaInsets
      ReportCard(model: model, report: report, done: done)
        .environment(\.reportViewport, g.size)
        .environment(\.screenGeometry, ScreenGeometry(
          size: CGSize(width: g.size.width + i.leading + i.trailing, height: g.size.height + i.top + i.bottom),
          safe: ScreenInsets(top: i.top, left: i.leading, bottom: i.bottom, right: i.trailing)))
        .environment(\.colorScheme, SkinStore.shared.skin.light ? .light : .dark)
    }
  }
}

/// What Settings opens from "Does a translation sound wrong? Tell us.": one box, sent as
/// feedback with the language and no game (PitchReport.settings).
struct TranslationReport: View {
  static var title: String { gameText("Send feedback") }

  let model: GameModel
  let done: () -> Void
  @State private var text = ""
  @State private var sending = false
  @State private var sent = false
  @State private var status = ""
  @FocusState private var typing: String?
  @Environment(\.displayScale) private var scale
  @Environment(\.screenGeometry) private var screen

  private var ready: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if sent {
        Text(gameText("Sent, thank you.")).accessibilityIdentifier("settings-wrong-sent")
        Button(gameText("DONE"), action: done).buttonStyle(WoodButton())
      } else {
        ReportField(
          label: gameText("Which words are wrong, and what would you say instead?"), value: $text,
          limit: PitchReport.feedbackChars, lines: 4...8, hint: nil, typing: $typing, sending: sending)
        Text(gameText("This sends what you typed, your language and the game's version. It is kept privately and not published."))
          .font(bodyFont(14, relativeTo: .footnote)).fixedSize(horizontal: false, vertical: true)
        if !status.isEmpty {
          Text(status).font(bodyFont(15, .bold)).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("settings-wrong-status")
        }
        Button(sending ? gameText("SENDING…") : gameText("SEND"), action: send)
          .buttonStyle(WoodButton()).disabled(sending || !ready)
          .accessibilityIdentifier("settings-wrong-send")
      }
    }
  }

  private func send() {
    sending = true
    Task {
      defer { sending = false }
      do {
        try await PitchConfiguration.client.report(
          PitchReport.settings(
            text, language: model.account.language.effective, version: GameModel.version,
            size: screen.size, scale: scale))
        sent = true
        model.count(.feedbackSent)
      } catch {
        let why = (error as? PitchError).flatMap { ReportCard.failures[$0.code] } ?? gameText("Try again in a moment.")
        status = gameText("\(gameText("Your feedback")) was not sent. \(why)")
      }
    }
  }
}

/// One answer box: its label, any hint, and the field. Where the card is short (a phone
/// on its side with the keyboard up, `cardShort`) the field keeps to three lines, so the
/// line being typed stays in view over the keyboard.
private struct ReportField: View {
  let label: String
  @Binding var value: String
  let limit: Int, lines: ClosedRange<Int>, hint: String?
  var typing: FocusState<String?>.Binding
  let sending: Bool
  @Environment(\.cardShort) private var short

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label).labelStyle()
      if let hint { Text(hint).font(bodyFont(14, relativeTo: .footnote)) }
      TextField("", text: $value, axis: .vertical).lineLimit(short ? 1...3 : lines)
        .cardField(bodyFont(16, relativeTo: .body), tall: short ? 48 : 72).focused(typing, equals: label).accessibilityLabel(label)
        .accessibilityHint(hint ?? "").disabled(sending)
        .onChange(of: value) { _, text in
          if text.unicodeScalars.count > limit {
            value = String(text.unicodeScalars.prefix(limit))
          }
        }
    }
  }
}
