import KubbPitch
import SwiftUI
import UIKit

/// A tag, small under its name, with COPY (Throwing Wood 3.0; the web's
/// src/ui/tag-line.js): every player, lasting pitch and kept game shows its tag. Quiet on
/// purpose: the name is what a player reads first, the tag is for finding and sharing.
/// Nothing for no tag (a Quick Pitch, a guest, a bot). COPY puts the tag on the
/// pasteboard and says COPIED for a moment.
struct TagLine: View {
  let tag: String?
  var id = "tag-line"
  /// The lobby and its sheets' look (the web's `.lobby .tag-text`): the tag as an ink chip,
  /// COPY a display word beside it.
  var chip = false
  @State private var copied = false
  @State private var timer: Task<Void, Never>?

  var body: some View {
    if let shown = Tags.read(tag) {
      HStack(spacing: chip ? 10 : 6) {
        Text(shown).font(.system(size: chip ? 15 : 14, weight: chip ? .heavy : .medium, design: .monospaced))
          .foregroundStyle(chip ? Color.woodInk : Color.woodMuted)
          .padding(.horizontal, chip ? 8 : 0).padding(.vertical, chip ? 3 : 0)
          .overlay {
            if chip { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.woodInk, lineWidth: 2) }
          }
          .textSelection(.enabled)
          .accessibilityIdentifier(id)
        Button {
          UIPasteboard.general.string = shown
          copied = true
          timer?.cancel()
          timer = Task {
            try? await Task.sleep(for: Tags.copiedFor)
            if !Task.isCancelled { copied = false }
          }
        } label: {
          Text(copied ? Tags.copied : Tags.copy)
            .font(chip ? displayFont(16, relativeTo: .subheadline) : bodyFont(14, .bold, relativeTo: .subheadline))
            .underline(true, color: .woodInk).foregroundStyle(Color.woodInk)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 4).frame(minWidth: TW.touch, minHeight: TW.touch).contentShape(Rectangle())
        }
        .buttonStyle(.gamePlain)
        .accessibilityLabel(copied ? Tags.copied : Tags.copyLabel(shown))
        .accessibilityIdentifier("\(id)-copy")
      }
      .frame(minHeight: TW.touch)
      .onDisappear { timer?.cancel() }
    }
  }
}
