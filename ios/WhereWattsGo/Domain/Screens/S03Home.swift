import SwiftUI
import WhereWattsGoLogic

struct HomeScreen: View {
  let workspace: Workspace
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav

  var body: some View {
    WattsPage(title: workspace.name == AppInfo.name ? S.t("home_title") : workspace.name, id: "S03") {
      if let split = app.wattsSplit() {
        if split.state != .over, let biggest = split.slices.max(by: { $0.kwh < $1.kwh }), let cost = biggest.cost,
           let strings = app.wattsRules.domain?.strings {
          let share = formatBillShare(cost, currency: app.wattsCurrency, strings: strings)
          Text(S.t("thing_bill_share", ["thing": biggest.name, "share": share]))
            .font(T.hero).fixedSize(horizontal: false, vertical: true)
        } else if split.billedKwh == nil {
          WattsMessage(key: "home_no_bill")
        }
        WattsBillGraphic(split: split, currency: app.wattsCurrency, strings: app.wattsRules.domain?.strings,
                         showRows: true, select: { index in
          let known = app.wattsThings.filter { energyPerDay($0.use).kwh != nil }
          if known.indices.contains(index) { nav.open(.thing(known[index].id)) }
        })
      }
      HStack(spacing: T.gap) {
        WattsAction(key: "add_thing", id: "S03.add-thing", style: .main) { nav.open(.addThing) }
        WattsAction(key: "add_bill", id: "S03.add-bill") { nav.open(.addBill) }
      }
      if !app.wattsThings.isEmpty {
        WattsAction(key: "hours_title", id: "S03.hours") { nav.open(.hours) }
      }
      HStack(spacing: T.gap) {
        if !app.wattsBills.isEmpty {
          WattsAction(key: "split_action", id: "S03.split") { nav.open(.split(nil)) }
        }
        WattsAction(key: "cut_list_title", id: "S03.cuts") { nav.open(.cuts) }
      }
    }
  }
}
