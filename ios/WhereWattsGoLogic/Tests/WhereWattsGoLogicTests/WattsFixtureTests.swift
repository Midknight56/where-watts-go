import Foundation
import Testing
import WhereWattsGoLogic

struct SavingsCase: FixtureCase {
    struct Change: Decodable {
        let kind: String
        let watts: Double?

        func action() throws -> SavingsChange {
            switch kind {
            case "one_hour_less": .oneHourLess
            case "lower_watts": .lowerWatts(try #require(watts))
            default: throw CocoaError(.fileReadCorruptFile)
            }
        }
    }

    struct Display: Decodable, Equatable {
        let kwh: Double
        let hours: Double
        let hoursNow: Double
        let shown: String

        enum CodingKeys: String, CodingKey {
            case kwh, hours, shown
            case hoursNow = "hours_now"
        }
    }

    let name: String
    let change: Change
    let expect: Display?
}

struct SavingsInputs: Decodable {
    let thing: ThingUse
    let bill: BillUse

    static func load() throws -> Self {
        try JSONDecoder().decode(Self.self, from: savingsFixtures.data())
    }
}

struct DomainRecordCase: FixtureCase {
    enum Record: Sendable {
        case workspace([String: String])
        case thing(ThingUse)
        case bill(BillRecord)
        case reading(Reading)
        case rate(RateCard)
    }

    let name: String
    let record: Record

    private enum CodingKeys: CodingKey { case name, schema, record }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        let schema = try container.decode(String.self, forKey: .schema)
        switch schema {
        case "workspace_fields.schema.json": record = .workspace(try container.decode([String: String].self, forKey: .record))
        case "thing.schema.json": record = .thing(try container.decode(ThingUse.self, forKey: .record))
        case "bill.schema.json": record = .bill(try container.decode(BillRecord.self, forKey: .record))
        case "reading.schema.json": record = .reading(try container.decode(Reading.self, forKey: .record))
        case "card.schema.json": record = .rate(try container.decode(RateCard.self, forKey: .record))
        default:
            throw DecodingError.dataCorruptedError(forKey: .schema, in: container, debugDescription: schema)
        }
    }
}

let savingsFixtures = FixtureFile<SavingsCase>(path: "logic/savings.json")
let recordFixtures = FixtureFile<DomainRecordCase>(path: "logic/domain_records.json")

private let ac = ThingUse(name: "A/C", watts: 1350, hoursPerDay: 8, dutyPercent: 50)
private let bill = BillUse(periodStart: "2026-10-01", periodEnd: "2026-10-31", kwhBilled: 400, totalAmount: 15000)

struct WattsFixtureTests {
    @Test("saving: $name", arguments: try savingsFixtures.load())
    func savedEnergy(_ sample: SavingsCase) throws {
        let inputs = try SavingsInputs.load()
        let days = try #require(periodDays(inputs.bill.periodStart, inputs.bill.periodEnd))
        let result = savings(inputs.thing, change: try sample.change.action(), days: Double(days), rate: allInRate(inputs.bill))
        let shown = try result.map {
            let cost = try #require($0.cost)
            return SavingsCase.Display(kwh: $0.kwh, hours: $0.hours, hoursNow: $0.hoursNow, shown: formatWholeCost(cost, currency: "USD"))
        }
        #expect(shown == sample.expect)
    }

    @Test("domain record: $name", arguments: try recordFixtures.load())
    func domainRecord(_ sample: DomainRecordCase) throws {
        switch sample.record {
        case let .workspace(fields):
            let currency = try #require(fields["currency"])
            #expect(fields.count == 1)
            #expect(formatWholeCost(BillCost(totalCents: 15000, kwh: 400, shareKwh: 162), currency: currency) == "$61")
        case let .thing(thing):
            #expect(thing == ac)
            #expect(energyPerDay(thing).kwh == 5.4)
        case let .bill(record):
            #expect(billSyncRecord(id: record.id, bill: record.bill, split: record.split) == record)
            #expect(allInRate(record.bill.use) == AllInRate(totalCents: 15000, kwh: 400))
        case let .reading(reading):
            #expect(reading == Reading(at: "2026-10-31", value: 1000))
            #expect(meterUse(reading, last: nil).ok)
        case let .rate(card):
            let data = try DomainData(shared: sharedURL())
            #expect(card == RateCard(topic: "fixed_charge", quote: "The fixed charge is $9."))
            #expect(checkRateCards(schedule: "The fixed charge is $9.", cards: [card], topics: data.rateTopics) == [card])
        }
    }

    @Test("explains the worked example from label to dollars")
    func workedExample() throws {
        #expect(energyPerDay(ac) == EnergyUse(source: .watts, watts: 1350, kwh: 5.4))
        #expect(periodDays(bill.periodStart, bill.periodEnd) == 30)
        let rate = try #require(allInRate(bill))
        #expect(rate == AllInRate(totalCents: 15000, kwh: 400))
        #expect(Double(rate.totalCents) / 100 / rate.kwh == 0.375)
        let split = try splitBill([ac], bill: bill)
        let slice = try #require(split.slices.first)
        let cost = try #require(slice.cost)
        #expect(slice == BillSlice(name: "A/C", kwh: 162, cost: BillCost(totalCents: 15000, kwh: 400, shareKwh: 162)))
        #expect(cost.shareKwh * Double(cost.totalCents) / cost.kwh == 6075)
        let data = try DomainData(shared: sharedURL())
        #expect(formatBillShare(cost, currency: "USD", strings: data.strings) == "$61 of your $150")
    }

    @Test("uses written watts before volts times amps")
    func wattsBeforeVoltsAmps() {
        let explicit = ThingUse(name: "A/C", watts: 1350, volts: 120, amps: 10, hoursPerDay: 8, dutyPercent: 50)
        let inferred = ThingUse(name: "A/C", volts: 120, amps: 10, hoursPerDay: 8, dutyPercent: 50)
        #expect(energyPerDay(explicit).source == .watts)
        #expect(energyPerDay(inferred) == EnergyUse(source: .labelMaximum, watts: 1200, kwh: 4.8))
    }

    @Test("uses written yearly energy as a daily average")
    func yearlyEnergy() {
        let yearly = ThingUse(name: "A/C", kwhPerYear: 365, hoursPerDay: 8, dutyPercent: 50)
        #expect(energyPerDay(yearly) == EnergyUse(source: .kwhPerYear, watts: nil, kwh: 1))
    }

    @Test("keeps the unexplained slice below the bill")
    func belowBill() throws {
        let split = try splitBill([ac], bill: bill)
        #expect(split.state == .under)
        #expect(split.explainedKwh == 162)
        #expect(split.billedKwh == 400)
        #expect(split.unexplainedKwh == 238)
    }

    @Test("reports an overshoot without a negative slice")
    func aboveBill() throws {
        let split = try splitBill([ac, ac, ac], bill: bill)
        #expect(split.state == .over)
        #expect(split.explainedKwh == 486)
        #expect(split.billedKwh == 400)
        #expect(split.unexplainedKwh == nil)
        #expect(split.messageKey == "split_over")
    }

    @Test("uses daily energy slices without a bill")
    func withoutBill() throws {
        let split = try splitBill([ac], bill: nil)
        #expect(split.state == .noBill)
        #expect(split.explainedKwh == 5.4)
        #expect(split.billedKwh == nil)
        #expect(split.unexplainedKwh == nil)
        #expect(split.slices == [BillSlice(name: "A/C", kwh: 5.4, cost: nil)])
    }

    @Test("refuses a meter reading lower than the last")
    func lowerMeter() {
        let check = meterUse(Reading(at: "2026-10-02", value: 99), last: Reading(at: "2026-10-01", value: 100))
        #expect(check == MeterCheck(ok: false, reason: .lower))
    }

    @Test("reports a bill that says it is estimated")
    func estimatedByBill() {
        let check = checkEstimatedBill(periodEnd: bill.periodEnd, readingKind: .estimated, currentReading: nil, reading: nil)
        #expect(check == EstimatedBillCheck(estimated: true, stated: true, differs: false))
    }

    @Test("reports a reading on the bill date more than two percent away")
    func estimatedByReading() {
        let check = checkEstimatedBill(
            periodEnd: bill.periodEnd, readingKind: .read, currentReading: 1000,
            reading: Reading(at: "2026-10-31", value: 1021)
        )
        #expect(check == EstimatedBillCheck(estimated: true, stated: false, differs: true))
    }

    @Test("flags watts more than fifteen percent away from volts times amps")
    func mismatchedLabelWatts() throws {
        let data = try DomainData(shared: sharedURL())
        let answer = LabelAnswer(
            watts: Quoted(value: 1000, quote: "1000 W"),
            volts: Quoted(value: 120, quote: "120 V"),
            amps: Quoted(value: 10, quote: "10 A")
        )
        #expect(checkLabel(text: "Rated 1000 W, 120 V, 10 A", answer: answer, limits: data.wattLimits).flag == "check the label")
    }

    @Test("refuses a digit in cut wording")
    func digitInCut() {
        let cut = CutText(thingName: "A/C", text: "Save 5 with {{SAVE_MONEY}}.")
        #expect(checkCutText(cut, names: ["A/C"]) == TextCheck(ok: false, reason: .digits))
    }

    @Test func currencyUsesTheTypeScriptFormatterAtHalfUnits() {
        let credit = BillCost(totalCents: -150, kwh: 1, shareKwh: 1)
        #expect(formatWholeCost(credit, currency: "USD") == "-$2")
    }
}

func sortedJSON<Value: Encodable>(_ value: Value) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return try encoder.encode(value)
}
