import AppKit

// Only the main control uses color. Group shortcuts keep their monochrome template symbols.
enum BarStatusIcon {
  private static let normal = draw(collapsed: false)
  private static let hidden = draw(collapsed: true)

  static func image(collapsed: Bool) -> NSImage {
    collapsed ? hidden : normal
  }

  private static func draw(collapsed: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 29, height: 20), flipped: false) { bounds in
      func color(_ rgb: Int) -> NSColor {
        NSColor(
          srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
          blue: CGFloat(rgb & 255) / 255, alpha: 1)
      }
      func tile(_ rect: NSRect, _ radius: CGFloat, _ top: Int, _ bottom: Int) {
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        NSGradient(starting: color(top), ending: color(bottom))?.draw(in: path, angle: -90)
      }

      // A dark rim separates the bright compartments from light and tinted menu bars.
      color(0x151931).setFill()
      NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5).fill()
      tile(NSRect(x: 1.5, y: 10.75, width: 6, height: 7.75), 2.25, 0x87ffeb, 0x1cddc9)
      tile(NSRect(x: 1.5, y: 1.5, width: 6, height: 7.75), 2.25, 0xc7baff, 0x9277ff)
      tile(NSRect(x: 9, y: 1.5, width: 18.5, height: 17), 3.5, 0xffb39a, 0xff5778)

      let ink = color(0x391431)
      ink.setFill()
      ink.setStroke()
      if collapsed {
        let chevron = NSBezierPath()
        chevron.move(to: NSPoint(x: 20.5, y: 14))
        chevron.line(to: NSPoint(x: 16, y: 10))
        chevron.line(to: NSPoint(x: 20.5, y: 6))
        chevron.lineWidth = 2.75
        chevron.lineCapStyle = .round
        chevron.lineJoinStyle = .round
        chevron.stroke()
      } else {
        func slider(_ x: CGFloat, _ y: CGFloat) {
          NSBezierPath(
            roundedRect: NSRect(x: 11.5, y: y - 1, width: 13.5, height: 2),
            xRadius: 1, yRadius: 1
          ).fill()
          NSBezierPath(ovalIn: NSRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5)).fill()
        }
        slider(20.5, 13)
        slider(16, 7)
      }
      return true
    }
    image.isTemplate = false
    image.accessibilityDescription = collapsed ? "BentoBar, icons collapsed" : "BentoBar"
    return image
  }
}
