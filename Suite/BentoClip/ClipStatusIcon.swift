import AppKit

enum ClipStatusIcon {
  static func image(recording: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 22, height: 20), flipped: false) { _ in
      let ink = NSColor(srgbRed: 0.17, green: 0.10, blue: 0.08, alpha: 1)
      let amber = NSColor(srgbRed: 1, green: 0.62, blue: 0.12, alpha: 1)
      func tile(
        _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
        _ radius: CGFloat, _ color: NSColor
      ) {
        color.setFill()
        NSBezierPath(
          roundedRect: NSRect(x: x, y: y, width: w, height: h),
          xRadius: radius, yRadius: radius
        ).fill()
      }
      // The two Bento tiles peek out behind the clipboard.
      tile(0, 1, 12, 17, 3, ink)
      tile(1, 10, 4, 6.5, 1.5, recording ? .systemMint : .lightGray)
      tile(1, 2.5, 4, 6, 1.5, recording ? .systemPurple : .lightGray)
      tile(4, 0, 18, 18, 3.5, ink)
      tile(5.5, 1.5, 15, 15, 2, recording ? amber : .lightGray)
      tile(8, 13, 10, 7, 2.5, ink)
      tile(10, 15, 6, 3, 1, .white)
      if recording {
        tile(8, 8.5, 10, 2.5, 1, ink)
        tile(8, 4, 7, 2.5, 1, ink)
      } else {
        for x: CGFloat in [9, 14] { tile(x, 4, 3, 7, 0.75, ink) }
      }
      return true
    }
    image.isTemplate = false
    image.accessibilityDescription = recording ? "BentoClip recording" : "BentoClip paused"
    return image
  }
}
