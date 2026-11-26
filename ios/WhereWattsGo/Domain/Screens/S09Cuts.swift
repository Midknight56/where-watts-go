import HybridKit
import SwiftUI
import WhereWattsGoLogic

struct WattsCuts: View {
  private struct Option: Identifiable {
    let id: String
    let thing: WattsThing
    let key: String
    let saving: Savings
  }

  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  @State private var model: WattsModelAnswer<WattsCutsAnswer>?
  @State private var busy = false
  @State private var replacements: [String: String] = [:]
  @State private var swap = false
  @State private var failed = false

  var body: some View {
    WattsPage(title: S.t("cut_list_title"), id: "S09", close: nav.back) {
      let choices = options
      if choices.isEmpty {
        WattsMessage(key: "cut_empty")
      } else if let strings = app.wattsRules.domain?.strings {
        WattsMessage(key: "estimate_notice")
        WattsAction(key: "write", id: "S09.write", held: busy, icon: T.icon.write) {
          Task { await write(choices) }
        }
        if busy { ReadingMark(word: app.wattsCredentialWait(for: .cuts) ?? S.t("writing")) }
        let filled = choices.map {
          WattsWording.cut(model?.value.cuts ?? [], thing: $0.thing, saving: $0.saving,
                           currency: app.wattsCurrency, strings: strings)
        }
        ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
          let result = filled[index]
          cutCard(choice, words: result.line.text, side: result.usedDraft ? model?.chip : nil, index: index)
        }
        DisclosureGroup(S.t("cut_lower_watts"), isExpanded: $swap) {
          ForEach(app.wattsThings.filter { energyPerDay($0.use).watts != nil }) { thing in
            Text(thing.name).font(T.bodyBold)
            WattsField(key: "replacement", id: "S09.swap.\(thing.id)",
                       text: Binding(get: { replacements[thing.id] ?? "" }, set: { replacements[thing.id] = $0 }),
                       keyboard: .decimalPad)
          }
        }
        if filled.allSatisfy(\.line.ok) {
          let text = zip(choices, filled).compactMap { choice, result in
            result.line.text.map { "\(choice.thing.name)\n\($0)" }
          }
          ShareLink(item: text.joined(separator: "\n\n")) { Text(S.t("export_cut")) }
            .buttonStyle(.sandbagSecond).accessibilityIdentifier("S09.export")
        } else {
          WattsMessage(key: "cut_missing")
          WattsAction(key: "export_cut", id: "S09.export", held: true) {}
        }
      }
      if failed { WattsMessage(key: "err.save", warning: true) }
    }
  }

  private func cutCard(_ choice: Option, words: String?, side: SourceChip.Side?, index: Int) -> some View {
    WattsCard {
      HStack(spacing: T.space.cozy) {
        SymbolIcon(T.icon.cut).foregroundStyle(T.p.accentText)
          .frame(width: T.size.touch, height: T.size.touch)
          .background(Circle().fill(T.p.raised))
        Text(choice.thing.name).font(T.statement)
      }
      if let side { SourceChip(side: side) }
      Text(S.t(choice.key)).font(T.label)
      if let words { Text(plainAnswer(words)).font(T.body) }
      if let cost = choice.saving.cost {
        let energy = S.t("energy_kwh", ["kwh": WattsFormat.number(choice.saving.kwh)])
        Text(S.t("saving", ["energy": energy, "money": formatWholeCost(cost, currency: app.wattsCurrency)]))
          .font(T.moneySmall).padding(.leading, T.pad)
          .overlay(alignment: .leading) {
            Rectangle().fill(T.savingGreen).frame(width: T.size.accentBar).accessibilityHidden(true)
          }
      }
      let done = app.wattsCutIsDone(choice.id)
      WattsAction(key: done ? "cut_undone" : "mark_done", id: "S09.done.\(index)", style: done ? .second : .main,
                  icon: T.icon.check) {
        failed = !app.setWattsCutDone(choice.id, !done)
      }
    }
  }

  private var options: [Option] {
    guard let bill = app.wattsBills.first?.bill.use, let rate = allInRate(bill),
          let days = periodDays(bill.periodStart, bill.periodEnd) else { return [] }
    var result: [Option] = []
    for thing in app.wattsThings {
      if let saved = savings(thing.use, change: .oneHourLess, days: Double(days), rate: rate), saved.kwh > 0 {
        result.append(Option(id: "\(thing.id)-hour", thing: thing, key: "cut_one_hour", saving: saved))
      }
      if let value = replacements[thing.id].flatMap(WattsFormat.parse),
         let saved = savings(thing.use, change: .lowerWatts(value), days: Double(days), rate: rate), saved.kwh > 0 {
        result.append(Option(id: "\(thing.id)-\(value)", thing: thing, key: "cut_lower_watts", saving: saved))
      }
    }
    return Array(result.sorted { a, b in
      a.saving.kwh == b.saving.kwh ? a.id < b.id : a.saving.kwh > b.saving.kwh
    }.prefix(5))
  }

  private func write(_ choices: [Option]) async {
    busy = true
    defer { busy = false }
    let names = choices.map(\.thing.name)
    model = await app.wordWattsCuts(names)
  }
}
