import Foundation
import SwiftUI
import Testing
@testable import WhereWattsGo

/// Palette values retained from the shell's starting theme.
@MainActor
struct ThemeTests {
  static func hex(_ c: Color) -> UInt32 {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
    return (UInt32((r * 255).rounded()) << 16) | (UInt32((g * 255).rounded()) << 8) | UInt32((b * 255).rounded())
  }

  @Test func paletteMatchesTheShellTokens() {
    let p = T.p
    let expected: [(Color, UInt32)] = [
      (p.background, 0x0B2233), (p.surface, 0x12384C), (p.raised, 0x1A4A62),
      (p.text, 0xF3FAFF), (p.secondText, 0xB8D3E0), (p.line, 0x2C6480),
      (p.main, 0xFFB020), (p.mainText, 0x0B2233), (p.deviceChip, 0x5FE0C0),
      (p.deviceChipText, 0x0B2233), (p.cloudChip, 0x7CC4FF), (p.cloudChipText, 0x0B2233),
      (p.waiting, 0xF2D9A0), (p.waitingText, 0x0B2233), (p.error, 0xFF9A8F), (p.heroFill, 0x2C6480),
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
