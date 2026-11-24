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
      if let strings = app.wattsRules.domain?.strings {
        if let period = try? formatBillPeriod(fields.use, strings: strings) {
          Text(period).font(T.body)
        }
        notice
        FlowLayout(spacing: T.gap) {
          if let current = fields.currentReading,
             let line = try? formatReadingsTable([Reading(at: end, value: current)], strings: strings) {
            source(S.t("from_bill"), line, icon: T.billIcon, mine: false)
          }
          if let personal, let line = try? formatReadingsTable([personal.reading], strings: strings) {
            source(S.t("from_meter"), line, icon: T.meterIcon, mine: true)
          }
        }
      } else {
        notice
      }
      if result.differs { WattsMessage(key: "bill_readings_differ", warning: true) }
      if result.estimated {
        splitAction
        editAction
      }
    } bar: {
      // The next step is pinned: Open note on an estimated bill, else See the split and Edit side by side.
      if estimated {
        WattsAction(key: "open_note", id: "S11.note", style: .main, icon: T.icon.note) { nav.open(.note(bill.id)) }
      } else {
        WattsButtonRow { splitAction; editAction }
      }
    }
  }

  private var estimated: Bool {
    checkEstimatedBill(periodEnd: fields.use.periodEnd, readingKind: fields.readingKind,
                       currentReading: fields.currentReading,
                       reading: app.wattsReadings.first { String($0.at.prefix(10)) == fields.use.periodEnd }?.reading).estimated
  }

  private var splitAction: some View {
    WattsAction(key: "split_action", id: "S11.split") { nav.open(.split(bill.id)) }
  }

  private var editAction: some View {
    WattsAction(key: "edit", id: "S11.edit") { nav.open(.editBill(bill.id)) }
  }

  /// How the bill was read. An estimated bill shows as a notice band with an info icon.
  @ViewBuilder private var notice: some View {
    if fields.readingKind == .estimated {
      HStack(alignment: .firstTextBaseline, spacing: T.space.cozy) {
        SymbolIcon(T.icon.about)
        Text(S.t(readingKey)).font(T.label).accessibilityIdentifier(readingKey)
      }
      .foregroundStyle(T.p.waitingText)
      .padding(.horizontal, T.gap).padding(.vertical, T.space.menu)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(T.p.waiting, in: RoundedRectangle(cornerRadius: T.radius.field))
    } else {
      WattsMessage(key: readingKey)
    }
  }

  /// A reading source card: the bill, or the reading from your own meter (edged in copper).
  private func source(_ title: String, _ line: String, icon: String, mine: Bool) -> some View {
    VStack(alignment: .leading, spacing: T.space.snug) {
      HStack(spacing: T.space.tight) {
        SymbolIcon(icon, scale: T.iconSize.chip)
        Text(title).font(T.label)
      }
      .foregroundStyle(mine ? T.p.accentText : T.p.secondText)
      Text(line).font(T.bodyBold).foregroundStyle(T.p.text)
    }
    .padding(T.gap)
    .frame(minWidth: T.size.sourceCard, alignment: .leading)
    .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.field))
    .overlay {
      RoundedRectangle(cornerRadius: T.radius.field)
        .strokeBorder(mine ? T.p.accent : T.p.hair, lineWidth: mine ? T.stroke.edge : T.stroke.hairline)
    }
    .accessibilityElement(children: .combine)
  }

  private var readingKey: String {
    switch fields.readingKind {
    case .read: "bill_read"
    case .estimated: "bill_estimated"
    case .unknown: "bill_unknown"
    }
  }
}
