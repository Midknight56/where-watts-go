import HybridKit
import SwiftUI
import WhereWattsGoLogic

struct WattsNote: View {
  let bill: BillRecord
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  @State private var name = ""
  @State private var account = ""
  @State private var draft: (kind: NoteCase, answer: WattsModelAnswer<String>)?
  @State private var manual = false
  @State private var typedSubject: String?
  @State private var typedBody: String?
  @State private var deviceTimedOut = false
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
      if deviceTimedOut { WattsMessage(key: "device_read_timeout") }
      let model = draft?.kind == kind ? draft?.answer : nil
      let strings = app.wattsRules.domain?.strings
      let note = strings.flatMap { filled(request: model?.value, strings: $0) }
      let subjectField = Binding(
        get: { typedSubject ?? note?.subject ?? strings?.noteSubject ?? "" },
        set: { typedSubject = $0; copied = false }
      )
      let bodyField = Binding(
        get: { typedBody ?? note?.body ?? "" },
        set: { typedBody = $0; copied = false }
      )
      let subject = manual ? subjectField.wrappedValue : note?.subject ?? ""
      let body = manual ? bodyField.wrappedValue : note?.body ?? ""
      if manual {
        WattsField(key: "note_subject_label", id: "S12.subject", text: subjectField)
        WattsEditor(key: "note_body_label", id: "S12.body", text: bodyField)
      } else if note?.ok == true {
        WattsCard {
          Text(subject).font(T.title)
          if let model { SourceChip(side: model.chip) }
          Text(body).font(T.body).textSelection(.enabled)
        }
      } else {
        WattsMessage(key: "note_fill_missing")
      }
      let canExport = !busy && !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      let text = "\(subject)\n\n\(body)"
      WattsButtonRow {
        WattsAction(key: copied ? "note_copied" : "copy", id: "S12.copy", held: !canExport) {
          UIPasteboard.general.string = text
          copied = true
        }
        if canExport {
          ShareLink(item: text) { Text(S.t("share")) }
            .buttonStyle(.sandbagSecond).accessibilityIdentifier("S12.share")
        } else {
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

  private func filled(request: String?, strings: DomainStrings) -> FilledNote? {
    let periodEnd = bill.bill.use.periodEnd
    let readings = app.wattsReadings.reversed().map(\.reading)
    guard let billDate = try? formatBillDate(periodEnd: periodEnd),
          let table = try? formatReadingsTable(readings, billDate: periodEnd, strings: strings) else { return nil }
    return WattsWording.note(request, kind: kind, values: [
      "NAME": name.trimmingCharacters(in: .whitespacesAndNewlines),
      "ACCOUNT": account.trimmingCharacters(in: .whitespacesAndNewlines),
      "BILL_DATE": billDate,
      "READINGS_TABLE": table
    ], strings: strings)
  }

  private func write() async {
    busy = true
    defer { busy = false }
    draft = nil
    deviceTimedOut = false
    let requestedKind = kind
    if let answer = await app.wordWattsNote(requestedKind, onDeviceTimeout: {
      deviceTimedOut = true
      manual = true
    }), kind == requestedKind {
      draft = (requestedKind, answer)
      manual = false
      typedSubject = nil
      typedBody = nil
    }
    copied = false
  }
}
