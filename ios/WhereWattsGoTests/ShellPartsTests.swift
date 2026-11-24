import Foundation
import SwiftUI
import Testing
import UIKit
@testable import WhereWattsGo

/// The redesign's shared iPhone parts: every icon a view names is in the bundled icon font, the tab bar keeps the
/// columns the boards draw, and a light and dark colour can be read while drawing off the main thread.
@MainActor
struct ShellPartsTests {
  static let app = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "WhereWattsGo")

  @Test func everyIconNameIsInTheIconFont() throws {
    var names: [String] = []
    let icon = try String(contentsOf: Self.app.appending(path: "UI/Icon.swift"), encoding: .utf8)
    names += icon.matches(of: /static let \w+ = "([a-z_.]+)"/).map { String($0.1) }
    let theme = try String(contentsOf: Self.app.appending(path: "UI/Theme.swift"), encoding: .utf8)
    names += theme.matches(of: /static let \w+Icon = "([a-z_.]+)"/).map { String($0.1) }
    for dir in ["UI", "Screens", "Domain/Screens"] {
      let base = Self.app.appending(path: dir)
      for f in try FileManager.default.contentsOfDirectory(atPath: base.path) where f.hasSuffix(".swift") {
        let text = try String(contentsOf: base.appending(path: f), encoding: .utf8)
        names += text.matches(of: /SymbolIcon\("([^"]+)"/).map { String($0.1) }
      }
    }
    #expect(names.count > 30)
    let missing = names.map { $0.hasSuffix(".fill") ? String($0.dropLast(5)) : $0 }.filter { Sym.codes[$0] == nil }
    #expect(missing.isEmpty, "not in symbols.txt: \(missing)")
  }

  @Test func tabsKeepOneRowAtNormalTextAndTwoColumnsAtTheLargestText() {
    #expect(TabGrid.columns(width: 390 - 32, count: 4, minColumn: TabGrid.column(60), gap: 12) == 4)
    #expect(TabGrid.columns(width: 320 - 32, count: 4, minColumn: TabGrid.column(180), gap: 12) == 2)
  }

  /// SwiftUI resolves a colour on its render thread, not only the main one. A light and dark colour whose closure
  /// belonged to the main actor stopped the app there (EXC_BREAKPOINT in Palette.init(light:dark:)).
  @Test func aLightAndDarkColourResolvesOffTheMainThread() async {
    let color = UIColor(Palette(light: ["text": 0x112233], dark: ["text": 0x445566]).text)
    let hex = await Task.detached { () -> UInt32 in
      let c = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
      var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
      c.getRed(&r, green: &g, blue: &b, alpha: &a)
      return (UInt32((r * 255).rounded()) << 16) | (UInt32((g * 255).rounded()) << 8) | UInt32((b * 255).rounded())
    }.value
    #expect(hex == 0x445566)
  }
}
