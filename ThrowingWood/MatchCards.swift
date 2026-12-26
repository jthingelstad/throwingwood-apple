import KubbRenderer
import KubbPitch
import SwiftUI
import UniformTypeIdentifiers

/// The person's throw (engine 1.3, `ThrowChoice`): Throw, Easy / Standard / Hard as a
/// segmented bar, the device's, wherever a person throws (the solo card under the name
/// row, the practice menu, the lobby's You row). It is the width of the meter's bars,
/// never a hidden miss (the owner, 2026-11-26: what you do shows).
struct ThrowRow: View {
  @Bindable var model: GameModel
  var body: some View {
    FormRow(ThrowChoice.label) { full in
      Segmented(
        label: ThrowChoice.label, choices: ThrowChoice.choices.map { ($0.id, $0.name) },
        value: $model.throwLevel, full: full)
    }
  }
}

/// Rows of `columns` equal tiles, `spacing` apart, a short last row centred (the web's
/// flex-wrap with justify-content: center); each row as tall as its tallest tile.
struct CentredRows: Layout {
  let columns: Int
  let spacing: CGFloat
  private func width(_ proposal: ProposedViewSize) -> CGFloat {
    let w = proposal.width ?? 320
    return max(1, (w - spacing * CGFloat(columns - 1)) / CGFloat(columns))
  }
  private func rows(_ subviews: Subviews, _ w: CGFloat) -> [(range: Range<Int>, height: CGFloat)] {
    stride(from: 0, to: subviews.count, by: columns).map { start in
      let r = start..<min(subviews.count, start + columns)
      let h = r.map { subviews[$0].sizeThatFits(ProposedViewSize(width: w, height: nil)).height }.max() ?? 0
      return (r, h)
    }
  }
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let w = width(proposal)
    let rs = rows(subviews, w)
    let h = rs.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rs.count - 1))
    return CGSize(width: proposal.width ?? w * CGFloat(columns) + spacing * CGFloat(columns - 1), height: h)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let w = width(ProposedViewSize(width: bounds.width, height: nil))
    var y = bounds.minY
    for (range, h) in rows(subviews, w) {
      let rowWidth = CGFloat(range.count) * w + spacing * CGFloat(range.count - 1)
      var x = bounds.minX + (bounds.width - rowWidth) / 2
      for i in range {
        subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: w, height: h))
        x += w + spacing
      }
      y += h + spacing
    }
  }
}

private struct NotationFile: FileDocument {
  static let readableContentTypes = [UTType.plainText]
  let text: String
  init(_ text: String) { self.text = text }
  init(configuration: ReadConfiguration) throws {
    guard let data = configuration.file.regularFileContents,
      let contents = String(data: data, encoding: .utf8)
    else { throw CocoaError(.fileReadCorruptFile) }
    text = contents
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: Data(text.utf8))
  }
}

private struct PitchsideShareSheet: UIViewControllerRepresentable {
  let file: PitchsideScoreFile
  @Environment(\.dismiss) private var dismiss
  func makeUIViewController(context: Context) -> UIActivityViewController {
    let controller = UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
    controller.completionWithItemsHandler = { _, _, _, _ in dismiss() }
    return controller
  }
  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct SheetCard: View {
  let sheet: ScoreSheet, done: () -> Void
  @State private var positions = false
  @State private var copied = false
  @State private var exporting = false
  @State private var exportError: String?
  @State private var errorTitle = gameText("Save failed")
  @State private var pitchsideFile: PitchsideScoreFile?
  var body: some View {
    // an iPad's: the web's .sheet, min(640px, 100%); a phone keeps its whole width
    CardScreen(width: UIDevice.current.largeScreen ? 640 : 760, fill: true) {
     VStack(alignment: .leading, spacing: 12) {
      Text(gameText("Score sheet")).cardTitle()
      HStack(spacing: 4) {
        Text(sheet.done ? gameText("The whole match.") : gameText("The match so far."))
        Link(destination: URL(string: "https://thingelstad.xyz/things/planet-kubb-score/?ref=kubb-sheet")!) { Text(gameText("How to read it")).underline() }
      }
      .font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodInk).tint(Color.woodInk)
      GeometryReader { box in
        ScrollView(.vertical) {
          // a line longer than the box (the rules, a comment) wraps inside it rather
          // than running past its right edge unseen; COPY and SAVE keep the text as it is
          Text(verbatim: positions ? sheet.text : sheet.shown.joined(separator: "\n"))
            .font(.system(size: 14, design: .monospaced))
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(10)
            // a sheet shorter than its box (an iPad's tall window) starts at the
            // top, as it does where it overflows, not in the box's middle
            .frame(width: box.size.width, alignment: .topLeading)
            .frame(minHeight: box.size.height, alignment: .topLeading)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.woodField, in: RoundedRectangle(cornerRadius: 6))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.woodInk, lineWidth: TW.line))
      // the switch went: a segmented bar, as every two-way choice is
      FormRow(gameText("Show positions")) { full in
        Segmented(onOff: gameText("Show positions"), value: $positions, full: full)
      }
      if !GameModel.offlineCandidate, sheet.canShareWithPitchside {
        Button {
          do { pitchsideFile = try PitchsideScoreFile(sheet: sheet) }
          catch {
            errorTitle = gameText("Could not share score sheet")
            exportError = error.localizedDescription
          }
        } label: {
          Label(gameText("SHARE WITH PITCHSIDE"), systemImage: "square.and.arrow.up")
        }
        .buttonStyle(WoodButton())
        .accessibilityHint(gameText("Choose Pitchside in the share sheet to send a copy of this game."))
      }
     }
    } buttons: {
      HStack(spacing: 12) {
        Button(copied ? gameText("COPIED") : gameText("COPY")) {
          UIPasteboard.general.string = sheet.text
          copied = true
        }.buttonStyle(WoodButton())
        Button(gameText("DOWNLOAD")) { exporting = true }.buttonStyle(WoodButton())
        Spacer(minLength: 0)
        Button(gameText("BACK"), action: done).buttonStyle(WoodButton(accent: true))
      }
    }
      .fileExporter(
        isPresented: $exporting, document: NotationFile(sheet.text),
        contentType: .plainText, defaultFilename: sheet.name
      ) { result in
        if case .failure(let error) = result {
          errorTitle = gameText("Save failed")
          exportError = error.localizedDescription
        }
      }
      .sheet(item: $pitchsideFile) { file in PitchsideShareSheet(file: file) }
      .alert(
        errorTitle,
        isPresented: Binding(
          get: { exportError != nil },
          set: { if !$0 { exportError = nil } })
      ) {
        Button(gameText("Close")) {}
      } message: {
        Text(exportError ?? "")
      }
  }
}

/// The match menu (the web's 3.1 menu, its MMenu board): BACK TO THE PITCH as go under
/// the title, then the plain rows (Settings, Score sheet, How to throw, Feedback), this
/// match's Raising, RESIGN and HOME quiet at the foot, the version under them.
struct MatchMenu: View {
  @Bindable var model: GameModel
  let pitch: PitchSession
  @Environment(\.dynamicTypeSize) private var type
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    if model.askingResign { ResignQuestion(model: model) { try pitch.resign() } } else { menu }
  }

  private var menu: some View {
    let footInRows = FootInRows.at(type, short: screen.short)
    return CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: TW.rowGap) {
        Text(gameText("Menu")).cardTitle()
        // a replay's throws are the log's: nothing to report
        MenuRows(model: model, feedback: !model.kidMatchShown && model.replay == nil) { model.screen = .match }
        // this match's own (the menu's Raising); the device's are in Settings
        RaisingSetting(model: model)
        if pitch.watching { WatchViewSetting(model: model) }
        if footInRows { VersionFooter(label: pitch.versionLabel, brief: true) }
      }
    } buttons: {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          if model.bots == nil, model.replay == nil { resign }
          Spacer()
          QuietButton(gameText("HOME"), action: model.home)
        }
        if !footInRows { VersionFooter(label: pitch.versionLabel, brief: true) }
      }
    }
  }

  private var resign: some View {
    QuietButton(pitch.need?.resignPending == nil ? gameText("RESIGN") : gameText("RESIGNING…")) {
      model.askingResign = true
    }.disabled(pitch.need?.resignPending != nil)
  }
}

/// A mode's menu, as Kubb's (the web's menu.js with the mode's rules in the Score sheet's
/// place). What a row opens comes over the game, and back to this menu.
struct ModeMenuCard: View {
  let model: GameModel, menu: ModeMenu
  private enum Page { case menu, settings, rules }
  @State private var page = Page.menu
  @State private var lesson: ModeLaunch?
  @State private var auto = false
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    GeometryReader { g in
      let i = g.safeAreaInsets
      let screen = ScreenGeometry(
        size: CGSize(width: g.size.width + i.leading + i.trailing, height: g.size.height + i.top + i.bottom),
        safe: ScreenInsets(top: i.top, left: i.leading, bottom: i.bottom, right: i.trailing))
      Group {
        if menu.asking { ResignQuestion(menu: menu) }
        else {
          switch page {
          case .menu: card(foot: FootInRows.at(type, short: screen.short))
          case .settings: SettingsCard(model: model, done: { page = .menu }, throwLocked: menu.throwLocked)
          case .rules: ModeRulesPage(id: menu.variant) { page = .menu }
          }
        }
      }
      .environment(\.screenGeometry, screen)
    }
    .environment(\.colorScheme, .light)
    .handCard()
    .modeLesson($lesson, model: model, over: menu.board)
  }

  private func card(foot: Bool) -> some View {
    CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: TW.rowGap) {
        Text(gameText("Menu")).cardTitle()
        Button(action: menu.back) {
          HStack(spacing: 8) {
          InputMark(.back)
          Text(gameText("BACK TO THE PITCH")).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity)
        }
        .buttonStyle(WoodButton(accent: true, big: true)).handMain().accessibilityIdentifier("menu-back")
        VStack(spacing: 10) {
          Button(gameText("Settings")) { page = .settings }.accessibilityIdentifier("hand.settings")
          if menu.variant != "lesson" {
            Button(gameText("How to throw")) { lesson = model.lesson { lesson = nil } }.accessibilityIdentifier("hand.howto")
            Button(HomeModeWords.how) { page = .rules }.accessibilityIdentifier("hand.rules")
          }
          if let report = menu.report, !GameModel.offlineCandidate {
            Button(gameText("Feedback"), action: report).accessibilityIdentifier("hand.feedback")
          }
          if let end = menu.end { Button(gameText("END THE GAME"), action: end) }
        }
        .buttonStyle(MenuRowStyle())
        if menu.raises {
          RaisingRow(pitch: menu.board, value: Binding(get: { auto }, set: { auto = $0; menu.board.raiseAutomatically = $0 }))
            .onAppear { auto = menu.board.raiseAutomatically }
        }
        if foot { VersionFooter(label: menu.board.versionLabel, brief: true) }
      }
    } buttons: {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          if let resign = menu.resign {
            QuietButton(menu.resigning ? gameText("RESIGNING…") : gameText("RESIGN"), action: resign)
              .disabled(menu.resigning).accessibilityIdentifier("hand.resign")
          }
          Spacer()
          QuietButton(gameText("HOME"), action: menu.home).accessibilityIdentifier("hand.close")
        }
        if !foot { VersionFooter(label: menu.board.versionLabel, brief: true) }
      }
    }
  }
}

extension View {
  /// How to throw over a mode's game, whose board waits behind it.
  func modeLesson(_ lesson: Binding<ModeLaunch?>, model: GameModel, over board: PitchSession) -> some View {
    fullScreenCover(item: lesson, onDismiss: { model.feedback.attach(board) }) { launch in
      ModeGameView(launch: launch, strip: { AnyView(ScoreStrip($0)) }, feel: { model.feedback.attach($0) },
                   menu: { AnyView(ModeMenuCard(model: model, menu: $0)) })
    }
  }
}

/// RESIGN asks first, in the menu's own place (the web's src/ui/menu.js `askResign`).
struct ResignQuestion: View {
  var mode = false
  let keep: () -> Void
  let resign: () -> Void
  /// Kubb's own, over its match.
  init(model: GameModel, resign: @escaping () throws -> Void) {
    keep = { model.screen = .match }
    self.resign = {
      model.perform {
        try resign()
        model.count(.matchResigned)
        model.screen = .match
      }
    }
  }
  init(menu: ModeMenu) { (mode, keep, resign) = (true, menu.back, menu.sure) }
  var body: some View {
    CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: TW.rowGap) {
        Text(gameText("Resign this game?")).cardTitle()
        Text(gameText("This cannot be undone."))
      }
    } buttons: {
      VStack(alignment: .leading, spacing: 8) {
        Button(action: keep) {
          Text(gameText("KEEP PLAYING")).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
        }
          .buttonStyle(WoodButton(accent: true, big: true)).handMain()
          .accessibilityIdentifier(mode ? "hand.resign.no" : "resign-no")
        HStack {
          Spacer()
          QuietButton(gameText("RESIGN"), action: resign).accessibilityIdentifier(mode ? "hand.resign.yes" : "resign-yes")
        }
      }
    }
  }
}

/// The menus' top (the web's menu.js, 3.1): BACK TO THE PITCH as go across the card, then
/// one plain row a line: Settings, Score sheet (a match's), How to throw, Feedback. A Kid
/// match (since 2.1 only a 2.0 host's Kid pitch on engine 1.13) has no Feedback (Jamie,
/// 2026-12-09: "No feedback in kid mode. No counting. Kid mode is just playing.").
struct MenuRows: View {
  let model: GameModel
  var sheet = true
  var feedback = true
  let back: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: TW.rowGap) {
      Button(action: back) {
        HStack(spacing: 8) {
          InputMark(.back)
          Text(gameText("BACK TO THE PITCH")).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity)
      }
      .buttonStyle(WoodButton(accent: true, big: true))
      .accessibilityIdentifier("menu-back")
      VStack(spacing: 10) {
        SettingsButton(model: model)
        #if targetEnvironment(macCatalyst)
        Button(gameText("Controls & timing")) { model.macCommand(.controls) }
        #endif
        if sheet { Button(action: model.showSheet) { Text(gameText("Score sheet")) } }
        Button(action: model.openHowTo) { Text(gameText("How to throw")) }
        if feedback, !GameModel.offlineCandidate { ReportButton(model: model, title: gameText("Feedback")) }
      }
      .buttonStyle(MenuRowStyle())
    }
  }
}

/// A menu row (the web's `.card.menu .btn.menu-row`): plain words at the left in Inter
/// bold 17, 52 pt tall, a 3 pt ink outline at radius 10 on paper, no shadow.
struct MenuRowStyle: GameButtonStyle {
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    Face(configuration: configuration)
  }
  private struct Face: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var enabled
    var body: some View {
      configuration.label
        .font(bodyFont(17, .bold, relativeTo: .body))
        .foregroundStyle(Color.woodInk)
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 16).padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.woodInk, lineWidth: TW.line))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .compositingGroup()
        .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.55)
    }
  }
}

/// The practice pitch's menu (the web's menu on the practice pitch, its words): BACK TO
/// THE PITCH as go, the plain rows (Settings, where the throw is, How to throw, Feedback), then
/// the practice's own Scene (its plate, CHANGE opening the scene picker, as the web's MENU
/// since 2.1.2), HOME quiet, the version at the foot. A change of Scene starts a new
/// practice in it, as on the web.
struct PracticeMenu: View {
  @Bindable var model: GameModel
  @Environment(\.dynamicTypeSize) private var type
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    // on a screen on its side, or at the largest text sizes, the version goes with the
    // rows (as the match menu's), so the pinned foot leaves the rows their room
    let footInRows = FootInRows.at(type, short: screen.short)
    CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: TW.rowGap) {
        Text(gameText("Menu")).cardTitle()
        MenuRows(model: model, sheet: false) { model.screen = .practice }
        if let options = model.offline?.options, options.takesScene,
          let rows = options.card(model.practiceScene)?.rows
        {
          // a scene is its surface and set (engine 1.10.0): Scene alone
          ForEach(rows.filter { $0.id == "scene" }) { row in
            if let pitch = model.offline {
              Text(row.label).labelStyle().accessibilityHidden(true)
              SceneChoice(
                scenery: pitch.scene.scenery, row: row,
                value: Binding(get: { model.practiceScene }, set: { model.practiceScene = $0 }),
                canChange: !model.playing)
            }
          }
        }
        if footInRows, let label = model.pitch?.versionLabel { VersionFooter(label: label, brief: true) }
      }
    } buttons: {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Spacer()
          QuietButton(gameText("HOME"), action: model.home)
        }
        if !footInRows, let label = model.pitch?.versionLabel { VersionFooter(label: label, brief: true) }
      }
    }
  }
}

struct MatchScreen: View {
  let model: GameModel, pitch: PitchSession, revision: Int, playing: Bool
  /// Where the winner card was going when the alerts ask took its buttons' place.
  @State private var leaving: (() -> Void)?
  @State private var following = false
  /// Why FOLLOW failed (WatchWords.refusal): the ask stays, to try again or say NOT NOW.
  @State private var followSaid: String?
  /// The end card's sides of a solo match, read once from the finished match.
  @State private var soloSides: EndSides?
  /// The strip's sides read once per match start, name and face, not on every frame.
  @State private var rosterCache = RosterCache()
  /// The end card's head on a pitch, once its record says whether it is a Quick Pitch.
  @State private var endHead: String?
  @State private var endFollow: EndFollow?
  /// A face tapped on the end card: that player's sheet.
  @State private var endPlayer: PlayerWho?
  /// A watcher's player card, opened from the Watching row (WatchersRow.swift).
  @State private var watcherCard: PlayerWho?
  /// The foot of the away line and the watchers' faces under the strip, while either shows.
  @State private var underFoot: CGFloat?
  /// The bot's speed and skip row's width, for its place beside the rail.
  @State private var cpuRowWidth: CGFloat?
  @Environment(\.screenGeometry) private var screen
  /// The match on the screen: a replay is none of these, whatever is under it.
  private var online: OnlinePitch? { model.replay == nil ? model.online : nil }
  private var bots: BotsMatch? { model.replay == nil ? model.bots : nil }
  private var sealed: SealedPitch? { model.replay == nil ? model.sealed : nil }
  var body: some View {
    if let n = pitch.need {
      ZStack {
        // behind the winner card nothing reads through the dim (the build list's
        // accessibility: "the dimmed header behind the winner card"): the screen under
        // it is the pitch alone
        if n.winner == nil {
          Group {
            if screen.wide {
              wide(n)
            } else {
              tall(n)
            }
          }
          .accessibilitySortPriority(10)
        } else {
          // MENU stays above the end card (the MatchEnd board): HOME and the score sheet
          // are in it
          // the strip alone, no pill (the web's MEnd board)
          // on an iPad or a Mac where it stood all match, beside where the map was
          let stood = screen.wide && !EndPlace.beside(screen) ? model.wideLook(size: screen.size, safe: screen.safe).header : nil
          strip(n, pill: false)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: {
              if model.headerBottom != $0 { model.headerBottom = $0 }
            }
            .frame(maxWidth: stood?.width ?? (screen.wide ? EndPlace.headerWidth(screen) : .infinity))
            .padding(.leading, stood.map { $0.minX - screen.safe.left } ?? 12).padding(.trailing, 12)
            .padding(.top, stood.map { $0.minY - screen.safe.top } ?? MatchLook.tune.railTop)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .accessibilitySortPriority(10)
        }
        // VoiceOver's order: the header, the prompt and distance, the meter, the tray,
        // the minimap (the build list's)
        MeterReader(model: model, pitch: pitch, need: n, playing: playing, revision: revision).accessibilitySortPriority(9)
        if model.replay == nil, !playing && pitch.canAim && !model.handMoves && !((n.kind == "raise" || n.kind == "punish") && pitch.acceptsInput) {
          tray.accessibilitySortPriority(8)
        }
        if n.winner == nil, pitch.handoff == nil {
          // (a container, or the priority makes its one button as large as the screen)
          lookParts(n).accessibilityElement(children: .contain).accessibilitySortPriority(8.5)
        }
        MapReader(model: model, pitch: pitch, need: n, revision: revision).accessibilitySortPriority(7)
        if pitch.freeOn && pitch.handoff == nil && n.winner == nil {
          // read before a replay's bar: what is read later lies on top for VoiceOver's touch,
          // and this and the map fill the screen
          FreeViewControls(model: model, pitch: pitch, revision: revision).accessibilitySortPriority(8.4)
        }
        // the member whose turn it is has gone (the web's awayLine, under its status
        // pill): who plays for them, or that everyone waits; then who watches (web
        // 3.2.22): their faces under the header, a tap their player card; on every
        // screen, while nothing covers the pitch
        // Over them, upright, a watcher's view switch, as on the web (a wide screen has it in the
        // top right corner).
        let views = pitch.watching && bots == nil && model.replay == nil && !screen.wide
        if let online, views || !online.awayLine.isEmpty || (!online.matchWatchers.isEmpty && !screen.wide),
          n.winner == nil, pitch.handoff == nil, !model.emoteOpen
        {
          VStack(alignment: .leading, spacing: 6) {
            if views {
              WatchViewButton(model: model, wide: pitch.wideOn).padding(.leading, 4).padding(.vertical, 4)
              watcherEmote.padding(.leading, 4)
            }
            if !online.awayLine.isEmpty { AwayLine(text: online.awayLine).padding(.leading, 4) }
            if !online.matchWatchers.isEmpty, !screen.wide {
              // (a turn's card stands over them for its moment; they keep their place)
              WatchersRow(watchers: online.matchWatchers) { watcherCard = $0.who }
                .opacity(pitch.cueShows ? 0 : 1).accessibilityHidden(pitch.cueShows)
            }
          }
            .cueClear()
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { underFoot = $0 }
            .onDisappear { underFoot = nil }
            // on a wide screen right of the header, as the web's `.net`, and under the turn
            // card's place; upright under the header, short of the minimap at the right
            .frame(width: screen.wide ? wideLines.width : nil)
            .padding(.leading, screen.wide ? wideLines.minX : screen.safe.left + 8)
            .padding(.trailing, screen.wide ? 0 : WideLayout.uprightMinimap(size: screen.size, safe: screen.safe).width + 24)
            .padding(.top, screen.wide ? wideLines.minY : (model.headerBottom ?? screen.safe.top + 66) + 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
            .sheet(item: $watcherCard) { who in PlayerSheet(model: model, who: who) { watcherCard = nil } }
            .accessibilitySortPriority(6)
        }
        // on a wide screen the watchers' faces hang under the header's pill, at its left, as
        // on the web
        if screen.wide, let online, !online.matchWatchers.isEmpty, n.winner == nil, pitch.handoff == nil, !model.emoteOpen {
          let head = model.wideLook(size: screen.size, safe: screen.safe, watch: pitch.watching && model.replay == nil).header
          WatchersRow(watchers: online.matchWatchers) { watcherCard = $0.who }
            .cueClear()
            .padding(.leading, head.minX)
            .padding(.top, head.minY + (model.stripHeight ?? head.height) + 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
            .sheet(item: $watcherCard) { who in PlayerSheet(model: model, who: who) { watcherCard = nil } }
            .accessibilitySortPriority(6)
        }
        if bots != nil, !screen.wide, n.winner == nil {
          VStack(alignment: .leading, spacing: 10) {
            WatchViewButton(model: model, wide: pitch.wideOn)
            watcherEmote
          }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { underFoot = $0 }
            .onDisappear { underFoot = nil }
            .padding(.leading, screen.safe.left + 12)
            .padding(.top, (model.headerBottom ?? screen.safe.top + 66) + 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
            .accessibilitySortPriority(6)
        }
        if let replay = model.replay {
          // the end once the wait after the last action is over
          if replay.ended, let w = n.winner {
            ReplayEndCard(model: model, replay: replay, need: n, winner: w).accessibilitySortPriority(20)
          } else {
            MatchReplay(model: model, replay: replay, wide: pitch.wideOn).accessibilitySortPriority(5)
          }
        } else if let w = n.winner, let bots {
          BotsEndCard(model: model, bots: bots, need: n, winner: w).accessibilitySortPriority(20)
        } else if let w = n.winner {
          // the end card at once; its badge row fills when the facts are in (BadgeMoment.swift)
          winner(n, w).accessibilitySortPriority(20)
        } else if let banner = online?.watchHandoff, pitch.result == nil {
          handoffCue(banner.handoff)
        } else if pitch.cueShows, pitch.togoCue {
          saidCue(HandoffWords.title(name: "", own: true), TogoWords.line(n)).accessibilitySortPriority(20)
        } else if pitch.cueShows, let c = pitch.cue {
          handoffCue(c).accessibilitySortPriority(20)
        } else if pitch.cueShows, let c = pitch.passCue {
          passCue(c).accessibilitySortPriority(20)
        } else if pitch.cueShows, let c = pitch.settleCue {
          settleCue(c, n).accessibilitySortPriority(20)
        }
        // emotes (3.0): each at its place over the pitch, and the
        // picker for a signed-in player, through their own aim and on the end card (over
        // it, so drawn after it)
        if let emotes = model.emotes, emotes.on {
          EmoteLayer(model: model, emotes: emotes, open: pitch.handoff == nil)
        }
      }
      .accessibilityElement(children: .contain)
      // the match's end, once: the end card and its badge row; a match moving on (a new
      // match, the lobby) takes the row away
      .onChange(of: n.winner != nil, initial: true) { _, over in
        if model.replay != nil { return }
        if over { model.matchEnded() } else { model.dropMoment() }
      }
    }
  }

  /// A phone held upright (the new look, web 3.1.8, the MReady board): the score strip
  /// across the top with the status pill under it, the captions under it short of the
  /// minimap, and the throw tray at the foot (BoardView draws its ground, the hint and the
  /// bar; `lookParts` places the plates' neighbours: the steps and the emote button).
  private func tall(_ n: MatchNeed) -> some View {
    VStack(spacing: 8) {
      strip(n)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: {
          if model.headerBottom != $0 { model.headerBottom = $0 }
        }
        .padding(.top, MatchLook.tune.railTop)
      // the minimap hangs under the header's right end: the captions keep left of it, and
      // above what the next throw is aimed at (WideLayout.verdictBand)
      let whole = WideLayout.verdictBand(
        size: screen.size, safe: screen.safe, headerBottom: model.headerBottom ?? (screen.safe.top + 66),
        aimTop: playing ? nil : pitch.aimTop(in: screen.size), tall: screen.size.height)
      // under the throw's steps while they show at its left (lookParts), and under the
      // away line and the watchers' faces
      let lines = underFoot.map { CGRect(x: whole.minX, y: whole.minY, width: whole.width, height: max(1, $0 - whole.minY)) }
      let band = WideLayout.verdictBand(whole, under: stepsShown(n) ? tallSteps : lines)
      captions(n, room: band.size)
        .frame(maxWidth: .infinity, maxHeight: band.height, alignment: .top)
        .padding(.top, band.minY - whole.minY)
        .clipShape(Rectangle().inset(by: -4))
        .padding(.trailing, WideLayout.uprightMinimap(size: screen.size, safe: screen.safe).width + 8)
        // the emote button is in the throw tray (lookParts)
      Spacer()
      // SKIP and the bot's speed stand over the throw tray (the web's .look-bar .skip-btn)
      bottom(n).padding(.bottom, trayShown(n) ? MatchLook.tune.barH + 12 : 0)
    }.padding(.horizontal, 12)
  }

  /// Whether the throw tray's ground is drawn (BoardView.lookBand): not over a raise or
  /// a punishment kubb, by hand or watched.
  private func trayShown(_ n: MatchNeed) -> Bool {
    model.replay == nil && n.kind != "raise" && n.kind != "punish" && !pitch.raiseShowing && !pitch.wideOn
  }

  /// The throw's steps show while this player's throw is aimed and nothing is said over it:
  /// not under the turn's cue, which stands where they do (on the web the cue covers them).
  private func stepsShown(_ n: MatchNeed) -> Bool {
    pitch.showsSteps && pitch.canAim && pitch.acceptsInput && !playing && model.result == nil && pitch.held == nil
      && !pitch.standHeld && !pitch.cueShows && trayShown(n)
  }

  /// The steps' column upright (MatchLook.tall), nil where it is too narrow to show.
  /// They go under the away line and the watchers' faces while those stand under the strip.
  private var tallSteps: CGRect? {
    let t = MatchLook.tall(
      size: screen.size, safe: screen.safe, side: model.meter.side, headerBottom: model.headerBottom,
      cornerFoot: underFoot)
    return t.steps.width >= 100 ? t.steps : nil
  }

  /// A watcher's emote button upright in the wide view, under the view's own button (the
  /// web's); the thrower's view has it at the tray's end.
  @ViewBuilder private var watcherEmote: some View {
    if pitch.wideOn, let emotes = model.emotes, model.emoteMay {
      EmoteButton(model: model, emotes: emotes, round: true)
        .frame(width: MatchLook.tune.emote, height: MatchLook.tune.emote)
    }
  }

  /// The throw tray's own parts upright (MatchLook.tall): the steps under the strip while
  /// this player's throw is aimed and nothing is said over it, and the emote button at the
  /// tray's end, dimmed while the throw runs (EmoteButton).
  @ViewBuilder private func lookParts(_ n: MatchNeed) -> some View {
    // upright in the throw tray (MatchLook.tall), on its side in the rail (MatchLook.wide:
    // the steps a row at its top, only on a screen tall enough)
    let parts: (steps: CGRect?, emote: CGRect) = {
      if screen.wide {
        let w = model.wideLook(size: screen.size, safe: screen.safe)
        return (w.steps, w.emote)
      }
      let t = MatchLook.tall(
        size: screen.size, safe: screen.safe, side: model.meter.side, headerBottom: model.headerBottom)
      return (tallSteps, t.emote)
    }()
    ZStack(alignment: .topLeading) {
      Color.clear
      if stepsShown(n), let steps = parts.steps {
        ThrowSteps(now: model.throwStep ?? "throw", row: screen.wide)
          .frame(width: screen.wide ? steps.width : nil, alignment: .topLeading)
          .offset(x: steps.minX, y: steps.minY)
      }
      if trayShown(n), let emotes = model.emotes, model.emoteMay {
        EmoteButton(
          model: model, emotes: emotes, round: true,
          tapped: { if pitch.openPlate != nil { model.perform { try pitch.tapPlate(nil) } } }
        )
          .frame(width: parts.emote.width, height: parts.emote.height)
          .offset(x: parts.emote.minX, y: parts.emote.minY)
      } else if !screen.wide, (n.kind == "raise" || n.kind == "punish") && pitch.acceptsInput, model.replay == nil,
        let emotes = model.emotes, model.emoteMay {
        // the raising panel has the foot: under the strip, as on the web
        EmoteButton(model: model, emotes: emotes, round: true)
          .frame(width: MatchLook.tune.emote, height: MatchLook.tune.emote)
          .offset(x: screen.safe.left + MatchLook.tune.plateEdge, y: (model.headerBottom ?? MatchLook.headerFoot(safe: screen.safe)) + MatchLook.tune.mapGap)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .ignoresSafeArea()
  }

  /// The score strip's two sides (the web's updateStrip): yours at the left (the side this
  /// device plays, else Team A), each with its face, its name ("Us" or "Them" for a side of
  /// several, a bot "<Level> Bot") and its kubbs standing.
  private func stripSides(_ n: MatchNeed) -> (us: StripSide, them: StripSide) {
    let shown = SeatWords.shownTeams(n.teams, level: model.botLevel)
    var people: [String: [EndPerson]] = [:]
    var me: String?
    if let online {
      let s = online.endSides()
      people = s.people
      me = s.me
    } else if let replay = model.replay {
      let s = EndSides.watched(teams: SeatWords.shownTeams(n.teams, level: replay.botLevel))
      people = s.people
    } else if bots != nil {
      for x in ["A", "B"] { people[x] = [EndPerson(name: n.teams?[x] ?? "", face: .guest, kind: .member(id: x, card: nil))] }
    } else if let start = pitch.matchStart {
      // the match's own roster (every player on a side, each bot at its level), as the end
      // card reads it, not one person guessed from a team's name (Codex on #293)
      let s = rosterCache.sides(start: start, name: model.playedName, face: myFace)
      people = s.people
      me = s.me
    } else {
      for x in ["A", "B"] {
        let raw = n.teams?[x] ?? ""
        let level = model.botLevel ?? "club"
        if raw == "Computer" || SeatWords.saysBot(raw) {
          people[x] = [EndPerson(name: SeatWords.botName(level), face: .bot(level: level), kind: .bot(level: level))]
        } else {
          people[x] = [EndPerson(name: model.playedName, face: myFace, kind: .me)]
          if me == nil { me = x }
        }
      }
    }
    let left = me == "B" ? "B" : "A", right = left == "A" ? "B" : "A"
    func side(_ x: String) -> StripSide {
      let ps = people[x] ?? []
      // (a watcher is on neither side: a side of several by its own name there)
      let name = ps.count > 1 && me != nil ? (x == left ? gameText("Us") : gameText("Them")) : (shown?[x] ?? n.teams?[x] ?? ps.first?.name ?? "")
      return StripSide(name: name, face: ps.first?.face ?? .guest, team: x, pips: n.standing?[x])
    }
    return (side(left), side(right))
  }

  /// The strip of the new look (ScoreStrip) for this need, its pill the header's words.
  private func strip(_ n: MatchNeed, pill: Bool = true) -> some View {
    let online = self.online != nil
    let sides = stripSides(n)
    // a kubb stood up or placed by hand has its card, which names the side and the count: no
    // pill says it again, only whose raise it is (the web's hud.ts)
    let carded = (n.kind == "raise" || n.kind == "punish") && pitch.acceptsInput && pitch.engineRaising == nil
    let says = pill && !carded
    let counts: String? = n.standing.map { c in
      let t = SeatWords.shownTeams(n.teams, level: model.botLevel)
      return HeaderWords.counts(a: c["A"] ?? 0, b: c["B"] ?? 0, teamA: t?["A"], teamB: t?["B"])
    }
    return ScoreStrip(
      us: sides.us, them: sides.them, pillFace: says ? headerFace(n, online: online) : nil,
      pillName: says ? headerName(n, online: online) : "", pillLine: says ? headerLine(n).uppercased() : "", counts: counts,
      tab: !pill ? nil : model.replay != nil ? pitch.replayTab : self.online.map(\.turnTab) ?? pitch.statusTab,
      said: model.result != nil || pitch.cueShows || self.online?.watchHandoff != nil
    ) { model.screen = .menu }
    .cueClear()
  }

  /// A screen on its side or an iPad (the new look, web 3.1.8's rail, the WPower board):
  /// the minimap at the pitch's top left with the score strip beside it (or under it
  /// where the pitch is narrow), the captions and the verdict beside the strip centred on
  /// the pitch (at the pitch's foot on a phone), SKIP in the pitch's top right corner
  /// beside the rail (under the strip where it reaches there), and the rail down the
  /// meter's edge (BoardView draws its ground, the bar and the hint; `lookParts` places
  /// the steps and the emote button, `tray` the plates) (MatchLook.wide).
  private func wide(_ n: MatchNeed) -> some View {
    let size = screen.size, safe = screen.safe
    let side = model.meter.side
    let watches = pitch.watching && model.replay == nil
    let look = model.wideLook(size: size, safe: safe, watch: watches)
    // the pitch's right edge: a watcher's wide view has no rail
    let edgeX = pitch.wideOn ? size.width - safe.right : look.pitchX1
    let verdict = look.verdict(size: size)
    let skip = look.skip(safe: safe, width: pitch.computerTurn ? cpuRowWidth : nil)
    // the captions' room: down from the strip's row, or up from the pitch's foot (the
    // web's .center, its top or its foot placed), never past the pitch's middle
    let room: CGRect = {
      let v = verdict.box
      if verdict.foot {
        let top = max(look.header.maxY + 8, (safe.top + look.pitchY1) / 2)
        return CGRect(x: v.minX, y: min(v.minY, top), width: v.width, height: v.maxY - min(v.minY, top))
      }
      return CGRect(x: v.minX, y: v.minY, width: v.width, height: max(v.height, (look.pitchY1 - v.minY) / 2))
    }()
    // the held slider's caption grows from the rail's side toward the middle
    let from: Alignment = side == .left ? .topLeading : .topTrailing
    let edge: Edge.Set = side == .left ? .leading : .trailing
    return ZStack(alignment: .topLeading) {
      Color.clear
      strip(n)
        .frame(width: look.header.width)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
          if model.stripHeight != $0 { model.stripHeight = $0 }
        }
        .offset(x: look.header.minX, y: look.header.minY)
      captions(n, held: from, room: room.size, row: true, heldApart: true)
        .frame(width: room.width, height: room.height, alignment: verdict.foot ? .bottom : .top)
        .clipShape(Rectangle().inset(by: -4))  // the plates' shadows
        .offset(x: room.minX, y: room.minY)
      heldCaption(n, look: look, size: size, safe: safe)
      if let line = pitch.advantageLine {
        // the pitch's foot, in its middle (the web's `.look-rail .adv`)
        AdvantageChip(text: line)
          .frame(width: look.pitchX1 - look.pitchX0, height: max(0, size.height - safe.bottom - 14), alignment: .bottom)
          .offset(x: look.pitchX0)
          .allowsHitTesting(false)
      }
      if !trayShown(n), let emotes = model.emotes, model.emoteMay {
        // the rail's parts hidden (a watcher's wide view, a raise): the emote button at the
        // left, level with the strip's foot, clear of the raise bar (the web's emote bar;
        // Codex on #295). The minimap is not shown then
        EmoteButton(model: model, emotes: emotes, round: true)
          .frame(width: MatchLook.tune.emote, height: MatchLook.tune.emote)
          // under the strip where it stacks under the minimap (a narrow window; Codex on #295)
          .offset(
            x: look.minimap.minX,
            y: look.stacked ? look.header.maxY + MatchLook.tune.mapGap : safe.top + MatchLook.raisedEmoteTop)
      }
      if (n.kind == "raise" || n.kind == "punish") && pitch.acceptsInput && WideLayout.isShort(size) {
        // a bar along the bottom (WideLayout.bar); its measured height keeps the
        // scene's working parts above it (PitchSession.stillFloor)
        let bar = WideLayout.bar(height: 0, size: size, safe: safe)
        PlacingPanel(pitch: pitch, n: n, bar: true) { model.perform($0) }
          .frame(width: bar.width)
          // the floor itself is the measured value, so a turn that moves the safe area
          // but leaves the bar's height alone still moves the floor
          .onGeometryChange(for: CGFloat.self) { safe.bottom + WideLayout.barLift + $0.size.height } action: { floor in
            pitch.stillFloor = Double(floor)
            model.refresh()
          }
          .onDisappear { pitch.stillFloor = nil; model.refresh() }
          .padding(.leading, bar.minX)
          .padding(.bottom, safe.bottom + WideLayout.barLift)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
      }
      if (n.kind == "raise" || n.kind == "punish") && pitch.acceptsInput && !WideLayout.isShort(size) {
        // the web's .panel: centred at the foot of the page
        PlacingPanel(pitch: pitch, n: n) { model.perform($0) }
          .padding(.bottom, safe.bottom + 12)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
      }
      // SKIP, or the bot's speed and skip in its place, in the pitch's top right corner
      // beside the rail (the web's skipPlace); a watcher's wide view has no rail, so there
      // it stands in the screen's own corner (the web's `placeRoom`)
      HStack(spacing: 8) {
        if model.replay != nil || (n.kind == "raise" || n.kind == "punish") && pitch.acceptsInput {
        } else if pitch.computerTurn {
          BotButtons(pitch: pitch, speed: Bindable(model).cpuSpeed) { model.perform { try pitch.skipComputer() } }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: {
              if cpuRowWidth != $0 { cpuRowWidth = $0 }
            }
        } else if playing, model.result == nil {
          // gone once the verdict is up, as the web's: nothing is left to skip, and a long
          // verdict's words reach its corner
          tool(gameText("SKIP"), label: gameText("Skip playback")) {
            if let online { try online.skip() } else { try pitch.skipPlayback() }
          }
        }
      }
      .padding(.trailing, size.width - edgeX + MatchLook.tune.plateEdge)
      .padding(.top, skip.top)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
      if watches, let row = look.corner {
        // the web's .tray: in that corner itself, or under the strip at its left
        WatchViewButton(model: model, wide: pitch.wideOn)
          .padding(.leading, look.cornerUnder ? row.minX : 0)
          .padding(.trailing, look.cornerUnder ? 0 : size.width - edgeX + MatchLook.tune.trayRight)
          .padding(.top, row.minY)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: look.cornerUnder ? .topLeading : .topTrailing)
      }
    }
    // flexible, so the screen it fills is the whole screen without growing the
    // safe area's container (a fixed frame did, widening the board under it)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .ignoresSafeArea()
  }

  /// The header (the 1.0 design's shared header, the rail): "Turn 4 · baton 2 of 6" over
  /// the thrower's name in sentence case, the base kubbs standing for each side as two
  /// numbers on the team colours (Team A marigold, Team B violet; spoken as the web
  /// says them, "Kubbs standing: Mighty Maple 5, Computer 5"), and MENU as a word inside the plate, upright and on
  /// its side. VoiceOver reads it in that order: the turn, the name, the counts, Menu.
  /// `fills`: on its side the plate fills the header's frame (WideLayout.rail).
  /// The header's name line, split out of `header` so the type checker has one
  /// expression at a time.
  private func headerName(_ n: MatchNeed, online: Bool) -> String {
    let thrower = n.setup?.thrower
    // the side the game plays whole, "Computer": "Club Bot" by its level (2.1.2 Words)
    let fallback = SeatWords.shown(thrower?.name ?? n.team ?? gameText("Match"), level: thrower?.level ?? model.botLevel)
    if n.kind == "togo" {
      // the throw to go: who throws this baton, or whose is still to come (nothing
      // of this device's own baton shows while it waits)
      // (on a pitch the pill beside this one says it)
      // (a replay waits for nobody: it names whose baton comes next, as the web's)
      if let waiting = pitch.togoWaitingFor {
        return online ? "" : model.replay != nil ? waiting[0] : TogoWords.waiting(for: waiting)
      }
      // while the batons are shown, a player's own side, as on the web
      if thrower == nil, n.team == nil {
        return n.teams?[online ? self.online?.controller.playingSide ?? "" : "A"] ?? ""
      }
      return fallback
    }
    if let r = pitch.engineRaising, let side = r.side, let team = n.teams?[side] {
      return SeatWords.shown(team, level: model.botLevel)
    }
    // a raise or punishment kubb by hand: the raising side's name as the score shows it
    if let name = HeaderWords.handRaise(n)?.name { return name }
    return fallback
  }

  /// The face before the header's name on a pitch (3.0, web #403): the throw's owner; none
  /// for the throw to go.
  private func headerFace(_ n: MatchNeed, online: Bool) -> PitchFace? {
    guard online, let o = self.online, n.kind != "togo" else { return nil }
    // the throw on the board, whose thrower the header names (during playback the
    // controller has moved on to the next need; Codex on #255)
    if n.kind == "throw", let th = n.setup?.thrower {
      return o.throwerFace(key: th.key, cpu: th.cpu, level: th.level)
    }
    return o.ownerFace
  }

  /// The header's line: "Turn 4 · baton 2 of 6", a raise's, the throw to go's.
  /// The tab over it says who throws, so the line never says "Watch" (the web's headerLine).
  private func headerLine(_ n: MatchNeed) -> String {
    if n.kind == "togo" { return TogoWords.header + HeaderWords.level(n.togoLevel) }
    if let r = pitch.engineRaising { return HeaderWords.engineRaise(turn: n.turn ?? 1, k: r.k, of: r.of, placed: r.placed) }
    if let line = HeaderWords.handRaise(n)?.line { return line }
    return HeaderWords.line(
      turn: n.turn ?? 1, n: n.setup?.n, of: n.setup?.of, projectile: n.setup?.projectile, rethrow: n.setup?.rethrow,
      at: n.kind == "throw" ? pitch.railAt : nil, thrower: n.kind == "throw" ? n.setup?.thrower : nil)
  }

  private func header(_ n: MatchNeed, nameSize: CGFloat, fills: Bool = false) -> some View {
    let online = self.online != nil
    return HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 0) {
        Text(HeaderWords.wrapped(headerLine(n)))
        // upright the line may take two lines, broken between its parts (wrapped); on its side
        // the header's plate has a fixed height
        .labelStyle().foregroundStyle(Color.woodMuted).lineLimit(fills ? 1 : 2).minimumScaleFactor(0.7)
        HStack(spacing: 6) {
          if let face = headerFace(n, online: online) { FacePicture(face: face, size: nameSize) }
          Text(headerName(n, online: online))
            .font(displayFont(nameSize, relativeTo: .title2)).foregroundStyle(Color.woodInk)
            .lineLimit(1).minimumScaleFactor(0.6)  // the widest name fits (NameFitTests)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      if let counts = n.standing {
        let a = counts["A"] ?? 0, b = counts["B"] ?? 0
        HStack(spacing: 4) {
          teamNumber(a, fill: Color(skin.teamA), ink: Color(skin.onTeamA))
          teamNumber(b, fill: Color(skin.teamB), ink: Color(skin.onTeamB))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel({
          let t = SeatWords.shownTeams(n.teams, level: model.botLevel)
          return HeaderWords.counts(a: a, b: b, teamA: t?["A"], teamB: t?["B"])
        }())
      }
      Button {
        model.screen = .menu
      } label: {
        Text(HeaderWords.menu).font(displayFont(17, relativeTo: .headline)).foregroundStyle(Color.woodInk)
          .lineLimit(1).fixedSize()
          .padding(.horizontal, 12).frame(minHeight: TW.touch)
          .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.controlRadius))
          .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: 2))
          .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityLabel(HeaderWords.menuLabel)
    }
    .padding(.leading, 8)
    .frame(maxHeight: fills ? .infinity : nil)
    .modifier(Plate(fill: .woodBaton, inset: 5))
    // a plate over the pitch beside two numbers and MENU: its words stop growing at the
    // first accessibility size, where the line still takes two lines and the widest name
    // one (at AX3XL the line took three and the name was cut, "Brave Bi...")
    .dynamicTypeSize(.xSmall ... .accessibility1)
  }

  /// A side's base kubbs standing: a chip on the team's colour.
  private func teamNumber(_ count: Int, fill: Color, ink: Color) -> some View {
    Text("\(count)").font(bodyFont(16, .bold, relativeTo: .headline)).monospacedDigit()
      .foregroundStyle(ink).frame(minWidth: 30)
      .padding(.horizontal, 4).padding(.vertical, 3)
      .background(fill, in: RoundedRectangle(cornerRadius: TW.controlRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
  }

  /// On its side, a held slider's or STAND's caption stands beside the open plate (itself
  /// beside the rail), toward the pitch, its top level with the plate's; with none open,
  /// beside the rail (the web's hud.js placeCaption with a rail): 160 to 330 wide.
  @ViewBuilder private func heldCaption(
    _ n: MatchNeed, look: MatchLook.Wide, size: CGSize, safe: ScreenInsets
  ) -> some View {
    let text: String? =
      !n.aims || model.slow ? nil
      : pitch.standCaption ?? pitch.heldCaption
    if let text {
      let f = TrayView.frames(
        size: size, safe: safe, side: model.meter.side, headerBottom: model.headerBottom,
        stripHeight: model.stripHeight)
      let rects = f.plates(open: pitch.openPlate)
      let open = pitch.openPlate.flatMap { rects[$0] }
      let plans = rects.values.reduce(CGRect.null) { $0.union($1) }
      let o = open ?? (plans.isNull ? look.rail : plans)
      let gap = Tray.gap
      let fromLeft = look.side == .left
      let edge = open.map { fromLeft ? $0.maxX : $0.minX } ?? (fromLeft ? look.rail.maxX : look.rail.minX)
      let room = fromLeft ? look.pitchX1 - edge : edge - look.pitchX0
      if room - 2 * gap >= 160 {
        let w = min(330, room - 2 * gap)
        // never over the strip and its turn pill where it reaches across the caption (on
        // the 16e on its side the open ARC plate's top was level with the pill)
        let x0 = fromLeft ? edge + gap : edge - gap - w
        let under = look.header.minX < x0 + w && x0 < look.header.maxX ? look.header.maxY + gap : 0
        let top = max(f.ceiling, under, min(o.minY, size.height - 52 - gap))
        SliderCaption(text: text, maxWidth: w)
          .frame(width: w, alignment: fromLeft ? .leading : .trailing)
          .offset(x: fromLeft ? edge + gap : edge - gap - w, y: top)
      } else {
        // a narrow window (an iPad's split view): no room beside the plate, so the
        // caption stands above it, centred on it and kept inside the safe area
        let x0 = safe.left + gap, x1 = size.width - safe.right - gap
        let w = max(0, min(330, x1 - x0))
        let x = min(max(o.midX - w / 2, x0), x1 - w)
        let h = max(0, o.minY - gap - max(f.ceiling, safe.top))
        SliderCaption(text: text, maxWidth: w)
          .frame(width: w, height: h, alignment: .bottom)
          .clipped()
          .offset(x: x, y: o.minY - gap - h)
      }
    }
  }

  /// `held`: on a phone on its side, where the held slider's or STAND's caption
  /// sits in the top strip (nil: centred, as upright). `room`: on its side, the
  /// room the stack has (WideLayout.captionRoom). Where all of it does not fit,
  /// the verdict gives way while a slider is held (its words are live), else the
  /// wind does, then the verdict's rest and words (the flag beside them first in
  /// a wide room); the room is never shorter than the flag alone, and the frame
  /// clips so nothing reaches a control.
  @ViewBuilder private func captions(
    _ n: MatchNeed, held from: Alignment? = nil, room: CGSize? = nil, row: Bool = false,
    heldApart: Bool = false
  ) -> some View {
    if let room {
      let live = model.slow || (!heldApart && n.aims && (pitch.standCaption != nil || pitch.held != nil))
      ViewThatFits(in: .vertical) {
        // on its side the verdict is a row, the flag beside its words (the web's verdict-row)
        if row && room.width >= 300 { captionStack(n, held: from, heldApart: heldApart, top: true, verdict: .full, row: true) }
        captionStack(n, held: from, heldApart: heldApart, top: true, verdict: .full)
        if live {
          captionStack(n, held: from, heldApart: heldApart, top: true, verdict: .short)
          captionStack(n, held: from, heldApart: heldApart, top: true, verdict: nil)
          // a held slider's words across a short, wide room take fewer lines
          captionStack(n, held: from, heldApart: heldApart, top: true, verdict: nil, wide: room.width)
        } else {
          captionStack(n, held: from, heldApart: heldApart, top: false, verdict: .full)
          if room.width >= 300 { captionStack(n, held: from, heldApart: heldApart, top: false, verdict: .full, row: true) }
          captionStack(n, held: from, heldApart: heldApart, top: false, verdict: .short)
          captionStack(n, held: from, heldApart: heldApart, top: false, verdict: .flag)
        }
      }
    } else {
      captionStack(n, held: from, heldApart: heldApart, top: true, verdict: .full)
    }
  }

  @ViewBuilder private func captionStack(
    _ n: MatchNeed, held from: Alignment?, heldApart: Bool = false, top: Bool, verdict cut: Verdict.Cut?,
    row: Bool = false, wide: CGFloat = 180
  ) -> some View {
    VStack(spacing: 8) {
      // the king between the stance and a field kubb (engine 1.13.0's aim.kingInLine): in
      // every cut of the stack, first, so a short room keeps it; no animation in or out
      if model.kingWarning, n.aims, !model.slow {
        Text(KingWords.inTheWay).font(bodyFont(14, .bold, relativeTo: .footnote))
          .multilineTextAlignment(.center)
          .modifier(Plate(inset: 5))
          .accessibilityIdentifier("kingWarning")
      }
      if !top {
      } else if model.slow {
        // the strip says SLOW MOTION
      } else if !heldApart, let stand = pitch.standCaption, n.aims {
        SliderCaption(text: stand, maxWidth: wide).aligned(from)
      } else if !heldApart, let caption = pitch.heldCaption, n.aims {
        SliderCaption(text: caption, maxWidth: wide).aligned(from)
      } else if let wind = pitch.windText, n.aims {
        Text(wind).font(bodyFont(14, .bold, relativeTo: .footnote)).modifier(Plate(inset: 5))
      }
      // on a wide screen it stands at the pitch's foot instead (`wide`)
      if top, !heldApart, let line = pitch.advantageLine { AdvantageChip(text: line) }
      // the engine's own raise watched: the last throw's verdict waits (its time does not run)
      if let cut, let result = model.result, n.kind == "throw" || n.kind == "togo", pitch.raiseWatch != .engine {
        Verdict(result: result, cut: cut, row: row)
      }
    }
    .cueClear()
  }

  @ViewBuilder private func bottom(_ n: MatchNeed) -> some View {
    if model.replay != nil {
      // the replay's bar has the foot
    } else if (n.kind == "raise" || n.kind == "punish") && pitch.acceptsInput {
      // the web's .panel, min(520px, 100% - 24px), centred: an iPad's is not a strip
      PlacingPanel(pitch: pitch, n: n) { model.perform($0) }.frame(maxWidth: .infinity)
    } else if pitch.computerTurn {
      // the computer's turn against the computer: its speed and the skip, where SKIP is
      HStack {
        Spacer()
        BotButtons(pitch: pitch, speed: Bindable(model).cpuSpeed) { model.perform { try pitch.skipComputer() } }
      }
    } else if playing, model.result == nil {
      // the bottom corner at the right (the web's `.look-bar .skip-btn`)
      HStack {
        Spacer()
        tool(gameText("SKIP"), label: gameText("Skip playback")) {
          if let online { try online.skip() } else { try pitch.skipPlayback() }
        }
      }
    }
  }

  /// The set-up tray (TrayView): upright at the edge beside the clock away from the
  /// throwing thumb, on its side at the edge away from the meter.
  private var tray: some View {
    let f = TrayView.frames(
      size: screen.size, safe: screen.safe, side: model.meter.side, headerBottom: model.headerBottom,
      stripHeight: model.stripHeight)
    return TrayView(model: model, pitch: pitch, revision: revision, tray: f)
      .ignoresSafeArea()
  }

  /// SKIP (the 1.0 design): a plain button of normal size, 48 pt tall.
  private func tool(
    _ text: String, label: String, _ action: @escaping () throws -> Void
  ) -> some View {
    Button {
      model.perform(action)
    } label: {
      HStack(spacing: 8) {
        InputMark(nil)
        Text(text)
      }.frame(minWidth: 72)
    }
    .buttonStyle(WoodButton())
    .accessibilityLabel(label)
  }

  /// The hand-off as a status cue (the web's `Cards.cue`, web 1.33.0; the owner,
  /// 2026-12-04: "too many of these confirmation style things you have to click on"): a
  /// short plate under the header, the pitch live and undimmed, nothing to tap, touches
  /// going through to the pitch. The title ("Your turn", or the team's turn this device
  /// watches), one line of what the thrower faces (HandoffWords.line) and, when the turn
  /// opens with a computer player, who. It goes after `Pacing.cueShown` or at the first
  /// press of the throw (`PitchSession.cue`), and VoiceOver hears it once.
  private func handoffCue(_ c: MatchNeed.Handoff) -> some View {
    let own = !(online != nil && !pitch.acceptsInput)
    let title = HandoffWords.title(c, own: own)
    let line = HandoffWords.line(c, at: pitch.railAt)
    return VStack(alignment: .leading, spacing: 4) {
      // a Kid match says so over the title (the web's handoffKid)
      if let kid = HandoffWords.kid(pitch.need) {
        Text(kid).labelStyle().fixedSize(horizontal: false, vertical: true)
      }
      Text(title).cardTitle(28).lineLimit(1).minimumScaleFactor(0.6)
      Text(line).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
      // a turn that opens with a computer player (engine 0.17): "Bold Birch throws first ·
      // computer · Pro", the web's second line (muted)
      if let first = SeatWords.handoffFirst(thrower: c.thrower, cpu: c.throwerCpu, level: c.throwerLevel) {
        Text(first).font(bodyFont(16, relativeTo: .callout)).foregroundStyle(Color.woodMuted)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: 352, alignment: .leading)
    .modifier(Plate(inset: 12))
    .cueClear()
    // where the verdict stands (WideLayout.verdictBand upright, captionRoom on its side):
    // under the header, clear of the minimap, the tray and the meter
    .modifier(CuePlace(room: cueRoom.box, foot: cueRoom.foot, height: screen.size.height))
    .ignoresSafeArea() // cueRoom is the whole screen's
    .allowsHitTesting(false)
    .transition(.opacity)
    .accessibilityElement(children: .combine)
    .task(id: "\(c.turn)-\(c.toName)") {
      guard UIAccessibility.isVoiceOverRunning else { return }
      AccessibilityNotification.Announcement("\(title). \(line)").post()
    }
  }

  /// "Over to X" as the baton passes inside a team, in the hand-off cue's place and time.
  private func passCue(_ c: MatchNeed.Pass) -> some View {
    let words = HandoffWords.pass(c)
    return VStack(alignment: .leading, spacing: 4) {
      Text(c.team.uppercased()).labelStyle()
      Text(words.title).cardTitle(28).lineLimit(1).minimumScaleFactor(0.6)
      Text(words.line).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: 352, alignment: .leading)
    .modifier(Plate(inset: 12))
    .cueClear()
    .modifier(CuePlace(room: cueRoom.box, foot: cueRoom.foot, height: screen.size.height))
    .ignoresSafeArea() // cueRoom is the whole screen's
    .allowsHitTesting(false)
    .transition(.opacity)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("pass")
    .task(id: words.line) {
      guard UIAccessibility.isVoiceOverRunning else { return }
      AccessibilityNotification.Announcement("\(words.title). \(words.line)").post()
    }
  }

  /// Whose raise or punishment kubb it is, by hand between two people, as the hand-off's cue
  /// (the web's "settle").
  private func settleCue(_ c: MatchNeed.Settle, _ n: MatchNeed) -> some View {
    let own = !(model.online != nil && !pitch.acceptsInput)
    let title = HandoffWords.title(name: c.toName, own: own), line = HandoffWords.line(c, kind: n.kind)
    return VStack(alignment: .leading, spacing: 4) {
      if let kid = HandoffWords.kid(n) { Text(kid).labelStyle().fixedSize(horizontal: false, vertical: true) }
      Text(title).cardTitle(28).lineLimit(1).minimumScaleFactor(0.6)
      Text(line).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: 352, alignment: .leading)
    .modifier(Plate(inset: 12))
    .modifier(CuePlace(room: cueRoom.box, foot: cueRoom.foot, height: screen.size.height))
    .ignoresSafeArea() // cueRoom is the whole screen's
    .allowsHitTesting(false)
    .transition(.opacity)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("settle")
    .task(id: title + line) {
      guard UIAccessibility.isVoiceOverRunning else { return }
      AccessibilityNotification.Announcement("\(title). \(line)").post()
    }
  }

  /// The hand-off cue's room, the verdict's (the web's verdictBox): under the header
  /// upright, beside it on a wide screen, and at the pitch's foot where a phone on its side
  /// has no room there.
  private var cueRoom: (box: CGRect, foot: Bool) {
    let size = screen.size, safe = screen.safe
    if !screen.wide {
      return (WideLayout.verdictBand(
        size: size, safe: safe, headerBottom: model.headerBottom ?? (safe.top + 66), aimTop: nil), false)
    }
    return model.wideLook(size: size, safe: safe, watch: pitch.watching && model.replay == nil).verdict(size: size)
  }

  /// The away line's room on a wide screen: under the turn card; on a phone on its side,
  /// where that card stands at the pitch's foot, right of the header and under THROWER'S
  /// VIEW, as the web's `.net`.
  private var wideLines: CGRect {
    let room = cueRoom
    guard room.foot else {
      return CGRect(x: room.box.minX, y: room.box.minY + 88, width: room.box.width, height: 0)
    }
    let head = model.wideLook(size: screen.size, safe: screen.safe, watch: true).header
    let x = head.maxX + 12
    return CGRect(
      x: x, y: screen.safe.top + 66, width: max(0, screen.size.width - screen.safe.right - 12 - x), height: 0)
  }

  /// A cue of a title and one line, as the hand-off's: the throw to go's.
  private func saidCue(_ title: String, _ line: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).cardTitle(28).lineLimit(1).minimumScaleFactor(0.6)
      Text(line).font(bodyFont(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: 352, alignment: .leading)
    .modifier(Plate(inset: 12))
    .cueClear()
    .modifier(CuePlace(room: cueRoom.box, foot: cueRoom.foot, height: screen.size.height))
    .ignoresSafeArea() // cueRoom is the whole screen's
    .allowsHitTesting(false)
    .transition(.opacity)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("togo")
    .task(id: title + line) {
      guard UIAccessibility.isVoiceOverRunning else { return }
      AccessibilityNotification.Announcement("\(title). \(line)").post()
    }
  }

  /// The end card (the MatchEnd board, EndCard.swift): the head, the result, the sides
  /// and the badge row, then PLAY AGAIN the go, REPLAY, SHARE and LOBBY under it, and HOME
  /// last (web 3.1.25). The score sheet is on MENU.
  private func winner(_ n: MatchNeed, _ w: MatchNeed.Winner) -> some View {
    EndCard(
      model: model, need: n, sides: endSides(n),
      // a shared match opened by its code is nobody's Backyard
      head: online != nil ? endHead : sealed == nil ? EndWords.backyard : nil,
      follow: endFollow, onFollow: followPitch, open: openPerson
    ) {
      if let go = leaving {
        alertsAsk(go)
      } else {
        endFoot
      }
    }
    .sheet(item: $endPlayer) { who in PlayerSheet(model: model, who: who) { endPlayer = nil } }
    // signed out (or in) or a profile renamed while the card shows: an unsent share
    // takes the new identity (Codex on #250)
    .onChange(of: model.profileName) { model.prepareShare() }
    .onChange(of: model.account.signedIn) { model.prepareShare() }
    .onAppear {
      model.prepareShare()
      model.countMatchFinished()
      model.endOnlineGame(winner: w.winner)
      if online == nil, sealed == nil, let found = model.save.finishedMatch() {
        soloSides = EndSides.solo(start: found.start, name: model.playedName, face: myFace)
      }
      #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
        // the review picture of the alerts ask (MATCH_REVIEW=moment with ALERTS_ASK=1)
        if ProcessInfo.processInfo.environment["ALERTS_ASK"] != nil { leaving = {} }
      #endif
    }
    .task(id: online?.link.code) { await lookAtPitch() }
  }

  /// The end card's sides: the pitch's members, a shared match's own teams (nobody is
  /// you; Codex on #261), or your Backyard game's start.
  private func endSides(_ n: MatchNeed) -> EndSides {
    if let online { return online.endSides() }
    if sealed != nil { return EndSides.watched(teams: n.teams) }
    return soloSides ?? fallbackSides(n)
  }

  /// Your face: your profile's king signed in, else a guest's mark.
  private var myFace: PitchFace {
    model.account.account?.card.map { .card(king: $0.king) } ?? .guest
  }

  /// The sides when the finished match could not be read: you on A, the bot on B.
  private func fallbackSides(_ n: MatchNeed) -> EndSides {
    var out = EndSides()
    let level = model.botLevel ?? "club"
    out.me = "A"
    out.people["A"] = [EndPerson(name: model.playedName, face: myFace, kind: .me)]
    out.people["B"] = [EndPerson(name: SeatWords.botName(level), face: .bot(level: level), kind: .bot(level: level))]
    out.names = ["A": model.playedName, "B": SeatWords.botName(level)]
    return out
  }

  /// A face or name on the end card: that player's sheet.
  private func openPerson(_ p: EndPerson) {
    let side = model.pitch?.need.map(endSides)?.people.first { $0.value.contains(p) }?.key
    switch p.kind {
    case .bot(let level): endPlayer = .bot(id: "end-bot-\(level)", level: level, team: side)
    case .member(let id, let card):
      endPlayer = card.map { .player(id: id, name: p.name, card: $0, team: side) } ?? .guest(id: id, name: p.name, team: side)
    case .me:
      if let a = model.account.account, let c = a.card {
        // your badges: this game's counts after it when the end card has them, else the
        // api's (the profile's load), so the sheet never says none for a player with some
        func mine(_ badges: [String: BadgeCount]?) -> PlayerWho {
          .player(
            id: "end-me", name: p.name,
            card: MemberCard(
              name: c.name, king: c.king, country: c.city?.country ?? "", city: c.city?.name, badges: badges,
              tag: a.tag),
            team: side)
        }
        if let b = model.endBadges, !b.guest {
          endPlayer = mine(b.after)
        } else {
          endPlayer = mine(nil)
          Task {
            guard let known = (try? await BadgesRow.load(model, wait: true))??.known, endPlayer?.id == "end-me",
              model.account.account?.id == a.id
            else { return }
            endPlayer = mine(known)
          }
        }
      } else {
        endPlayer = .guest(id: "end-me", name: p.name, team: side)
      }
    }
  }

  /// The head on a pitch (the web's winnerCard): "Quick Pitch · today only" on a Quick
  /// Pitch, else the pitch's name or tag; FOLLOW for a signed-in player on a lasting
  /// pitch they do not follow (never a house pitch, a Quick Pitch or one that faded).
  private func lookAtPitch() async {
    guard let online else { return }
    let code = online.link.code
    let title = online.pitchTitle
    var record: PitchRecord?
    if model.socialOn(.pitches), online.houseLevel == nil {
      record = (try? await model.account.api.pitchRecord(code: code)) ?? nil
    }
    guard self.online?.link.code == code else { return }
    endHead = record?.quick == true ? EndWords.quick : title
    guard model.account.signedIn, let record, !record.quick, record.faded == nil, title != nil,
      let list = try? await WatchCalls(send: model.account.api.sendCall).watching(),
      self.online?.link.code == code
    else { return }
    if !list.contains(where: { $0.code == code }) { endFollow = .offered }
  }

  private func followPitch() {
    guard let code = online?.link.code else { return }
    endFollow = .sending
    Task {
      do {
        try await WatchCalls(send: model.account.api.sendCall).watch(code)
        endFollow = .done
      } catch {
        endFollow = .offered
      }
    }
  }

  @ViewBuilder private var lobbyButton: some View {
    if let online, !online.observing {
      Button { leave { model.runOnline { try await online.playAgain(false) } } } label: {
        Text(EndWords.lobby).frame(maxWidth: .infinity)
      }
      .buttonStyle(WoodButton())
      .accessibilityIdentifier("winner-lobby")
    }
  }

  private var otherButton: some View {
    Button { leave { model.otherGameOpen = true } } label: {
      Text(gameText("Something else").uppercased()).frame(maxWidth: .infinity)
    }
    .buttonStyle(WoodButton())
    .accessibilityIdentifier("winner-other")
  }

  /// The foot (the web's end-foot): PLAY AGAIN the go across the card, 60 tall, then
  /// REPLAY and SHARE (and LOBBY on a pitch) side by side in equal columns under it; a
  /// watcher's line; HOME across the card last (web 3.1.25; Jamie, 2026-12-15: "there
  /// isn't an obvious way to get back to the main screen").
  private var endFoot: some View {
    let lobby = online.flatMap { $0.observing ? nil : $0 }
    return VStack(spacing: 10) {
      if let again = againAction {
        Button(action: again) {
          Text(EndWords.again).font(displayFont(24)).frame(maxWidth: .infinity, minHeight: 60 - 2 * TW.line)
        }
        .buttonStyle(WoodButton(accent: true))
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityIdentifier("rematch")
      }
      // two by two where there are four, as the web's
      let others = !model.groupGames.isEmpty
      let four = others && replayAction != nil && shareAction != nil && lobby != nil
      if replayAction != nil || shareAction != nil || lobby != nil || others {
        HStack(spacing: 10) {
          if let replay = replayAction {
            Button(action: replay) { Text(EndWords.replay).frame(maxWidth: .infinity) }
              .buttonStyle(WoodButton())
              .accessibilityIdentifier("winner-replay")
          }
          if let share = shareAction {
            Button(action: share) { Text(EndWords.share).frame(maxWidth: .infinity) }
              .buttonStyle(WoodButton())
              .accessibilityIdentifier("winner-share")
          }
          if !four { lobbyButton; if others { otherButton } }
        }
        if four { HStack(spacing: 10) { lobbyButton; otherButton } }
      }
      if let online, online.observing {
        Text(gameText("The players start the next game."))
          .font(bodyFont(15)).foregroundStyle(Color.woodMuted)
      }
      Button { leave { model.home() } } label: { BackLabel(EndWords.home).frame(maxWidth: .infinity) }
        .buttonStyle(WoodButton())
        .accessibilityIdentifier("end-home")
    }
  }

  /// PLAY AGAIN: on a pitch every player's (the host's device starts the match); against
  /// bots back to the Backyard lobby; none for a watcher or a sealed pitch opened by its code.
  private var againAction: (() -> Void)? {
    if let online {
      return online.observing ? nil : { leave { model.runOnline { try await online.playAgain(true) } } }
    }
    return sealed == nil ? { model.screen = .options } : nil
  }

  /// REPLAY (ReplayBar.swift): against bots the match kept on this device; on a pitch the
  /// game just played, and a shared match opened by its code, from what the api keeps.
  private var replayAction: (() -> Void)? {
    if let online {
      guard let n = online.controller.matchNumber else { return nil }
      let code = online.link.code
      return { model.openGame(code: code, n: n) }
    }
    if let sealed {
      return sealed.kept.map { kept in { model.openKept(kept, link: sealed.match.map { PitchLink.gameURL(code: sealed.code, n: $0.n) }) } }
    }
    return { model.openReplay() }
  }

  /// Leaves the winner card, through the alerts ask the first time it is due.
  private func leave(_ go: @escaping () -> Void) {
    guard model.alertsAskDue else { return go() }
    model.alertsAsked()
    leaving = go
  }

  /// The alerts ask (the MatchEnd board's third panel), in the buttons' place: either
  /// answer carries on to where the player was going.
  private func alertsAsk(_ go: @escaping () -> Void) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(WatchWords.askTitle(pitch: online?.pitchName)).cardTitle(28)
      Text(WatchWords.askBody(device: LobbyFollowToggle.device))
        .font(bodyFont(16)).fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 12) {
        Button {
          leaving = nil
          followSaid = nil
          go()
        } label: { Text(WatchWords.notNow).frame(maxWidth: .infinity) }
          .buttonStyle(WoodButton())
        Button {
          following = true
          followSaid = nil
          Task {
            let said = await model.followAfterMatch()
            following = false
            if let said {
              followSaid = said
              return
            }
            leaving = nil
            go()
          }
        } label: { Text(WatchWords.watchPitch).frame(maxWidth: .infinity) }
          .buttonStyle(WoodButton(accent: true))
      }
      .disabled(following)
      if let followSaid { Text(followSaid).helperText() }
    }
  }

  /// The end card's one SHARE (the web's word, its src/ui/cards.js): a finished pitch
  /// with its replay, and a shared match opened by its code, open the link card
  /// (LinkCard.swift); a match against bots opens the share card first (ShareCard.swift).
  /// versions.json's `share` off hides the solo match's (the web's docs/VERSIONS.md); its
  /// `reels` switch is for the App Store's older apps, whose SHARE made a reel, and this
  /// build has no reels to switch off. A Kid match (a kept one from before 2.1) has none:
  /// `prepareShare` makes no share for it.
  private var shareAction: (() -> Void)? {
    if let sealed { return { model.openLink(code: sealed.code, match: sealed.match) } }
    if online == nil, model.share != nil, model.isOn(.share) { return model.openShare }
    if let code = model.onlineLinkCode {
      return { model.openLink(code: code, match: online?.controller.finishedReplay) }
    }
    return nil
  }
}

/// A kubb a game mode asks this player to put down (the web's placePanel). It slides along the
/// free stretches only, so there is never a wrong spot to explain.
struct PlaceOnePanel: View {
  let team: String, left: Int, bar: Bool
  let place: () -> Void
  var body: some View {
    Group {
      if bar {
        HStack(spacing: 12) { words.frame(maxWidth: .infinity, alignment: .leading); button.fixedSize() }
          .padding(.horizontal, 12).padding(.top, 5).padding(.bottom, 6)
      } else {
        VStack(alignment: .leading, spacing: 8) { words; button.frame(maxWidth: .infinity, alignment: .trailing) }
          .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
      }
    }
    .modifier(Plate(inset: 0))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("hand.placing")
  }
  private var words: some View {
    let who = team.uppercased()
    return VStack(alignment: .leading, spacing: 2) {
      Text(left > 1 ? gameText("\(who)  \(left) KUBBS TO PLACE") : gameText("\(who)  ONE KUBB TO PLACE"))
        .labelStyle().foregroundStyle(Color.woodMuted)
      Text(gameText("Drag or tap along your baseline. It can’t touch another kubb."))
        .font(bodyFont(16, .bold, relativeTo: .subheadline))
    }
    .fixedSize(horizontal: false, vertical: true)
  }
  private var button: some View {
    Button(gameText("PLACE IT"), action: place).buttonStyle(WoodButton(accent: true)).accessibilityIdentifier("hand.place")
  }
}

/// The raising panel, and the punishment kubb's: whose kubb, the automatic choices, and what
/// a finger does on the pitch. Kubb's match and every mode's raise with it.
struct PlacingPanel: View {
  let pitch: PitchSession
  let n: MatchNeed
  /// One row along the foot (WideLayout.bar), on a phone on its side.
  var bar = false
  /// Runs a button, showing what went wrong.
  let perform: (() throws -> Void) -> Void

  var body: some View { if bar { strip } else { panel } }

  private var panel: some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading, spacing: 2) {
        HStack {
          // whole beside THROWER'S VIEW, on a second line where the name is long
          Text(title).labelStyle().foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 8)
          throwerViewButton.fixedSize()
        }
        words
        if let why = barWhy(n) { reason(why).padding(.top, 4) }
      }
      placementButtons(n, gap: 8)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
    .modifier(Plate(inset: 0))
    .frame(maxWidth: 520)
  }

  /// A phone on its side (WideLayout.bar, the web's game.css .panel): the kicker
  /// on the first row with a refused spot's reason beside it, the words under it,
  /// the buttons in one row at the right across both rows. It covers grass only:
  /// the scene keeps its lowest working point 8 pt above it (WideLayout.stillLift).
  private var strip: some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        HStack(alignment: .center, spacing: 8) {
          // (on two lines where the name is long, as the web's kicker)
          Text(title).labelStyle().foregroundStyle(Color.woodMuted).fixedSize(horizontal: false, vertical: true)
          throwerViewButton.fixedSize()
          Spacer(minLength: 0)
          if let why = barWhy(n) { reason(why) }
        }
        words
      }
      placementButtons(n, gap: 8, spread: false).fixedSize()
    }
    .padding(.horizontal, 12).padding(.top, 5).padding(.bottom, 6)
    .frame(maxWidth: .infinity, alignment: .leading)
    .modifier(Plate(inset: 0))
  }

  private var title: String {
    let who = SeatWords.shown(n.team ?? "", level: nil).uppercased(), k = n.n ?? 1, of = n.of ?? 1
    return n.kind == "raise" ? gameText("\(who)  RAISE \(k) OF \(of)") : gameText("\(who)  PUNISHMENT KUBB \(k) OF \(of)")
  }

  private func reason(_ why: String) -> some View {
    Text(why).font(displayFont(15)).foregroundStyle(Color(skin.onWarn)).lineLimit(1)
      .padding(.horizontal, 8).padding(.vertical, 1)
      .background(Color(skin.warn), in: RoundedRectangle(cornerRadius: 3))
  }

  private func say(_ text: String) -> some View {
    Text(text).font(bodyFont(16, .bold, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder private var throwerViewButton: some View {
    if !raisingAuto && pitch.canTurnRaiseView {
      Button(gameText("THROWER’S VIEW")) { perform { try pitch.turnRaiseView() } }
        .buttonStyle(WoodButton(accent: pitch.raiseFromThrower))
        .accessibilityValue(pitch.raiseFromThrower ? gameText("On") : gameText("Off"))
    }
  }

  private var raisingAuto: Bool { pitch.raiseAutomatically || pitch.raisingRest }

  /// The bar's reason chip: a refused spot (punishment) or a refused end (raise).
  private func barWhy(_ n: MatchNeed) -> String? {
    if n.kind == "punish" { return pitch.placement?.ok == false ? pitch.placement?.label.map(ScreenWords.shared.label) : nil }
    return raisingAuto ? nil : pitch.placement?.label.map(ScreenWords.shared.label)
  }

  @ViewBuilder private var words: some View {
    if n.kind == "punish" {
      say(gameText("Drag or tap a spot in your half, clear of the circles."))
    } else if raisingAuto {
      say(
        pitch.raiseAutomatically
          ? gameText("Raising automatically for the rest of the game.") : gameText("Raising the rest automatically.")
      )
    } else {
      // The kubb on the pitch is the control (RaiseTouch): END 1 and END 2 stay for
      // VoiceOver only, as actions on this text, which names the end on each side.
      let ends = pitch.raiseEndNames()
      let others = pitch.otherLyingNames()
      #if targetEnvironment(macCatalyst)
      let how = others.isEmpty
        ? gameText("Click the kubb to stand it up, nearer the end it should stand on.")
        : gameText("Click any kubb to stand it up, nearer the end it should stand on.")
      #else
      let how = others.isEmpty
        ? gameText("Touch the kubb or drag it to the end to stand it on.")
        : gameText("Pick any kubb. Touch it or drag it to the end to stand it on.")
      #endif
      say(how)
        .accessibilityLabel(
          gameText("A kubb lying, to be stood up: \(ends.map(\.name).joined(separator: ", ")). Tap the kubb nearer the end to stand it on, or use the actions.")
        )
        .accessibilityActions {
          ForEach(ends.filter(\.ok), id: \.index) { e in
            Button(gameText("Stand it on \(e.name)")) { perform { try pitch.raise(end: e.which) } }
          }
          ForEach(others, id: \.id) { o in
            Button(gameText("Pick \(o.name)")) { perform { try pitch.pickLying(id: o.id) } }
          }
        }
    }
  }

  /// The raise and punishment panel's buttons (the 1.0 design's two-slot rule): the
  /// automatic choices plain at the left (AUTO and AUTO ALL; BY HAND and REST OF GAME),
  /// the one confirming action go at the right (PLACE IT), in every state. A state with
  /// nothing for a slot leaves it empty. `gap`: 6 pt on the panel, 8 in the bar (the
  /// web's .panel .row); `spread`: the panel's row spans its width, the slots at its
  /// ends.
  @ViewBuilder private func placementButtons(_ n: MatchNeed, gap: CGFloat = 6, spread: Bool = true) -> some View {
    HStack(spacing: gap) {
      if spread {
        // onto a second line where a language's words are long (the web's .panel-auto)
        FlowRow(spacing: gap) { automatic(n) }.buttonStyle(WoodButton())
        Spacer(minLength: 0)
      } else {
        HStack(spacing: gap) { automatic(n) }.buttonStyle(WoodButton())
      }
      confirming(n)
    }
  }

  /// The left slot: the automatic choices, plain.
  @ViewBuilder private func automatic(_ n: MatchNeed) -> some View {
    if n.kind == "punish" {
      EmptyView()
    } else if raisingAuto {
      Button(gameText("BY HAND")) { perform { pitch.raiseByHand() } }
        .accessibilityHint(gameText("Choose the end for each kubb again"))
      if !pitch.raiseAutomatically {
        Button(gameText("REST OF GAME")) { perform { pitch.raiseAutomatically = true } }
          .accessibilityHint(gameText("Raise every kubb automatically for the rest of this match"))
      }
    } else {
      Button(gameText("AUTO")) { perform { try pitch.raiseWatched() } }
        .accessibilityHint(gameText("Stand this kubb on the end the game chooses"))
      if (n.n ?? 1) < (n.of ?? 1) {
        Button { perform { pitch.raiseRest() } } label: {
          Text(gameText("AUTO ALL")).lineLimit(1).fixedSize()
        }
        .accessibilityHint(gameText("Stand this kubb and the rest of this turn's on the ends the game chooses"))
      }
      Button { perform { pitch.raiseAutomatically = true } } label: {
        Text(gameText("REST OF GAME")).lineLimit(1).fixedSize()
      }
      .accessibilityHint(gameText("Raise every kubb automatically for the rest of this match"))
    }
  }

  /// The right slot: the one confirming action, go. A raise by hand is confirmed on the
  /// kubb itself (RaiseTouch), so it has none.
  @ViewBuilder private func confirming(_ n: MatchNeed) -> some View {
    if n.kind == "punish" {
      Button(gameText("PLACE IT")) { perform { try pitch.placePunishment() } }
        .buttonStyle(WoodButton(accent: true)).disabled(pitch.placement?.ok != true)
    }
  }
}

/// The computer's turn against the computer (engine 1.4.0, `CpuSpeed`): the speed it is
/// watched at, 1x, 2x or 4x, a tap moving to the next and the choice kept for every turn
/// and match after, and the skip to the person's next throw (the engine's `cpuPlay`).
/// Both plain, 48 pt; they stand where SKIP does. Every mode's too.
struct BotButtons: View {
  let pitch: PitchSession
  @Binding var speed: Int
  let skip: () -> Void
  var body: some View {
    HStack(spacing: 8) {
      Button { speed = CpuSpeed.next(after: speed) } label: {
        Text(CpuSpeed.label(speed)).monospacedDigit().frame(minWidth: 48)
      }
      .buttonStyle(WoodButton())
      .accessibilityLabel(gameText("Bot's speed"))
      .accessibilityValue(CpuSpeed.spoken(speed))
      .accessibilityHint(gameText("Watch the bot's turn faster"))
      Button(action: skip) {
        Image(systemName: "forward.end.fill").font(.system(size: 20, weight: .bold)).frame(minWidth: 48)
      }
      .buttonStyle(WoodButton())
      .accessibilityLabel(gameText("Skip the bot's turn"))
      .accessibilityIdentifier("hand.skipBot")
    }
  }
}

/// The menu's Raising: By hand or Automatic, for the rest of this match, a segmented
/// bar. Shown once this device has been asked to raise in the match (the web's
/// menu-raise): a match whose own Raising option is Automatic never asks.
struct RaisingSetting: View {
  @Bindable var model: GameModel
  var body: some View {
    if let pitch = model.pitch, model.bots == nil, model.replay == nil, !pitch.watching {
      RaisingRow(pitch: pitch, value: $model.raiseAutomatically)
    }
  }
}

/// Shown where the match raises by hand, and once this device has raised (the web's menu.js).
struct RaisingRow: View {
  let pitch: PitchSession
  @Binding var value: Bool
  /// Nil until the match has been asked.
  @State private var byHand: Bool?
  var body: some View {
    if byHand == nil {
      Color.clear.frame(height: 0).onAppear { byHand = pitch.raisesByHand() }
    } else if pitch.need?.kind != "over", byHand == true || pitch.raiseSeen {
      FormRow(gameText("Raising")) { full in
        Segmented(
          label: gameText("Raising"), choices: [(false, gameText("By hand")), (true, gameText("Automatic"))],
          value: $value, full: full)
      }
    }
  }
}

extension View {
  /// Set to one side of the width it is given, or as it is (nil).
  @ViewBuilder fileprivate func aligned(_ alignment: Alignment?) -> some View {
    if let alignment { frame(maxWidth: .infinity, alignment: alignment) } else { self }
  }
}

/// The app's version at the foot of a menu, in small type (VersionLabel.swift):
/// `0.2 (0.8.1)`, then the build number and any older engine this build also plays.
struct VersionFooter: View {
  let label: VersionLabel
  /// A match's menu says the version alone (the web's); Settings its detail too.
  var brief = false
  var body: some View {
    VStack(spacing: 2) {
      Text(label.text)
      ForEach(brief ? [] : label.detail, id: \.self) { Text($0) }
    }
    .frame(maxWidth: .infinity)
    .font(bodyFont(14, .semibold, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
    .accessibilityElement(children: .combine)
  }
}

/// The watcher's free camera controls (the web's watch-view.js): RESET VIEW low on the
/// left once the view has moved, and in its place the hint until the first move or 8 s.
/// Nothing is stored.
private struct FreeViewControls: View {
  let model: GameModel, pitch: PitchSession, revision: Int
  @Environment(\.screenGeometry) private var screen
  /// Said once for a pitch, also when this view comes and goes round a raise.
  private var hintOver: Bool { model.lookedAround == ObjectIdentifier(pitch) }
  private static var hint: String {
    #if targetEnvironment(macCatalyst)
    gameText("Drag to look around. Scroll to zoom.")
    #else
    gameText("Drag to look around. Pinch to zoom.")
    #endif
  }
  /// A replay's bar has the foot: under the strip there (the web's `.replaying .cam-bar`).
  private var atTop: Bool { model.replay != nil }
  /// Wide: under both status pills, which stand one over the other below the header.
  private var top: CGFloat {
    screen.wide ? screen.safe.top + 146 : (model.headerBottom ?? screen.safe.top + 92) + 10
  }
  var body: some View {
    let safe = screen.safe
    ZStack(alignment: atTop ? .topLeading : .bottomLeading) {
      // (a result stands in the same place)
      if !hintOver && !pitch.freeCamera.touched && model.result == nil {
        Text(Self.hint)
          .font(bodyFont(14, .bold, relativeTo: .footnote)).tracking(0.7).foregroundStyle(Color.woodInk)
          .padding(.horizontal, 10).padding(.vertical, 5)
          .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 4))
          .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: 2))
          .padding(.leading, safe.left + 12)
          .padding(atTop ? .top : .bottom, atTop ? top : safe.bottom + 12)
          .allowsHitTesting(false)
          .transition(.opacity)
      }
      if pitch.freeCamera.moved {
        Button(gameText("RESET VIEW")) {
          model.perform { pitch.resetView(reduced: UIAccessibility.isReduceMotionEnabled) }
        }
        .buttonStyle(WoodButton(side: 11, size: 17))
        .accessibilityHint(gameText("Back to the view of the whole pitch"))
        .padding(.leading, safe.left + 12)
        .padding(atTop ? .top : .bottom, atTop ? top : safe.bottom + 12)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: atTop ? .topLeading : .bottomLeading)
    .ignoresSafeArea()
    .task {
      // each throw takes this view away and brings it back: the time counts from the first
      let id = ObjectIdentifier(pitch)
      let since = model.lookHintSince.flatMap { $0.pitch == id ? $0.at : nil } ?? .now
      model.lookHintSince = (id, since)
      let left = FreeCam.hintTime + since.timeIntervalSinceNow
      if left > 0 { do { try await Task.sleep(for: .seconds(left)) } catch { return } }
      withAnimation { model.lookedAround = ObjectIdentifier(pitch) }
    }
  }
}

/// The solo strip's sides (`EndSides.solo`), parsed again only when the match, the name or
/// the face changes. A class so the body may fill it while it draws.
@MainActor
final class RosterCache {
  private var key: (start: String, name: String, face: PitchFace)?
  private var value = EndSides()

  func sides(start: String, name: String, face: PitchFace) -> EndSides {
    if let k = key, k.start == start, k.name == name, k.face == face { return value }
    value = EndSides.solo(start: start, name: name, face: face)
    key = (start, name, face)
    return value
  }
}

/// The away line (the web's `awayLine` in its `.net` line under the status pill): a
/// plate under the header, read by VoiceOver as it changes.
struct AwayLine: View {
  let text: String
  var body: some View {
    Text(text).font(bodyFont(14, .heavy)).tracking(0.7).foregroundStyle(Color.woodInk)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 12).padding(.vertical, 5)
      .background(RoundedRectangle(cornerRadius: 4).fill(Color.woodPaper))
      .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: 2))
      .accessibilityIdentifier("away-line")
      .accessibilityAddTraits(.updatesFrequently)
  }
}

/// A cue card in its room: centred across it (the web's `.card-layer > .cue`), its top at
/// the room's, or its foot at the room's foot.
private struct CuePlace: ViewModifier {
  let room: CGRect, foot: Bool, height: CGFloat
  func body(content: Content) -> some View {
    content
      .frame(width: room.width)
      .padding(.leading, room.minX)
      .padding(foot ? .bottom : .top, foot ? max(0, height - room.maxY) : room.minY)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: foot ? .bottomLeading : .topLeading)
  }
}
