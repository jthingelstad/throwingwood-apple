import KubbPitch
import KubbRenderer
import SwiftUI

/// Scene first (Throwing Wood 2.1.2, the canvas's Scenes and Start boards; Jamie,
/// 2026-12-09; the web's src/ui/scene-tiles.js `sceneTiles`, `scenePlate`,
/// `openScenePicker`).

/// A scene's picture as the app's renderer draws it (the tiles' postcard camera), on the
/// scene's own ground and set: the pitch with only its stakes, still, drawn at the web's 192
/// points across and shown at the tile's size, so a small one keeps its thin ink.
struct ScenePostcard: View {
  let scenery: PitchScene
  let id: String
  var body: some View {
    Canvas { ctx, size in
      guard size.width > 0 else { return }
      let zoom = max(1, 192 / size.width)
      let scene = scenery.dressed(id).bare
      ctx.withCGContext { cg in
        cg.scaleBy(x: 1 / zoom, y: 1 / zoom)
        PitchRenderer.draw(
          in: cg, size: CGSize(width: size.width * zoom, height: size.height * zoom), camera: PitchScene.postcard,
          scene: scene, look: id, reduced: true, scenery: true)
      }
    }
    .accessibilityHidden(true)
  }
}

/// The scene picked, as a plate (the solo card's top, the lobby's for every player,
/// practice's MENU): its picture, its name, "Demanding · changes as you play", and CHANGE
/// where `change` is given (the lobby's host only, never on a house pitch).
struct ScenePlate: View {
  let scenery: PitchScene
  let id: String
  let name: String
  var change: (() -> Void)? = nil
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    let plate = HStack(spacing: 12) {
      ScenePostcard(scenery: scenery, id: id)
        .frame(width: 96, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 4))
      VStack(alignment: .leading, spacing: 0) {
        Text(name).font(bodyFont(18, .bold, relativeTo: .headline)).foregroundStyle(Color.woodInk)
        if let line = SceneWords.plateLine(id) {
          Text(line).font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      .accessibilityLabel(SceneWords.short(id, name))
    }
    VStack(alignment: .leading, spacing: 8) {
      if type >= .accessibility3 {
        plate
        changeButton
      } else {
        HStack(spacing: 10) {
          plate
          changeButton
        }
      }
    }
    .padding(.vertical, 6)
  }

  @ViewBuilder private var changeButton: some View {
    if let change {
      Button(SceneWords.change, action: change)
        .buttonStyle(CornerPlate(pressedOn: false, edge: nil))
        .fixedSize()
        .accessibilityLabel(SceneWords.changeScene(name))
        .accessibilityIdentifier("scene-change")
    }
  }
}

/// The scenes as one flat grid (the web's `sceneTiles({ flat })`, src/styles/game/you.css
/// `.tiles-flat`): the nine in the engine's order, three a row at every width, each the
/// scene's postcard as the app's own renderer draws it with its name under it in sentence
/// case (Inter bold 14). The one picked has its name in ink with paper type and a
/// marigold ring round the tile, so the choice is told by fill and shape as well as
/// colour. Every tile is at least 48 pt tall. At the accessibility text sizes each tile is
/// a row, its picture beside its name. VoiceOver reads the group as Scene and each tile as
/// the bar's parts are ("Camping, selected, 3 of 9"). Make a pitch and the scene picker.
struct SceneTiles: View {
  /// The pieces the postcards show (the pitch behind the card).
  let scenery: PitchScene
  let row: MatchOption
  @Binding var value: String
  /// The scene in use has the focus first (the picker), not the page's go button.
  var leads = false
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    let names = row.choices.map { (id: $0[0], name: $0[1]) }
    Group {
      if type.isAccessibilitySize {
        VStack(spacing: 8) {
          ForEach(Array(names.enumerated()), id: \.offset) { i, scene in tile(i, scene, count: names.count, wide: true) }
        }
      } else {
        CentredRows(columns: SceneGrid.columns, spacing: SceneGrid.gap) {
          ForEach(Array(names.enumerated()), id: \.offset) { i, scene in tile(i, scene, count: names.count, wide: false) }
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(row.label)
  }

  private func tile(_ i: Int, _ scene: (id: String, name: String), count: Int, wide: Bool) -> some View {
    let on = value == scene.id
    // the postcard keeps its own shape and fills the tile's shorter frame, cut at the
    // top and foot (the web's `aspect-ratio: 96 / 44` over an `object-fit: cover` picture)
    let picture = Color.clear
      .aspectRatio(SceneGrid.picture, contentMode: .fit)
      .overlay { ScenePostcard(scenery: scenery, id: scene.id).aspectRatio(96 / 56, contentMode: .fill) }
      .clipped()
    let name = Text(scene.name).font(bodyFont(14, .bold, relativeTo: .subheadline))
      .lineLimit(wide ? nil : 2).minimumScaleFactor(0.8).multilineTextAlignment(wide ? .leading : .center)
      .fixedSize(horizontal: false, vertical: true)
      .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
    return Button {
      value = scene.id
    } label: {
      Group {
        if wide {
          HStack(spacing: 0) {
            picture.frame(width: 96)
            Rectangle().fill(Color.woodInk).frame(width: 2)
            name.padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: TW.touch, alignment: .leading)
              .frame(maxHeight: .infinity).background(on ? Color.woodInk : Color.woodBaton)
          }
        } else {
          VStack(spacing: 0) {
            // the picture its whole width first, the name the rest
            picture.layoutPriority(1)
            Rectangle().fill(Color.woodInk).frame(height: 2)
            name.padding(.horizontal, 2).padding(.vertical, 4)
              .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
              .background(on ? Color.woodInk : Color.woodBaton)
          }
          .frame(minHeight: TW.touch)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: TW.controlRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .modifier(PickedRing(on: on, radius: TW.controlRadius, offset: 1))
      .contentShape(Rectangle())
    }
    .buttonStyle(GamePlain(leads: leads && on))
    .accessibilityLabel(scene.name)
    .accessibilityValue(SegmentWords.value(index: i, count: count, selected: on))
    .accessibilityAddTraits(on ? .isSelected : [])
    .accessibilityIdentifier("scene-tile-\(scene.id)")
  }
}

/// The flat grid's numbers (the web's `.tiles-flat`).
enum SceneGrid {
  static let columns = 3
  static let gap: CGFloat = 8
  /// A tile's picture, wider than the postcard's own 96 by 56.
  static let picture: CGFloat = 96 / 44
}

/// The scene picker over the screen (the web's `openScenePicker`): "Pick a scene", the
/// nine tiles flat, three by three, one line about the scene picked ("Park · Everyday.
/// Forgiving and relaxed..."), then the one go button, named by `go` (DONE). Each tile
/// pressed is `preview`ed (the pitch behind shows it); the go button gives the pick to
/// `pick`. A press beside the card, or Escape, closes it with no change: `close(nil)`,
/// and the caller puts the scene it opened on back.
struct PickAScene: View {
  let scenery: PitchScene
  let row: MatchOption
  let go: (String) -> String
  let close: (String?) -> Void
  var preview: ((String) -> Void)? = nil
  @State private var picked: String
  init(
    scenery: PitchScene, row: MatchOption, value: String, go: @escaping (String) -> String,
    preview: ((String) -> Void)? = nil, close: @escaping (String?) -> Void
  ) {
    self.scenery = scenery
    self.row = row
    self.go = go
    self.preview = preview
    self.close = close
    _picked = State(initialValue: value)
  }

  var body: some View {
    let name = row.choices.first { $0.first == picked }?.last ?? picked
    ZStack(alignment: .top) {
      // the dim is the way out with no change, as the web's scrim is
      SkinDim().ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { close(nil) }
        .accessibilityHidden(true)
        .accessibilityIdentifier("scene-outside")
      CardScreen(width: 640, dim: false) {
        VStack(alignment: .leading, spacing: 10) {
          Text(SceneWords.pick).cardTitle()
          SceneTiles(
            scenery: scenery, row: row,
            value: Binding(
              get: { picked },
              set: {
                picked = $0
                preview?($0)
              }), leads: true)
          Text(SceneWords.lineFlat(picked, name))
            .font(bodyFont(15, relativeTo: .body)).foregroundStyle(Color.woodInk)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 40, alignment: .topLeading)
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityIdentifier("scene-line")
        }
      } buttons: {
        Button { close(picked) } label: {
          Text(go(name)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
        }
        .buttonStyle(WoodButton(accent: true, big: true))
        .accessibilityIdentifier("scene-go")
      }
    }
    .presentationBackground(.clear)
    #if targetEnvironment(macCatalyst)
    .modifier(MacLayer { close(nil) })
    #endif
    .accessibilityAction(.escape) { close(nil) }
  }
}

/// A Scene row as a plate with its own picker (the lobby, practice's MENU): CHANGE, where
/// `canChange`, opens the picker named DONE, and DONE sets `value`.
struct SceneChoice: View {
  let scenery: PitchScene
  let row: MatchOption
  @Binding var value: String
  var canChange = true
  @State private var picking = false
  var body: some View {
    ScenePlate(
      scenery: scenery, id: value, name: row.choices.first { $0.first == value }?.last ?? value,
      change: canChange ? { picking = true } : nil)
      .fullScreenCover(isPresented: $picking) {
        PickAScene(scenery: scenery, row: row, value: value, go: { _ in SceneWords.done }) { picked in
          if let picked, picked != value { value = picked }
          picking = false
        }
      }
  }
}
