import SwiftUI
import HybridKit
import WhereWattsGoLogic

struct WattsAddThing: View {
  private enum Entry { case type, typical, photo }
  private struct Citation: Identifiable {
    let id = UUID()
    let source: TypicalSource
    let quote: String
  }
  @Environment(AppModel.self) private var app
  @Environment(WattsNavigation.self) private var nav
  @State private var entry: Entry?
  @State private var form = WattsThingInput()
  @State private var label = ""
  @State private var warning: String?
  @State private var refusedLabelFields: [String] = []
  @State private var side: SourceChip.Side?
  @State private var flag = false
  @State private var photo: Data?
  @State private var citation: Citation?
  @State private var confirmPhotoText = false
  @State private var busy = false

  private var typical: Typical? {
    #if DEBUG
    if let url = WattsDebug.typicalURL { return app.wattsRules.typical(at: url) }
    #endif
    return app.wattsRules.typical()
  }

  private var canReadText: Bool { app.gateState == .ready || app.online && app.wattsCloudBlock(label) == nil }

  var body: some View {
    let table = typical
    let rows = table?.typicalRows() ?? []
    let strings = app.wattsRules.domain?.strings
    ScrollViewReader { scroll in
      WattsPage(title: S.t("thing_add_title"), id: "S04", close: back) {
        switch entry {
        case nil: choose(hasTypical: !rows.isEmpty && strings != nil)
        case .typical:
          if let table, let strings { typicalList(rows, table: table, strings: strings) }
        case .photo:
          WattsPhotoControls { data in takePhoto(data) }
          if let notice = app.wattsReadNotice(.labelPhoto) {
            WattsReadModelCard(notice: notice, id: "S04") { entry = .type }
          }
        case .type: fields(scroll: scroll)
        }
      }
    }
    .sheet(item: $citation) { item in
      if let strings {
        WattsPage(title: strings.typicalSource, id: "S04.source", close: { citation = nil }) {
          WattsCard { WattsTypicalCitation(source: item.source, quote: item.quote) }
        }
      }
    }
  }

  private func choose(hasTypical: Bool) -> some View {
    VStack(alignment: .leading, spacing: T.gap) {
      if app.wattsCanUsePhoto {
        WattsAction(key: "label_photo", id: "S04.photo", style: .main, action: choosePhoto)
      }
      WattsAction(key: "label_type", id: "S04.type", style: app.wattsCanUsePhoto ? .second : .main) { entry = .type }
      if hasTypical {
        WattsAction(key: "label_typical", id: "S04.typical") { entry = .typical }
      }
      if let notice = app.wattsReadNotice(.label) {
        WattsReadModelCard(notice: notice, id: "S04") { entry = .type }
      }
    }
  }

  @ViewBuilder private func typicalList(_ rows: [TypicalRow], table: Typical, strings: DomainStrings) -> some View {
    if let header = table.typicalHeader(strings: strings) {
      VStack(alignment: .leading, spacing: T.space.none) {
        Text(header)
          .font(T.small)
          .foregroundStyle(T.p.secondText)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityIdentifier("S04.source.header")
        if let mainRow = rows.first(where: { table.typicalCard($0.id, strings: strings)?.source == nil }),
           let mainSource = table.source(for: mainRow) {
          Button(strings.typicalSource) { citation = Citation(source: mainSource, quote: mainRow.quote) }
            .font(T.small)
            .buttonStyle(TextLinkButtonStyle(alignment: .topLeading))
            .accessibilityIdentifier("S04.source.main")
        }
      }
    }
    LazyVStack(spacing: T.space.tight) {
      ForEach(rows) { row in
        if let card = table.typicalCard(row.id, strings: strings) {
          VStack(alignment: .leading, spacing: T.space.none) {
            Button {
              if let value = table.pickTypical(row.id) { pick(value) }
            } label: {
              VStack(alignment: .leading, spacing: T.space.none) {
                // The watts sit beside a name that fits on one line, else under it ("Barbecue 1350 W", then "grill").
                ViewThatFits(in: .horizontal) {
                  HStack(alignment: .firstTextBaseline, spacing: T.space.tight) {
                    Text(card.name).font(T.bodyBold).fixedSize()
                    Text(card.watts).font(T.small).fixedSize()
                  }
                  VStack(alignment: .leading, spacing: T.space.none) {
                    Text(card.name).font(T.bodyBold)
                    Text(card.watts).font(T.small)
                  }
                }
                if let hours = card.hours { Text(hours).font(T.small) }
              }
              .padding(.horizontal, T.gap)
              .padding(.top, T.space.tight)
              // A source row sits right under the hours line; its own tap frame gives the card its bottom space.
              .padding(.bottom, card.source == nil ? T.space.tight : T.space.none)
              .frame(maxWidth: .infinity, minHeight: T.size.touch, alignment: .leading)
              .multilineTextAlignment(.leading)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("S04.typical.\(row.id)")
            if let source = card.source {
              Button {
                if let source = table.source(for: row) { citation = Citation(source: source, quote: row.quote) }
              } label: {
                Text(source).font(T.small)
              }
              .buttonStyle(TextLinkButtonStyle(alignment: .topLeading))
              .accessibilityIdentifier("S04.source.\(row.id)")
              .padding(.horizontal, T.gap)
              .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.card))
        }
      }
    }
  }

  @ViewBuilder private func fields(scroll: ScrollViewProxy) -> some View {
    let notice = app.wattsReadNotice(.label, text: label)
    if canReadText || confirmPhotoText {
      WattsEditor(key: confirmPhotoText ? "label_text_confirm" : "label_type", id: "S04.label", text: $label)
      WattsAction(key: confirmPhotoText ? "confirm" : "read_label", id: "S04.read",
                  held: label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy) {
        wattsDismissKeyboard()
        confirmPhotoText = false
        Task { await readLabel() }
      }
    }
    if let notice {
      WattsReadModelCard(notice: notice, id: "S04", held: busy) { scroll.scrollTo("S04.typed-form", anchor: .top) }
    }
    if busy { ReadingMark(word: app.wattsCredentialWait(for: .label, .labelPhoto) ?? S.t("common.reading")) }
    if let warning, notice == nil || !["no_model_label", "label_value_refused", "photo_error"].contains(warning) {
      WattsMessage(key: warning, warning: true)
    }
    if flag { WattsMessage(key: "check_label", warning: true) }
    if let side { SourceChip(side: side) }
    Group {
      WattsThingForm(prefix: "S04", input: $form, refusedLabelFields: refusedLabelFields)
    }
    .id("S04.typed-form")
    WattsAction(key: "save", id: "S04.save", style: .main, held: busy, action: save)
  }

  private func pick(_ value: TypicalPick) {
    side = nil
    let draft = WattsThing(name: value.name, watts: value.watts, volts: value.volts, amps: value.amps,
                           kwhPerYear: value.kwhPerYear, quotes: value.quotes, source: .typical)
    form = WattsThingInput(draft)
    form.hours = value.hoursPerDay.map(WattsFormat.input) ?? ""
    form.duty = ""
    entry = .type
  }

  private func choosePhoto() {
    #if DEBUG
    if Launch.value("-watts") == "S04.photo", let bytes = WattsDebug.photo {
      takePhoto(bytes)
      return
    }
    #endif
    entry = .photo
  }

  /// The send sheet shows the photo and waits for the image tick. Not now leaves the fields to type.
  private func takePhoto(_ bytes: Data) {
    entry = .type
    photo = bytes
    Task { await readPhoto(bytes) }
  }

  private func back() {
    guard !busy else { return }
    guard entry != nil else { nav.back(); return }
    entry = nil
    photo = nil
    confirmPhotoText = false
    warning = nil
    flag = false
    side = nil
  }

  private func readPhoto(_ bytes: Data) async {
    busy = true
    side = nil
    defer { busy = false }
    let result = await app.readWattsPhoto(WattsLabelPhotoAnswer.self, purpose: .label, bytes: bytes)
    if let answer = try? result.get(), let read = checkLabelText(answer.value.text, confirmed: true) {
      label = read
      confirmPhotoText = true
      warning = nil
      side = answer.chip
    } else {
      if case let .failure(error) = result, error.detail == WattsAsk.notNow { warning = nil } else { warning = "photo_error" }
      photo = nil
    }
  }

  /// The refused fields the screen marks in red.
  static func shownRefusals(_ answer: WattsModelAnswer<LabelCheck>) -> [String] {
    answer.value.refused.filter { !answer.madeUp.contains($0) }
  }

  private func readLabel() async {
    busy = true
    side = nil
    defer { busy = false }
    guard let answer = await app.readWattsLabel(label) else {
      refusedLabelFields = []
      warning = "no_model_label"
      return
    }
    let facts = answer.value.facts
    refusedLabelFields = Self.shownRefusals(answer)
    if facts.watts == nil && facts.kwhPerYear == nil && (facts.volts == nil || facts.amps == nil) {
      warning = refusedLabelFields.isEmpty ? "no_model_label" : "label_value_refused"
    } else {
      warning = refusedLabelFields.isEmpty ? nil : "label_value_refused"
    }
    flag = answer.value.flag != nil
    form.use(facts, side: answer.side)
    if form.source?.quotes.isEmpty == false { side = answer.chip }
  }

  private func save() {
    wattsDismissKeyboard()
    guard !confirmPhotoText, let record = form.record(rules: app.wattsRules) else {
      warning = "required_fields"
      return
    }
    if app.saveWattsThing(record, photo: photo) {
      nav.replace(.thing(record.id))
    } else {
      warning = app.wattsThings.count >= (app.config.string("things_max").flatMap(Int.init) ?? 60) ? "thing_limit" : "err.save"
    }
  }
}
