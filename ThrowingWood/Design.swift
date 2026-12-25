import KubbPitch
import KubbRenderer
import SwiftUI

extension UIDevice {
  /// An iPad, or a Mac, which draws the iPad's layout at the Mac's own scale (device family
  /// 6): a point is a point on the screen there, as a pixel of the web's page is.
  var largeScreen: Bool { userInterfaceIdiom == .pad || userInterfaceIdiom == .mac }
}

// The Throwing Wood 1.0 system on the iPhone and iPad (kubb-sources design: the build
// list's "Shared by every client" and "iPhone and iPad", design/system/tokens.json).
// Ink outlines and hard ink shadows on flat paper; Londrina Solid Black for titles
// (sentence case), buttons, prompts and flags (capitals), never a body sentence; Inter
// for everything else; nothing under 14 pt. Every colour is the scene's skin
// (SceneSkin: the day's are the system's tokens), so a scene skins these as before.

/// The system's shapes (tokens.json: line, radius, shadow, touch).
enum TW {
  /// The ink outline of every card and control; a chip's.
  static let line: CGFloat = 3
  static let chipLine: CGFloat = 2
  /// The hairline between a group's rows (ink at 20%, `Color.woodHairline`).
  static let hairline: CGFloat = 2
  /// Round corners (the owner, 2026-11-21): 6 on controls, 8 on cards.
  static let controlRadius: CGFloat = 6
  static let cardRadius: CGFloat = 8
  /// The hard shadow: 3 on controls, 5 on cards; a chip has none (it cannot be pressed).
  static let controlShadow: CGFloat = 3
  static let cardShadow: CGFloat = 5
  /// Every pressable thing on a phone; never under 44.
  static let touch: CGFloat = 48
  /// The card's padding (space-5) and the gap between its rows (space-3).
  static let cardPadding: CGFloat = 20
  static let rowGap: CGFloat = 12
  /// Every card's top edge under the safe top, upright (the build list's item 7).
  static let cardTop: CGFloat = 64
  /// pt from the screen's sides to a card on a phone held upright.
  static let cardSide: CGFloat = 16
  /// How far a card's scrolling rows fade at the cut while more rows are below.
  static let moreBelowFade: CGFloat = 36
}

@MainActor extension Color {
  /// The insides of things (the header plate, chips, instrument faces).
  static var woodBaton: Color { Color(skin.baton) }
  /// A segmented bar's parts not chosen.
  static var woodField: Color { Color(skin.field) }
  static var woodMuted: Color { Color(skin.muted) }
  /// The line between rows of a group (2.1.2 "Fewer boxes", the web's `--hairline`): ink
  /// at 20%. Outlines are for what you press; a group is rows with hairlines between them.
  static var woodHairline: Color { woodInk.opacity(0.2) }
  /// The wood line between the rows of a page or a card (the web's 2 px #ecd09a); the
  /// hairline where a scene has its own colours (1-bit, night).
  static var woodLine: Color { skin.isDay ? HomeLook.wood : woodHairline }
}

// MARK: - Type

/// Inter (bundled, its OFL beside it in Fonts), scaled with Dynamic Type from `size` at
/// the default text size.
func bodyFont(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
  .custom("Inter", size: size, relativeTo: style).weight(weight)
}

/// Londrina Solid Black, scaled with Dynamic Type.
func displayFont(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
  .custom("LondrinaSolid-Black", size: size, relativeTo: style)
}

extension View {
  /// A row label or kicker: Inter bold 14, capitals, 0.06 em tracking.
  func labelStyle() -> some View {
    font(bodyFont(14, .bold, relativeTo: .subheadline)).tracking(14 * 0.06).textCase(.uppercase)
  }
  /// A card's title: Londrina at 34, sentence case.
  func cardTitle(_ size: CGFloat? = nil) -> some View { modifier(CardTitle(size: size)) }
  /// Helper text: Inter 14 in the muted colour.
  func helperText() -> some View {
    font(bodyFont(14, relativeTo: .footnote)).foregroundStyle(Color.woodMuted)
      .fixedSize(horizontal: false, vertical: true)
  }
}

// MARK: - The three buttons

/// The quiet button: underlined display capitals with a full touch target, for leaving
/// (HOME, RESIGN, NOT NOW, JUST WATCH).
struct QuietButton: View {
  let title: String
  let action: () -> Void
  init(_ title: String, action: @escaping () -> Void) {
    self.title = title
    self.action = action
  }
  var body: some View {
    Button(action: action) {
      Text(title).font(displayFont(20, relativeTo: .headline)).underline(true, color: .woodInk)
        .foregroundStyle(Color.woodInk).lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 8).frame(minWidth: TW.touch, minHeight: TW.touch)
        .contentShape(Rectangle())
    }
    .buttonStyle(QuietPress())
  }
  private struct QuietPress: GameButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
      configuration.label.opacity(enabled ? (configuration.isPressed ? 0.6 : 1) : 0.45)
    }
  }
}

// MARK: - The segmented bar

/// One joined ink bar for two to four choices, the chosen part ink with paper type
/// (the build list's item 1): every two to four way choice on the iPhone (Settings, the
/// solo card, the lobby, the menu's Raising, the score sheet's positions). VoiceOver
/// reads the bar by its label and each part as "Clock, selected, 1 of 2"
/// (`SegmentWords`). `full`: the parts share the width given (a row whose control has
/// dropped under its label). `off`: parts that cannot be picked now (the lobby's Sides
/// smaller than a side already is), dimmed.
struct Segmented<Value: Hashable>: View {
  let label: String
  let choices: [(value: Value, text: String)]
  @Binding var value: Value
  var full = false
  var off: [Value] = []
  @Environment(\.isEnabled) private var enabled
  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    bar
    // each part is the whole 48 pt tall (its touch); the bar's 3 pt ink line is drawn
    // over their outer edges, the 2 pt rules between them are the ink showing through
    .padding(.horizontal, TW.line - 1)
    .background(Color.woodInk)
    .clipShape(RoundedRectangle(cornerRadius: TW.controlRadius))
    .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .fixedSize(horizontal: !full, vertical: false)
    .compositingGroup()
    .opacity(enabled ? 1 : 0.55)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(label)
  }

  /// The parts side by side; at the largest text sizes one over another where a row would
  /// cut their words short ("1…", "Six bat…").
  @ViewBuilder private var bar: some View {
    if full && type.isAccessibilitySize {
      ViewThatFits(in: .horizontal) {
        // the row is measured with each part as wide as the longest: they share it evenly
        HStack(spacing: 2) { parts(even: true) }
        VStack(spacing: 2) { parts() }
      }
    } else {
      HStack(spacing: 2) { parts() }
    }
  }

  private func parts(even: Bool = false) -> some View {
    ForEach(Array(choices.enumerated()), id: \.offset) { i, c in
      let on = c.value == value
      let isOff = off.contains(c.value)
      let part = Button {
        if !on, !isOff { value = c.value }
      } label: {
        ZStack {
          if even { ForEach(Array(choices.enumerated()), id: \.offset) { Text($0.element.text).hidden() } }
          Text(c.text)
        }
        .font(bodyFont(15, .bold, relativeTo: .subheadline))
        .lineLimit(1).minimumScaleFactor(0.75)
        .foregroundStyle(on ? Color.woodPaper : Color.woodInk)
        .padding(.horizontal, 12)
        .frame(minWidth: 52, maxWidth: full ? .infinity : nil, minHeight: TW.touch)
        .background(on ? Color.woodInk : Color.woodField)
        .contentShape(Rectangle())
        // an off part: the whole part at 40% over the bar's field (the web's
        // `.seg-btn[disabled]` on `.seg`'s `--field`)
        .opacity(isOff ? 0.4 : 1)
        .background(Color.woodField)
      }
      Group {
        // the system's plain style dims a disabled label again, so an off part has none
        if isOff { part.buttonStyle(OffPart()).disabled(true) } else { part.buttonStyle(.gamePlain) }
      }
      .accessibilityLabel(c.text)
      .accessibilityValue(SegmentWords.value(index: i, count: choices.count, selected: on))
      .accessibilityIdentifier("seg-\(label)-\(i)")
    }
  }
}

/// An off part of a segmented bar: drawn as given, since nothing presses it.
private struct OffPart: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View { configuration.label }
}

extension Segmented where Value == Bool {
  /// On and Off, as Sound and Haptics are.
  init(onOff label: String, value: Binding<Bool>, full: Bool = false) {
    self.init(label: label, choices: [(true, gameText("On")), (false, gameText("Off"))], value: value, full: full)
  }
}

// MARK: - A card's row

/// A row: the label at the left in 14 pt capitals, its control at the right, 48 tall.
/// From the largest three text sizes, or where the two do not fit side by side, the
/// control drops under its label at full width (`stacked` tells the control so).
struct FormRow<Control: View>: View {
  let label: String
  @ViewBuilder let control: (_ stacked: Bool) -> Control
  @Environment(\.dynamicTypeSize) private var type
  init(_ label: String, @ViewBuilder control: @escaping (_ stacked: Bool) -> Control) {
    self.label = label
    self.control = control
  }
  var body: some View {
    if type >= .accessibility3 {
      stacked
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 10) {
          title
          Spacer(minLength: 8)
          control(false)
        }.frame(minHeight: TW.touch)
        stacked
      }
    }
  }
  private var title: some View {
    Text(label).labelStyle().foregroundStyle(Color.woodInk).accessibilityHidden(true)
  }
  private var stacked: some View {
    VStack(alignment: .leading, spacing: 6) {
      title
      control(true).frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

/// The hairline between a card's groups of rows (2.1.2 "Fewer boxes": ink at 20%).
struct Rule: View {
  var body: some View { Rectangle().fill(Color.woodLine).frame(height: TW.hairline).accessibilityHidden(true) }
}

extension View {
  /// A row of a group (2.1.2 "Fewer boxes", the web's `.opt`, `.find-row`, `.watch-row`):
  /// 6 pt above and below, a hairline under it unless it is the group's last.
  func hairlineRow(last: Bool = false) -> some View {
    padding(.vertical, 6)
      .overlay(alignment: .bottom) { if !last { Rule() } }
  }
}

// MARK: - The card

/// Every card (the build list's item 7): one top edge (64 pt under the safe top upright),
/// one dim over the pitch (ink at 50% in the day), the card's face (paper, a 3 pt ink
/// line, radius 8, a 5 pt shadow, 20 pt in). Its rows scroll where it does not fit (a
/// phone on its side, the largest text sizes) and its button row stays pinned in view
/// under them (but where that would leave the rows almost no room: the keyboard up on
/// a phone on its side). Upright on a phone it is the screen's width less 16 a side; elsewhere
/// (on its side, an iPad) it keeps `width`, centred.
struct CardScreen<Rows: View, Buttons: View>: View {
  var width: CGFloat = 400
  /// The card takes the height it is given (the score sheet's notation box).
  var fill = false
  /// No dim (a card over a card, or a screen with no pitch to dim).
  var dim = true
  @ViewBuilder let rows: () -> Rows
  @ViewBuilder let buttons: () -> Buttons
  @Environment(\.screenGeometry) private var screen
  /// The height the card's screen gives it (less where the keyboard is up) and its
  /// button row's own: where the rows would keep less than `FitHeightRule.rowsRoom`
  /// (a phone on its side with the keyboard up), the button row scrolls under them.
  @State private var room: CGFloat = .infinity
  @State private var buttonsHeight: CGFloat = 0
  /// A Mac's scroll bar stays in view and takes the card's own edge, not the rows'.
  private var barRoom: CGFloat {
    #if targetEnvironment(macCatalyst)
      16
    #else
      0
    #endif
  }
  var body: some View {
    let upright = !screen.wide
    let phone = UIDevice.current.userInterfaceIdiom == .phone
    // the web's `.scrim`: a card stands in the middle; one that fills keeps the cards' top edge
    let top = !upright ? WideLayout.edge : fill ? TW.cardTop : TW.cardSide
    let pinned =
      fill
      || FitHeightRule.pinsButtons(
        room: Double(room - top - TW.cardSide - 2 * TW.cardPadding), buttons: Double(buttonsHeight))
    ZStack(alignment: fill ? .top : .center) {
      if dim { SkinDim().ignoresSafeArea().accessibilityHidden(true) }
      VStack(alignment: .leading, spacing: 14) {
        if fill {
          rows().frame(maxHeight: .infinity, alignment: .top)
        } else {
          // one copy of the rows, always in the scroll view, as tall as they are where
          // they fit (FitHeight): never two copies to pick between, which swapped when
          // the keyboard took the room and dropped the focused field with its keyboard
          // (Send feedback, build 181 to 1.0.0)
          FitHeight {
            ScrollView {
              VStack(alignment: .leading, spacing: 14) {
                rows().fixedSize(horizontal: false, vertical: true)
                  .environment(\.cardShort, !pinned)
                if !pinned { buttonRow(upright: upright) }
              }
              // room for a wide button's hard shadow and a picked tile's ring, which the
              // scroll view would cut
              .padding(.leading, TW.controlShadow)
              .padding(.trailing, barRoom + TW.controlShadow).padding(.bottom, TW.controlShadow)
            }
            .scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(Self.anchor)
            // no fade where the rows are short: it would fall on the line being typed
            // (inside the room for the shadow, which its mask would cut)
            .modifier(MoreBelow(fades: pinned))
            .padding(.leading, -TW.controlShadow)
            .padding(.trailing, -barRoom - TW.controlShadow).padding(.bottom, -TW.controlShadow)
          }
          // the rows are offered all the height the button row leaves (a VStack
          // would offer them a share), so a card that fits is shown whole
          .layoutPriority(1)
        }
        if pinned { buttonRow(upright: upright) }
      }
      .padding(TW.cardPadding)
      // the web's cards are 460 wide, or wider where they hold more
      .frame(maxWidth: upright && phone ? .infinity : max(460, width), alignment: .leading)
      .modifier(CardFace())
      .padding(.horizontal, TW.cardSide)
      .padding(.top, top)
      .padding(.bottom, TW.cardSide)
      .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .top)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: fill ? .top : .center)
    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
  }

  /// The button row keeps its whole height, pinned under the rows; on its side a phone
  /// is about 390 pt tall, so there its words stop growing at the first accessibility
  /// size and the rows keep room to scroll.
  private func buttonRow(upright: Bool) -> some View {
    buttons().fixedSize(horizontal: false, vertical: true)
      .dynamicTypeSize(upright ? .xSmall ... .accessibility5 : .xSmall ... .accessibility1)
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { buttonsHeight = $0 }
  }
}

/// A card's title. Where no size is given it is the web's `.card h2`: 32 pt on a phone,
/// growing with the window to 42 on an iPad or a Mac, 30 on a phone on its side.
private struct CardTitle: ViewModifier {
  let size: CGFloat?
  @Environment(\.screenGeometry) private var screen
  private var web: CGFloat {
    if screen.size.height > 0 && screen.size.height <= 460 { return 30 }
    return min(42, max(32, screen.size.width * 0.07))
  }
  func body(content: Content) -> some View {
    content.font(displayFont(size ?? web, relativeTo: .largeTitle)).foregroundStyle(Color.woodInk)
      .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
  }
}

extension EnvironmentValues {
  /// The card's rows have little room (a phone on its side with the keyboard up): a
  /// text field keeps to fewer lines, so the line being typed stays in view.
  @Entry var cardShort = false
}

/// Its one view as tall as it would be (a scroll view: its rows' height), and no taller
/// than it is offered: a card's rows shown whole where they fit and scrolling where they
/// do not, with one identity either way (`FitHeightRule`), so a focused text field keeps
/// its focus when the keyboard takes the room.
struct FitHeight: Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard let view = subviews.first else { return .zero }
    let ideal = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
    return CGSize(
      width: proposal.width ?? ideal.width,
      height: CGFloat(FitHeightRule.height(ideal: Double(ideal.height), offered: proposal.height.map { Double($0) })))
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
  }
}

extension CardScreen {
  /// Where a card's scrolling rows open: the top, or the foot for a review picture of
  /// a card's last rows (`REVIEW_CARD_FOOT`, the simulator only).
  static var anchor: UnitPoint {
    #if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
      if ProcessInfo.processInfo.environment["REVIEW_CARD_FOOT"] != nil { return .bottom }
    #endif
    return .top
  }
}

extension CardScreen where Buttons == EmptyView {
  init(width: CGFloat = 400, fill: Bool = false, dim: Bool = true, @ViewBuilder rows: @escaping () -> Rows) {
    self.init(width: width, fill: fill, dim: dim, rows: rows, buttons: { EmptyView() })
  }
}

extension View {
  /// A card not redrawn by the 1.0 design keeps its rows and buttons and takes the
  /// shared shell: the top edge, the dim, the face, scrolling where it does not fit.
  func cardScreen(width: CGFloat = 400) -> some View {
    CardScreen(width: width) { self }
  }
}

/// A card in two columns (2.1.2's wide layouts, the Desktop and iPad boards; the web's
/// item 13), in a window at least 1100 by 600 (`ScreenGeometry.columns`): the main column
/// at the left, the side column at the right behind a 2 pt hairline and 24 pt in, then the
/// tail (notes) and the button row across both. The card is the web's 1120 at most,
/// centred, at the cards' top edge; each column is as tall as its rows and scrolls on its
/// own where the window is shorter, so the button row is always in reach. The columns
/// share the width as the web's grid does (`WideColumns.Split`). The phone's cards and any
/// narrower window keep `CardScreen`.
struct ColumnsCard<Main: View, Side: View, Tail: View, Buttons: View>: View {
  let split: WideColumns.Split
  /// The card's title across both columns (Play a bot, Settings); the lobby's is in its
  /// main column, as the web's kicker is.
  var title: String? = nil
  var dim = true
  @ViewBuilder let main: () -> Main
  @ViewBuilder let side: () -> Side
  @ViewBuilder let tail: () -> Tail
  @ViewBuilder let buttons: () -> Buttons
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    let card = WideColumns.cardWidth(size: screen.size, safe: screen.safe, side: TW.cardSide)
    let cols = WideColumns.columns(inner: card - 2 * TW.cardPadding, split: split)
    ZStack(alignment: .top) {
      if dim { SkinDim().ignoresSafeArea().accessibilityHidden(true) }
      VStack(alignment: .leading, spacing: 14) {
        if let title { Text(title).cardTitle() }
        HStack(alignment: .top, spacing: split.gap) {
          ColumnScroll(content: main).frame(width: cols.main)
          ColumnScroll(content: side)
            .padding(.leading, WideColumns.sideInset)
            .frame(width: cols.side, alignment: .leading)
            .overlay(alignment: .leading) {
              Rectangle().fill(Color.woodHairline).frame(width: TW.hairline).accessibilityHidden(true)
            }
        }
        // the columns take what the tail and the buttons leave
        .layoutPriority(1)
        tail().fixedSize(horizontal: false, vertical: true)
        buttons().fixedSize(horizontal: false, vertical: true)
      }
      .padding(TW.cardPadding)
      .frame(width: card, alignment: .leading)
      .modifier(CardFace())
      .padding(.top, WideLayout.edge)
      .padding(.bottom, TW.cardSide)
      .frame(maxWidth: .infinity, alignment: .top)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }
}

extension ColumnsCard where Tail == EmptyView {
  init(
    split: WideColumns.Split, title: String? = nil, dim: Bool = true, @ViewBuilder main: @escaping () -> Main,
    @ViewBuilder side: @escaping () -> Side, @ViewBuilder buttons: @escaping () -> Buttons
  ) {
    self.init(split: split, title: title, dim: dim, main: main, side: side, tail: { EmptyView() }, buttons: buttons)
  }
}

/// One column of a `ColumnsCard` (or the home's Play online): as tall as its rows where
/// they fit, scrolling on its own where they do not, saying so (`MoreBelow`).
struct ColumnScroll<Content: View>: View {
  @ViewBuilder let content: () -> Content
  var body: some View {
    FitHeight {
      ScrollView {
        VStack(alignment: .leading, spacing: 12) { content() }
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          // room for the hard shadows at the column's edge
          .padding(.trailing, TW.controlShadow).padding(.bottom, TW.controlShadow)
      }
      .scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(.top)
      .modifier(MoreBelow())
    }
  }
}

/// Rows that scroll say so: the indicator flashes when they open, and while rows are
/// still below the cut the last few points fade into the paper, so a cut row (a phone
/// on its side shows a card's first rows only) reads as more to come, not as the end.
struct MoreBelow: ViewModifier {
  var fades = true
  @State private var below = false
  func body(content: Content) -> some View {
    content
      .scrollIndicatorsFlash(onAppear: true)
      .onScrollGeometryChange(for: Bool.self) { g in
        // more than a rounding's worth below: a point or two hidden is no row to scroll to,
        // and its fade would only grey the last row out (the winner card's chips, QA 12-10)
        g.contentOffset.y + g.containerSize.height < g.contentSize.height - 6
      } action: { _, more in below = more }
      .mask {
        VStack(spacing: 0) {
          Color.black
          LinearGradient(colors: [.black, below && fades ? .black.opacity(0.15) : .black],
                         startPoint: .top, endPoint: .bottom)
            .frame(height: TW.moreBelowFade)
        }
      }
  }
}

/// Where a card's foot line (the version) goes: under the button row as drawn, or at
/// the end of the scrolling rows where room is short (a phone on its side, the
/// accessibility text sizes), so the pinned button row stays small enough to show.
struct FootInRows {
  static func at(_ type: DynamicTypeSize, short: Bool) -> Bool { short || type.isAccessibilitySize }
}

/// A card's face: paper, the ink line, radius 8, the 5 pt hard shadow.
struct CardFace: ViewModifier {
  func body(content: Content) -> some View {
    content.foregroundStyle(Color.woodInk)
      .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.cardRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.cardRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
      .background(CardDrop(radius: TW.cardRadius, offset: TW.cardShadow))
  }
}

/// What a card throws behind it (the web's `--shadow`): the hard ink shadow, or in Camping
/// and Techno a glow round the card.
struct CardDrop: View {
  let radius: CGFloat
  let offset: CGFloat
  var body: some View {
    let shape = RoundedRectangle(cornerRadius: radius)
    if let glow = skin.cardGlow {
      shape.fill(Color(skin.paper))
        .shadow(color: Color(glow.light), radius: 8)
        .overlay(RoundedRectangle(cornerRadius: radius + 1).stroke(Color(glow.ring), lineWidth: 1).padding(-0.5))
    } else {
      shape.fill(Color.woodDrop).offset(x: offset, y: offset)
    }
  }
}

/// A card's button row: the quiet buttons at the left, then the plain, the go last
/// (the system: go is last in its row). Where they do not fit side by side, they stack,
/// go at the foot and still at the right.
struct ButtonRow<Leading: View, Trailing: View>: View {
  @ViewBuilder let leading: () -> Leading
  @ViewBuilder let trailing: () -> Trailing
  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 12) {
        leading()
        Spacer(minLength: 0)
        trailing()
      }
      // one under the other where they do not fit side by side: the go still at the
      // right, last
      VStack(alignment: .leading, spacing: 10) {
        leading()
        HStack {
          Spacer(minLength: 0)
          trailing()
        }
      }
    }
  }
}

// MARK: - A tag

/// A tag (HOST, a house pitch's level; the web's `.tag`): a tint and no line, since it
/// cannot be pressed (2.1.2 "Fewer boxes"). `you` is ink with paper type (`.tag.you`).
struct Tag: ViewModifier {
  var you = false
  func body(content: Content) -> some View {
    content.font(bodyFont(14, .heavy, relativeTo: .subheadline)).tracking(14 * 0.05)
      .foregroundStyle(you ? Color.woodPaper : Color.woodInk)
      .padding(.horizontal, 5)
      .background(you ? Color.woodInk : Color.woodHairline, in: RoundedRectangle(cornerRadius: 3))
  }
}

// MARK: - A chip

/// A chip: a 2 pt ink line, radius 6, no shadow (it cannot be pressed).
struct Chip: ViewModifier {
  var fill: Color = .woodBaton
  var ink: Color = .woodInk
  func body(content: Content) -> some View {
    content.font(bodyFont(14, .bold, relativeTo: .subheadline)).foregroundStyle(ink)
      .padding(.horizontal, 8).padding(.vertical, 2)
      .background(fill, in: RoundedRectangle(cornerRadius: TW.controlRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
  }
}

/// What an empty field says, dark enough to read on white (the system's grey is not; the
/// web's is the browser's #757575).
func fieldPrompt(_ words: String) -> Text { Text(words).foregroundStyle(Color(white: 0x75 / 255)) }

extension View {
  /// A card's text field (the web's `.account-field`): white, the 3 pt ink outline, 48 tall
  /// at least, the words 10 in. The system's rounded one has no outline here, and on the
  /// Mac it is a control 22 tall.
  func cardField(_ font: Font = bodyFont(17, relativeTo: .body), tall: CGFloat = 48) -> some View {
    textFieldStyle(.plain).font(font).foregroundStyle(Color.woodInk)
      .padding(.horizontal, 13).padding(.vertical, 8).frame(minHeight: tall)
      .background(Color.woodField, in: RoundedRectangle(cornerRadius: TW.controlRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
  }
}
