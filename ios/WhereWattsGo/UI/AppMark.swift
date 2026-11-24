import SwiftUI

/// The app mark: an ink tile with a copper wire running into three rising bars (warm white, warm white, copper). It
/// always uses the default palette's light colours, so the header mark matches the app icon in light and dark.
struct AppMark: View {
  var size: CGFloat
  var square = false

  var body: some View {
    let light = Theme.light
    Canvas { context, frame in
      let unit = frame.width / 1024
      func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit), cornerRadius: 30 * unit)
      }
      context.fill(Path(roundedRect: CGRect(origin: .zero, size: frame), cornerRadius: square ? 0 : frame.width * 0.25),
                   with: .color(light.text))
      var wire = Path()
      wire.move(to: CGPoint(x: -40 * unit, y: 744 * unit))
      wire.addLine(to: CGPoint(x: 284 * unit, y: 744 * unit))
      context.stroke(wire, with: .color(light.main), style: StrokeStyle(lineWidth: 56 * unit, lineCap: .round))
      context.fill(box(336, 548, 128, 224), with: .color(light.background))
      context.fill(box(504, 408, 128, 364), with: .color(light.background))
      context.fill(box(672, 252, 128, 520), with: .color(light.main))
    }
    .frame(width: size, height: size)
    .clipShape(RoundedRectangle(cornerRadius: square ? 0 : size * 0.25))
    .accessibilityHidden(true)
  }
}

/// The mark beside the app name: the app icon as a tile, as a home screen shows it. The AppMark image set
/// (tools/app_mark.py, from the board icon SVG) shows; without it the drawn mark above shows.
struct AppTile: View {
  var size: CGFloat

  var body: some View {
    Group {
      if let image = UIImage(named: "AppMark") {
        Image(uiImage: image).resizable().interpolation(.high).scaledToFill()
      } else {
        AppMark(size: size, square: true)
      }
    }
    .frame(width: size, height: size)
    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    .accessibilityHidden(true)
  }
}
