import Foundation
import SwiftUI
import Testing
@testable import WhereWattsGo

/// Palette values defined for the power bill screens.
@MainActor
struct ThemeTests {
  static func hex(_ c: Color) -> UInt32 {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
    return (UInt32((r * 255).rounded()) << 16) | (UInt32((g * 255).rounded()) << 8) | UInt32((b * 255).rounded())
  }

  @Test func paletteMatchesTheCopperWireTokens() {
    let p = T.p
    let expected: [(Color, UInt32)] = [
      (p.background, 0xF7F5F0), (p.surface, 0xFFFDF8), (p.raised, 0xEDE8DD),
      (p.text, 0x1E2422), (p.secondText, 0x505C54), (p.line, 0xCABFAF),
      (p.main, 0x973E1C), (p.mainText, 0xFFFDF8), (p.deviceChip, 0x286247),
      (p.deviceChipText, 0xFFFDF8), (p.cloudChip, 0x355C6C), (p.cloudChipText, 0xFFFDF8),
      (p.waiting, 0x754310), (p.waitingText, 0xFFFDF8), (p.error, 0x9E362B), (p.heroFill, 0xF1E6D4),
      (T.copper, 0xC0622B), (T.savingGreen, 0x1C8C5E),
    ]
    for (token, value) in expected { #expect(Self.hex(token) == value) }
  }

  @Test func theLaunchFlagForAnotherPaletteIsGone() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let files = FileManager.default.enumerator(at: root.appending(path: "WhereWattsGo"), includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    #expect(files.contains { $0.lastPathComponent == "Theme.swift" })
    for f in files {
      let text = try String(contentsOf: f, encoding: .utf8)
      #expect(!text.contains("-palette"), "\(f.lastPathComponent) still reads a palette flag")
      #expect(!text.contains("dryLand") && !text.contains("blueTarp"), "\(f.lastPathComponent) still has palette B or C")
    }
  }

  @Test func theWordsComeFromTheSharedFile() {
    #expect(S.t("common.cancel") == "Cancel")
    #expect(S.t("common.bytes", ["n": 2]) == "2 bytes")
    #expect(S.t("tab.home") == "Home")
    #expect(S.t("not.a.key") == "not.a.key")
  }
}
