import KubbPitch
import KubbRenderer
import SwiftUI

/// A dead link (the 3.0 polish's Join board, "A dead link"; the web's `goneCard`): a pitch
/// the pitch server closed (30 days with no game; `no-pitch`), one whose record faded (90
/// days, or its maker pulled up stakes; `faded`) or a Quick Pitch from yesterday says what
/// happened in one line and hands over a game: BACK, the pitch's scene faded, "This pitch
/// is gone.", the line, then the Backyard and the top two of the ranked list with PLAY and
/// JOIN, and PICK A PITCH. Its maker sees OPEN AGAIN as the go instead (`POST
/// pitch/<code>/open-again`, API.md "Opening it again").
struct GoneCard: View {
  let model: GameModel
  /// The dead pitch's code.
  let code: String
  /// The pitch server's word: closed (`no-pitch`), else faded.
  let closed: Bool
  /// The refusal's scene (a faded pitch's), when the engine takes it.
  let scene: String?
  @State private var record: PitchRecord?
  @State private var rows: [PitchRow] = []
  @State private var opening = false
  @State private var failed = false

  private var why: GoneWords.Why { closed ? .closed : record?.quick == true ? .quick : .faded }
  /// Its maker, signed in, on a faded pitch: OPEN AGAIN.
  private var mine: Bool { !closed && record?.mine == true && (model.account.signedIn || reviewing) }
  private var reviewing: Bool {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      model.reviewGone != nil
    #else
      false
    #endif
  }
  private var shownScene: String {
    let id = scene ?? record?.scene ?? "day"
    return SceneWords.info[id] != nil ? id : "day"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      QuietButton(GoneWords.back, action: model.back)
        .padding(.leading, -8)
        .accessibilityIdentifier("gone-back")
      Group {
        if let scenery = model.pitch?.scene.scenery {
          ScenePostcard(scenery: scenery, id: shownScene)
        } else {
          Color.woodMuted.opacity(0.2)
        }
      }
      .frame(maxWidth: .infinity).frame(height: 140)
      .clipShape(RoundedRectangle(cornerRadius: 6))
      // faded: the pitch is gone
      .saturation(0.5).opacity(0.45)
      .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.woodInk.opacity(0.4), lineWidth: 2))
      .accessibilityHidden(true)
      Text(GoneWords.title).cardTitle()
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("gone-title")
      Text(GoneWords.line(why, mine: mine)).font(bodyFont(17, relativeTo: .body)).foregroundStyle(Color.woodInk)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("gone-why")
      if mine {
        Button {
          Task { await openAgain() }
        } label: {
          Text(GoneWords.openAgain).frame(maxWidth: .infinity)
        }
        .buttonStyle(WoodButton(accent: true))
        .disabled(opening)
        .accessibilityIdentifier("gone-open-again")
        if failed {
          Text(GoneWords.failed).font(bodyFont(15)).foregroundStyle(Color.woodInk)
            .accessibilityIdentifier("gone-failed")
        }
      } else {
        VStack(spacing: 0) {
          BackyardPickRow(model: model)
          ForEach(rows.prefix(2)) { r in
            PickRule()
            GoneRow(model: model, row: r)
          }
          PickRule()
        }
        .accessibilityIdentifier("gone-list")
        Button {
          model.back()
          model.showTab(.pitches)
        } label: {
          Text(GoneWords.pick).frame(maxWidth: .infinity)
        }
        .buttonStyle(WoodButton())
        .accessibilityIdentifier("gone-pick")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("join-gone")
    .task(id: code) { await load() }
  }

  /// A faded pitch's maker is known from its record (read with the sign-in); anyone else
  /// gets the top of the list.
  private func load() async {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if let review = model.reviewGone {
        (record, rows) = (review.record, review.rows)
        return
      }
    #endif
    guard model.account.isOn else { return }
    if !closed, model.account.signedIn {
      record = (try? await model.account.api.pitchRecord(code: code)) ?? nil
    }
    guard !mine, model.online?.link.code == code else { return }
    if let page = try? await model.account.api.pitchList(PitchListQuery()), model.online?.link.code == code {
      rows = page.pitches
    }
  }

  private func openAgain() async {
    opening = true
    failed = false
    // the pitch this card stands on: if the player left it while the api answered, the
    // pitch is open again for anyone and nothing here moves them
    let origin = model.online
    do {
      _ = try await model.account.api.openAgain(code: code)
      guard let origin, model.online === origin, origin.link.code == code else {
        opening = false
        return
      }
      // in again: the pitch as anyone arriving finds it
      guard let link = PitchLink(code) else { return }
      model.leaveOnline()
      model.enter(link, create: false)
    } catch {
      failed = true
    }
    opening = false
  }
}

/// One of the list's pitches on a dead link: its picture, name and line, JOIN or WATCH;
/// the whole row goes in as its action does (the web's gone rows are links).
private struct GoneRow: View {
  let model: GameModel
  let row: PitchRow
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    let t = row.title(houseNames: model.houseNames)
    let watch = row.action == .watch
    let words = watch ? PickWords.watch : PickWords.join
    let go = { model.joinRow(row, watch: watch) }
    HStack(spacing: 12) {
      Button(action: go) {
        PickRowLayout.of(type).callAsFunction {
          PitchPicture(model: model, scene: row.scene, variant: row.variant)
          VStack(alignment: .leading, spacing: 3) {
            if t.isTag {
              TagChip(tag: t.text)
            } else {
              Text(t.text).font(displayFont(22, relativeTo: .title3)).foregroundStyle(Color.woodInk)
                .lineLimit(1).minimumScaleFactor(0.5)
            }
            Text(line).font(bodyFont(14, relativeTo: .subheadline)).foregroundStyle(Color.woodInk)
              .fixedSize(horizontal: false, vertical: true)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.gamePlain)
      .accessibilityElement(children: .combine)
      PickAct(words: words, label: "\(words), \(t.text)", action: go)
        .accessibilityIdentifier("gone-row-\(watch ? "watch" : "join")")
    }
    .padding(.vertical, 10)
    .accessibilityIdentifier("gone-row")
  }

  private var line: String {
    row.line(sceneName: { SceneWords.info[$0] != nil ? SceneID.entry($0).name : $0 }, filter: .all)
      .map { p in
        switch p {
        case .words(let w): w
        case .pin: PickWords.pin
        }
      }
      .joined(separator: " · ")
  }
}
