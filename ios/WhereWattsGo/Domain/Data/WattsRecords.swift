import Foundation
import HybridKit
import WhereWattsGoLogic

nonisolated struct WattsThing: Codable, Identifiable, Equatable, Sendable {
  enum Source: String, Codable, Sendable { case label, typed, typical }
  enum Side: String, Codable, Sendable { case device, cloud, none }

  var id = Dates.newId()
  var name: String
  var watts: Double?
  var volts: Double?
  var amps: Double?
  var kwhPerYear: Double?
  var quotes: [String: String] = [:]
  var source: Source = .typed
  var hoursPerDay: Double = 0
  var dutyPercent: Double = 100
  var side: Side = .none
  var at = Dates.stamp()

  var use: ThingUse {
    ThingUse(name: name, watts: watts, volts: volts, amps: amps, kwhPerYear: kwhPerYear,
             hoursPerDay: hoursPerDay, dutyPercent: dutyPercent)
  }

  enum CodingKeys: String, CodingKey {
    case id, name, watts, volts, amps, quotes, source, side, at
    case kwhPerYear = "kwh_per_year"
    case hoursPerDay = "hours_per_day"
    case dutyPercent = "duty_percent"
  }
}

nonisolated struct WattsBillPrivate: Codable, Equatable, Sendable {
  var billText = ""
  var accountNumber = ""
  var customerName = ""
  var serviceAddress = ""
  var quotes: [String: String] = [:]

  var values: [String] { [billText, accountNumber, customerName, serviceAddress] }

  enum CodingKeys: String, CodingKey {
    case quotes
    case billText = "bill_text"
    case accountNumber = "account_number"
    case customerName = "customer_name"
    case serviceAddress = "service_address"
  }
}

nonisolated struct WattsReading: Codable, Identifiable, Equatable, Sendable {
  enum Source: String, Codable, Sendable { case photo, typed }
  var id = Dates.newId()
  var at: String
  var value: Double
  var source: Source = .typed

  var reading: Reading { Reading(at: at, value: value) }
}

nonisolated struct WattsRate: Codable, Identifiable, Sendable {
  var id: String
  var topic: String
  var quote: String
  var sourceName: String

  enum CodingKeys: String, CodingKey { case id, topic, quote, sourceName = "source_name" }
}

nonisolated struct WattsPhotoFile: Codable, Sendable {
  let bytes: Data
}

nonisolated struct WattsCutProgress: Codable, Sendable {
  let done: Bool
}
