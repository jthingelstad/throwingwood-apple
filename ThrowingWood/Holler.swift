import KubbPitch
import KubbRenderer
import SwiftUI

// HOLLER on a shared pitch (2.1.2, the design's Hollers board; the web's src/ui/holler.js).
// Three parts, none of them ever over the throw:
//
//   HollerButton + HollerSheet  HOLLER opens one sheet from the bottom with every holler:
//                               the emoji on top, then each group's phrases in rows, no
//                               tabs. Never while this device aims, so it never has to
//                               keep clear of the meter.
//   MomentRowView               after a throw lands, three hollers that fit what it did and
//                               MORE, for four seconds under a bar that runs down, for
//                               everyone but the next thrower. A tap sends one; the row goes.
//   HollerPops                  a holler pops at the top with its sender's name; an emoji
//                               also floats up and fades. No list under the rail.
//   CrowdLineView               the watchers' hollers (the crowd hollers, frame 5): one line
//                               at the head of the pops, "👀 CROWD Jolly Pine: HOLY COW! ·
//                               Witty Elm 🎉 · 2 watching", never a pop over the players'
//                               names. A watcher on a revision 3 pitch hollers too.
//
// The lists are `Holler` (KubbPitch), the web's /hollers.json; nothing else is ever sent or
// drawn.

/// Where the hollers come from and go: the pitch (OnlinePitch), or the simulator review's
/// stand-in.
@MainActor protocol HollerSource: AnyObject {
  /// The hollers popped at the top, newest last.
  var pops: [ShownHoller] { get }
  /// The watchers' hollers, at the head of the pops.
  var crowd: CrowdLine { get }
  /// Each watcher's face in the Crowd line, by member id (3.0); empty while faces are off.
  var crowdFaces: [String: PitchFace] { get }
  /// The pops and the Crowd line are drawn (hollers on), on every screen, a watcher's too.
  var popsShown: Bool { get }
  /// The moment row's offer, or nil.
  var moment: MomentOffer? { get }
  var observing: Bool { get }
  /// HOLLER may be shown at all (a player, or a watcher who may holler, with hollers on).
  var hollerShown: Bool { get }
  /// This device aims: quiet (no HOLLER, no sheet, no moment row).
  var aiming: Bool { get }
  func shout(_ piece: Holler.Piece)
  func sendMoment(_ piece: Holler.Piece)
  func dismissMoment()
}

extension OnlinePitch: HollerSource {}

enum HollerWords {
  static let button = "HOLLER"
  static let buttonLabel = "Holler"
  static let buttonHint = "Opens phrases and emoji to send to everyone on the pitch."
  static let title = "Holler"
  static let close = "CLOSE"
  static let more = "MORE"
  static let emoji = "Emoji"
  /// Settings' row (device scope, the web's settings.js).
  static let setting = "Hollers"
}

/// HOLLER: opens the sheet. A watcher has it only on a revision 3 pitch that takes the
/// crowd's hollers (the web's docs/OBSERVER.md).
struct HollerButton: View {
  let model: GameModel
  /// On a wide screen it keeps to SHOUT's old frame (`WideLayout.shoutSize`), which the
  /// captions are laid out round.
  var wide = false
  var body: some View {
    Button(HollerWords.button) {
      model.hollerOpen = true
    }
    .buttonStyle(WoodButton(accent: false, side: wide ? 9 : 14))
    .frame(maxWidth: wide ? WideLayout.shoutSize.width : nil, alignment: .trailing)
    .accessibilityLabel(HollerWords.buttonLabel)
    .accessibilityHint(HollerWords.buttonHint)
    .accessibilityIdentifier("holler")
  }
}

/// One holler's button: a phrase in display capitals on a plain chip, or an emoji drawn
/// large. `fill`: it shares a row's width (the moment row).
struct HollerItemButton: View {
  let piece: Holler.Piece
  var fill = false
  var hint = "Sends it to everyone."
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      Group {
        if piece.isEmoji {
          Text(piece.text).font(.system(size: 26)).dynamicTypeSize(.large)
        } else {
          Text(piece.text).font(displayFont(17, relativeTo: .headline)).foregroundStyle(Color.woodInk)
            .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
        }
      }
      .padding(.horizontal, piece.isEmoji ? 4 : 10)
      .frame(minWidth: TW.touch, maxWidth: fill ? .infinity : nil, minHeight: TW.touch)
      .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.controlRadius))
      .overlay(RoundedRectangle(cornerRadius: TW.controlRadius).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
      .background(
        RoundedRectangle(cornerRadius: TW.controlRadius).fill(Color.woodDrop).offset(x: 2, y: 2))
      .contentShape(Rectangle())
    }
    .buttonStyle(HollerPress())
    .accessibilityLabel(piece.isEmoji ? Holler.emojiNames[piece.text] ?? piece.text : piece.text.capitalized)
    .accessibilityHint(hint)
  }
  private struct HollerPress: GameButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
      configuration.label.offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 2 : 0)
    }
  }
}

/// The sheet (the board's frame 4): from the bottom, "Holler" and CLOSE, the twelve emoji,
/// then each group's name and its phrases in rows, no tabs. One tap sends and closes; a
/// press above it or CLOSE closes it. Scrolls inside where it is short (a phone on its side).
struct HollerSheet: View {
  let model: GameModel
  let source: any HollerSource
  @Environment(\.screenGeometry) private var screen
  var body: some View {
    let size = screen.size, safe = screen.safe
    let width = min(520, size.width)
    ZStack(alignment: .bottom) {
      Color.clear.contentShape(Rectangle())
        .onTapGesture { model.hollerOpen = false }
        .accessibilityHidden(true)
      VStack(spacing: 0) {
        // the sheet's grip
        Capsule().fill(Color.woodHairline).frame(width: 44, height: 5).padding(.top, 8)
          .accessibilityHidden(true)
        HStack(alignment: .center) {
          Text(HollerWords.title).font(displayFont(30, relativeTo: .title)).foregroundStyle(Color.woodInk)
            .accessibilityAddTraits(.isHeader)
          Spacer(minLength: 8)
          QuietButton(HollerWords.close) { model.hollerOpen = false }
            .accessibilityIdentifier("holler-close")
        }
        .padding(.horizontal, 18)
        FitHeight {
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 4) {
              ForEach(Holler.emoji, id: \.self) { e in
                Button {
                  send(.emoji(e))
                } label: {
                  Text(e).font(.system(size: 28)).dynamicTypeSize(.large)
                    .frame(maxWidth: .infinity, minHeight: TW.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.gamePlain)
                .accessibilityLabel(Holler.emojiNames[e] ?? e)
                .accessibilityHint("Emoji. Sends it to everyone.")
              }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(HollerWords.emoji)
            ForEach(Holler.groups) { g in
              Rule()
              VStack(alignment: .leading, spacing: 8) {
                Text(g.name).labelStyle().foregroundStyle(Color.woodMuted).accessibilityAddTraits(.isHeader)
                FlowRow(spacing: 8) {
                  ForEach(g.phrases, id: \.self) { w in
                    HollerItemButton(piece: .phrase(w), hint: g.name + ". Sends it to everyone.") { send(.phrase(w)) }
                  }
                }
              }
              .accessibilityElement(children: .contain)
              .accessibilityLabel(g.name)
            }
          }
          .padding(.horizontal, 18)
          .padding(.top, 4)
          .padding(.bottom, safe.bottom + 20)
          .fixedSize(horizontal: false, vertical: true)
        }
        .scrollBounceBehavior(.basedOnSize)
        }
      }
      .frame(width: width)
      .frame(maxHeight: size.height - safe.top - 12, alignment: .bottom)
      .background(Color.woodPaper, in: UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20))
      .overlay(
        UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20)
          .strokeBorder(Color.woodInk, lineWidth: TW.line)
      )
      // the bottom line under the screen's edge: the sheet stands on it
      .offset(y: TW.line)
      // a sheet over the pitch: its words stop growing at the first accessibility size
      .dynamicTypeSize(.xSmall ... .accessibility1)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(HollerWords.title)
      .accessibilityAddTraits(.isModal)
      .accessibilityAction(.escape) { model.hollerOpen = false }
      .accessibilityIdentifier("holler-sheet")
      .transition(.move(edge: .bottom))
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .ignoresSafeArea()
  }

  private func send(_ piece: Holler.Piece) {
    model.hollerOpen = false
    source.shout(piece)
  }
}

/// The moment row (the board's frame 2): the kicker ("BRAVE BIRCH KNOCKED ONE DOWN"), the
/// three hollers that fit the throw and MORE, and under them a bar that runs down over the
/// row's four seconds. A tap sends one and the row goes; MORE opens the sheet.
struct MomentRowView: View {
  let model: GameModel
  let source: any HollerSource
  let offer: MomentOffer
  @State private var left: CGFloat = 1
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 6) {
        // the thrower's face before the kicker (3.0, the web's moment row)
        if let face = offer.face { FacePicture(face: face, size: 18) }
        Text(offer.kicker).labelStyle().foregroundStyle(Color.woodMuted)
          .lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("moment-kicker")
      HStack(spacing: 8) {
        ForEach(offer.items, id: \.self) { piece in
          HollerItemButton(piece: piece, fill: true) { source.sendMoment(piece) }
        }
        QuietButton(HollerWords.more) {
          source.dismissMoment()
          model.hollerOpen = true
        }
        .accessibilityHint("All the hollers")
        .accessibilityIdentifier("moment-more")
      }
      // the bar runs down over the row's time
      GeometryReader { g in
        ZStack(alignment: .leading) {
          Capsule().fill(Color.woodHairline)
          Capsule().fill(Color.woodInk).frame(width: g.size.width * left)
        }
      }
      .frame(height: 4)
      .accessibilityHidden(true)
    }
    .padding(.horizontal, 14).padding(.vertical, 12)
    .frame(maxWidth: 440)
    .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: TW.cardRadius))
    .overlay(RoundedRectangle(cornerRadius: TW.cardRadius).strokeBorder(Color.woodInk, lineWidth: TW.line))
    .background(
      RoundedRectangle(cornerRadius: TW.cardRadius).fill(Color.woodDrop).offset(x: TW.cardShadow, y: TW.cardShadow))
    .dynamicTypeSize(.xSmall ... .accessibility1)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(offer.kicker.capitalized)
    .accessibilityIdentifier("moment-row")
    .onAppear { run() }
    .onChange(of: offer) { run() }
  }

  private func run() {
    let now = Double(Date().timeIntervalSince1970 * 1000)
    let total = Double(OnlinePitch.momentMs)
    let remaining = max(0, min(total, Double(offer.until) - now))
    var start = Transaction()
    start.disablesAnimations = true
    // the review's row holds still part way down (its `until` is far off)
    let still = Double(offer.until) - now > total
    withTransaction(start) { left = still ? 0.6 : CGFloat(remaining / total) }
    guard !still else { return }
    withAnimation(.linear(duration: remaining / 1000)) { left = 0 }
  }
}

/// The hollers at the top (the board's frame 3): each with its sender's name, centred under
/// the rail, newest last; an emoji also floats up over the pitch and fades.
struct HollerPops: View {
  let source: any HollerSource
  /// The review's pictures hold an emoji part way up instead of letting it go.
  var still = false
  /// The Crowd line at the start of the strip (upright, left of the minimap), else centred.
  var crowdLeading = false
  var body: some View {
    let pops = source.pops
    let crowd = source.crowd
    VStack(spacing: 4) {
      if !crowd.isEmpty {
        CrowdLineView(crowd: crowd, faces: source.crowdFaces)
          .frame(maxWidth: .infinity, alignment: crowdLeading ? .leading : .center)
          .transition(.opacity)
      }
      ForEach(pops) { s in
        // the name beside the holler, or over it where the room is narrow
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .center, spacing: 8) { name(s); said(s) }
          VStack(spacing: 0) { name(s); said(s) }
        }
        .padding(.horizontal, 10).padding(.vertical, s.piece.isEmoji ? 2 : 4)
        .background(Color.woodPaper, in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.woodInk, lineWidth: TW.chipLine))
        .background(RoundedRectangle(cornerRadius: 4).fill(Color.woodDrop).offset(x: 2, y: 2))
        .transition(.scale(scale: 0.6).combined(with: .opacity))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.spoken)
      }
    }
    .frame(maxWidth: 420)
    .animation(.easeOut(duration: 0.18), value: pops.map(\.id))
    .animation(.easeOut(duration: 0.18), value: crowd.isEmpty)
    .overlay(alignment: .bottom) {
      ZStack {
        ForEach(pops.filter(\.piece.isEmoji)) { s in
          HollerFloat(emoji: s.piece.text, seed: s.id, still: still)
        }
      }
      .frame(maxWidth: .infinity)
      .offset(y: 48)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
    .dynamicTypeSize(.xSmall ... .accessibility1)
    .allowsHitTesting(false)
    .accessibilityElement(children: .contain)
  }

  private func name(_ s: ShownHoller) -> some View {
    HStack(spacing: 4) {
      if let face = s.face { FacePicture(face: face, size: 20) }
      Text(s.name).font(bodyFont(14, .heavy, relativeTo: .footnote)).foregroundStyle(Color.woodInk)
        .lineLimit(1).minimumScaleFactor(0.8)
    }
  }
  @ViewBuilder private func said(_ s: ShownHoller) -> some View {
    if s.piece.isEmoji {
      Text(s.piece.text).font(.system(size: 40)).dynamicTypeSize(.large)
    } else {
      Text(s.piece.text).font(displayFont(20, relativeTo: .headline)).foregroundStyle(Color.woodInk)
        .lineLimit(1).minimumScaleFactor(0.7)
    }
  }
}

/// The Crowd line (the web's .crowd-line): 👀, CROWD, then the watchers' newest two hollers
/// and how many watch, in one line on a paper pill. It wraps (up to three lines where the
/// strip is narrow, beside HOLLER) rather than cut a name.
struct CrowdLineView: View {
  let crowd: CrowdLine
  /// The watchers' faces by member id (3.0): each stands before its name, as on the web.
  var faces: [String: PitchFace] = [:]
  var body: some View {
    Group {
      if crowd.said.contains(where: { face($0) != nil }) {
        // a face before each name: the line's parts wrap between them
        FaceFlow(spacing: 4) {
          label
          ForEach(Array(crowd.said.enumerated()), id: \.offset) { i, said in
            HStack(spacing: 4) {
              // the web's " · " stands before the next face, not after it
              if i > 0 { Text("·") }
              if let f = face(said) { FacePicture(face: f, size: 16) }
              Text(said.text)
            }
          }
          if crowd.watching > 0 { Text("· " + Holler.watching(crowd.watching)) }
        }
      } else {
        (label + Text(" " + crowd.text))
          .multilineTextAlignment(.center)
          .lineLimit(3)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
      .font(bodyFont(14, .bold, relativeTo: .footnote))
      .foregroundStyle(Color.woodInk)
      .padding(.horizontal, 10).padding(.vertical, 3)
      .background(Color.woodPaper.opacity(0.88), in: RoundedRectangle(cornerRadius: 12))
      .shadow(color: Color.woodInk.opacity(0.18), radius: 2, x: 0, y: 1)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(crowd.spoken)
      .accessibilityAddTraits(.updatesFrequently)
      .accessibilityIdentifier("crowd-line")
  }

  private var label: Text {
    Text("👀 ") + Text(Holler.crowdWord.uppercased()).tracking(14 * 0.06).foregroundStyle(Color.woodMuted)
  }
  private func face(_ said: CrowdLine.Said) -> PitchFace? { said.from.flatMap { faces[$0] } }
}

/// An emoji floating up 120 pt and fading over a holler's 2.6 s, somewhere across the
/// middle of the screen (the web's `.holler-float`). Under Reduce Motion it does not float.
private struct HollerFloat: View {
  let emoji: String
  let seed: Int
  let still: Bool
  @State private var up = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  var body: some View {
    GeometryReader { g in
      // 30 to 70% across, the same for the same holler
      let x = g.size.width * (0.3 + 0.4 * CGFloat((seed &* 7919) % 100) / 100)
      Text(emoji).font(.system(size: 40)).dynamicTypeSize(.large)
        .position(x: x, y: 20)
        .offset(y: still ? 0 : (up ? -120 : 0))
        .opacity(still ? 0.7 : (up ? 0 : 1))
    }
    .frame(height: 40)
    .opacity(reduceMotion && !still ? 0 : 1)
    .onAppear {
      guard !still else { return }
      withAnimation(.easeOut(duration: Double(OnlinePitch.popMs) / 1000)) { up = true }
    }
  }
}

#if targetEnvironment(simulator)
  /// The review pictures' hollers with no pitch server, over a solo match drawn as a
  /// pitch's, only invented names (MATCH_REVIEW "holler" opens the sheet, "hollered" shows
  /// a phrase and an emoji popped, "hollermoment" the moment row after a kubb down,
  /// "hollerquiet" the aimer's quiet screen with its own holler popped, "crowdaim" the
  /// Crowd line over the aimer's screen, "crowdwatch" a watcher's screen with the Crowd
  /// line and the king's moment row). Sending shows the holler as the pitch would.
  @MainActor @Observable final class ReviewHoller: HollerSource {
    private(set) var pops: [ShownHoller] = []
    private(set) var moment: MomentOffer?
    private(set) var crowd = CrowdLine()
    /// The review's watchers with faces (3.0): a card's, then a guest's grey mark.
    let crowdFaces: [String: PitchFace] = ["Jolly Pine": .card(king: "beach-king"), "Witty Elm": .guest]
    let observing: Bool
    let hollerShown = true
    let popsShown = true
    let aiming: Bool
    private var serial = 0
    init(mode: String) {
      aiming = mode == "hollerquiet" || mode == "crowdaim"
      observing = mode == "crowdwatch"
      // the Crowd line: two watchers' hollers and how many watch, on a player's screen
      // while they aim ("crowdaim") and on a watcher's with the king's moment row
      // ("crowdwatch")
      if mode == "crowdaim" || mode == "crowdwatch" {
        let far = Int(Date().timeIntervalSince1970 * 1000) + 3_600_000
        crowd.add(CrowdLine.Said(name: "Jolly Pine", piece: .phrase("HOLY COW!"), from: "Jolly Pine", at: far))
        crowd.add(CrowdLine.Said(name: "Witty Elm", piece: .emoji("🎉"), from: "Witty Elm", at: far))
        crowd.watching = 2
      }
      if mode == "crowdwatch" {
        moment = MomentOffer(
          kind: .king, kicker: Holler.kicker(.king, thrower: "Stormy Cedar"), items: Holler.moment(.king),
          until: Int(Date().timeIntervalSince1970 * 1000) + 3_600_000, face: .bot(level: "pro"))
      }
      if mode == "hollered" {
        pop("Brave Birch", .phrase("NICE STICK!"))
        pop("Salty Moss", .emoji("🔥"))
      }
      // aiming: others' hollers wait; this device's own (Brave Birch's) shows at once
      if mode == "hollerquiet" { pop("Brave Birch", .emoji("🔥")) }
      if mode == "hollermoment" {
        moment = MomentOffer(
          kind: .kubb, kicker: Holler.kicker(.kubb, thrower: "Brave Birch"), items: Holler.moment(.kubb),
          until: Int(Date().timeIntervalSince1970 * 1000) + 3_600_000, face: .card(king: "beach-king"))
      }
    }
    private func pop(_ name: String, _ piece: Holler.Piece) {
      serial += 1
      // the review's senders with faces (3.0): a card's, then a guest's grey mark
      let face: PitchFace = serial % 2 == 1 ? .card(king: "beach-king") : .guest
      pops.append(ShownHoller(name: name, piece: piece, from: name, id: serial, face: face))
      if pops.count > OnlinePitch.popsMost { pops.removeFirst() }
    }
    func shout(_ piece: Holler.Piece) {
      if observing {
        crowd.add(CrowdLine.Said(name: "Witty Elm", piece: piece, from: "Witty Elm", at: Int(Date().timeIntervalSince1970 * 1000) + 3_600_000))
      } else {
        pop("Witty Elm", piece)
      }
    }
    func sendMoment(_ piece: Holler.Piece) {
      moment = nil
      shout(piece)
    }
    func dismissMoment() { moment = nil }
  }
#endif
