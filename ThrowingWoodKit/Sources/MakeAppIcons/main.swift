// Writes the app's icons into its asset catalogue from the game's own king drawing
// (KubbRenderer's AppIconArt): one icon set per entry of `AppIconArt.icons`, each a
// single 1024 px PNG, the primary with its dark and tinted appearances.
//
//   swift run --package-path ThrowingWoodKit make-app-icons [<Assets.xcassets>]
//
// (scripts/make-app-icons.sh). With no path it writes ThrowingWood/Assets.xcassets
// beside the package. Icon sets it does not make are left alone.
import CoreGraphics
import Foundation
import ImageIO
import KubbRenderer
import UniformTypeIdentifiers

let here = URL(fileURLWithPath: #filePath)
let catalogue =
  CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) }
  ?? here.deletingLastPathComponent().appending(path: "../../../ThrowingWood/Assets.xcassets").standardized

func png(_ image: CGImage, _ url: URL) throws {
  guard let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    throw CocoaError(.fileWriteUnknown)
  }
  CGImageDestinationAddImage(out, image, nil)
  guard CGImageDestinationFinalize(out) else { throw CocoaError(.fileWriteUnknown) }
}

func json(_ value: Any) throws -> Data {
  var data = try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys])
  data.append(0x0a)
  return data
}

if CommandLine.arguments.dropFirst().first == "--tvos" {
  // The Apple TV's brand assets (docs/TVOS.md): the layered icon at its two home screen
  // scales and the App Store's size, Front the king and Back Park, and the static Top
  // Shelf picture, standard and wide, each at 1x and 2x.
  let catalog = here.deletingLastPathComponent().appending(path: "../../../ThrowingWoodTV/Assets.xcassets").standardized
  let brand = catalog.appending(path: "App Icon & Top Shelf Image.brandassets")
  let info: [String: Any] = ["author": "make-app-icons", "version": 1]
  func write(_ dir: URL, _ contents: [String: Any]) throws {
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try json(contents.merging(["info": info]) { a, _ in a }).write(to: dir.appending(path: "Contents.json"))
  }
  func stack(_ name: String, width: Int, height: Int, scales: [Int]) throws {
    let dir = brand.appending(path: "\(name).imagestack")
    for layer in ["Front", "Back"] {
      let set = dir.appending(path: "\(layer).imagestacklayer/Content.imageset")
      var images: [[String: Any]] = []
      for scale in scales {
        let file = "\(layer)@\(scale)x.png"
        guard
          let image = AppIconArt.tvLayer(foreground: layer == "Front", width: width * scale, height: height * scale, zoom: 1.6)
        else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        try png(image, set.appending(path: file))
        images.append(["filename": file, "idiom": "tv", "scale": "\(scale)x"])
      }
      try write(set, ["images": images])
      try write(set.deletingLastPathComponent(), [:])
    }
    try write(dir, ["layers": ["Front", "Back"].map { ["filename": "\($0).imagestacklayer"] }])
  }
  func shelf(_ name: String, width: Int, height: Int) throws {
    let set = brand.appending(path: "\(name).imageset")
    var images: [[String: Any]] = []
    for scale in [1, 2] {
      let file = "\(name.replacingOccurrences(of: " ", with: ""))@\(scale)x.png"
      guard let image = AppIconArt.tvLayer(foreground: false, width: width * scale, height: height * scale, zoom: 4)
      else { throw CocoaError(.fileWriteUnknown) }
      // the king over his field, flattened: the shelf takes one opaque picture
      let ctx = CGContext(
        data: nil, width: width * scale, height: height * scale, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      let rect = CGRect(x: 0, y: 0, width: width * scale, height: height * scale)
      ctx.draw(image, in: rect)
      if let king = AppIconArt.tvLayer(foreground: true, width: width * scale, height: height * scale, zoom: 4) {
        ctx.draw(king, in: rect)
      }
      try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
      try png(ctx.makeImage()!, set.appending(path: file))
      images.append(["filename": file, "idiom": "tv", "scale": "\(scale)x"])
    }
    try write(set, ["images": images])
  }
  try? FileManager.default.removeItem(at: brand)
  try stack("App Icon - App Store", width: 1280, height: 768, scales: [1])
  try stack("App Icon", width: 400, height: 240, scales: [1, 2])
  try shelf("Top Shelf Image", width: 1920, height: 720)
  try shelf("Top Shelf Image Wide", width: 2320, height: 720)
  try write(brand, [
    "assets": [
      ["filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"],
      ["filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"],
      ["filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"],
      ["filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"],
    ]
  ])
  try write(catalog, [:])
  exit(0)
}

for icon in AppIconArt.icons where !icon.kept {
  let set = catalogue.appending(path: "\(icon.asset).appiconset")
  try? FileManager.default.removeItem(at: set)
  try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
  let variants: [AppIconArt.Variant] = icon.asset == AppIconArt.primary ? AppIconArt.Variant.allCases : [.any]
  var images: [[String: Any]] = []
  for variant in variants {
    let file = variant == .any ? "\(icon.asset).png" : "\(icon.asset)-\(variant.rawValue).png"
    guard let image = AppIconArt.image(icon, variant: variant) else {
      FileHandle.standardError.write(Data("could not draw \(icon.asset) \(variant)\n".utf8))
      exit(1)
    }
    try png(image, set.appending(path: file))
    var entry: [String: Any] = ["filename": file, "idiom": "universal", "platform": "ios", "size": "1024x1024"]
    if variant != .any {
      entry["appearances"] = [["appearance": "luminosity", "value": variant.rawValue]]
    }
    images.append(entry)
  }
  try json(["images": images, "info": ["author": "make-app-icons", "version": 1]])
    .write(to: set.appending(path: "Contents.json"))
  print("\(icon.asset): \(AppIconArt.name(icon)), \(variants.map(\.rawValue).joined(separator: ", "))")
}
