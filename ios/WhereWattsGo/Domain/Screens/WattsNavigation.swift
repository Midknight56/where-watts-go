import Observation
import SwiftUI

enum WattsRoute: Hashable {
  case addThing
  case thing(String)
  case hours
  case duty
  case addBill
  case editBill(String)
  case split(String?)
  case cuts
  case billCheck(String)
  case note(String)
  case rates
}

@Observable
final class WattsNavigation {
  var path: [WattsRoute] = []

  func open(_ route: WattsRoute) { path.append(route) }
  func back() { if !path.isEmpty { path.removeLast() } }
  func replace(_ route: WattsRoute) { back(); open(route) }
}

struct WattsDestination: View {
  var route: WattsRoute
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav

  @ViewBuilder var body: some View {
    switch route {
    case .addThing: WattsAddThing()
    case let .thing(id):
      if let thing = app.wattsThings.first(where: { $0.id == id }) { WattsThingScreen(thing: thing) }
    case .hours: WattsHours()
    case .duty: WattsHours(dutyOnly: true)
    case .addBill: WattsBills(add: true)
    case let .editBill(id):
      if let bill = app.wattsBills.first(where: { $0.id == id }) { WattsBills(existing: bill) }
    case let .split(id): WattsSplitScreen(bill: app.wattsBills.first { $0.id == id })
    case .cuts: WattsCuts()
    case let .billCheck(id):
      if let bill = app.wattsBills.first(where: { $0.id == id }) { WattsBillCheck(bill: bill) }
    case let .note(id):
      if let bill = app.wattsBills.first(where: { $0.id == id }) { WattsNote(bill: bill) }
    case .rates: WattsRates()
    }
  }
}
