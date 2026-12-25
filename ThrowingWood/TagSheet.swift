import KubbPitch
import KubbRenderer
import SwiftUI

/// Find by tag (3.0; the web's src/ui/find-tag.js): a small field and FIND. It takes the
/// tag with or without "#", in any case; anything else says so here and asks nothing.
struct FindTagForm: View {
  var value = ""
  let go: (String) -> Void
  @State private var text = ""
  @State private var bad = false
  @FocusState private var focused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(TagWords.findLabel).labelStyle().accessibilityHidden(true)
      HStack(spacing: 10) {
        TextField(TagWords.findPlaceholder, text: $text, prompt: fieldPrompt(TagWords.findPlaceholder))
          .font(bodyFont(17))
          .textInputAutocapitalization(.characters)
          .autocorrectionDisabled()
          .submitLabel(.search)
          .focused($focused)
          .onSubmit(find)
          .onChange(of: text) { bad = false }
          .padding(.horizontal, 12).frame(minHeight: TW.touch)
          .background(Color.woodField, in: RoundedRectangle(cornerRadius: 6))
          .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.woodInk, lineWidth: 3))
          .accessibilityLabel(TagWords.findLabel)
          .accessibilityIdentifier("find-tag-field")
        Button(TagWords.find, action: find).buttonStyle(WoodButton())
          .accessibilityIdentifier("find-tag-go")
      }
      // room for the button's shadow inside the card
      .padding(.trailing, 6)
      if bad {
        Text(TagWords.findBad).helperText().accessibilityIdentifier("find-tag-said")
      }
    }
    .onAppear { if text.isEmpty { text = value } }
  }

  private func find() {
    guard let tag = Tags.read(text) else {
      bad = true
      focused = true
      return
    }
    bad = false
    focused = false
    go(tag)
  }
}

/// What a tag names (3.0; the web's /t/<TAG>, src/ui/tag-page.js): a player opens as
/// their profile, a pitch as its card (JOIN only for an Open one), a game as who won, its
/// players by name and tag, the pitch it was played on, and WATCH while the replay is
/// kept. Nothing found is "Nothing has that tag." with Find by tag. A sheet over a match's
/// screens, or a page pushed over Pick a pitch (`page`, 3.0 polish).
struct TagSheet: View {
  @Bindable var model: GameModel
  let start: String
  /// Pushed as a page over Pick a pitch (3.0 polish): the page's back closes it, no DONE.
  var page = false
  let close: () -> Void

  private enum Stage: Equatable {
    case loading
    case said(String, again: Bool, find: Bool)
    case found(TagAnswer)
  }
  @State private var tag = ""
  @State private var stage = Stage.loading

  var body: some View {
    Group {
      switch stage {
      case .found(.player(let card)):
        PlayerPage(model: model, tag: card.tag ?? tag, given: card, whole: true, opensPitches: page, close: page ? nil : close)
      case .found(.pitch(let p, let join)):
        PitchCardSheet(model: model, code: p.code, given: p, joinCode: join, page: page, close: close)
      default:
        own
      }
    }
    .task(id: tag) { await load() }
    .onAppear { if tag.isEmpty { tag = start } }
  }

  private var own: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          if case .found(.game) = stage { Text(TagWords.kicker["game"] ?? "").labelStyle() }
          Spacer()
          if !page { QuietButton(PitchCardWords.done, action: close).accessibilityIdentifier("tag-page-done") }
        }
        switch stage {
        case .loading:
          Text(TagWords.loading).helperText()
        case .said(let words, let again, let find):
          Text(words).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("tag-page-said")
          if again {
            Button { Task { await load() } } label: { Text(TagWords.tryAgain) }.buttonStyle(WoodButton())
              .accessibilityIdentifier("tag-page-again")
          }
          if find { FindTagForm(value: tag) { tag = $0 } }
        case .found(.game(let g)):
          game(g)
        case .found:
          EmptyView()
        }
      }
      .padding(.horizontal, 18).padding(.top, 24).padding(.bottom, 18)
      .frame(maxWidth: 520, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) { foot }
    .background(Color.woodPaper)
    .presentationBackground(Color.woodPaper)  // the whole sheet, wider than its column on an iPad
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
    .presentationCornerRadius(20)
    .accessibilityIdentifier("tag-page")
  }

  @ViewBuilder private func game(_ g: TagGame) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(TagGameWords.result(g)).font(displayFont(28, relativeTo: .title)).foregroundStyle(Color.woodInk)
        .lineLimit(2).minimumScaleFactor(0.6)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("tag-page-name")
      Text(TagWords.line(g)).font(bodyFont(15))
    }
    .accessibilityElement(children: .combine)
    TagLine(tag: g.tag, id: "tag-page-tag")
    Rule()
    Text(TagWords.players).labelStyle()
    VStack(alignment: .leading, spacing: 0) {
      ForEach(Array(g.players.enumerated()), id: \.offset) { n, s in
        HStack(alignment: .firstTextBaseline, spacing: 10) {
          VStack(alignment: .leading, spacing: 0) {
            Text(TagGameWords.seat(s, level: g.botLevel)).font(bodyFont(16, .bold))
            TagLine(tag: s.bot ? nil : s.tag, id: "tag-page-player-tag")
          }
          Spacer(minLength: 4)
          if let note = TagGameWords.note(s, in: g) {
            Text(note).font(bodyFont(14)).foregroundStyle(Color.woodMuted)
          }
        }
        .padding(.vertical, 6)
        .hairlineRow(last: n == g.players.count - 1)
      }
    }
    .accessibilityIdentifier("tag-page-players")
    Rule()
    Text(TagWords.playedOn).labelStyle()
    if let pitch = g.pitch {
      let name = pitch.name ?? pitch.tag ?? YourPitchesWords.aPitch
      VStack(alignment: .leading, spacing: 0) {
        if let t = pitch.tag {
          // the pitch's own tag opens its card here
          Button { tag = t } label: {
            Text(name).font(bodyFont(16, .bold)).underline()
              .frame(minHeight: TW.touch, alignment: .leading).contentShape(Rectangle())
          }
          .buttonStyle(.gamePlain).foregroundStyle(Color.woodInk)
          .accessibilityIdentifier("tag-page-pitch")
        } else {
          Text(name).font(bodyFont(16, .bold))
        }
        TagLine(tag: pitch.name == nil ? nil : pitch.tag, id: "tag-page-pitch-tag")
      }
    } else {
      Text(TagWords.sharedMatch).helperText()
    }
  }

  @ViewBuilder private var foot: some View {
    if case .found(.game(let g)) = stage {
      HStack(spacing: 12) {
        if let kept = g.kept {
          Spacer(minLength: 0)
          Button { model.openKept(kept, link: Tags.link(g.tag)) } label: { Text(TagWords.watch).frame(minWidth: 120) }
            .buttonStyle(WoodButton(accent: true))
            .accessibilityIdentifier("tag-page-watch")
        } else {
          Text(TagWords.expired).helperText().accessibilityIdentifier("tag-page-watch-said")
          Spacer(minLength: 0)
        }
      }
      .padding(.horizontal, 18).padding(.vertical, 10)
      .frame(maxWidth: 520)
      .frame(maxWidth: .infinity)
      .background(alignment: .top) {
        Color.woodPaper.ignoresSafeArea(edges: .bottom).overlay(alignment: .top) { Rule() }
      }
    }
  }

  private func load() async {
    guard !tag.isEmpty else { return }
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = TagReview.answer(tag) {
        stage = review
        return
      }
    #endif
    guard model.account.isOn else {
      stage = .said(TagWords.off, again: false, find: false)
      return
    }
    guard Tags.read(tag) != nil else {
      stage = .said(TagWords.bad, again: false, find: true)
      return
    }
    stage = .loading
    switch await model.account.api.lookUpTag(tag) {
    case .found(let a): stage = .found(a)
    case .none: stage = .said(TagWords.none, again: false, find: true)
    case .slow: stage = .said(TagWords.slow, again: false, find: false)
    case .off: stage = .said(TagWords.off, again: false, find: false)
    case .failed: stage = .said(TagWords.failed, again: true, find: false)
    }
  }

  #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
    /// The review pictures' answers (TAG_REVIEW game, nothing), invented: no api asked.
    private enum TagReview {
      static func answer(_ tag: String) -> Stage? {
        if let card = PlayerPageReview.card(tag) { return .found(.player(card)) }
        guard let mode = ProcessInfo.processInfo.environment["TAG_REVIEW"] else { return nil }
        if mode == "nothing" { return .said(TagWords.none, again: false, find: true) }
        let text = ##"{"kind":"game","game":{"tag":"#G4MEZ7WX","n":3,"at":1765400000000,"pitch":{"tag":"#PK7MPQ2R","name":"Kelp Cove"},"result":{"winner":"A","turn":14,"computer":{"level":"club"},"teams":{"A":"Brave Birch","B":"Computer"}},"players":[{"side":"A","name":"Brave Birch","tag":"#B4CDF6GH"},{"side":"A","name":"Salty Moss","tag":"#M4RS8BTQ"},{"side":"B","name":"Computer","bot":true}]},"replay":{"v":1}}"##
        return (try? JSONNode.parse(text)).flatMap(TagAnswer.read).map(Stage.found)
      }
    }
  #endif
}
