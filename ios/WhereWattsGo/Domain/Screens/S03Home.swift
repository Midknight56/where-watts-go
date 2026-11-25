import SwiftUI
import WhereWattsGoLogic

struct HomeScreen: View {
  let workspace: Workspace
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav

  var body: some View {
    #if DEBUG
    if ShellTestScenario.launched == .tabLayout { layoutForm } else { page }
    #else
    page
    #endif
  }

  #if DEBUG
  /// The kit's 320 point layout test form in place of the home page.
  private var layoutForm: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: T.gap) {
        Text(workspace.name).font(T.title).foregroundStyle(T.p.text).accessibilityAddTraits(.isHeader)
        TabLayoutForm()
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding([.horizontal, .bottom], T.edge)
      // The tab shell provides the first part of the top inset.
      .padding(.top, T.edge - T.gap)
    }
    .scrollDismissesKeyboard(.never)
    .accessibilityIdentifier("test.tabs.form")
  }
  #endif

  private var page: some View {
    WattsPage(title: workspace.name == AppInfo.name ? S.t("home_title") : workspace.name, id: "S03") {
      if let split = app.wattsSplit() {
        if split.state != .over, let biggest = split.slices.max(by: { $0.kwh < $1.kwh }), let cost = biggest.cost,
           let strings = app.wattsRules.domain?.strings {
          let share = formatBillShare(cost, currency: app.wattsCurrency, strings: strings)
          WattsAnswer(text: S.t("thing_bill_share", ["thing": biggest.name, "share": share]),
                      copper: formatWholeCost(cost, currency: app.wattsCurrency))
        } else if split.billedKwh == nil {
          WattsMessage(key: "home_no_bill")
        }
        WattsBillGraphic(split: split, currency: app.wattsCurrency, strings: app.wattsRules.domain?.strings,
                         showRows: true, noticeInside: false, select: { index in
          let known = app.wattsThings.filter { energyPerDay($0.use).kwh != nil }
          if known.indices.contains(index) { nav.open(.thing(known[index].id)) }
        })
      }
      WattsButtonRow {
        WattsAction(key: "add_thing", id: "S03.add-thing", style: .main, icon: T.icon.plus) { nav.open(.addThing) }
        WattsAction(key: "add_bill", id: "S03.add-bill") { nav.open(.addBill) }
      }
      WattsLinks(links: links)
    }
  }

  /// Hours, See the split and Cut list, as rows in one card (each shown when it was shown as a button before).
  private var links: [WattsLink] {
    var all: [WattsLink] = []
    if !app.wattsThings.isEmpty { all.append(WattsLink(key: "hours_title", id: "S03.hours", icon: T.icon.hours) { nav.open(.hours) }) }
    if !app.wattsBills.isEmpty { all.append(WattsLink(key: "split_action", id: "S03.split", icon: T.icon.split) { nav.open(.split(nil)) }) }
    all.append(WattsLink(key: "cut_list_title", id: "S03.cuts", icon: T.icon.cut) { nav.open(.cuts) })
    return all
  }
}

/// The one sentence answer, with the cost in copper words.
struct WattsAnswer: View {
  var text: String
  var copper: String

  var body: some View {
    var words = AttributedString(text)
    if let range = words.range(of: copper) { words[range].foregroundColor = T.p.accentText }
    return Text(words).font(T.statement).foregroundStyle(T.p.text).fixedSize(horizontal: false, vertical: true)
  }
}
