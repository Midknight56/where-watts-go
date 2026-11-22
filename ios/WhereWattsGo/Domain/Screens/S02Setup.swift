import SwiftUI

struct SetupScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  var done: () -> Void
  @State private var name = ""
  @State private var currency: String?
  @State private var failed = false

  var body: some View {
    WattsPage(title: S.t("setup_title"), id: "S02") {
      WattsCard {
        WattsField(key: "setup.name", id: "setup.name", text: $name, hintText: S.nameHint, error: tooLong)
        if !app.wattsRules.currencies.isEmpty {
          Text(S.t("setup_money")).font(T.smallBold)
          Menu {
            ForEach(app.wattsRules.currencies, id: \.self) { code in
              Button(code) { currency = code }
            }
          } label: {
            HStack {
              Text(currency ?? app.wattsRules.defaultCurrency).font(T.moneyBody)
              Spacer()
              Image(systemName: T.wattsDisclosure).accessibilityHidden(true)
            }
            .frame(minHeight: T.size.touch)
          }
          .accessibilityLabel(S.t("setup_money"))
          .accessibilityValue(currency ?? app.wattsRules.defaultCurrency)
          .accessibilityIdentifier("S02.currency")
        }
      }
      if failed { WattsMessage(key: "setup.save_failed", warning: true) }
      WattsAction(key: "start", id: "setup.start", style: .main, held: tooLong != nil, action: { start() })
      HStack(spacing: T.gap) {
        WattsAction(key: "add_thing", id: "S02.add-thing", held: tooLong != nil) { start(.addThing) }
        WattsAction(key: "add_bill", id: "S02.add-bill", held: tooLong != nil) { start(.addBill) }
      }
    }
  }

  /// The same limit as maxLength on the name in shared/schemas/workspace.schema.json.
  static let nameLimit = 60

  private var tooLong: String? {
    name.trimmingCharacters(in: .whitespacesAndNewlines).count > Self.nameLimit ? S.t("setup.name_too_long") : nil
  }

  private func start(_ route: WattsRoute? = nil) {
    let entered = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard app.startWorkspace(name: entered.isEmpty ? AppInfo.name : entered,
                             currency: currency ?? app.wattsRules.defaultCurrency) else {
      failed = true
      return
    }
    done()
    if let route { nav.open(route) }
  }
}
