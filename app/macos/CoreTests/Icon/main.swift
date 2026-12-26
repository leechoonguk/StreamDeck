import AppKit
import Foundation

// Renders the app icon into the asset catalog: the keypad itself — two knobs
// over nine keys, one of them lit — on a violet tile. Drawn with CoreGraphics at
// every catalog size, so no bitmap is ever scaled.
//
//   streamdeck-icon <path to AppIcon.appiconset>

let catalogSizes: [(points: Int, scale: Int)] = [
  (16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2),
]

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
  CGColor(
    red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
    blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
  CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// Fills `path` with a top-to-bottom gradient.
func fill(_ path: CGPath, _ top: UInt32, _ bottom: UInt32, in g: CGContext) {
  let box = path.boundingBox
  let gradient = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color(top), color(bottom)] as CFArray, locations: [0, 1])!
  g.saveGState()
  g.addPath(path)
  g.clip()
  g.drawLinearGradient(
    gradient, start: CGPoint(x: box.midX, y: box.maxY), end: CGPoint(x: box.midX, y: box.minY), options: [])
  g.restoreGState()
}

/// The path's shadow, drawn under what fills it next.
func shadow(_ path: CGPath, _ tint: CGColor, dy: CGFloat, blur: CGFloat, in g: CGContext) {
  g.saveGState()
  g.setShadow(offset: CGSize(width: 0, height: dy), blur: blur, color: tint)
  g.setFillColor(color(0x2A2140))
  g.addPath(path)
  g.fillPath()
  g.restoreGState()
}

/// Draws the icon in a 1024-unit space. Below 64 pixels the fine parts go and
/// the keys grow, so it still reads as a keypad with one lit key.
func drawIcon(in g: CGContext, pixels: Int) {
  let small = pixels < 64
  // macOS icon template: the artwork fills an 824pt rounded square centred in 1024.
  let tile = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 185)
  // A context's shadow ignores its scale, so it is sized in pixels here.
  let unit = CGFloat(pixels) / 1024
  shadow(tile, color(0x000000, alpha: 0.35), dy: -12 * unit, blur: 28 * unit, in: g)
  fill(tile, 0xA98BFF, 0x4B2BC4, in: g)

  let slab = rounded(
    small ? CGRect(x: 180, y: 180, width: 664, height: 664) : CGRect(x: 262, y: 192, width: 500, height: 640), 92)
  if !small { shadow(slab, color(0x1B0A66, alpha: 0.55), dy: -18 * unit, blur: 36 * unit, in: g) }
  fill(slab, 0x3B3450, 0x1D1829, in: g)

  if !small {
    for x in [CGFloat(396), 628] {
      let knob = CGPath(ellipseIn: CGRect(x: x - 66, y: 656, width: 132, height: 132), transform: nil)
      shadow(knob, color(0x000000, alpha: 0.5), dy: -8 * unit, blur: 14 * unit, in: g)
      fill(knob, 0xF4F1FF, 0xB9B1D6, in: g)
      fill(CGPath(ellipseIn: CGRect(x: x - 46, y: 676, width: 92, height: 92), transform: nil), 0xD9D3EE, 0xF7F5FF, in: g)
      g.setFillColor(color(0x4B2BC4))
      g.addPath(rounded(CGRect(x: x - 7, y: 726, width: 14, height: 38), 7))
      g.fillPath()
    }
  }

  let side: CGFloat = small ? 168 : 126
  let gap: CGFloat = small ? 36 : 20
  let left = 512 - (side * 3 + gap * 2) / 2
  let bottom: CGFloat = small ? left : 224
  for row in 0..<3 {
    for column in 0..<3 {
      let key = rounded(
        CGRect(
          x: left + CGFloat(column) * (side + gap), y: bottom + CGFloat(row) * (side + gap),
          width: side, height: side), small ? 40 : 30)
      if row == 1, column == 1 {
        shadow(key, color(0xFFB340, alpha: 0.9), dy: 0, blur: 44 * unit, in: g)
        fill(key, 0xFFE07A, 0xFF9A1F, in: g)
      } else {
        fill(key, small ? 0xB7AED6 : 0x7D7399, small ? 0x8E83B5 : 0x574E73, in: g)
      }
    }
  }
}

func render(pixels: Int) -> Data {
  let context = CGContext(
    data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
  drawIcon(in: context, pixels: pixels)
  return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 2 else {
  print("usage: streamdeck-icon <AppIcon.appiconset>")
  exit(2)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
var entries: [[String: String]] = []
for (points, scale) in catalogSizes {
  let name = scale == 1 ? "icon_\(points).png" : "icon_\(points)@\(scale)x.png"
  try render(pixels: points * scale).write(to: folder.appendingPathComponent(name))
  entries.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
}
let manifest: [String: Any] = ["images": entries, "info": ["author": "streamdeck-icon", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
try (String(decoding: json, as: UTF8.self) + "\n").write(
  to: folder.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("wrote \(entries.count) sizes")
