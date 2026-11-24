import SwiftUI
import Testing
import UIKit
@testable import WhereWattsGo

/// Home's Hours, See the split and Cut list rows draw their icons in the copper accent, as the board does.
@MainActor
struct LinkIconTests {
  @Test func theLinkIconsAreCopper() throws {
    let links = WattsLinks(links: [WattsLink(key: "hours_title", id: "t.hours", icon: T.icon.hours, action: {})])
      .frame(width: 320).environment(\.colorScheme, .light)
    let renderer = ImageRenderer(content: links)
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    let w = image.width, h = image.height
    var data = [UInt8](repeating: 0, count: w * h * 4)
    let context = try #require(CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                         space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    UIColor(Theme.light.accentText).getRed(&r, green: &g, blue: &b, alpha: &a)
    let copper = [r, g, b].map { Int($0 * 255) }
    // Only the icon column, the first 60 points: the words are not copper.
    var hits = 0
    for y in 0..<h { for x in 0..<min(w, 120) {
      let i = (y * w + x) * 4
      if data[i + 3] > 200, zip([Int(data[i]), Int(data[i + 1]), Int(data[i + 2])], copper).allSatisfy({ abs($0 - $1) < 24 }) { hits += 1 }
    } }
    #expect(hits > 20, "copper pixels in the icon column: \(hits)")
  }
}
