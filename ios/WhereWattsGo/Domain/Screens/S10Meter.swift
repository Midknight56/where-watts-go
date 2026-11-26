import SwiftUI
import HybridKit
import WhereWattsGoLogic

struct WattsMeter: View {
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  @State private var editing = false
  @State private var existing: WattsReading?
  @State private var date = ""
  @State private var input = ""
  @State private var photo: Data?
  @State private var pickPhoto = false
  @State private var busy = false
  @State private var warning: String?
  @State private var side: SourceChip.Side?
  @State private var confirmDelete = false
  @State private var confirmedValue: Reading?

  var body: some View {
    let notice = app.wattsReadNotice(.meter)
    let readings = app.wattsReadings
    let table = app.wattsRules.domain.flatMap { try? formatReadingsTable(readings.map(\.reading), strings: $0.strings) }
    let lines = table?.split(separator: "\n").map(String.init) ?? []
    WattsPage(title: S.t("meter_title"), id: "S10") {
      if readings.isEmpty { WattsMessage(key: "meter_first") }
      if !editing {
        WattsButtonRow {
          if app.wattsCanUsePhoto {
            WattsAction(key: "meter_snap", id: "S10.photo", held: busy, action: choosePhoto)
          }
          WattsAction(key: "meter_type", id: "S10.type", style: .main) { start() }
        }
      }
      if !editing, let notice {
        WattsReadModelCard(notice: notice, id: "S10", held: busy) { start() }
      }
      if pickPhoto { WattsPhotoControls { data in takePhoto(data) } }
      if editing { fields }
      if busy { ReadingMark(word: app.wattsCredentialWait(for: .meter) ?? S.t("common.reading")) }
      if let warning, warning != "photo_error" || notice == nil { WattsMessage(key: warning, warning: true) }
      if let side { SourceChip(side: side) }
      if editing { actions }
      ForEach(Array(zip(readings, lines)), id: \.0.id) { reading, line in
        WattsCard {
          WattsRow(title: line, action: { start(reading) })
          if let before = readings.first(where: { $0.at < reading.at }),
             let perDay = meterUse(reading.reading, last: before.reading).perDay {
            WattsMessage(key: meterUse(reading.reading, last: before.reading).flag == nil ? "meter_use" : "check_reading")
            Text(S.t("day_kwh", ["kwh": WattsFormat.number(perDay)])).font(T.moneySmall)
          }
        }
      }
      if let bill = app.wattsBills.first {
        WattsAction(key: "bill_check_title", id: "S10.bill-check") { nav.open(.billCheck(bill.id)) }
      }
    }
    .confirmationDialog(S.t("delete_record"), isPresented: $confirmDelete, titleVisibility: .visible) {
      Button(S.t("delete_record"), role: .destructive) {
        if let existing, app.deleteWattsRecord("reading", existing.id) { reset() }
        else { warning = "err.save" }
      }
    }
  }

  private var fields: some View {
    Group {
      WattsField(key: "meter_date", id: "S10.date", text: $date, hint: "date_hint", keyboard: .numbersAndPunctuation)
      WattsField(key: "meter_value", id: "S10.value", text: Binding(get: { input }, set: { value in
        input = value
        side = nil
      }), keyboard: .decimalPad)
      if let existing, let bytes = app.wattsPhoto("reading", existing.id), let image = UIImage(data: bytes) {
        Image(uiImage: image).resizable().scaledToFit()
          .frame(maxHeight: T.size.photoPreview).accessibilityLabel(S.t("photo_added"))
      }
    }
  }

  private var actions: some View {
    Group {
      WattsAction(key: "common.save", id: "S10.save", style: .main, held: busy, action: save)
      WattsAction(key: "common.cancel", id: "S10.cancel", action: reset)
      if existing != nil {
        WattsAction(key: "delete_record", id: "S10.delete", style: .danger) { confirmDelete = true }
      }
    }
  }

  private func start(_ reading: WattsReading? = nil) {
    reset()
    existing = reading
    date = reading.map { String($0.at.prefix(10)) } ?? app.today()
    input = reading.map { WattsFormat.input($0.value) } ?? ""
    editing = true
  }

  private func reset() {
    warning = nil
    side = nil
    existing = nil
    photo = nil
    editing = false
    pickPhoto = false
    confirmedValue = nil
  }

  private func choosePhoto() {
    #if DEBUG
    if Launch.value("-watts") == "S10.photo", let bytes = WattsDebug.photo {
      takePhoto(bytes)
      return
    }
    #endif
    pickPhoto.toggle()
  }

  /// The send sheet shows the photo and waits for the image tick. Not now leaves the field to type.
  private func takePhoto(_ bytes: Data) {
    guard app.wattsReadNotice(.meter) == nil else { return }
    start()
    photo = bytes
    Task { await readMeterPhoto(bytes) }
  }

  private func readMeterPhoto(_ bytes: Data) async {
    busy = true
    defer { busy = false }
    let startingInput = input
    let result = await app.readWattsPhoto(MeterPhotoAnswer.self, purpose: .meter, bytes: bytes)
    guard photo == bytes, input == startingInput else { return }
    guard let answer = try? result.get() else {
      if case let .failure(error) = result, error.detail == WattsAsk.notNow { warning = nil } else { warning = "photo_error" }
      photo = nil
      return
    }
    guard let rules = app.wattsRules.meterPhoto else {
      warning = "check_reading"
      photo = nil
      return
    }
    let checked = checkMeter(answer.value, at: date, last: app.wattsReadings.first?.reading,
                             rules: rules, onDevice: answer.onDevice)
    guard checked.ok else {
      warning = checked.reason == .lower ? "meter_lower" : "check_reading"
      photo = nil
      return
    }
    input = answer.value.wholeDigits
    warning = checked.flag == nil ? "verify_photo" : "check_reading"
    side = answer.chip
  }

  private func save() {
    wattsDismissKeyboard()
    guard isCalendarDate(date), let value = WattsFormat.parse(input), value >= 0 else {
      warning = "required_fields"; return
    }
    let others = app.wattsReadings.filter { $0.id != existing?.id }
    let last = existing == nil ? others.first : others.first { $0.at < date }
    let reading = Reading(at: date, value: value)
    let check = meterUse(reading, last: last?.reading)
    guard check.ok else {
      warning = check.reason == .lower ? "meter_lower" : "check_reading"
      return
    }
    if check.flag != nil && confirmedValue != reading {
      warning = "check_reading"
      confirmedValue = reading
      return
    }
    let record = WattsReading(id: existing?.id ?? Dates.newId(), at: date, value: value,
                              source: photo != nil || existing?.source == .photo ? .photo : .typed)
    if app.saveWattsReading(record, photo: photo) { reset() }
    else { warning = "check_reading" }
  }
}
