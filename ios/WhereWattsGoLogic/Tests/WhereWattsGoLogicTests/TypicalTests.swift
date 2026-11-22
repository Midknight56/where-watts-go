import Foundation
import Testing
@testable import WhereWattsGoLogic

struct TypicalTests {
    private func table() throws -> Typical {
        try Typical(contentsOf: sharedURL().appending(path: "rules/typical.json"))
    }

    @Test("has sourced rows, each with its source, status, read date and exact quote")
    func hasSourcedRows() throws {
        let table = try table()
        let rows = table.typicalRows()
        #expect(rows.count == 35)
        for row in rows {
            let source = try #require(table.source(for: row), "\(row.id)")
            #expect(source.url.range(of: #"^https://www1?\.(eere\.)?energy\.gov/"#, options: .regularExpression) != nil)
            #expect(source.httpStatus == 200)
            #expect(source.readDate == "2026-11-22")
            #expect(row.quote.contains(NSNumber(value: row.watts).stringValue))
            #expect(row.dutyPercent == nil)
        }
    }

    @Test("keeps ids unique and watts inside the label range")
    func uniqueIDsAndWattsInRange() throws {
        let rows = try table().typicalRows()
        #expect(Set(rows.map(\.id)).count == rows.count)
        for row in rows {
            #expect((0.1...20_000).contains(row.watts))
        }
    }

    @Test("picks the microwave as the source prints it")
    func picksMicrowave() throws {
        let pick = try #require(table().pickTypical("microwave_oven"))
        #expect(pick.name == "Microwave oven")
        #expect(pick.watts == 1000)
        #expect(pick.volts == nil)
        #expect(pick.amps == nil)
        #expect(pick.kwhPerYear == nil)
        #expect(pick.quotes == ["watts": "Microwave Oven 1000 5-30 5-30 $.50-$3.00"])
        #expect(pick.source.rawValue == "typical")
        #expect(pick.hoursPerDay == nil)
        #expect(pick.hoursPerMonth?.min == 5)
        #expect(pick.hoursPerMonth?.max == 30)
    }

    @Test("gives the TV its hours a day from the 2022 survey")
    func picksTelevision() throws {
        let pick = try #require(table().pickTypical("television"))
        #expect(pick.watts == 81)
        #expect(pick.hoursPerDay == 5.8)
        #expect(pick.source.rawValue == "typical")
        #expect(pick.quotes == ["watts": "81 W active mode; 5.8 hours/day per TV"])
        #expect(pick.hoursPerMonth == nil)
    }

    @Test("keeps a decimal hours range exactly (toaster 1 to 3.5 hours a month)")
    func keepsDecimalHours() throws {
        let hours = try #require(table().pickTypical("toaster")?.hoursPerMonth)
        #expect(hours.min == 1)
        #expect(hours.max == 3.5)
    }

    @Test("returns null for an id that is not in the table")
    func unknownID() throws {
        #expect(try table().pickTypical("jet_engine") == nil)
    }

    @Test("lists the rows sorted by name for the picker")
    func sortsByName() throws {
        let names = try table().typicalRows().map(\.name)
        #expect(names == names.sorted { $0.compare($1, locale: Locale(identifier: "en")) == .orderedAscending })
        #expect(names.count == 35)
    }

    @Test("makes a valid thing once the person adds hours, duty, side and time")
    func makesValidThing() throws {
        let shared = try sharedURL()
        let pick = try #require(table().pickTypical("clothes_dryer"))
        let thing: [String: Any] = [
            "id": "0b7c2b8e-4c1a-4f3e-9a51-6f2d8c1e3a40",
            "name": pick.name, "watts": pick.watts,
            "volts": pick.volts as Any? ?? NSNull(), "amps": pick.amps as Any? ?? NSNull(),
            "kwh_per_year": pick.kwhPerYear as Any? ?? NSNull(),
            "quotes": pick.quotes, "source": pick.source.rawValue, "hours_per_day": 1,
            "duty_percent": 100, "side": "device", "at": "2026-11-22T12:00:00.000Z",
        ]
        let schemaData = try Data(contentsOf: shared.appending(path: "schemas/thing.schema.json"))
        let schema = try #require(JSONSerialization.jsonObject(with: schemaData) as? [String: Any])
        let required = try #require(schema["required"] as? [String])
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(Set(required).isSubset(of: thing.keys))
        #expect(Set(thing.keys).isSubset(of: properties.keys))
        let data = try JSONSerialization.data(withJSONObject: thing)
        let use = try JSONDecoder().decode(ThingUse.self, from: data)
        let limits = try DomainData(shared: shared).wattLimits
        #expect((limits.minimum...limits.maximum).contains(pick.watts))
        #expect(energyPerDay(use).kwh == pick.watts / 1000)
        #expect(pick.quotes["watts"]?.isEmpty == false)
        #expect(pick.source.rawValue == "typical")
    }

    @Test("gives each source a short name, with the real author for the TV figure")
    func shortSourceNames() throws {
        let table = try table()
        let rows = table.typicalRows()
        let microwave = try #require(rows.first { $0.id == "microwave_oven" })
        let tv = try #require(rows.first { $0.id == "television" })
        #expect(table.source(for: microwave)?.shortName == "the U.S. Department of Energy")
        #expect(table.source(for: tv)?.shortName == "Fraunhofer USA")
    }

    @Test("puts the main source in one top line")
    func header() throws {
        let strings = try DomainData(shared: sharedURL()).strings
        #expect(try table().typicalHeader(strings: strings) == "Typical values from the U.S. Department of Energy")
    }

    @Test("shows a DOE card with its monthly hours and no source line")
    func doeCard() throws {
        let strings = try DomainData(shared: sharedURL()).strings
        let card = try #require(try table().typicalCard("microwave_oven", strings: strings))
        #expect(card.name == "Microwave oven")
        #expect(card.watts == "1000 W")
        #expect(card.hours == "5 to 30 hours a month")
        #expect(card.source == nil)
    }

    @Test("shows the TV card with hours a day and its own source line")
    func tvCard() throws {
        let strings = try DomainData(shared: sharedURL()).strings
        let card = try #require(try table().typicalCard("television", strings: strings))
        #expect(card.name == "TV")
        #expect(card.watts == "81 W")
        #expect(card.hours == "5.8 hours a day")
        #expect(card.source == "From Fraunhofer USA")
    }

    @Test("labels the row that opens the full citation")
    func sourceRow() throws {
        let strings = try DomainData(shared: sharedURL()).strings
        #expect(try table().typicalCard("jet_engine", strings: strings) == nil)
        #expect(strings.typicalSource == "Source")
    }
}
