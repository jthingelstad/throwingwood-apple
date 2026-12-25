import CoreGraphics

/// A mode's foot, Kubb's own (the web's modes share its tray, src/ui and layout.js barParts):
/// ARC and TILT, THROW and the emote button. Upright they stand in a row at the foot, on a
/// wide screen in a column at the right. No dark band: each control has its own ground.
public struct ModeFoot: Equatable, Sendable {
  public var plates: TrayFrames
  public var hint: CGRect
  public var emote: CGRect
  /// The map: beside the score on a wide screen, under its right end upright.
  public var minimap: CGRect
  /// A wide screen's parts; nil upright.
  public var wide: MatchLook.Wide?

  /// Whole-screen points. `header`: the foot of the score, which an open plate stays under;
  /// `strip`: how tall the score is; `corner`: the foot of what stands over the map upright,
  /// where the score leaves it the room beside it.
  public init(size: CGSize, safe: ScreenInsets, header: CGFloat? = nil, strip: CGFloat? = nil, corner: CGFloat? = nil) {
    if WideLayout.isWide(size) {
      let look = MatchLook.wide(size: size, safe: safe, side: .right, stripHeight: strip)
      (plates, hint, emote, minimap, wide) = (look.plates, look.hint, look.emote, look.minimap, look)
    } else {
      let look = MatchLook.tall(size: size, safe: safe, side: .right, headerBottom: header)
      (plates, hint, emote, minimap) = (look.plates, look.hint, look.emote, look.minimap)
      if let corner { minimap = MatchLook.tall(size: size, safe: safe, side: .right, headerBottom: corner).minimap }
    }
  }

  /// The emote button's place while the raising panel has the foot (the map is not shown then).
  public func raisedEmote(under header: CGRect, safe: ScreenInsets) -> CGRect {
    let t = MatchLook.tune
    let at = wide == nil ? CGPoint(x: safe.left + t.plateEdge, y: header.maxY + t.mapGap)
      : CGPoint(x: minimap.minX, y: wide?.stacked == true ? header.maxY + t.mapGap : safe.top + MatchLook.raisedEmoteTop)
    return CGRect(origin: at, size: CGSize(width: t.emote, height: t.emote))
  }

  /// The room the foot takes at the screen's right end or, upright, over its whole width.
  public func height(in size: CGSize) -> CGFloat { size.height - min(hint.minY, emote.minY) }
}
