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

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      SectionHead(ChipsWords.title, right: ChipsWords.streakLine(chips))
      if balance {
        Text(ChipsWords.balance(chips.balance))
          .font(displayFont(28, relativeTo: .title2)).foregroundStyle(Color.woodInk)
          .accessibilityIdentifier("chips-balance")
      }
      HStack(alignment: .bottom, spacing: 12) {
        ChipsKubbs(left: chips.left, of: chips.of)
        Text(ChipsWords.today(chips)).helperText()
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.top, 4).padding(.bottom, 6)
      let recent = Array(chips.recent.prefix(MyChips.listed))
      if recent.isEmpty {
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
        Spacer(minLength: 8)
        // a spend (an emote bought) reads with a minus sign, styled as the rest (the web's chips-plus)
        Text(ChipsWords.amount(payment.amount)).font(bodyFont(16, .bold)).foregroundStyle(Color.woodInk)
      }
      if !row.line.isEmpty { Text(row.line).helperText() }
    }
    .padding(.vertical, 8)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("chips-payment")
  }
}

#if targetEnvironment(simulator)
  /// The review pictures' chips (simulator only, CHIPS_REVIEW, with REVIEW_ACCOUNT and
  /// SOCIAL=accounts,badges,chips to show them): `1` a day part way (two of five paid, a
  /// run of 3), `locker` the same with the Locker review's 1,340, `down` all five paid,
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
      default: return MyChips(balance: 96, paid: 2, streak: 3, recent: [match, lost, badge])
      }
    }
  }
#endif
