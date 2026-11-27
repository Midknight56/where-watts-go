import HybridKit
import SwiftUI
import WhereWattsGoLogic

struct WattsCuts: View {
  struct Read {
    let model: WattsModelAnswer<CutText>?
    let ruleSource: String?
  }

  private struct Option: Identifiable {
    let id: String
    let thing: WattsThing
    let key: String
    let saving: Savings
  }

  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  @State private var read: Read?
  @State private var busy = false
  @State private var replacements: [String: String] = [:]
  @State private var swap = false
  @State private var failed = false

  var body: some View {
    WattsPage(title: S.t("cut_list_title"), id: "S09", close: nav.back) {
      let basis = cutBasis
      let choices = basis.map { options(days: $0.days, rate: $0.rate) } ?? []
      let filled = app.wattsRules.domain.map { domain in
        choices.map {
          WattsWording.cut(thing: $0.thing, saving: $0.saving, currency: app.wattsCurrency, strings: domain.strings)
        }
      }
      if choices.isEmpty {
        WattsMessage(key: "cut_empty")
      } else if let filled {
        WattsMessage(key: "estimate_notice")
        WattsAction(key: "write", id: "S09.write", held: busy, icon: T.icon.write) {
          Task { await write(choices) }
        }
        if busy { ReadingMark(word: app.wattsCredentialWait(for: .cuts) ?? S.t("writing")) }
        if let model = read?.model, let words = app.wattsRules.writingWords,
           checkCutTip(model.value, names: thingNames(choices), words: words) {
          Text(model.value.text).font(T.body)
          SourceChip(side: model.chip)
        }
        if let source = read?.ruleSource { ChipView(text: source, kind: .plain) }
        ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
          cutCard(choice, words: filled[index].text, index: index)
        }
      }
      if basis != nil { replacementInputs }
      if !choices.isEmpty, let filled {
        if filled.allSatisfy(\.ok) {
          let text = zip(choices, filled).compactMap { choice, result in
            result.text.map { "\(choice.thing.name)\n\($0)" }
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

  private func cutCard(_ choice: Option, words: String?, index: Int) -> some View {
    WattsCard {
      HStack(spacing: T.space.cozy) {
        SymbolIcon(T.icon.cut).foregroundStyle(T.p.accentText)
          .frame(width: T.size.touch, height: T.size.touch)
          .background(Circle().fill(T.p.raised))
        Text(choice.thing.name).font(T.statement)
      }
      Text(S.t(choice.key)).font(T.label)
      if let words { Text(words).font(T.body) }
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

  @ViewBuilder private var replacementInputs: some View {
    let things = app.wattsThings.filter { energyPerDay($0.use).watts != nil }
    if !things.isEmpty {
      DisclosureGroup(S.t("cut_lower_watts"), isExpanded: $swap) {
        ForEach(things) { thing in
          Text(thing.name).font(T.bodyBold)
          WattsField(key: "replacement", id: "S09.swap.\(thing.id)",
                     text: Binding(get: { replacements[thing.id] ?? "" }, set: { replacements[thing.id] = $0 }),
                     keyboard: .decimalPad)
        }
      }
    }
  }

  private var cutBasis: (days: Int, rate: AllInRate)? {
    guard let bill = app.wattsBills.first?.bill.use, let rate = allInRate(bill),
          let days = periodDays(bill.periodStart, bill.periodEnd) else { return nil }
    return (days, rate)
  }

  private func options(days: Int, rate: AllInRate) -> [Option] {
    var result: [Option] = []
    for thing in app.wattsThings {
      if let saved = Self.hourCut(for: thing, days: Double(days), rate: rate) {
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

  static func hourCut(for thing: WattsThing, days: Double, rate: AllInRate) -> Savings? {
    // A thing in use all day may need to stay on even when it cycles, like a fridge.
    guard thing.hoursPerDay < 24,
          let saved = savings(thing.use, change: .oneHourLess, days: days, rate: rate),
          saved.kwh > 0 else { return nil }
    return saved
  }

  private func write(_ choices: [Option]) async {
    busy = true
    defer { busy = false }
    read = nil
    read = await Self.write(app, names: thingNames(choices))
  }

  static func write(_ app: AppModel, names: [String]) async -> Read {
    switch await app.wordWattsCuts(names) {
    case let .success(model):
      Read(model: model, ruleSource: nil)
    case let .failure(error):
      Read(model: nil, ruleSource: error.kind == .guardrail ? String(localized: "cuts.source.app", table: "Cuts") : nil)
    }
  }

  private func thingNames(_ choices: [Option]) -> [String] {
    var seen: Set<String> = []
    return choices.filter { seen.insert($0.thing.id).inserted }.map(\.thing.name)
  }
}
