import HybridKit
import Testing
@testable import WhereWattsGo

@MainActor
struct PhoneReadingTests {
  private func watts(_ value: String, line: String, source: AnswerSource = .onDevice) async -> Double? {
    let raw = #"{"watts":{"value":\#(value),"quote":"\#(line)"},"volts":null,"amps":null,"kwh_per_year":null}"#
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.answer(raw, source: source)], online: false)
    return await app.readWattsLabel(line)?.value.facts.watts?.value
  }

  @Test func onlyANumberWithItsOwnUnitIsRead() async {
    #expect(await watts(#""1,350.5""#, line: "Heater 1,350.5 W") == 1350.5)
    #expect(await watts(#""12,50""#, line: "Lamp 12,50 W") == 12.5)
    #expect(await watts(#""1500 W""#, line: "Kettle 1500 W") == 1500)
    #expect(await watts(#""900""#, line: "Kettle 1500 W") == nil)
    #expect(await watts(#""1,350.5""#, line: "Heater 1,350.5 W", source: .inCloud) == nil)
  }

  @Test func aWrittenKilowattAmountIsNotConvertedDuringRepair() async {
    #expect(await watts(#""1,2 kW""#, line: "Power: 1,2 kW  230V") == nil)
    #expect(await watts(#""1200""#, line: "Power: 1,2 kW  230V") == 1200)
  }
}
