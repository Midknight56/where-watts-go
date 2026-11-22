import SwiftUI
import WhereWattsGoLogic

struct WattsSplitScreen: View {
  var bill: BillRecord?
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav

  var body: some View {
    WattsPage(title: S.t("split_title"), id: "S08", close: nav.back) {
      if let split = app.wattsSplit(for: bill) {
        WattsBillGraphic(split: split, currency: app.wattsCurrency, strings: app.wattsRules.domain?.strings,
                         showRows: true)
      }
      HStack(spacing: T.gap) {
        WattsAction(key: "fix_hours", id: "S08.hours") { nav.open(.hours) }
        WattsAction(key: "fix_percent", id: "S08.percent") { nav.open(.duty) }
      }
    }
  }
}
