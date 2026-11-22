import Foundation
import Testing
import WhereWattsGoLogic

struct DisplayTests {
    private var strings: DomainStrings {
        get throws { try DomainData(shared: sharedURL()).strings }
    }

    @Test("shows a day as month and day")
    func day() throws {
        #expect(try formatDay("2026-11-09") == "Nov 9")
    }

    @Test("shows a pay period as \"Nov 2 to Nov 15\"")
    func sameYear() throws {
        #expect(try formatDateRange("2026-11-02", "2026-11-15", strings: strings) == "Nov 2 to Nov 15")
    }

    @Test("adds the years only when a range crosses a year")
    func acrossYears() throws {
        #expect(try formatDateRange("2026-12-28", "2027-01-10", strings: strings) == "Dec 28, 2026 to Jan 10, 2027")
    }

    @Test("shows one day once")
    func sameDay() throws {
        #expect(try formatDateRange("2026-11-09", "2026-11-09", strings: strings) == "Nov 9")
    }

    @Test("shows a shift as \"9:00 AM to 5:30 PM\" in the time written on the shift")
    func shift() throws {
        #expect(try formatTimeRange("2026-11-09T09:00:00-05:00", "2026-11-09T17:30:00-05:00", strings: strings) == "9:00 AM to 5:30 PM")
    }

    @Test("keeps noon, midnight and a shift past midnight readable")
    func noonAndMidnight() throws {
        #expect(try formatTime("2026-11-09T12:00:00-05:00") == "12:00 PM")
        #expect(try formatTime("2026-11-10T00:15:00-05:00") == "12:15 AM")
        #expect(try formatTimeRange("2026-11-09T22:00:00-05:00", "2026-11-10T06:00:00-05:00", strings: strings) == "10:00 PM to 6:00 AM")
    }

    @Test("uses the offset on the stamp across a clock change night")
    func clockChange() throws {
        #expect(try formatTime("2026-11-01T01:30:00-04:00") == "1:30 AM")
        #expect(try formatTime("2026-11-01T01:30:00-05:00") == "1:30 AM")
    }

    @Test("never prints a dash or a raw ISO date")
    func cleanRanges() throws {
        let shown = [
            try formatDateRange("2026-11-02", "2026-11-15", strings: strings),
            try formatTimeRange("2026-11-09T09:00:00-05:00", "2026-11-09T17:30:00-05:00", strings: strings),
        ]
        for line in shown {
            #expect(line.range(of: #"\d{4}-\d{2}-\d{2}|[‐-―-]|[  ]"#, options: .regularExpression) == nil)
        }
    }

    @Test("has the workspace name hint for the shell")
    func workspaceHint() throws {
        let data = try Data(contentsOf: sharedURL().appending(path: "tables/strings.domain.en.json"))
        #expect(try JSONDecoder().decode([String: String].self, from: data)["workspace_name_hint"] == "Home")
    }

    @Test("writes the bill period as \"Oct 1 to Oct 31\"")
    func billPeriod() throws {
        let bill = BillUse(periodStart: "2026-10-01", periodEnd: "2026-10-31", kwhBilled: 400, totalAmount: 15000)
        #expect(try formatBillPeriod(bill, strings: strings) == "Oct 1 to Oct 31")
    }

    @Test("writes the bill date (its end date) with its year, \"Oct 31, 2026\"")
    func billDate() throws {
        #expect(try formatBillDate(periodEnd: "2026-10-31") == "Oct 31, 2026")
    }

    @Test("writes meter readings one per line as \"Oct 1 · 500\"")
    func readings() throws {
        let rows = [Reading(at: "2026-10-01T08:00:00Z", value: 500), Reading(at: "2026-10-31", value: 900.5)]
        #expect(try formatReadingsTable(rows, strings: strings) == "Oct 1 · 500\nOct 31 · 900.5")
    }

    @Test("adds the year to every line when the readings cross a year")
    func readingsAcrossYears() throws {
        let rows = [Reading(at: "2025-12-28", value: 480), Reading(at: "2026-01-27", value: 900)]
        #expect(try formatReadingsTable(rows, billDate: "2026-01-27", strings: strings) == "Dec 28, 2025 · 480\nJan 27, 2026 · 900")
        #expect(try formatReadingsTable(rows, strings: strings) == "Dec 28, 2025 · 480\nJan 27, 2026 · 900")
    }

    @Test("adds the year when the readings are all in a year the bill date is not")
    func readingsDifferFromBillYear() throws {
        let rows = [Reading(at: "2025-11-01", value: 400), Reading(at: "2025-12-01", value: 450)]
        #expect(try formatReadingsTable(rows, billDate: "2026-01-05", strings: strings) == "Nov 1, 2025 · 400\nDec 1, 2025 · 450")
    }

    @Test("keeps short lines when every reading is in the bill date year")
    func readingsInBillYear() throws {
        let rows = [Reading(at: "2026-10-01", value: 500), Reading(at: "2026-10-31", value: 900)]
        #expect(try formatReadingsTable(rows, billDate: "2026-10-31", strings: strings) == "Oct 1 · 500\nOct 31 · 900")
    }
}
