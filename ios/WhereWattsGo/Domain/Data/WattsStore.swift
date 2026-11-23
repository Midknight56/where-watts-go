import Foundation
import HybridKit
import WhereWattsGoLogic

extension AppModel {
  static let wattsChildKinds = ["thing", "bill", "reading", "card"]

  var wattsThings: [WattsThing] {
    guard workspace != nil else { return [] }
    return store.all("thing", as: WattsThing.self).sorted { ($0.at, $0.id) < ($1.at, $1.id) }
  }

  var wattsBills: [BillRecord] {
    guard workspace != nil else { return [] }
    return store.all("bill", as: BillRecord.self).sorted { ($0.bill.use.periodEnd, $0.id) > ($1.bill.use.periodEnd, $1.id) }
  }

  var wattsReadings: [WattsReading] {
    guard workspace != nil else { return [] }
    return store.all("reading", as: WattsReading.self).sorted { ($0.at, $0.id) > ($1.at, $1.id) }
  }

  var wattsCards: [WattsRate] {
    guard workspace != nil else { return [] }
    return store.all("card", as: WattsRate.self).sorted { ($0.sourceName, $0.id) < ($1.sourceName, $1.id) }
  }

  var wattsCurrency: String { workspace?.currency ?? wattsRules.defaultCurrency }
  var wattsRules: WattsRules { WattsRules(shared: shared) }

  func wattsSplit(for bill: BillRecord? = nil) -> BillSplit? {
    try? splitBill(wattsThings.map(\.use), bill: (bill ?? wattsBills.first)?.bill.use)
  }

  func wattsBillPrivate(_ id: String) -> WattsBillPrivate {
    privateStore.get("watts_bill_private", id, as: WattsBillPrivate.self) ?? WattsBillPrivate()
  }

  func wattsPhoto(_ kind: String, _ id: String) -> Data? {
    privateStore.get("watts_photo", "\(kind)-\(id)", as: WattsPhotoFile.self)?.bytes
  }

  func wattsMayWrite() -> Bool {
    workspace != nil && !storeUnreadable && !accountSwitching && !deletingData
  }

  @discardableResult
  func saveWattsThing(_ thing: WattsThing, photo: Data? = nil) -> Bool {
    guard wattsMayWrite() else { return false }
    let all = wattsThings
    guard all.contains(where: { $0.id == thing.id }) || all.count < (config.string("things_max").flatMap(Int.init) ?? 60) else { return false }
    return saveWattsRecord("thing", id: thing.id, value: thing, photo: photo)
  }

  @discardableResult
  func saveWattsBill(id: String, bill: BillFields, details: WattsBillPrivate) -> Bool {
    // The split is worked out from the list on every screen, so the saved bill carries it as null (a derived field).
    guard wattsMayWrite(), (try? splitBill(wattsThings.map(\.use), bill: bill.use)) != nil else { return false }
    let split: BillSplit? = nil
    var local = details
    local.quotes = bill.quotes
    let save = billSyncRecord(id: id, bill: bill, split: split,
                              localDetails: BillLocalDetails(accountNumber: details.accountNumber,
                                                             customerName: details.customerName,
                                                             serviceAddress: details.serviceAddress))
    // A pasted quote can include private lines the person did not fill in separately.
    let publicBill: BillRecord
    if details.billText.isEmpty && details.quotes.isEmpty {
      publicBill = save
    } else {
      let facts = BillFields(use: bill.use, fixedCharges: bill.fixedCharges, readingKind: bill.readingKind,
                             previousReading: bill.previousReading, currentReading: bill.currentReading)
      publicBill = billSyncRecord(id: id, bill: facts, split: split)
    }
    return saveWattsRecord("bill", id: id, value: publicBill, privateItems: [("watts_bill_private", id, local)])
  }

  @discardableResult
  func saveWattsReading(_ reading: WattsReading, photo: Data? = nil) -> Bool {
    let other = wattsReadings.filter { $0.id != reading.id }
    let before = other.first { $0.at < reading.at }
    let after = other.last { $0.at >= reading.at }
    guard meterUse(reading.reading, last: before?.reading).ok,
          after.map({ meterUse($0.reading, last: reading.reading).ok }) ?? true else { return false }
    return saveWattsRecord("reading", id: reading.id, value: reading, photo: photo)
  }

  @discardableResult
  func deleteWattsRecord(_ kind: String, _ id: String) -> Bool {
    guard wattsMayWrite(), Self.wattsChildKinds.contains(kind), commit(remove: [(kind, id)]) else { return false }
    removeWattsPrivate([("watts_bill_private", id), ("watts_photo", "\(kind)-\(id)")])
    return true
  }

  func wattsCutIsDone(_ id: String) -> Bool {
    privateStore.get("watts_cut", id, as: WattsCutProgress.self)?.done == true
  }

  func setWattsCutDone(_ id: String, _ done: Bool) -> Bool {
    wattsMayWrite() && commitPrivate([("watts_cut", id, WattsCutProgress(done: done))])
  }

  private func saveWattsRecord(_ kind: String, id: String, value: any Encodable, photo: Data? = nil,
                               privateItems: [(kind: String, id: String, value: any Encodable)] = []) -> Bool {
    guard wattsMayWrite() else { return false }
    var deviceItems = privateItems
    if let photo { deviceItems.append(("watts_photo", "\(kind)-\(id)", WattsPhotoFile(bytes: photo))) }
    guard !deviceItems.isEmpty else { return commit([(kind, id, value)]) }

    // Keep the previous local values if the public-record write is refused.
    let previous = deviceItems.map { item in (item.kind, item.id, privateStore.records["\(item.kind)/\(item.id)"]) }
    guard commitPrivate(deviceItems) else { return false }
    if commit([(kind, id, value)]) { return true }
    for (kind, id, value) in previous {
      if let value { try? privateStore.put(json: value, kind: kind, id: id) }
      else { try? privateStore.remove(kind, id) }
    }
    return false
  }

  func removeWattsPrivate(_ keys: [(kind: String, id: String)]) {
    let found = keys.filter { privateStore.records["\($0.kind)/\($0.id)"] != nil }
    if !found.isEmpty { try? privateStore.remove(found) }
  }

  func wattsPrivateDataHits(_ text: String) -> Bool {
    let values = wattsBills.flatMap { wattsBillPrivate($0.id).values }
    return PersonalScan.hit(text, values: values)
  }

  var wattsArchiveRecords: JSONValue? {
    let records = store.records.filter { key, _ in
      Self.wattsChildKinds.contains(String(key.split(separator: "/").first ?? ""))
    }
    return records.isEmpty ? nil : .object(records)
  }

  func wattsRecords(in copy: JSONValue) -> [(kind: String, id: String, value: JSONValue)]? {
    guard let value = copy["power_records"] else { return [] }
    guard let records = value.objectValue else { return nil }
    var result: [(String, String, JSONValue)] = []
    for (key, record) in records {
      let path = key.split(separator: "/")
      guard path.count == 2, Self.wattsChildKinds.contains(String(path[0])),
            record["id"]?.stringValue == String(path[1]),
            store.passes("\(path[0]).schema.json", record) else { return nil }
      let kind = String(path[0])
      result.append((kind, String(path[1]), cloudShape(kind: kind, record)))
    }
    return result
  }

  func wattsAccountRecords() async throws -> [(kind: String, id: String, value: JSONValue)] {
    guard let remote = syncRemote, case let .signedIn(uid) = await remote.signInQuietly() else { return [] }
    var result: [(String, String, JSONValue)] = []
    for kind in Self.wattsChildKinds {
      let path = "users/\(uid)/\(Self.workspacePath)/\(kind)s"
      for document in try await remote.documents(path) {
        guard document.data["id"]?.stringValue == document.id, store.passes("\(kind).schema.json", document.data) else { continue }
        result.append((kind, document.id, cloudShape(kind: kind, document.data)))
      }
    }
    return result
  }
}
