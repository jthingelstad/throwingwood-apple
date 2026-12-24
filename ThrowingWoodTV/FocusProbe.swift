import SwiftUI
import UIKit

extension View {
  /// A Debug build's UI test (`TV_FOCUS_PROBE=1`) reads what really has the focus: XCTest's
  /// own `hasFocus` sometimes says nothing does, on every element, with NEW PITCH plainly
  /// focused (ThrowingWoodTVUITests/Remote.swift). Nothing is drawn or read otherwise.
  @ViewBuilder func focusProbed() -> some View {
    #if DEBUG
      if FocusProbe.on { overlay(alignment: .topLeading) { FocusProbe() } } else { self }
    #else
      self
    #endif
  }
}

#if DEBUG
  /// The focus system's focused item as `x y width height Type` on the screen, or `none`. It is
  /// asked, never the app's own idea of the focus, so a focus that is really missing reads
  /// as missing.
  private struct FocusProbe: View {
    static let on = ProcessInfo.processInfo.environment["TV_FOCUS_PROBE"] == "1"
    @State private var text = "none"
    var body: some View {
      Text(text).font(.system(size: 14)).opacity(0.01)
        .accessibilityIdentifier("focus-probe").accessibilityLabel(text)
        .task {
          while !Task.isCancelled {
            let now = Self.read()
            if now != text { text = now }
            try? await Task.sleep(for: .milliseconds(100))
          }
        }
    }

    private static func read() -> String {
      for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
        guard let item = scene.focusSystem?.focusedItem else { continue }
        var parent = item.parentFocusEnvironment
        while let at = parent {
          if let container = at.focusItemContainer {
            let r = container.coordinateSpace.convert(item.frame, to: scene.screen.coordinateSpace)
            return [r.minX, r.minY, r.width, r.height].map { String(Int($0.rounded())) }.joined(separator: " ")
              + " " + String(describing: type(of: item)).replacing(" ", with: "")
          }
          parent = at.parentFocusEnvironment
        }
        return "unplaced \(type(of: item))"
      }
      return "none"
    }
  }
#endif
