#if DEBUG && (os(iOS) || os(tvOS))
import GameController
import KubbPitch
import SwiftUI
import UIKit

/// A separate local launch route until services can announce and verify 4.1.
/// It has no pitch socket, identity, payment or replay upload path.
public struct DevelopmentGameView: View {
  @State private var shell: HandShell
  @State private var mode = HandGame.Mode.kubb
  @State private var bot = "beginner"
  @State private var innings = 6
  @State private var level: String
  @Environment(\.scenePhase) private var phase
  @Environment(\.accessibilityReduceMotion) private var reduced

  public init(lag: TimeInterval = 0) {
    let model = HandShell(lag: lag)
    _shell = State(initialValue: model)
    _level = State(initialValue: model.game?.level ?? "easy")
  }

  public var body: some View {
    ZStack {
      if let game = shell.game {
        HandPitch(shell: shell, game: game)
          .ignoresSafeArea()
          .allowsHitTesting(shell.live && !shell.paused)
        if shell.live {
          if shell.paused { pause(game) }
          else { play(game) }
        } else {
          setup(game)
        }
      } else {
        Text(gameText("This game needs a newer version of Throwing Wood."))
      }
    }
    .onChange(of: shell.language.effective, initial: true) { _, chosen in
      ScreenWords.shared.use(chosen)
      shell.words = shell.language.words
      shell.refresh()
    }
    .onChange(of: phase, initial: true) { _, phase in
      if phase == .active { shell.language.systemChanged() }
      else if shell.live { shell.pause() }
    }
    .onChange(of: reduced, initial: true) { _, value in shell.game?.board.reduceMotion = value }
    .alert(gameText("Error"), isPresented: $shell.failed) {
      Button("OK") {}
    } message: { Text(gameText("The game could not be opened or saved. Try again.")) }
    #if os(tvOS)
    .onExitCommand { if shell.live { shell.paused ? shell.resume() : shell.pause() } }
    .onPlayPauseCommand {
      guard shell.info.lesson && shell.info.canThrow && !shell.paused else { return }
      shell.run { try shell.game?.finishLesson() }
    }
    #endif
  }

  private var title: String {
    switch mode {
    case .kubb: "Kubb"
    case .baseball: "Baseball Kubb"
    case .practice: gameText("Practice")
    }
  }

  private func setup(_ game: HandGame) -> some View {
    let saved = mode != .practice && ((try? game.save(mode).holdsUnfinished()) == true)
    return HandCard {
      HStack {
        Text("Throwing Wood").font(.custom("LondrinaSolid-Black", size: 36, relativeTo: .title))
        Spacer()
        Text(game.board.versionLabel.text).font(.caption).foregroundStyle(.secondary)
      }
      HStack {
        ForEach(HandGame.Mode.allCases, id: \.self) { choice in
          Button {
            mode = choice
          } label: {
            Text(choice == .practice ? gameText("Practice") : choice == .baseball ? "Baseball Kubb" : "Kubb")
          }
          .buttonStyle(HandButton(active: mode == choice))
          .accessibilityIdentifier("hand.mode." + choice.rawValue)
          .accessibilityAddTraits(mode == choice ? .isSelected : [])
        }
      }
      if mode == .baseball {
        Text(gameText("Each baseline kubb scores a run. Field kubbs score no runs."))
          .font(.subheadline)
      }
      if !saved {
        if mode == .baseball {
          option(gameText("Innings"), id: "innings", values: Array(6...9), selected: $innings) { String($0) }
        }
        if mode != .practice {
          option(gameText("Bot level"), id: "bot", values: game.board.options.levels, selected: $bot) {
            switch $0 {
            case "beginner": gameText("Beginner")
            case "pro": gameText("Pro")
            default: gameText("Club")
            }
          }
        }
        option(gameText("Throw"), id: "throw", values: ThrowChoice.choices.map(\.id), selected: $level) { id in
          ThrowChoice.choices.first { $0.id == id }?.name ?? id
        }
      }
      Button(saved ? gameText("Resume") + " · " + title : gameText("Play") + " · " + title) {
        shell.run {
          if saved { try game.resume(mode) }
          else {
            game.defaults.set(level, forKey: HandGame.levelKey)
            let name: String = try game.board.names.roll(NameKind.player)?.text ?? Names.playerDefault(1)
            try game.begin(.init(mode: mode, name: name, level: level, computer: bot, innings: innings))
          }
        }
      }
      .buttonStyle(HandButton(active: true))
      .accessibilityIdentifier(saved ? "hand.resume" : "hand.start")
      Button(gameText("How to throw")) {
        shell.run { try game.begin(.init(mode: .practice, level: level), guide: true) }
      }
      .buttonStyle(HandButton())
      .accessibilityIdentifier("hand.lesson")
      Button(shell.words.languageTitle + " · " + shell.words.languageName(shell.language.selection)) {
        let choices = GameLanguage.choices
        let old = choices.firstIndex(of: shell.language.selection) ?? 0
        shell.language.select(choices[(old + 1) % choices.count])
      }
      .buttonStyle(HandButton())
    }
  }

  private func option<T: Hashable>(
    _ label: String, id: String, values: [T], selected: Binding<T>, title: @escaping (T) -> String
  ) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(label).font(.subheadline.bold())
      HStack {
        ForEach(values, id: \.self) { value in
          Button(title(value)) { selected.wrappedValue = value }
            .buttonStyle(HandButton(active: selected.wrappedValue == value))
            .accessibilityIdentifier("hand." + id + "." + String(describing: value))
            .accessibilityAddTraits(selected.wrappedValue == value ? .isSelected : [])
        }
      }
    }
  }

  private func pause(_ game: HandGame) -> some View {
    HandCard {
      Text(title).font(.title.bold())
      Button(gameText("Continue")) { shell.resume() }.buttonStyle(HandButton(active: true))
      #if os(tvOS)
      if game.lesson == .repeatField {
        Button(shell.words.message("timedHand.again")) {
          shell.run { try game.guideAgain(); shell.resume() }
        }.buttonStyle(HandButton())
      }
      #endif
      Button(gameText("Close")) { shell.run { try game.close() } }
        .buttonStyle(HandButton()).accessibilityIdentifier("hand.close")
      if game.board.need != nil && game.board.need?.kind != "over" {
        Button(gameText("RESIGN")) {
          shell.run { try game.board.resign(); shell.resume() }
        }.buttonStyle(HandButton())
      }
    }
  }

  private func play(_ game: HandGame) -> some View {
    let info = shell.info
    return ZStack {
      VStack(spacing: 4) {
        HStack(alignment: .top, spacing: 8) {
          VStack(alignment: .leading, spacing: 3) {
            Text(info.title).font(.headline)
            if let detail = info.detail { Text(detail).font(.subheadline) }
          }
          .foregroundStyle(.white)
          .padding(10)
          .background(.black.opacity(0.74), in: RoundedRectangle(cornerRadius: 8))
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("hand.status")
          .allowsHitTesting(false)
          Spacer()
          Button { shell.pause() } label: {
            #if os(tvOS)
            Image(systemName: "chevron.backward.circle")
            #else
            Image(systemName: "pause.fill")
            #endif
          }
            .buttonStyle(HandButton())
            .frame(width: 56)
            .accessibilityLabel(gameText("Menu"))
            .accessibilityIdentifier("hand.menu")
        }
        Spacer()
        if !info.swinging {
          HStack(spacing: 6) {
            if info.lesson && info.canThrow {
              #if os(tvOS)
              Label(shell.words.message("timedHand.skip"), systemImage: "playpause.fill")
                .padding(8).background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(.white)
              #else
              Button(shell.words.message("timedHand.skip")) { shell.run { try game.finishLesson() } }
                .frame(maxWidth: 150)
                .accessibilityIdentifier("hand.skipLesson")
              if game.fumbles >= 2 && game.lesson == .repeatField {
                Button(shell.words.message("timedHand.again")) { shell.run { try game.guideAgain() } }
              }
              #endif
            } else if info.bot {
              Button(CpuSpeed.label(game.board.cpuSpeed)) {
                game.board.cpuSpeed = CpuSpeed.next(after: game.board.cpuSpeed)
                CpuSpeed.keep(game.board.cpuSpeed, in: game.defaults)
                shell.refresh()
              }
              Button(gameText("SKIP")) { shell.run { try game.board.skipComputer() } }
                .accessibilityIdentifier("hand.skipBot")
            } else if info.raising {
              Button(gameText("AUTO ALL")) { game.board.raiseRest() }
            } else if info.punish {
              Button(gameText("PLACE")) { shell.run { try game.board.placePunishment() } }
            } else if info.canThrow {
              Button { shell.run { try game.step(-1, size: shell.size) } } label: {
                Image(systemName: "chevron.left")
              }.accessibilityLabel(gameText("Aim left"))
              Button { shell.run { try game.step(1, size: shell.size) } } label: {
                Image(systemName: "chevron.right")
              }.accessibilityLabel(gameText("Aim right"))
            }
            Spacer(minLength: info.canThrow ? 146 : 0)
          }
          .buttonStyle(HandButton())
          .frame(maxWidth: 520)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      .padding(10)
      #if os(tvOS)
      // While throwing, Select belongs to the board. Menu opens the pause
      // card, and Play/Pause skips either stage of the lesson.
      .disabled(info.canThrow)
      #endif
      if info.canThrow {
        let button = ThrowHud.button
        Color.clear.frame(width: button.width, height: button.height)
          .accessibilityElement()
          .accessibilityLabel(shell.words.button(info.step))
          .accessibilityHint(info.hint)
          .accessibilityIdentifier("hand.board")
          .accessibilityAddTraits(.isButton)
          .accessibilityAction {
            shell.run { try game.down(.enter, at: CACurrentMediaTime()); game.up(.enter) }
          }
          .allowsHitTesting(false)
          .padding(.trailing, button.edge)
          .padding(.bottom, button.foot)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
      }
      if info.choose || info.over {
        HandCard {
          if info.choose {
            Text(gameText("You won the opening throw. Choose when to bat.")).font(.headline)
            Button(gameText("Bat first")) { shell.run { try game.bat(first: true) } }
              .buttonStyle(HandButton(active: true))
              .accessibilityIdentifier("hand.batFirst")
            Button(gameText("Bat last")) { shell.run { try game.bat(first: false) } }
              .buttonStyle(HandButton())
              .accessibilityIdentifier("hand.batLast")
          } else {
            Text(info.title).font(.title.bold())
            if let detail = info.detail { Text(detail) }
            Button(gameText("Home")) { shell.run { try game.close() } }.buttonStyle(HandButton(active: true))
          }
        }
      }
    }
  }
}

private struct HandCard<Content: View>: View {
  @ViewBuilder let content: Content
  var body: some View {
    ZStack {
      Color.black.opacity(0.20).ignoresSafeArea()
      ScrollView {
        VStack(alignment: .leading, spacing: 13) { content }
          .foregroundStyle(.black)
          .padding(18)
          .background(RoundedRectangle(cornerRadius: 10).fill(handPaper)
            .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: 4))
          .overlay(RoundedRectangle(cornerRadius: 10).stroke(.black, lineWidth: 3))
          .frame(maxWidth: 610)
          .padding(14)
          .frame(maxWidth: .infinity)
      }
      .defaultScrollAnchor(.center, for: .alignment)
    }
  }
}

private var handPaper: Color { Color(red: 0.99, green: 0.97, blue: 0.91) }
private struct HandButton: ButtonStyle {
  var active = false
  @Environment(\.isFocused) private var focused
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.custom("LondrinaSolid-Black", size: 21, relativeTo: .headline))
      .multilineTextAlignment(.center)
      .minimumScaleFactor(0.78)
      .foregroundStyle(.black)
      .padding(.horizontal, 6)
      .frame(maxWidth: .infinity, minHeight: 48)
      .background(active ? Color(red: 1, green: 0.76, blue: 0.12) : handPaper,
                  in: RoundedRectangle(cornerRadius: 6))
      .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black, lineWidth: 2.5))
      .background(RoundedRectangle(cornerRadius: 6).fill(.black).offset(y: configuration.isPressed ? 0 : 2))
      .offset(y: configuration.isPressed ? 2 : 0)
      .scaleEffect(focused ? 1.08 : 1)
      .overlay(RoundedRectangle(cornerRadius: 7).stroke(.blue, lineWidth: focused ? 4 : 0))
      .contentShape(Rectangle())
  }
}

private struct HandInfo: Equatable {
  var title = "", detail: String?
  var step: HandThrow.Step = .throw
  var hint = ""
  var live = false, canThrow = false, swinging = false, lesson = false
  var bot = false, raising = false, punish = false, choose = false, over = false
  var speed = 1, misses = 0
}

@MainActor @Observable private final class HandShell {
  let game: HandGame?
  let language: LanguageSettings
  var words: HandWords
  var info = HandInfo()
  var failed = false
  var paused = false
  var live: Bool { info.live }
  @ObservationIgnored var size = CGSize.zero

  init(lag: TimeInterval) {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    let api = AccountAPI(base: URL(string: "http://127.0.0.1")!, appVersion: version, session: MemoryAccountSession())
    let test = ProcessInfo.processInfo.environment["TW4_TEST_GAME"].flatMap(UUID.init(uuidString:))?.uuidString
    let defaults = test.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    language = LanguageSettings(api: api, defaults: defaults)
    words = language.words
    #if os(tvOS)
    let root = URL.cachesDirectory
    #else
    let root = URL.applicationSupportDirectory
    #endif
    game = try? HandGame(appVersion: version, defaults: defaults,
                         directory: root.appending(path: test ?? "development-solo"), lag: lag)
  }

  func pause() {
    paused = true
    run { try game?.pause() }
  }

  func resume() { paused = false; refresh() }

  func run(_ operation: () throws -> Void) {
    do { try operation() }
    catch {
      try? game?.interrupt()
      failed = true
      paused = game?.active == true
    }
    refresh()
  }

  func refresh() {
    guard let game else { return }
    let board = game.board
    if !game.active { paused = false }
    var state = HandInfo()
    state.live = game.active
    state.swinging = game.swinging
    state.canThrow = game.canThrow
    state.step = game.hand?.step ?? .throw
    state.hint = game.cue(at: CACurrentMediaTime(), words: words) ?? ""
    state.lesson = game.lesson != nil
    state.over = !board.playing && board.need?.kind == "over"
    state.choose = game.choosing
    state.bot = board.computerTurn
    state.speed = board.cpuSpeed
    state.misses = game.fumbles
    state.raising = !board.playing && board.raiseIsOurs
    state.punish = !board.playing && board.need?.kind == "punish"
    if state.lesson {
      state.title = words.message(game.lesson == .guided ? "timedHand.guided" : "timedHand.field")
      state.detail = game.lesson == .guided ? words.message("timedHand.field") : nil
    } else if state.over {
      state.title = board.need?.winner?.winner == "A" ? gameText("You won") : gameText("You lost")
      if let score = game.score { state.detail = words.finalScore(a: score.line["A"]?.R ?? 0, b: score.line["B"]?.R ?? 0) }
    } else if board.need?.kind == "togo" {
      state.title = gameText("Your throw to go: at the king")
      if let score = game.score {
        state.detail = "Baseball Kubb · " + ScreenWords.shared.label("\(score.innings) innings") + " · 0–0"
      } else { state.detail = "Kubb" }
    } else if let score = game.score {
      let a = score.line["A"]?.R ?? 0, b = score.line["B"]?.R ?? 0
      let half = score.half == "top" ? gameText("Top") : gameText("Bottom")
      state.title = "\(half) \(score.inning)/\(score.innings)  ·  \(gameText("You")) \(a) – \(b) \(gameText("Bot"))"
      let unit = gameText(score.unlimited != true && score.batonsLeft == 1 ? "baton" : "batons")
      state.detail = (state.bot ? gameText("Bot throws") : gameText("Your throw")) + " · "
        + (score.unlimited == true ? "∞" : String(score.batonsLeft)) + " " + unit
        + " · " + gameText("Strikes") + " \(score.strikes)/3"
      if score.unlimited == true { state.detail! += "\n" + gameText("The last inning never runs dry: batons keep coming until three strikes.") }
    } else if board.need == nil {
      state.title = gameText("Practice")
    } else {
      state.title = state.bot ? gameText("Bot throws") : gameText("Your throw")
      if board.need?.setup?.kingShot == true { state.detail = gameText("The king shot") }
      else if board.projectile == "kubb" { state.detail = gameText("Throw the kubb into their half") }
      else { state.detail = HeaderWords.aimsAt(board.railAt) }
    }
    if state != info { info = state }
  }
}

private struct HandPitch: UIViewRepresentable {
  let shell: HandShell
  let game: HandGame
  func makeUIView(context: Context) -> HandBoard { HandBoard(shell: shell, game: game) }
  func updateUIView(_ view: HandBoard, context: Context) {
    view.update(running: shell.live && !shell.paused)
  }
  static func dismantleUIView(_ view: HandBoard, coordinator: ()) { view.stop() }
}

/// The picture samples the hand without moving it. Only original touch,
/// pointer, key and gamepad events can make an engine input.
@MainActor private final class HandBoard: UIView {
  let shell: HandShell
  let game: HandGame
  private var display: CADisplayLink?
  private var last: TimeInterval?
  private var running = false
  private var aiming: UITouch?
  private var throwing: UITouch?
  private var pad: GCController?
  private var voiceCue: String?
  private var safe: ScreenInsets {
    ScreenInsets(top: safeAreaInsets.top, left: safeAreaInsets.left, bottom: safeAreaInsets.bottom, right: safeAreaInsets.right)
  }
  private var button: CGRect { ThrowHud.throwButton(size: bounds.size, safe: safe) }
  private var board: PitchSession { game.board }

  init(shell: HandShell, game: HandGame) {
    self.shell = shell
    self.game = game
    super.init(frame: .zero)
    #if !os(tvOS)
    isMultipleTouchEnabled = true
    #endif
    backgroundColor = .black
    isAccessibilityElement = false
    NotificationCenter.default.addObserver(self, selector: #selector(padsChanged), name: .GCControllerDidConnect, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(padsChanged), name: .GCControllerDidDisconnect, object: nil)
  }

  required init?(coder: NSCoder) { nil }
  override var canBecomeFirstResponder: Bool { running }
  #if os(tvOS)
  override var canBecomeFocused: Bool { running && game.canThrow }
  #endif

  func update(running: Bool) {
    setNeedsDisplay()
    #if os(tvOS)
    if running && game.canThrow && !isFocused { setNeedsFocusUpdate() }
    #endif
    guard running != self.running else { return }
    self.running = running
    last = nil
    if running {
      let link = CADisplayLink(target: self, selector: #selector(drawTick(_:)))
      display = link
      link.add(to: .main, forMode: .common)
      becomeFirstResponder()
      padsChanged()
    } else {
      stop()
    }
  }
  func stop() {
    display?.invalidate()
    display = nil
    throwing = nil
    aiming = nil
    resignFirstResponder()
    clearPad()
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    shell.size = bounds.size
    setNeedsDisplay()
  }
  @objc private func drawTick(_ link: CADisplayLink) {
    let now = link.timestamp
    let delta = now - (last ?? now - 1.0 / 60)
    last = now
    guard running && !shell.paused else { return }
    shell.run { try game.tick(dt: delta, at: now) }
    setNeedsDisplay()
  }

  override func draw(_ rect: CGRect) {
    guard let c = UIGraphicsGetCurrentContext() else { return }
    let now = CACurrentMediaTime()
    PitchRenderer.draw(in: c, size: bounds.size, camera: board.shownCamera, scene: board.scene,
                       effects: board.effects, time: board.lookTime, reduced: board.reduceMotion, scenery: true)
    guard running && game.canThrow else { return }
    let words = shell.words
    let picture = game.hand?.frame(at: now)
    let box = HandOverlay.bounds(size: bounds.size, safe: safe)
    HandOverlay.draw(in: c, bounds: box, frame: picture, piece: board.projectile == "kubb" ? .kubb : .baton,
                     words: words, reduceMotion: board.reduceMotion)
    let label = words.button(game.hand?.step ?? .throw)
    let hint = game.cue(at: now, words: words)
    if UIAccessibility.isVoiceOverRunning, hint != voiceCue, let hint {
      UIAccessibility.post(notification: .announcement, argument: hint)
    }
    voiceCue = hint
    let tip = picture == nil ? board.result?.headline ?? hint : hint
    if let tip {
      let beside = picture != nil && button.minX - safe.left > 160
      let maxWidth = beside ? min(440, button.minX - safe.left - 20) : min(bounds.width - safe.left - safe.right - 26, 440)
      let font = UIFont.systemFont(ofSize: 16, weight: .semibold)
      let paragraph = NSMutableParagraphStyle()
      paragraph.alignment = .center
      let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white, .paragraphStyle: paragraph]
      let size = (tip as NSString).boundingRect(with: CGSize(width: maxWidth - 22, height: 80),
        options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil).integral.size
      let width = min(maxWidth, size.width + 22)
      let x = beside ? button.minX - width - 10 : (bounds.width - width) / 2
      let y = beside ? button.midY - size.height / 2 - 7 : button.minY - size.height - 24
      let area = CGRect(x: x, y: y, width: width, height: size.height + 14)
      UIColor.black.withAlphaComponent(0.9).setFill()
      UIBezierPath(roundedRect: area, cornerRadius: 8).fill()
      (tip as NSString).draw(in: area.insetBy(dx: 9, dy: 6), withAttributes: attrs)
    }
    let shape = UIBezierPath(roundedRect: button, cornerRadius: 7)
    UIColor(red: 1, green: 0.79, blue: 0.12, alpha: 1).setFill()
    shape.fill()
    UIColor.black.setStroke()
    shape.lineWidth = 3
    shape.stroke()
    let font = UIFont(name: "LondrinaSolid-Black", size: 24) ?? .boldSystemFont(ofSize: 22)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
    let s = (label as NSString).size(withAttributes: attrs)
    (label as NSString).draw(at: CGPoint(x: button.midX - s.width / 2, y: button.midY - s.height / 2), withAttributes: attrs)
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    #if !os(tvOS)
    guard running, !shell.paused, touches.count == 1, throwing == nil, aiming == nil,
      let touch = touches.first else { cancel(); return }
    let p = touch.location(in: self)
    if game.swinging || button.insetBy(dx: -5, dy: -5).contains(p) {
      throwing = touch
      shell.run { try game.down(touch.type == .indirectPointer ? .primaryClick : .touch, at: touch.timestamp, onButton: true) }
    } else {
      aiming = touch
      shell.run {
        if board.need?.kind == "punish" { try board.movePunishment(to: p, size: bounds.size) }
        else { try game.aim(p, size: bounds.size) }
      }
    }
    #endif
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    if let aiming, touches.contains(aiming) {
      shell.run { try game.aim(aiming.location(in: self), size: bounds.size) }
    }
  }
  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    if let throwing, touches.contains(throwing) {
      game.up(throwing.type == .indirectPointer ? .primaryClick : .touch)
      self.throwing = nil
    }
    if let aiming, touches.contains(aiming) { self.aiming = nil }
  }
  private func cancel() {
    throwing = nil
    aiming = nil
    shell.run { try game.interrupt() }
  }
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { cancel() }
  override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) { cancel() }

  private func key(_ press: UIPress) -> HandThrow.Button? {
    switch press.key?.keyCode {
    case .keyboardSpacebar: return .space
    case .keyboardReturnOrEnter: return .enter
    case .keyboardLeftArrow, .keyboardRightArrow, .keyboardUpArrow, .keyboardDownArrow: return .remoteDirection
    default: break
    }
    if press.type == .select { return .remoteSelect }
    if press.type == .leftArrow || press.type == .rightArrow || press.type == .upArrow || press.type == .downArrow {
      return .remoteDirection
    }
    return nil
  }

  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    for press in presses {
      if press.key?.keyCode == .keyboardEscape || press.type == .menu { shell.pause(); continue }
      guard let button = key(press), game.canThrow else {
        super.pressesBegan([press], with: event)
        continue
      }
      shell.run {
        if button == .remoteDirection {
          let previous = press.type == .leftArrow || press.type == .upArrow
            || press.key?.keyCode == .keyboardLeftArrow || press.key?.keyCode == .keyboardUpArrow
          try game.direction(previous ? -1 : 1, at: press.timestamp, size: bounds.size)
        } else {
          try game.down(button, at: press.timestamp)
        }
      }
    }
  }

  override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    for press in presses {
      if let button = key(press) { game.up(button) }
      else { super.pressesEnded([press], with: event) }
    }
  }

  private func clearPad() {
    if let inputs = pad?.extendedGamepad {
      inputs.buttonA.pressedChangedHandler = nil
      inputs.rightTrigger.pressedChangedHandler = nil
      inputs.dpad.valueChangedHandler = nil
    }
    if pad != nil {
      game.up(.controllerA)
      game.up(.rightTrigger)
      game.up(.remoteDirection)
    }
    pad = nil
  }
  @objc private func padsChanged() {
    clearPad()
    guard running, let device = GCController.controllers().first(where: { $0.extendedGamepad != nil }),
      let inputs = device.extendedGamepad else { return }
    pad = device
    device.handlerQueue = .main
    func bind(_ control: GCControllerButtonInput, _ button: HandThrow.Button) {
      control.pressedChangedHandler = { [weak self, weak device] _, _, down in
        MainActor.assumeIsolated {
          guard let self, let device, self.pad === device, self.running, !self.shell.paused else { return }
          let time = device.physicalInputProfile.lastEventTimestamp
          if !down { self.game.up(button) }
          else { self.shell.run { try self.game.down(button, at: time) } }
        }
      }
    }
    bind(inputs.buttonA, .controllerA)
    bind(inputs.rightTrigger, .rightTrigger)
    inputs.dpad.valueChangedHandler = { [weak self, weak device] _, x, y in
      MainActor.assumeIsolated {
        guard let self, let device, self.pad === device, self.running, !self.shell.paused else { return }
        let time = device.physicalInputProfile.lastEventTimestamp
        let delta = abs(x) > 0.5 ? (x > 0 ? 1 : -1) : abs(y) > 0.5 ? (y > 0 ? -1 : 1) : 0
        self.shell.run { try self.game.direction(delta, at: time, size: self.bounds.size) }
      }
    }
  }
}
#endif
