import Foundation
import Testing
import WhereWattsGoLogic

struct DomainChecksTests {
    @Test("needs readable label text and a confirmation")
    func confirmedLabelText() {
        #expect(checkLabelText("160 W", confirmed: true) == "160 W")
        #expect(checkLabelText("160 W", confirmed: false) == nil)
        #expect(checkLabelText("  ", confirmed: true) == nil)
    }

    @Test("counts dates over leap day and rejects a nonexistent date")
    func leapDate() {
        #expect(periodDays("2028-02-28", "2028-03-01") == 2)
        #expect(periodDays("2026-02-29", "2026-03-01") == nil)
    }

    @Test("keeps exact totals stable even with decimal arithmetic")
    func exactDecimalTotals() throws {
        let inputs = try SavingsInputs.load()
        let bulb = ThingUse(name: inputs.thing.name, watts: 100, hoursPerDay: 1, dutyPercent: 100)
        let bill = BillUse(
            periodStart: inputs.bill.periodStart, periodEnd: inputs.bill.periodEnd,
            kwhBilled: 9, totalAmount: inputs.bill.totalAmount
        )
        let split = try splitBill([bulb, bulb, bulb], bill: bill)
        #expect(split.state == .exact)
        #expect(split.unexplainedKwh == nil)
        #expect(split.messageKey == nil)
        let empty = BillUse(periodStart: bill.periodStart, periodEnd: bill.periodEnd, kwhBilled: 0, totalAmount: bill.totalAmount)
        #expect(allInRate(empty) == nil)
    }

    @Test("flags use over 200 kWh per day and accepts exactly 200")
    func dailyMeterLimit() {
        let last = Reading(at: "2026-10-01", value: 1000)
        let at = "2026-10-03"
        #expect(meterUse(Reading(at: at, value: 1401), last: last) == MeterCheck(
            ok: true, kwh: 401, perDay: 200.5, flag: "check the reading"
        ))
        #expect(meterUse(Reading(at: at, value: 1400), last: last) == MeterCheck(ok: true, kwh: 400, perDay: 200))
        #expect(checkMeter(digits: "1 400", at: at, last: last) == MeterCheck(ok: false, reason: .digits))
    }

    @Test("needs more than a 2 percent difference on the bill date")
    func twoPercentBoundary() {
        let end = "2026-10-31"
        func check(_ date: String, value: Double, billed: Double = 1000) -> EstimatedBillCheck {
            checkEstimatedBill(
                periodEnd: end, readingKind: .read, currentReading: billed,
                reading: Reading(at: date, value: value)
            )
        }
        #expect(!check(end, value: 980).estimated)
        #expect(!check("2026-10-30", value: 970).estimated)
        #expect(check(end, value: 979).differs)
        #expect(!check(end, value: 1.02, billed: 1).estimated)
    }

    @Test("refuses digits in note subjects and bodies")
    func digitsInNotes() {
        let refused = FilledNote(ok: false, reason: .digits)
        #expect(fillNote(NoteText(subject: "Check bill 5", body: "Hello"), values: [:]) == refused)
        #expect(fillNote(NoteText(subject: "Check bill", body: "Check reading \u{0665}"), values: [:]) == refused)
    }

    @Test("blocks unknown and omitted slots and lets the built in text fill")
    func slotBoundaries() throws {
        let saving = try #require(cutFixtures.load().first).saving
        let data = try DomainData(shared: sharedURL())
        let cut = builtinCut(thingName: "Fan", strings: data.strings)
        #expect(fillCut(cut, names: ["Fan"], saving: saving, currency: "USD").ok)
        #expect(fillCut(cut, names: ["Lamp"], saving: saving, currency: "USD") == FilledCut(ok: false, reason: .thing))

        let extra = CutText(thingName: cut.thingName, text: cut.text + " {{EXTRA}}")
        let omitted = CutText(thingName: cut.thingName, text: cut.text.replacingOccurrences(of: "{{HOURS}}", with: "each day"))
        for invalid in [extra, omitted] {
            #expect(fillCut(invalid, names: ["Fan"], saving: saving, currency: "USD") == FilledCut(ok: false, reason: .slots))
        }

        let values = try #require(noteFixtures.load().first).values
        #expect(fillNote(builtinNote(.estimated, strings: data.strings), values: values).ok)
        #expect(fillNote(builtinNote(.readingsDiffer, strings: data.strings), values: values).ok)
    }

    @Test("shows the worked example with one estimate notice beside the bar")
    func estimateNotice() throws {
        let strings = try DomainData(shared: sharedURL()).strings
        let share = strings.thingBillShare.replacingOccurrences(of: "{thing}", with: "A/C")
            .replacingOccurrences(of: "{share}", with: "$61 of your $150")
        #expect(share == "The A/C is $61 of your $150.")
        #expect("\(share) \(strings.estimateNotice)".components(separatedBy: "estimate").count - 1 == 1)
    }

    @Test(arguments: [
        ("", "save 1.49 kWh and "),
        (" kWh", "save 1.49 kWh and "),
        ("kWh", "save 1.49kWh and "),
        (" kilowatt hours", "save 1.49 kilowatt hours and "),
    ])
    func aCutLineNamesTheEnergyUnit(_ unit: String, _ expected: String) throws {
        let saving = Savings(kwh: 1.49, cost: BillCost(totalCents: 55, kwh: 1.49, shareKwh: 1.49), hours: 7, hoursNow: 8)
        let cut = CutText(thingName: "Fridge", text: "At {{HOURS}} hours not {{HOURS_NOW}}, save {{SAVE_KWH}}\(unit) and {{SAVE_MONEY}}.")
        let result = fillCut(cut, names: ["Fridge"], saving: saving, currency: "USD")
        let text = try #require(result.text)
        #expect(text.contains(expected))
        #expect(text.matches(of: /kWh|kilowatt/).count == 1)
    }

    @Test("requires fresh permission to build either photo body")
    func photoConsent() {
        #expect(cloudLabelPhotoBody(image: "SAMPLE LABEL IMAGE", consent: false) == nil)
        #expect(cloudMeterBody(image: "SAMPLE METER IMAGE", consent: false) == nil)
    }

    enum Payload: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case labelPhoto = "label photo"
        case labelText = "label text"
        case hours
        case meterPhoto = "meter photo"
        case rateSchedule = "rate schedule"
        case cutWording = "cut wording"
        case noteWording = "note wording"

        var testDescription: String { rawValue }
    }

    @Test("builds only the allowed fields for %s", arguments: Payload.allCases)
    func allowedCloudFields(_ payload: Payload) throws {
        let body: Data
        let allowed: String
        switch payload {
        case .labelPhoto:
            body = try sortedJSON(cloudLabelPhotoBody(image: "SAMPLE LABEL IMAGE", consent: true))
            allowed = #"{"image":"SAMPLE LABEL IMAGE"}"#
        case .labelText:
            body = try sortedJSON(cloudLabelTextBody("120 W"))
            allowed = #"{"text":"120 W"}"#
        case .hours:
            body = try sortedJSON(cloudHoursBody(line: "Fan 4 hours", thingNames: ["Fan"]))
            allowed = #"{"line":"Fan 4 hours","thing_names":["Fan"]}"#
        case .meterPhoto:
            body = try sortedJSON(cloudMeterBody(image: "SAMPLE METER IMAGE", consent: true))
            allowed = #"{"image":"SAMPLE METER IMAGE"}"#
        case .rateSchedule:
            body = try sortedJSON(cloudRateBody(schedule: "Fixed charge $9."))
            allowed = #"{"schedule":"Fixed charge $9."}"#
        case .cutWording:
            body = try sortedJSON(cloudCutsBody(thingNames: ["Fan"]))
            allowed = #"{"slots":["{{SAVE_MONEY}}","{{SAVE_KWH}}","{{HOURS}}","{{HOURS_NOW}}"],"thing_names":["Fan"]}"#
        case .noteWording:
            body = try sortedJSON(cloudNoteBody(kind: .estimated))
            allowed = #"{"kind":"estimated"}"#
        }

        #expect(body == Data(allowed.utf8))
        expectNoPrivateFields(body)
    }

    @Test("keeps personal lines and fields out of the bill sync record")
    func privateBillDetails() throws {
        let sample = try #require(billFixtures.load().first)
        let mixed = ([sample.text] + privateBill.sorted { $0.key < $1.key }.map(\.value)).joined(separator: "\n")
        var answer = sample.answer
        answer.totalAmount = Quoted(value: 150, quote: mixed)
        let checked = checkBill(text: mixed, answer: answer)
        #expect(checked.ok)
        let bill = try #require(checked.bill)
        let local = BillLocalDetails(
            accountNumber: privateBill["account_number"], customerName: privateBill["customer_name"],
            serviceAddress: privateBill["service_address"]
        )
        let record = billSyncRecord(id: "sample-bill", bill: bill, split: nil, localDetails: local)
        expectNoPrivateFields(try sortedJSON(record))
        #expect(record.bill.use.totalAmount == 15000)
        #expect(record.bill.use.kwhBilled == 400)
        #expect(record.bill.quotes["total_amount"] == nil)
        #expect(record.bill.quotes["kwh_billed"] == "Use 400 kWh")
    }
}

private let privateBill = [
    "account_number": "DUMMY ACCOUNT", "customer_name": "SAMPLE CUSTOMER", "service_address": "SAMPLE ADDRESS",
    "bill_picture": "SAMPLE BILL PICTURE", "bill_text": "SAMPLE BILL TEXT", "photo_local_id": "SAMPLE DEVICE ID",
]

private func expectNoPrivateFields(_ body: Data) {
    let sent = String(decoding: body, as: UTF8.self)
    for (field, value) in privateBill {
        #expect(!sent.contains(field))
        #expect(!sent.contains(value))
    }
}
