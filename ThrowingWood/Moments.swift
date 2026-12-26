import KubbPitch
import SwiftUI

// The game's small moments (web 3.1.25, src/ui/motion.js and count-up.jsx): a chips
// balance counts to its new value (the end card from before the match to after, the top
// bar, the Locker and the Shop), a row pops in, a purchase flies chips off the price, and the
// bought emote flies to the way back to the Locker (Locker.swift).
// Under Reduce Motion a number is simply the new one and nothing moves.

/// A number that counts to its new value. The first value shows as it is unless `from`
/// says where to count from; each later value counts from the one shown.
struct CountingText: View {
  let value: Int
  let format: (Int) -> String
  @State private var shown: Double
  @Environment(\.accessibilityReduceMotion) private var still

  init(_ value: Int, from: Int? = nil, format: @escaping (Int) -> String) {
    self.value = value
    self.format = format
    _shown = State(initialValue: Double(from ?? value))
  }

  var body: some View {
    CountFrame(value: shown, format: format)
      .onAppear { if shown != Double(value) { go() } }
      .onChange(of: value) { go() }
  }

  private func go() {
    let seconds = Moments.countSeconds(from: Int(shown.rounded()), to: value)
    guard !still, seconds > 0 else {
      shown = Double(value)
      return
    }
    withAnimation(.easeOut(duration: seconds)) { shown = Double(value) }
  }
}

/// One frame of a count: SwiftUI hands it each value between.
private struct CountFrame: View, Animatable {
  var value: Double
  let format: (Int) -> String
  nonisolated var animatableData: Double {
    get { value }
    set { value = newValue }
  }
  var body: some View {
    Text(format(Int(value.rounded()))).monospacedDigit()
  }
}

/// Pops in once when it appears: from small to a little past its size, then settles.
/// `once: false` leaves it as it is (a tile that is not new).
struct PopIn: ViewModifier {
  var delay: Double = 0
  var once = true
  @State private var on = false
  @Environment(\.accessibilityReduceMotion) private var still
  func body(content: Content) -> some View {
    let shown = on || still || !once
    content
      .scaleEffect(shown ? 1 : 0.6)
      .opacity(shown ? 1 : 0)
      .onAppear {
        guard !still, once else { return }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.55).delay(delay)) { on = true }
      }
  }
}

/// Bumps each time `count` goes up: a little larger and back (the web's .moment-bump).
struct Bump: ViewModifier {
  let count: Int
  @Environment(\.accessibilityReduceMotion) private var still
  func body(content: Content) -> some View {
    content.keyframeAnimator(initialValue: 1.0, trigger: count) { view, k in
      view.scaleEffect(k)
    } keyframes: { _ in
      CubicKeyframe(still ? 1 : 1.12, duration: 0.18)
      CubicKeyframe(1, duration: 0.18)
    }
  }
}

/// The chips that fly up off a price as it is paid (the web's .lk-chip-burst).
struct ChipBurst: View {
  @State private var gone = false
  @Environment(\.accessibilityReduceMotion) private var still
  private static let paths: [(x: CGFloat, y: CGFloat, delay: Double)] = [
    (-26, -70, 0), (8, -92, 0.07), (38, -64, 0.14), (-6, -110, 0.21), (56, -96, 0.28), (22, -122, 0.35),
  ]

  var body: some View {
    if !still {
      ZStack {
        ForEach(Array(Self.paths.enumerated()), id: \.offset) { _, p in
          ChipPicture(kind: .inline, size: 22)
            .offset(x: gone ? p.x : 0, y: gone ? p.y : 0)
            .rotationEffect(.degrees(gone ? 200 : 0))
            .scaleEffect(gone ? 0.6 : 1)
            .opacity(gone ? 0 : 1)
            .animation(.easeOut(duration: 0.76).delay(p.delay), value: gone)
        }
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      .onAppear { gone = true }
    }
  }
}
