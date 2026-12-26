// Render the app's local vector artwork at every Finder icon resolution.
import AppKit

func rgb(_ v: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255,
    blue: CGFloat(v & 255) / 255, alpha: 1)
}
func gradient(_ shape: NSBezierPath, _ top: Int, _ bottom: Int) {
  NSGradient(starting: rgb(top), ending: rgb(bottom))!.draw(in: shape, angle: -90)
}
func shadow(_ y: CGFloat, _ blur: CGFloat, _ a: CGFloat) {
  let s = NSShadow()
  s.shadowOffset = NSSize(width: 0, height: y)
  s.shadowBlurRadius = blur
  s.shadowColor = rgb(0x001736).withAlphaComponent(a)
  s.set()
}
// The two left compartments form the family mark. The larger cell identifies the tool.
func suiteIcon(_ app: String) {
  func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
  }
  func tile(_ path: NSBezierPath, _ top: Int, _ bottom: Int) {
    gradient(path, top, bottom)
    NSColor.white.withAlphaComponent(0.28).setStroke()
    path.lineWidth = 4
    path.stroke()
  }
  func line(_ points: [(CGFloat, CGFloat)], _ width: CGFloat) {
    let p = NSBezierPath()
    for (index, xy) in points.enumerated() {
      let pt = NSPoint(x: xy.0, y: xy.1)
      if index == 0 { p.move(to: pt) } else { p.line(to: pt) }
    }
    p.lineWidth = width
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    p.stroke()
  }
  let base = box(100, 100, 824, 824, 191)
  NSGraphicsContext.saveGraphicsState()
  shadow(-14, 22, 0.32)
  rgb(0x14203c).setFill()
  base.fill()
  NSGraphicsContext.restoreGraphicsState()
  tile(base, 0x32426d, 0x101832)
  NSGraphicsContext.saveGraphicsState()
  shadow(-9, 13, 0.25)
  tile(box(181, 535, 167, 308, 63), 0x8dffec, 0x2ad2c6)
  tile(box(181, 181, 167, 308, 63), 0xc7bcff, 0x8878fd)
  let cell = box(393, 181, 450, 662, 88)
  if app == "Bento" {
    tile(box(393, 448, 450, 395, 85), 0xffffff, 0xd6e8ff)
    tile(box(393, 181, 450, 222, 75), 0xffdc98, 0xff9463)
    NSGraphicsContext.restoreGraphicsState()
    return
  }
  let colors: [String: (Int, Int, Int)] = [
    "BentoClean": (0x9ae9ff, 0x46aafa, 0x102e5b),
    "BentoSnap": (0xe1ccff, 0xad89fc, 0x382165),
    "BentoClip": (0xffde93, 0xffa550, 0x5d301d),
    "BentoPower": (0xb2ffda, 0x37d790, 0x083e3f),
    "BentoBar": (0xffb6a8, 0xfd6779, 0x581d3d),
  ]
  guard let (a, b, ink) = colors[app] else { fatalError("Unknown app") }
  tile(cell, a, b)
  NSGraphicsContext.restoreGraphicsState()
  rgb(ink).setFill()
  rgb(ink).setStroke()
  switch app {
  case "BentoBar":
    box(454, 602, 328, 88, 39).fill()
    box(454, 469, 203, 83, 32).fill()
    box(694, 469, 88, 83, 32).fill()
    box(454, 339, 328, 82, 34).fill()
  case "BentoClip":
    let p = box(490, 339, 256, 320, 42)
    p.lineWidth = 43
    p.stroke()
    box(542, 606, 152, 96, 35).fill()
    line([(559, 522), (677, 522)], 33)
    line([(559, 447), (636, 447)], 33)
  case "BentoClean":
    let spark = NSBezierPath()
    spark.move(to: NSPoint(x: 613, y: 716))
    spark.curve(
      to: .init(x: 789, y: 510), controlPoint1: .init(x: 638, y: 565),
      controlPoint2: .init(x: 651, y: 550))
    spark.curve(
      to: .init(x: 613, y: 305), controlPoint1: .init(x: 651, y: 474),
      controlPoint2: .init(x: 638, y: 455))
    spark.curve(
      to: .init(x: 441, y: 510), controlPoint1: .init(x: 590, y: 453),
      controlPoint2: .init(x: 572, y: 473))
    spark.curve(
      to: .init(x: 613, y: 716), controlPoint1: .init(x: 572, y: 552),
      controlPoint2: .init(x: 590, y: 568))
    spark.fill()
    line([(734, 636), (734, 714)], 26)
    line([(695, 675), (773, 675)], 26)
  case "BentoPower":
    let p = NSBezierPath()
    p.move(to: .init(x: 647, y: 735))
    for v in [(456, 478), (586, 478), (553, 290), (779, 552), (643, 552), (680, 735)] {
      p.line(to: .init(x: CGFloat(v.0), y: CGFloat(v.1)))
    }
    p.close()
    p.fill()
  case "BentoSnap":
    let p = box(464, 373, 308, 278, 43)
    p.lineWidth = 43
    p.stroke()
    line([(617, 638), (617, 385)], 38)
    line([(472, 568), (758, 568)], 35)
  default: break
  }
}
let dir = URL(fileURLWithPath: CommandLine.arguments[1])
for n in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = n * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
    let factor = CGFloat(pixels) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: factor, y: factor)
    suiteIcon(CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "BentoClean")
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(n)x\(n)" + (scale == 2 ? "@2x" : "") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(name))
  }
}
func chunk(_ key: String, _ content: Data) -> Data {
  var count = UInt32(8 + content.count).bigEndian
  return Data(key.utf8) + withUnsafeBytes(of: &count) { Data($0) } + content
}
let keys = [
  ["icp4", "ic11"], ["icp5", "ic12"], ["ic07", "ic13"], ["ic08", "ic14"], ["ic09", "ic10"],
]
var body = Data()
for (i, n) in [16, 32, 128, 256, 512].enumerated() {
  for index in 0..<2 {
    let name = "icon_\(n)x\(n)" + (index == 1 ? "@2x" : "") + ".png"
    body += chunk(keys[i][index], try Data(contentsOf: dir.appendingPathComponent(name)))
  }
}
try chunk("icns", body).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
