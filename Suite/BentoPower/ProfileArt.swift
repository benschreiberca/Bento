import SwiftUI

/// Small vector scenes sized for the five use-case choices.
struct ProfileArt: View {
  let profile: Profile
  var body: some View {
    Canvas { ctx, size in
      let ink = Color(red: 0.10, green: 0.20, blue: 0.32)
      let teal = Color(red: 0.03, green: 0.68, blue: 0.59)
      let blue = Color(red: 0.18, green: 0.46, blue: 0.95)
      let purple = Color(red: 0.51, green: 0.37, blue: 0.9)
      let steel = Color(red: 0.50, green: 0.61, blue: 0.73)
      let pale = Color(red: 0.78, green: 0.85, blue: 0.94)
      let accent: Color
      switch profile {
      case .server: accent = teal
      case .headless: accent = blue
      case .desk: accent = purple
      case .everyday: accent = Color(red: 0.06, green: 0.63, blue: 0.82)
      case .travel: accent = Color(red: 0.95, green: 0.54, blue: 0.17)
      }
      func rect(
        _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ c: Color,
        _ bottom: Color? = nil
      ) {
        let path = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
        ctx.fill(
          path,
          with: .linearGradient(
            Gradient(colors: [c, bottom ?? c]), startPoint: .init(x: x, y: y),
            endPoint: .init(x: x + w * 0.25, y: y + h)))
      }
      func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        ctx.fill(
          Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
          with: .color(color))
      }
      func line(_ a: CGPoint, _ b: CGPoint, _ c: Color, _ width: CGFloat = 1.6) {
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        ctx.stroke(path, with: .color(c), style: StrokeStyle(lineWidth: width, lineCap: .round))
      }
      dot(43, 28, 25, accent.opacity(0.10))
      dot(15, 17, 2, accent.opacity(0.42))
      dot(72, 37, 2.5, accent.opacity(0.40))
      dot(68, 9, 1.5, accent.opacity(0.58))
      ctx.fill(
        Path(ellipseIn: CGRect(x: 12, y: 47, width: 62, height: 5)), with: .color(ink.opacity(0.14))
      )
      switch profile {
      case .server:
        for n in 0..<3 {
          let y = CGFloat(n) * 13 + 9
          rect(18, y, 48, 14, 4, steel, ink)
          rect(18, y + 3, 48, 11, 3, Color(red: 0.17, green: 0.31, blue: 0.4), ink)
          rect(23, y + 7, 16, 2.5, 1.25, teal.opacity(0.92))
          dot(54, y + 8, 1.6, .white)
          dot(60, y + 8, 1.6, Color(red: 0.39, green: 1, blue: 0.72))
        }
      case .headless:
        for x: CGFloat in [20, 42, 64] {
          let y: CGFloat = x == 42 ? 8 : 17
          line(.init(x: 42, y: 32), .init(x: x, y: y), blue.opacity(0.65), 2.3)
          dot(x, y, 5.5, blue)
          dot(x, y, 2, .white)
        }
        rect(17, 29, 50, 18, 6, steel, ink)
        rect(17, 27, 50, 13, 6, .white, pale)
        rect(37, 32, 10, 3, 1.5, blue)
        dot(58, 43, 1.3, .green)
      case .desk, .everyday:
        let desk = profile == .desk
        let x: CGFloat = desk ? 14 : 18
        let y: CGFloat = desk ? 7 : 12
        let w: CGFloat = 84 - 2 * x
        let h: CGFloat = desk ? 33 : 31
        rect(37, 36, 10, 11, 1, steel, pale)
        rect(29, 46, 26, 3, 1.5, pale, steel)
        rect(x, y, w, h, 4, ink)
        rect(x + 2.5, y + 2.5, w - 5, h - 5, 2, accent, desk ? .indigo : blue)
        var sky = ctx
        sky.clip(
          to: Path(
            roundedRect: CGRect(x: x + 2.5, y: y + 2.5, width: w - 5, height: h - 5),
            cornerRadius: 2))
        sky.fill(
          Path(ellipseIn: CGRect(x: x - 11, y: y + 12, width: w, height: 39)),
          with: .color(.white.opacity(0.26)))
        sky.fill(
          Path(ellipseIn: CGRect(x: x + 9, y: y + 15, width: w, height: 30)),
          with: .color(desk ? purple : teal))
        sky.fill(
          Path(ellipseIn: CGRect(x: x + 19, y: y + 20, width: w, height: 21)),
          with: .color(.white.opacity(0.28)))
        sky.fill(
          Path(ellipseIn: CGRect(x: x + w - 17, y: y + 6, width: 6, height: 6)),
          with: .color(.white.opacity(0.85)))
        if !desk {
          rect(12, 42, 60, 6, 3, pale, steel)
          rect(36, 42, 12, 2, 1, steel)
        }
      case .travel:
        rect(34, 10, 16, 10, 3, ink)
        rect(37, 13, 10, 7, 2, .white)
        rect(23, 44, 5, 6, 2, ink)
        rect(56, 44, 5, 6, 2, ink)
        rect(18, 16, 48, 30, 6, Color(red: 1, green: 0.74, blue: 0.33), accent)
        for x: CGFloat in [26, 54] { rect(x, 16, 4, 30, 1, ink.opacity(0.72)) }
        var symbol = ctx
        symbol.translateBy(x: 42, y: 31)
        symbol.rotate(by: .degrees(-25))
        symbol.draw(
          Text(Image(systemName: "airplane")).font(.system(size: 17, weight: .bold))
            .foregroundColor(.white), at: .zero)
      }
    }.frame(width: 84, height: 56).accessibilityHidden(true)
  }
}
