import KubbPitch
import KubbRenderer
import SwiftUI

// Chips on your profile (3.0; Jamie, 2026-12-13), the web's src/ui/chips.js
// `chipsSection`, under the badges' shelf: the balance, today's five baseline kubbs (each
// match that earns knocks one down; all five down, the rest of the day's matches earn
// nothing until midnight in the player's zone), the run of wins from two, and the five
// newest payments with what each was for. Asked while badges are on; shown while
// `social.chips` is on, or for an account the api's answer marks `preview`.

extension GameModel {
  /// Chips are asked for while badges are on (the web asks with `socialOn("badges")`).
  var chipsAsked: Bool { badgesShown }
}

struct ChipsPart: View {
  let chips: MyChips
  /// The balance under the head (the Locker's chips card has it instead).
  var balance = true
  /// The kubbs paid down since this device last showed them fall (the Locker only, the
  /// web's locker.jsx; KubbsFall).
  var falls = false

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      SectionHead(ChipsWords.title, right: ChipsWords.streakLine(chips))
      if balance {
        Text(ChipsWords.balance(chips.balance))
          .font(displayFont(28, relativeTo: .title2)).foregroundStyle(Color.woodInk)
          .accessibilityIdentifier("chips-balance")
      }
      // with the modes' days under it, Kubb's own is named too
      if !chips.modes.isEmpty { Text("Kubb").font(bodyFont(16, .semibold)).foregroundStyle(Color.woodInk) }
      HStack(alignment: .bottom, spacing: 12) {
        if falls {
          FallingChipsKubbs(chips: chips)
        } else {
          ChipsKubbs(left: chips.left, of: chips.of)
        }
        Text(ChipsWords.today(chips)).helperText()
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.top, 4).padding(.bottom, 6)
      ForEach(chips.modes) { mode in
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(ChipsWords.modeName(mode.id) ?? "").font(bodyFont(16, .semibold)).foregroundStyle(Color.woodInk)
          Spacer(minLength: 8)
          Text(LockerWords.today(left: mode.left, of: mode.of, paid: mode.paid)).helperText()
            .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chips-mode-\(mode.id)")
      }
      let recent = Array(chips.newest.prefix(MyChips.listed))
      if recent.isEmpty, chips.balance == 0 {
        Text(ChipsWords.empty).helperText().accessibilityIdentifier("chips-empty")
      } else {
        ForEach(Array(recent.enumerated()), id: \.offset) { n, p in
          ChipsRow(payment: p).hairlineRow(last: n == recent.count - 1)
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("account-chips")
  }
}

/// Today's five baseline kubbs: standing for each match that still earns, down for each
/// one paid.
struct ChipsKubbs: View {
  let left: Int
  let of: Int

  var body: some View {
    HStack(alignment: .bottom, spacing: 5) {
      ForEach(0..<max(0, of), id: \.self) { i in
        let up = i < left
        RoundedRectangle(cornerRadius: 2)
          .fill(up ? Color(skin.knob) : Color.clear)
          .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(up ? Color.woodInk : Color.woodMuted, lineWidth: 2))
          .frame(width: up ? 10 : 22, height: up ? 22 : 10)
      }
    }
    .frame(height: 24, alignment: .bottom)
    .fixedSize()
    .accessibilityElement()
    .accessibilityLabel(ChipsWords.kubbs(left, of))
    .accessibilityIdentifier("chips-kubbs")
  }
}

/// Today's five kubbs in the Locker (web 3.1.29, chips.js `chipsSection` with `fall`): each
/// match paid since this device last showed them knocks its kubb down, once, as the row
/// comes onto the screen (a row never scrolled to falls next time). Worked out once for the
/// day's count; a newer answer with the same count changes nothing, and once down they
/// stay down. Under Reduce Motion they are simply down.
struct FallingChipsKubbs: View {
  let chips: MyChips
  /// The kubbs to knock down, for the day's count `key` (the web's `until:paid`).
  @State private var falls: (key: String, fall: [Int])
  /// When the falls started: the row came onto the screen.
  @State private var started: Date?
  @State private var visible = false
  @Environment(\.accessibilityReduceMotion) private var still

  init(chips: MyChips) {
    self.chips = chips
    _falls = State(initialValue: (Self.key(chips), KubbsFall.toFall(chips, seen: KubbsFall.seen())))
  }

  private static func key(_ c: MyChips) -> String { "\(c.until.map { String($0) } ?? "-"):\(c.paid)" }

  var body: some View {
    let moving = still ? [] : falls.fall
    let left = chips.left
    TimelineView(.animation(paused: started == nil || moving.isEmpty)) { context in
      let ms = started.map { context.date.timeIntervalSince($0) * 1000 }
      HStack(alignment: .bottom, spacing: 5) {
        ForEach(0..<max(0, chips.of), id: \.self) { i in
          if i < left {
            kubb(up: true)
          } else if let k = moving.firstIndex(of: i) {
            falling(KubbsFall.pose(atMs: ms.map { $0 - KubbsFall.delayMs(k) } ?? -1))
          } else {
            kubb(up: false)
          }
        }
      }
    }
    .frame(height: 24, alignment: .bottom)
    .fixedSize()
    .accessibilityElement()
    .accessibilityLabel(ChipsWords.kubbs(left, chips.of))
    .accessibilityIdentifier("chips-kubbs")
    .onScrollVisibilityChange(threshold: 0.01) { on in
      visible = on
      if on { seen() }
    }
    .onChange(of: Self.key(chips)) { _, key in
      falls = (key, KubbsFall.toFall(chips, seen: KubbsFall.seen()))
      started = nil
      if visible { seen() }
    }
  }

  /// The five are on the screen: the count is kept, and the falls start (over once they
  /// have played: drawn again, they are simply down).
  private func seen() {
    KubbsFall.see(chips)
    guard started == nil, !falls.fall.isEmpty else { return }
    let now = Date()
    started = now
    let shown = falls
    Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(Int(KubbsFall.totalMs(shown.fall.count))))
      if falls.key == shown.key, started == now { falls.fall = [] }
    }
  }

  private func kubb(up: Bool) -> some View {
    RoundedRectangle(cornerRadius: 2)
      .fill(up ? Color(skin.knob) : Color.clear)
      .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(up ? Color.woodInk : Color.woodMuted, lineWidth: 2))
      .frame(width: up ? 10 : 22, height: up ? 22 : 10)
  }

  /// A falling kubb: the down kubb's box turned on its bottom left corner (the web's
  /// `.chips-kubb.falling`), its colours the standing kubb's until it lies.
  private func falling(_ pose: KubbsFall.Pose) -> some View {
    let d = pose.down
    return RoundedRectangle(cornerRadius: 2)
      .fill(Color(skin.knob).opacity(1 - d))
      .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.woodInk.opacity(1 - d), lineWidth: 2))
      .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color.woodMuted.opacity(d), lineWidth: 2))
      .frame(width: 22, height: 10)
      .rotationEffect(.degrees(pose.degrees), anchor: .bottomLeading)
      .offset(x: pose.x)
  }
}

/// One payment: what it was for and "+36", with what it was made of under it.
struct ChipsRow: View {
  let payment: ChipsPayment

  var body: some View {
    let names = BadgeDefs.current.map { Dictionary($0.badges.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }) }
    let catalog = EmoteStore.shared.catalog
    let row = ChipsWords.row(payment, emoteName: { catalog?.emote($0)?.name }) { names?[$0] }
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .firstTextBaseline) {
        Text(row.name).font(bodyFont(16, .semibold)).foregroundStyle(Color.woodInk)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 8)
        // a spend (an emote bought) reads with a minus sign, styled as the rest (the web's chips-plus)
        if let amount = ChipsWords.amount(payment) {
          Text(amount).font(bodyFont(16, .bold)).foregroundStyle(Color.woodInk)
        }
      }
      if !row.line.isEmpty { Text(row.line).helperText() }
    }
    .padding(.vertical, 8)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("chips-payment")
  }
}

#if targetEnvironment(simulator) || (targetEnvironment(macCatalyst) && DEBUG)
  /// The review pictures' chips (simulator only, CHIPS_REVIEW, with REVIEW_ACCOUNT and
  /// SOCIAL=accounts,badges,chips to show them): `1` a day part way (two of five paid, a
  /// run of 3, one of three in each game mode), `locker` the same with the Locker review's 1,340, `down` all five paid,
  /// `empty` none yet, `preview` the first with the api's
  /// `preview` (shown with the switch off). Invented payments only.
  @MainActor enum ChipsReview {
    static func mine() -> MyChips? {
      guard let state = ProcessInfo.processInfo.environment["CHIPS_REVIEW"] else { return nil }
      let match = ChipsPayment(
        at: 0, amount: 36,
        kind: .match(opponent: "club", won: true, parts: .init(played: 10, won: 10, standing: 6, streak: 10)))
      let lost = ChipsPayment(at: 0, amount: 10, kind: .match(opponent: "person", won: false, parts: .init(played: 10)))
      let badge = ChipsPayment(at: 0, amount: 50, kind: .badge(id: "double", level: "club"))
      switch state {
      case "empty": return MyChips(balance: 0, paid: 0)
      case "preview": return MyChips(balance: 96, paid: 2, streak: 3, recent: [match, lost, badge], preview: true)
      case "locker": return MyChips(balance: 1_340, paid: 2, streak: 3, recent: [match, lost, badge])
      case "down": return MyChips(balance: 1_240, paid: 5, streak: 0, recent: [lost, match, badge, match, lost, match])
      default:
        return MyChips(
          balance: 96, paid: 2, streak: 3, recent: [match, lost, badge],
          modes: ["baseball", "power", "speed"].map { ModeChips(id: $0, paid: 1, of: 3) })
      }
    }
  }
#endif
