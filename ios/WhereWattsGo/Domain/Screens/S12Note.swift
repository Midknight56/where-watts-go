import HybridKit
import SwiftUI
import WhereWattsGoLogic

struct WattsNote: View {
  let bill: BillRecord
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  @State private var name = ""
  @State private var account = ""
  @State private var model: WattsModelAnswer<NoteText>?
  @State private var busy = false
  @State private var copied = false
  @State private var loaded = false

  var body: some View {
    WattsPage(title: S.t("note_title"), id: "S12", close: nav.back) {
      WattsField(key: "note_name", id: "S12.name", text: $name)
      WattsField(key: "note_account", id: "S12.account", text: $account)
      WattsAction(key: "write", id: "S12.write", style: .main, held: busy) {
        wattsDismissKeyboard()
        Task { await write() }
      }
      if busy { ReadingMark(word: app.wattsCredentialWait(for: .note) ?? S.t("writing")) }
      if let draft = filled, let subject = draft.note.subject, let body = draft.note.body {
        WattsCard {
          Text(plainAnswer(subject)).font(T.title)
          if !busy, draft.usedDraft, let side = model?.chip { SourceChip(side: side) }
          Text(plainAnswer(body)).font(T.body).textSelection(.enabled)
        }
        WattsButtonRow {
          WattsAction(key: copied ? "note_copied" : "copy", id: "S12.copy") {
            UIPasteboard.general.string = "\(plainAnswer(subject))\n\n\(plainAnswer(body))"
            copied = true
          }
          ShareLink(item: "\(plainAnswer(subject))\n\n\(plainAnswer(body))") { Text(S.t("share")) }
            .buttonStyle(.sandbagSecond).accessibilityIdentifier("S12.share")
        }
      } else {
        WattsMessage(key: "note_fill_missing")
        WattsButtonRow {
          WattsAction(key: "copy", id: "S12.copy", held: true) {}
          WattsAction(key: "share", id: "S12.share", held: true) {}
        }
      }
    }
    .onAppear {
      guard !loaded else { return }
      loaded = true
      let local = app.wattsBillPrivate(bill.id)
      name = local.customerName
      account = local.accountNumber
    }
    .onChange(of: name) { _, _ in copied = false }
    .onChange(of: account) { _, _ in copied = false }
  }

  private var kind: NoteCase {
    let period = bill.bill.use.periodEnd
    let reading = app.wattsReadings.first { $0.at.prefix(10) == period }?.reading
    let result = checkEstimatedBill(periodEnd: period, readingKind: bill.bill.readingKind,
                                    currentReading: bill.bill.currentReading, reading: reading)
    return result.differs ? .readingsDiffer : .estimated
  }

  private var filled: (note: FilledNote, usedDraft: Bool)? {
    let periodEnd = bill.bill.use.periodEnd
    let readings = app.wattsReadings.reversed().map(\.reading)
    guard let strings = app.wattsRules.domain?.strings,
          let billDate = try? formatBillDate(periodEnd: periodEnd),
          let table = try? formatReadingsTable(readings, billDate: periodEnd, strings: strings) else { return nil }
    return WattsWording.note(model?.value, kind: kind, values: [
      "NAME": name.trimmingCharacters(in: .whitespacesAndNewlines),
      "ACCOUNT": account.trimmingCharacters(in: .whitespacesAndNewlines),
      "BILL_DATE": billDate,
      "READINGS_TABLE": table
    ], strings: strings)
  }

  private func write() async {
    busy = true
    defer { busy = false }
    model = await app.wordWattsNote(kind)
  }
}
