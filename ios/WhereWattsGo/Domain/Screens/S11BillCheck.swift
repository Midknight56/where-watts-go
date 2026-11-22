import SwiftUI
import WhereWattsGoLogic

struct WattsBillCheck: View {
  let bill: BillRecord
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav

  private var fields: BillFields { bill.bill }

  var body: some View {
    WattsPage(title: S.t("bill_check_title"), id: "S11", close: nav.back) {
      let end = fields.use.periodEnd
      let personal = app.wattsReadings.first { String($0.at.prefix(10)) == end }
      let result = checkEstimatedBill(periodEnd: end, readingKind: fields.readingKind,
                                      currentReading: fields.currentReading, reading: personal?.reading)
      WattsCard {
        if let strings = app.wattsRules.domain?.strings {
          if let period = try? formatBillPeriod(fields.use, strings: strings) {
            Text(period).font(T.bodyBold)
          }
          WattsMessage(key: readingKey)
          if let current = fields.currentReading,
             let line = try? formatReadingsTable([Reading(at: end, value: current)], strings: strings) {
            WattsRow(title: S.t("from_bill"), detail: line)
          }
          if let personal, let line = try? formatReadingsTable([personal.reading], strings: strings) {
            WattsRow(title: S.t("from_meter"), detail: line)
          }
        } else {
          WattsMessage(key: readingKey)
        }
        if result.differs { WattsMessage(key: "bill_readings_differ", warning: true) }
      }
      if result.estimated {
        WattsAction(key: "open_note", id: "S11.note", style: .main) { nav.open(.note(bill.id)) }
      }
      WattsAction(key: "split_action", id: "S11.split") { nav.open(.split(bill.id)) }
      WattsAction(key: "edit", id: "S11.edit") { nav.open(.editBill(bill.id)) }
    }
  }

  private var readingKey: String {
    switch fields.readingKind {
    case .read: "bill_read"
    case .estimated: "bill_estimated"
    case .unknown: "bill_unknown"
    }
  }
}
