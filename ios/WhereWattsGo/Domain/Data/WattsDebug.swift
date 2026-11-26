#if DEBUG
import HybridKitTesting
import SwiftUI
import WhereWattsGoLogic

enum WattsDebug {
  static func prepare(_ app: AppModel, routes: WattsNavigation, nav: Nav) {
    guard let state = Launch.value("-watts") else { return }
    app.today = { "2026-11-22" }
    app.finishTour(skipped: true)
    if state == "S02" { return }
    app.startWorkspace(name: AppInfo.name, currency: "USD")
    if !Launch.modelMissing {
      app.remoteFresh = true
      app.answerEligibility(adult: true, country: "US")
      app.setCloudHelp(true)
    }

    let suffix = String(state.split(separator: ".").dropFirst().first ?? "")
    let screen = String(state.prefix(3))
    let thing = WattsThing(id: "thing-fixture", name: "A/C", watts: 1350, quotes: ["watts": "1,350 W"],
                           source: suffix == "typed" ? .typed : .label, hoursPerDay: 8, dutyPercent: 50, side: .device)
    let billID = "bill-fixture"
    switch screen {
    case "S03", "S05", "S06", "S08", "S09": app.saveWattsThing(thing)
    default: break
    }
    // A typed name that is none of the things: the read asks which thing it is.
    // A second thing the typed line names with no hours: the screen asks for it.
    if state == "S06.missing" {
      app.saveWattsThing(WattsThing(id: "thing-fan", name: "Fan", watts: 40, quotes: ["watts": "40 W"],
                                    source: .typed, hoursPerDay: 2, dutyPercent: 100, side: .device))
    }
    if state == "S06.pick" {
      app.saveWattsThing(WattsThing(id: "thing-fridge", name: "Fridge", watts: 150, quotes: ["watts": "150 W"],
                                    source: .typed, hoursPerDay: 24, dutyPercent: 40, side: .device))
    }
    if state == "S03.bill" || state == "S10.estimated" || ["S08", "S09", "S11", "S12"].contains(screen) {
      let use = BillUse(periodStart: "2026-10-01", periodEnd: "2026-10-31", kwhBilled: suffix == "over" ? 100 : 400,
                        totalAmount: 15000)
      let bill = BillFields(use: use, readingKind: screen == "S12" || suffix == "estimated" ? .estimated : .read,
                            previousReading: 600, currentReading: 1000)
      let details = suffix == "ready" ? WattsBillPrivate(accountNumber: "12345", customerName: "Alex Lee", serviceAddress: "12 Elm Street") : WattsBillPrivate()
      app.saveWattsBill(id: billID, bill: bill, details: details)
    }
    if state == "S10.estimated" {
      let use = BillUse(periodStart: "2026-09-01", periodEnd: "2026-09-30", kwhBilled: 380, totalAmount: 14000)
      app.saveWattsBill(id: "older-bill", bill: BillFields(use: use, readingKind: .read), details: WattsBillPrivate())
      app.saveWattsReading(WattsReading(at: "2026-10-31", value: 1000))
    }
    // A slow model: a schedule stays waiting on the cloud while online.
    if state == "S13.waiting" { (app.ai.backend as? FakeBackend)?.push(.slow(.seconds(120), .fail(.timeout))) }
    if suffix == "lower" { app.saveWattsReading(WattsReading(at: "2026-11-21", value: 100)) }
    if suffix == "differs" || suffix == "ready" {
      app.saveWattsReading(WattsReading(at: "2026-10-31", value: suffix == "differs" ? 900 : 1000))
    }
    switch screen {
    case "S04": routes.open(.addThing)
    case "S05": routes.open(.thing(thing.id))
    case "S06": routes.open(.hours)
    case "S07": routes.open(.addBill)
    case "S08": routes.open(.split(nil))
    case "S09": routes.open(.cuts)
    case "S10": nav.tab = .meter
    case "S11": routes.open(.billCheck(billID))
    case "S12": routes.open(.note(billID))
    case "S13": routes.open(.rates)
    default: break
    }
  }

  static var typicalURL: URL? {
    if let path = Launch.value("-wattsTypical"), FileManager.default.isReadableFile(atPath: path) {
      return URL(fileURLWithPath: path)
    }
    if let raw = ProcessInfo.processInfo.environment["WATTS_TEST_TYPICAL"], let data = Data(base64Encoded: raw) {
      let url = FileManager.default.temporaryDirectory.appending(path: "watts-fixture-typical.json")
      if (try? data.write(to: url, options: .atomic)) != nil { return url }
    }
    return nil
  }

  static var photo: Data? {
    let size = CGSize(width: 640, height: 360)
    let render = UIGraphicsImageRenderer(size: size)
    return render.jpegData(withCompressionQuality: 0.85) { ctx in
      UIColor(white: 0.8, alpha: 1).setFill()
      ctx.fill(CGRect(origin: .zero, size: size))
      let text = NSAttributedString(string: "A/C  1,350 W", attributes: [
        .font: UIFont.monospacedSystemFont(ofSize: 46, weight: .semibold), .foregroundColor: UIColor.black
      ])
      text.draw(at: CGPoint(x: 92, y: 148))
    }
  }

  static func answer(_ feature: WattsFeature, vars: [String: String]) -> String {
    switch feature {
    case .labelPhoto: #"{"text":"A/C 1,350 W"}"#
    case .label:
      if Launch.value("-watts") == "S04.refused" {
        #"{"watts":{"value":99,"quote":"99 W"},"volts":null,"amps":null,"kwh_per_year":null}"#
      } else {
        #"{"watts":{"value":1350,"quote":"1,350 W"},"volts":null,"amps":null,"kwh_per_year":null}"#
      }
    case .hours:
      if Launch.value("-watts") == "S06.pick" {
        #"{"items":[{"thing_name":"desk fan","hours_per_day":10}]}"#
      } else {
        #"{"items":[{"thing_name":"A/C","hours_per_day":8}]}"#
      }
    case .bill:
      #"{"period_start":{"value":"2026-10-01","quote":"2026-10-01"},"period_end":{"value":"2026-10-31","quote":"2026-10-31"},"kwh_billed":{"value":400,"quote":"400 kWh"},"total_amount":{"value":150,"quote":"150.00"},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#
    case .meter: #"{"digits":"1000"}"#
    case .rates:
      if let quote = vars["schedule"], let encoded = WattsJSON.text(quote) {
        #"{"cards":[{"topic":"energy_rate","quote":"# + encoded + "}]}"
      } else { #"{"cards":[]}"# }
    case .cuts:
      if Launch.value("-watts") == "S09.chip" {
        #"{"cuts":[{"thing_name":"A/C","text":"Try {{HOURS}} hours a day instead of {{HOURS_NOW}} to save {{SAVE_KWH}} kWh and {{SAVE_MONEY}}."}]}"#
      } else {
        #"{"cuts":[{"thing_name":"A/C","text":"Save 900 dollars."}]}"#
      }
    case .note:
      if Launch.value("-watts") == "S12.ready.chip" {
        #"{"subject":"Please review this bill","body":"Please check the bill dated {{BILL_DATE}} for {{NAME}}, account {{ACCOUNT}}, using these readings:\n{{READINGS_TABLE}}."}"#
      } else {
        #"{"subject":"Question 4","body":"Please check the bill."}"#
      }
    }
  }
}
#endif
