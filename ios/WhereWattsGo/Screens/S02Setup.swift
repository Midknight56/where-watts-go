import SwiftUI

struct SetupScreen: View {
  @Environment(AppModel.self) private var app
  var done: () -> Void
  @State private var name = ""
  @State private var saveFailed = false

  var body: some View {
    ScreenFrame(title: S.t("setup.title"), close: nil) {
      HintField(label: S.t("setup.name"), hint: S.t("setup.name_hint"), text: $name)
        .accessibilityIdentifier("setup.name")
        .pointTarget("setup.name")
      if saveFailed { ErrorLine(text: S.t("setup.save_failed")) }
      MainButton(title: S.t("setup.start"), id: "setup.start", why: validation, fix: .point("setup.name")) {
        if app.startWorkspace(name: name) { done() } else { saveFailed = true }
      }
    }
  }

  private var validation: String? {
    let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.isEmpty { return S.t("setup.name_required") }
    if value.count > 120 { return S.t("setup.name_too_long") }
    return nil
  }
}
