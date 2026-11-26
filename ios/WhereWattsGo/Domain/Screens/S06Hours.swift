import SwiftUI
import WhereWattsGoLogic

struct WattsHours: View {
  var dutyOnly = false
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  @State private var line = ""
  @State private var busy = false
  @State private var failed = false
  @State private var side: SourceChip.Side?
  @State private var proposals: [HoursItem] = []
  @State private var picks: [HoursItem] = []
  @State private var unread: [String] = []
  @State private var moved: Set<String> = []
  @State private var confirmed: Set<Int> = []
  @State private var dropped: Set<Int> = []
  @State private var pickedThing: [Int: WattsThing] = [:]

  private var canRead: Bool { app.gateState == .ready || (app.online && app.wattsCloudBlock(line) == nil) }

  var body: some View {
    let input = app.wattsHoursVars(line, names: app.wattsThings.map(\.name)).values.joined(separator: "\n")
    let notice = app.wattsReadNotice(.hours, text: input)
    ScrollViewReader { scroll in
      WattsPage(title: S.t(dutyOnly ? "fix_percent" : "hours_title"), id: "S06", close: nav.back) {
        if !dutyOnly && canRead && !app.wattsThings.isEmpty {
          WattsField(key: "hours_title", id: "S06.line", text: $line, hint: "hours_example")
          WattsAction(key: "read_hours", id: "S06.read", style: .main, held: busy || line.isEmpty) {
            wattsDismissKeyboard()
            Task { await read() }
          }
          if busy { ReadingMark(word: app.wattsCredentialWait(for: .hours) ?? S.t("common.reading")) }
          if let side { SourceChip(side: side) }
          suggestions
        }
        if !dutyOnly, let first = app.wattsThings.first, let notice {
          WattsReadModelCard(notice: notice, id: "S06", held: busy) { scroll.scrollTo(first.id, anchor: .top) }
        }
        if !dutyOnly { WattsMessage(key: "hours_typed_fallback") }
        if failed { WattsMessage(key: "err.save", warning: true) }
        ForEach(app.wattsThings) { thing in
          WattsUseSlider(thing: thing, dutyOnly: dutyOnly) { value in
            var update = thing
            if dutyOnly { update.dutyPercent = value }
            else { update.hoursPerDay = value; moved.insert(thing.id) }
            failed = !app.saveWattsThing(update)
          }
          .id(thing.id)
        }
        if app.wattsThings.isEmpty { WattsMessage(key: "no_things") }
      }
    }
  }

  private var suggestions: some View {
    Group {
      ForEach(Array(proposals.enumerated()), id: \.offset) { index, item in
        let choices = app.wattsThings.filter { $0.name == item.thingName }
        if choices.count == 1, let thing = choices.first {
          WattsCard {
            Text(item.thingName).font(T.bodyBold)
            Text(S.t("hour_value", ["hours": WattsFormat.number(item.hoursPerDay)])).font(T.moneyBody)
            confirmationChip(item, thing: thing, index: index)
          }
        } else {
          selection(item, index: index)
        }
      }
      ForEach(Array(picks.enumerated()), id: \.offset) { index, item in
        if !dropped.contains(proposals.count + index) { pickRow(item, index: proposals.count + index) }
      }
      // Ask for each missing entry until its matching slider is moved.
      ForEach(unread.filter { name in
        !app.wattsThings.contains { $0.name.lowercased() == name.lowercased() && moved.contains($0.id) }
      }, id: \.self) { name in
        WattsCard {
          Text(name).font(T.bodyBold).accessibilityIdentifier("S06.unread.\(name)")
          Text(S.t("hours_missing")).font(T.body)
        }
      }
    }
  }

  private func confirmationChip(_ item: HoursItem, thing: WattsThing, index: Int) -> some View {
    let done = confirmed.contains(index)
    let shape = RoundedRectangle(cornerRadius: T.radius.card)
    return Button {
      use(item, on: thing, index: index)
    } label: {
      Text(S.t(done ? "common.done" : "confirm"))
        .contentTransition(.identity)
        .font(T.button)
        .foregroundStyle(T.p.text)
        .padding(T.pad)
        .frame(maxWidth: .infinity, minHeight: T.buttonHeight)
        .background(done ? T.p.raised : T.p.surface, in: shape)
        .overlay { shape.strokeBorder(T.p.line, lineWidth: T.stroke.edge).allowsHitTesting(false) }
        .contentShape(shape)
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("S06.confirm.\(index)")
    .disabled(done)
    .transaction {
      $0.animation = nil
      $0.disablesAnimations = true
    }
  }

  private func selection(_ item: HoursItem, index: Int) -> some View {
    WattsCard {
      Text(item.thingName).font(T.bodyBold)
      Text(S.t("hour_value", ["hours": WattsFormat.number(item.hoursPerDay)]))
      Menu(S.t(confirmed.contains(index) ? "common.done" : "hours_pick")) {
        ForEach(app.wattsThings) { thing in
          Button(thing.name) { use(item, on: thing, index: index) }
        }
      }
      .disabled(confirmed.contains(index))
    }
  }

  /// A typed name that is none of the things: what was typed, the question, each thing by name and "None of these".
  /// A button never carries the hours, so it cannot read as the app's own choice.
  private func pickRow(_ item: HoursItem, index: Int) -> some View {
    WattsCard {
      Text(S.t("hours_pick_head", ["thing": item.thingName, "hours": WattsFormat.number(item.hoursPerDay)]))
        .font(T.bodyBold).accessibilityIdentifier("S06.pick.\(index).head")
      if let picked = pickedThing[index] {
        confirmationChip(item, thing: picked, index: index)
      } else {
        Text(S.t("hours_pick_ask")).font(T.body).accessibilityIdentifier("S06.pick.\(index).ask")
        ForEach(app.wattsThings) { thing in
          Button(thing.name) { if use(item, on: thing, index: index) { pickedThing[index] = thing } }
            .buttonStyle(SandbagButtonStyle(kind: .second))
            .accessibilityIdentifier("S06.pick.\(index).\(thing.id)")
        }
        WattsAction(key: "hours_pick_none", id: "S06.pick.\(index).none") { dropped.insert(index) }
      }
    }
  }

  private func read() async {
    busy = true
    defer { busy = false }
    let answer = await app.readWattsHours(line, things: app.wattsThings)
    proposals = answer?.value.match.matched ?? []
    picks = answer?.value.match.pick ?? []
    unread = answer?.value.unread ?? []
    moved = []
    side = proposals.isEmpty && picks.isEmpty ? nil : answer?.chip
    confirmed = []
    dropped = []
    pickedThing = [:]
  }

  @discardableResult
  private func use(_ item: HoursItem, on thing: WattsThing, index: Int) -> Bool {
    var updated = thing
    updated.hoursPerDay = item.hoursPerDay
    if app.saveWattsThing(updated) { confirmed.insert(index); failed = false; return true }
    failed = true
    return false
  }
}

private struct WattsUseSlider: View {
  let thing: WattsThing
  let dutyOnly: Bool
  let save: (Double) -> Void
  @State private var draft: Double?

  var body: some View {
    let value = draft ?? (dutyOnly ? thing.dutyPercent : thing.hoursPerDay)
    WattsCard {
      HStack {
        Text(thing.name).font(T.bodyBold)
        Spacer()
        Text(S.t(dutyOnly ? "percent_value" : "hour_value",
                 dutyOnly ? ["percent": WattsFormat.number(value)] : ["hours": WattsFormat.number(value)]))
          .font(T.moneyBody)
      }
      Slider(value: Binding(get: { value }, set: { draft = $0 }), in: dutyOnly ? 1...100 : 0...24, step: dutyOnly ? 1 : 0.25) {
        Text(S.t(dutyOnly ? "duty_percent" : "hours_per_day"))
      } onEditingChanged: { editing in
        if !editing, let draft { save(draft); self.draft = nil }
      }
      .accessibilityIdentifier("S06.slider.\(thing.id)")
    }
  }
}
