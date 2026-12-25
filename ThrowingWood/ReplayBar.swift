import KubbEngine
import KubbPitch
import KubbRenderer
import SwiftUI

// A finished match played again in the app (SoloReplay), as the web's src/replay/player.js:
// a match against the bots from this device, a pitch's game from what the api keeps, a
// shared match, and a mode's (ModeGameView gives it its own board). It plays on the
// match's own screen in the wide view or the thrower's, with MENU and the score strip, the
// bar at the foot and the score sheet beside the pitch, and goes back to where it was
// opened. A pitch stays joined under it, and its news waits (`GameModel.closeReplay`).

/// Where a replay was opened, and the link its end card shares.
struct ReplayPlace {
  let screen: GameModel.Screen
  let link: URL?
}

extension GameModel {
  /// The finished match against the bots on this device, set out again from its start.
  func openReplay() {
    guard let offline, let match = save.finishedMatch(), match.complete else {
      replayRefusal = .old
      return
    }
    do {
      showReplay(try SoloReplay(match: match, appVersion: Self.version, catalog: offline.catalog), link: nil)
    } catch is OldMatch {
      replayRefusal = .old
    } catch {
      perform { throw error }
    }
  }

  /// One game of a pitch (its end card, This pitch's games, Your games, or a link that
  /// names it, `/p/<code>#<n>`): what the api keeps of it, never a join.
  func openGame(code: String, n: Int, tag: String? = nil) {
    linkTask?.cancel()
    let from = screen, catalog = offline?.catalog ?? .bundled
    replayLoading = true
    linkTask = Task { [weak self] in
      defer { self?.replayLoading = false }
      do {
        let replay = try await OnlineReplay.open(pitch: code, n: n, appVersion: Self.version, catalog: catalog) {
          try await PitchConfiguration.client.replay(pitch: code, n: n)
        }
        guard let self, !Task.isCancelled, screen == from else { return }
        showReplay(replay, link: Tags.link(replay.kept?.tag ?? tag) ?? PitchLink.gameURL(code: code, n: n))
      } catch let refusal as ReplayRefusal {
        guard let self, !Task.isCancelled, screen == from else { return }
        if refusal == .old { count(.oldDataRefused) }
        replayRefusal = refusal
      } catch {}
    }
  }

  /// A replay already in hand: a tag's own page, or a shared match.
  func openKept(_ kept: KeptReplay, link: URL?) {
    do {
      showReplay(try OnlineReplay.play(kept, appVersion: Self.version, catalog: offline?.catalog ?? .bundled), link: link)
    } catch {
      replayRefusal = error as? ReplayRefusal
    }
  }

  func showReplay(_ replay: SoloReplay, link: URL?) {
    replay.emotes = replayEmotes()
    replayPlace = ReplayPlace(screen: screen, link: link)
    feedback.silence()
    feedback.attach(replay.board)
    self.replay = replay
    screen = .match
    refresh()
  }

  /// BACK TO THE PITCH: where it was opened, and what the pitch heard meanwhile.
  func closeReplay() {
    guard let place = replayPlace else { return dropReplay() }
    dropReplay()
    screen = place.screen
    refresh()
    online?.changed?()
  }

  /// The replay's board goes; the screen is the caller's to choose.
  func dropReplay() {
    guard let replay else { return }
    feedback.silence()
    replay.close()
    self.replay = nil
    replayPlace = nil
  }

  /// The screens a replay stays open under, its own and what its MENU opens; any other
  /// (a link, a notification, HOME) ends it.
  func leaveReplay() {
    switch screen {
    case .match, .menu, .sheet, .settings, .howTo: return
    default: dropReplay()
    }
  }

  /// A REPLAY control's action, any engine error reported as the app's others are.
  func replayRun(_ body: (SoloReplay) throws -> Void) {
    guard let replay else { return }
    perform { try body(replay) }
  }
}

/// Why a match does not play again (the web's notice card): its title and one sentence. OK
/// leaves what was up as it was.
struct ReplayNotice: ViewModifier {
  let model: GameModel
  /// This view is the one in front.
  let shows: Bool
  func body(content: Content) -> some View {
    content
      .overlay {
        if shows, model.replayLoading {
          ProgressView().padding(16).background(.regularMaterial, in: Capsule())
            .accessibilityIdentifier("replay-loading")
        }
      }
      .alert(
        model.replayRefusal?.title ?? "",
        isPresented: Binding(
          get: { shows && model.replayRefusal != nil && model.error == nil },
          set: { if !$0 { model.replayRefusal = nil } })
      ) {
        Button("OK") { model.replayRefusal = nil }
      } message: {
        Text(model.replayRefusal?.text ?? "")
      }
  }
}

/// A Kubb replay's bar, with the view it is watched in.
struct MatchReplay: View {
  @Bindable var model: GameModel
  let replay: SoloReplay
  /// `PitchSession.wideOn`, which nothing observes.
  let wide: Bool
  var body: some View {
    ReplayBar(
      replay: replay,
      // a window too small for the wide view shows the thrower's: no switch
      view: model.watchWide && !wide ? nil : (wide, { model.watchWide.toggle(); model.refresh() }),
      run: { model.perform($0) }, close: model.closeReplay)
  }
}

/// The web's replay bar at the foot, centred: REPLAY, the count and the match's tag, then
/// BACK, PAUSE or PLAY, NEXT THROW, the speeds, the view, SHEET and BACK TO THE PITCH,
/// wrapping where the width runs out; the score sheet at the right, open from 900 points.
struct ReplayBar: View {
  let replay: SoloReplay
  /// The view shown (wide or the thrower's) and its switch; nil where there is none.
  var view: (wide: Bool, change: () -> Void)?
  /// It has a score sheet: Kubb's.
  var sheet = true
  let run: (() throws -> Void) -> Void
  let close: () -> Void
  @Environment(\.screenGeometry) private var screen
  /// SHEET was pressed: open or closed since.
  @State private var asked: Bool?
  @State private var barHeight: CGFloat = 0
  /// The web's `replayTune.sheetWide`.
  static let sheetWide: CGFloat = 900

  private var sheetOpen: Bool { sheet && (asked ?? (screen.size.width >= Self.sheetWide)) }

  var body: some View {
    let safe = screen.safe
    ZStack {
      Color.clear.allowsHitTesting(false)
      if sheetOpen {
        ReplaySheet(replay: replay)
          // (across the screen on a phone, the web's rule at 420 px)
          .frame(width: screen.size.width <= 420 ? screen.size.width - safe.left - safe.right - 24 : min(300, screen.size.width * 0.32))
          .frame(maxHeight: max(80, screen.size.height - safe.top - 64 - safe.bottom - barHeight - 24), alignment: .top)
          .padding(.top, safe.top + 64).padding(.trailing, safe.right + 12)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
      }
      bar
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
        .padding(.leading, safe.left + 12).padding(.trailing, safe.right + 12)
        .padding(.bottom, safe.bottom + 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
    .ignoresSafeArea()
  }

  private var bar: some View {
    ViewThatFits(in: .horizontal) {
      VStack(alignment: .leading, spacing: 6) {
        head
        HStack(spacing: 6) { controls }
      }
      .fixedSize()
      .modifier(Plate(inset: 10))
      VStack(alignment: .leading, spacing: 6) {
        head
        FlowRow(spacing: 6) { controls }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .modifier(Plate(inset: 10))
    }
    .dynamicTypeSize(.xSmall ... .accessibility1)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("replay-bar")
  }

  @ViewBuilder private var head: some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      Text(gameText("REPLAY")).font(displayFont(18))
      Text(replay.info.count).font(bodyFont(14, .heavy)).monospacedDigit().tracking(0.7)
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityIdentifier("replay-count")
      if let tag = replay.kept?.tag { TagLine(tag: tag, id: "replay-tag") }
    }
    if replay.info.differs {
      Text(SoloReplay.differs).font(bodyFont(14, .bold)).fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("replay-differs")
    }
  }

  @ViewBuilder private var controls: some View {
    Button(gameText("BACK")) { run { try replay.back() } }
      .accessibilityIdentifier("replay-back")
      .accessibilityHint(gameText("The start of the previous turn"))
      .buttonStyle(WoodButton())
    Button(replay.playing ? gameText("PAUSE") : gameText("PLAY")) { run { try replay.toggle() } }
      .accessibilityIdentifier("replay-play")
      .buttonStyle(WoodButton())
    Button(gameText("NEXT THROW")) { run { try replay.nextThrow() } }
      .accessibilityIdentifier("replay-next")
      .buttonStyle(WoodButton())
    HStack(spacing: 4) {
      ForEach(SoloReplay.Tune.speeds, id: \.self) { x in
        Button("\(Int(x))X") { replay.setSpeed(x) }
          .buttonStyle(SpeedStyle(on: replay.speed == x))
          .accessibilityLabel(gameText("Speed \(Int(x)) times"))
          .accessibilityAddTraits(replay.speed == x ? .isSelected : [])
          .accessibilityIdentifier("replay-speed-\(Int(x))")
      }
    }
    if let view {
      Button(view.wide ? gameText("THROWER'S VIEW") : gameText("WIDE VIEW"), action: view.change)
        .accessibilityIdentifier("replay-view")
        .buttonStyle(WoodButton())
    }
    if sheet {
      Button(gameText("SHEET")) { asked = !sheetOpen }
        .accessibilityIdentifier("replay-sheet-toggle")
        .buttonStyle(WoodButton())
    }
    Button(gameText("BACK TO THE PITCH"), action: close)
      .accessibilityIdentifier("replay-close")
      .buttonStyle(WoodButton())
  }

  /// A speed, filled with ink while it is the one played at.
  private struct SpeedStyle: GameButtonStyle {
    let on: Bool
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
      configuration.label.font(.custom("LondrinaSolid-Black", size: 20, relativeTo: .headline))
        .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
        .lineLimit(1).fixedSize().frame(minHeight: TW.touch - 8).padding(.horizontal, 12)
        .modifier(Plate(fill: on ? .woodInk : .woodPaper, inset: 4))
        .offset(y: configuration.isPressed ? 2 : 0)
    }
  }
}

/// The score sheet beside a replay, kept at its newest line.
private struct ReplaySheet: View {
  let replay: SoloReplay
  var body: some View {
    // read again as each action plays
    let _ = (replay.info, replay.revision)
    let text = ((try? replay.board.sheet().shown) ?? []).joined(separator: "\n")
    VStack(alignment: .leading, spacing: 6) {
      Text(gameText("SCORE SHEET")).labelStyle()
      FitHeight {
        ScrollView {
          Text(verbatim: text).font(.system(size: 14, weight: .medium, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("replay-sheet")
        }
        .defaultScrollAnchor(.bottom)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .modifier(Plate(inset: 10))
    .accessibilityElement(children: .contain)
    .accessibilityLabel(gameText("The score sheet"))
  }
}

/// The end of a replay (the web's winner card, src/ui/cards.js `winner`): the result as the
/// match ended, REPLAY AGAIN first.
struct ReplayEndCard: View {
  let model: GameModel, replay: SoloReplay, need: MatchNeed, winner: MatchNeed.Winner

  private func named(_ name: String) -> String { SeatWords.shown(name, level: replay.botLevel) }

  var body: some View {
    CardScreen(width: 400) {
      VStack(alignment: .leading, spacing: 10) {
        Text(EndWords.kicker(need)).labelStyle().foregroundStyle(Color.woodMuted)
        Text(EndWords.wins(named(winner.winnerName))).cardTitle(40).accessibilityIdentifier("replay-title")
        Text(EndWords.how(need.how ?? "")).font(bodyFont(17))
        Text(verbatim: EndWords.stats(winner)).font(bodyFont(16, .heavy))
        ForEach(Array((winner.players ?? []).enumerated()), id: \.offset) { _, p in
          Text(gameText("\(named(p.name)): \(p.hits) of \(p.thrown) batons")).font(bodyFont(15))
        }
        if replay.info.differs {
          Text(SoloReplay.differs).font(bodyFont(16)).foregroundStyle(Color.woodMuted)
            .accessibilityIdentifier("replay-differs")
        }
      }
      .fixedSize(horizontal: false, vertical: true)
    } buttons: {
      VStack(spacing: 10) {
        Button { model.replayRun { try $0.load() } } label: {
          Text(gameText("REPLAY AGAIN")).font(displayFont(24)).frame(maxWidth: .infinity, minHeight: 60 - 2 * TW.line)
        }
        .buttonStyle(WoodButton(accent: true)).accessibilityIdentifier("replay-again")
        HStack(spacing: 10) {
          Button(action: model.showSheet) { Text(gameText("SCORE SHEET")).frame(maxWidth: .infinity) }
            .accessibilityIdentifier("replay-end-sheet")
          Button(action: model.closeReplay) { Text(gameText("BACK TO THE PITCH")).frame(maxWidth: .infinity) }
            .accessibilityIdentifier("replay-close")
        }
        .buttonStyle(WoodButton(side: 8)).lineLimit(1).minimumScaleFactor(0.7)
        if let link = model.replayPlace?.link {
          ShareLink(item: link) { Text(EndWords.share).frame(maxWidth: .infinity) }
            .buttonStyle(WoodButton()).accessibilityIdentifier("replay-share")
        }
        QuietButton(EndWords.home, action: model.home).accessibilityIdentifier("replay-home")
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("replay-end")
  }
}
