import SwiftUI
import WhereWattsGoLogic

/// A Where Watts Go screen: the two row header (Back with the status chips, then the large title), scrolling content
/// and, on a task screen, the next step pinned in the bottom bar.
struct WattsPage<Content: View, Bar: View>: View {
  let title: String
  let id: String
  var close: (() -> Void)?
  @ViewBuilder var content: () -> Content
  @ViewBuilder var bar: () -> Bar

  init(title: String, id: String, close: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content,
       @ViewBuilder bar: @escaping () -> Bar) {
    self.title = title
    self.id = id
    self.close = close
    self.content = content
    self.bar = bar
  }

  var body: some View {
    VStack(spacing: T.space.none) {
      Header(title: title, titleID: "\(id).title", row1: close != nil) {
        if let close {
          Button(action: close) { BackLabel(text: S.t("common.back")).frame(minHeight: T.size.touch).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityIdentifier("\(id).back")
        }
      }
      ScrollView {
        VStack(alignment: .leading, spacing: T.gap, content: content)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, T.edge)
          .padding(.bottom, T.edge)
      }
      .scrollDismissesKeyboard(.interactively)
      if Bar.self != EmptyView.self { bar().pinnedBar() }
    }
    .foregroundStyle(T.p.text)
    .background(T.p.background)
  }
}

extension WattsPage where Bar == EmptyView {
  init(title: String, id: String, close: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
    self.init(title: title, id: id, close: close, content: content, bar: { EmptyView() })
  }
}

/// A card: the surface colour, radius 18, a hairline edge.
struct WattsCard<Content: View>: View {
  var spacing: CGFloat = T.gap
  @ViewBuilder var content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: spacing, content: content)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(T.edge)
      .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.card))
      .overlay {
        RoundedRectangle(cornerRadius: T.radius.card).strokeBorder(T.p.hair, lineWidth: T.stroke.hairline)
          .allowsHitTesting(false)
      }
  }
}

/// One step on the copper wire down a card: a ring on the wire, then the wire on to the next step. The last step ends
/// in a filled dot. The wire is drawn, not an icon, and hidden from VoiceOver.
struct WattsWireStep<Content: View>: View {
  var last = false
  @ViewBuilder var content: () -> Content

  var body: some View {
    HStack(alignment: .top, spacing: T.gap) {
      VStack(spacing: T.space.none) {
        Circle()
          .strokeBorder(T.copper, lineWidth: last ? T.wireRing : T.stroke.edge)
          .background(Circle().fill(last ? T.copper : T.p.surface))
          .frame(width: T.wireDot, height: T.wireDot)
          .padding(.top, T.space.tight)
        if !last { Rectangle().fill(T.copper).frame(width: T.wireTrunk).frame(maxHeight: .infinity) }
      }
      .frame(width: T.wireDot)
      .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: T.space.hair, content: content)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, last ? T.space.none : T.gap)
    }
  }
}

/// Rows that open a screen, in one card with hairline dividers (Hours, See the split, Cut list).
struct WattsLink: Identifiable {
  var key: String
  var id: String
  var icon: String
  var action: () -> Void
}

struct WattsLinks: View {
  var links: [WattsLink]

  var body: some View {
    ListCard {
      ForEach(links) { link in
        ListRow(name: S.t(link.key), icon: link.icon, iconColor: T.p.accentText, action: link.action).accessibilityIdentifier(link.id)
      }
    }
  }
}

struct WattsField: View {
  var key: String
  var id: String
  @Binding var text: String
  var hint = ""
  /// Hint words already looked up, for a hint that is not one table key (the setup name hint).
  var hintText: String?
  var keyboard: UIKeyboardType = .default
  /// Plain error words under the field; the field gets a red ring and the words as its accessibility hint.
  var error: String?

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      Text(S.t(key)).font(T.label).foregroundStyle(T.p.text)
      TextField(S.t(key), text: $text, prompt: (hintText ?? (hint.isEmpty ? nil : S.t(hint))).map { Text($0) })
        .font(T.body)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .keyboardType(keyboard)
        .accessibilityIdentifier(id)
        .padding(.horizontal, T.space.choice)
        .frame(minHeight: T.buttonHeight)
        .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.field))
        .overlay {
          RoundedRectangle(cornerRadius: T.radius.field)
            .strokeBorder(error == nil ? T.p.line : T.p.error, lineWidth: T.stroke.edge)
            .allowsHitTesting(false)
        }
        .accessibilityHint(error ?? "")
      if let error { ErrorLine(text: error) }
    }
  }
}

struct WattsEditor: View {
  var key: String
  var id: String
  @Binding var text: String

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      Text(S.t(key)).font(T.label).foregroundStyle(T.p.text)
      TextEditor(text: $text)
        .font(T.body)
        .autocorrectionDisabled()
        .accessibilityLabel(S.t(key))
        .accessibilityIdentifier(id)
        .scrollContentBackground(.hidden)
        .frame(minHeight: T.wattsEditor)
        .padding(T.pad)
        .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.field))
        .overlay { RoundedRectangle(cornerRadius: T.radius.field).strokeBorder(T.p.line, lineWidth: T.stroke.edge).allowsHitTesting(false) }
    }
  }
}

struct WattsAction: View {
  var key: String
  var id: String
  var style: SandbagKind = .second
  var held = false
  var icon: String?
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      if let icon {
        HStack(spacing: T.space.snug) { SymbolIcon(icon); Text(S.t(key)) }
      } else {
        Text(S.t(key))
      }
    }
      .buttonStyle(SandbagButtonStyle(kind: style))
      .accessibilityIdentifier(id)
      .disabled(held)
  }
}

struct WattsRow: View {
  var title: String
  var detail: String?
  var action: (() -> Void)?

  @ViewBuilder var body: some View {
    if let action {
      Button(action: action) {
        HStack(spacing: T.gap) {
          labels
          Spacer()
          SymbolIcon(T.wattsDisclosure).foregroundStyle(T.p.secondText)
        }
        .frame(minHeight: T.size.touch)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    } else {
      labels
    }
  }

  private var labels: some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      Text(title).font(T.bodyBold)
      if let detail { Text(detail).font(T.small).foregroundStyle(T.p.secondText) }
    }
    .multilineTextAlignment(.leading)
  }
}

struct WattsMessage: View {
  var key: String
  var warning = false

  var body: some View {
    Text(S.t(key))
      .font(warning ? T.bodyBold : T.small)
      .foregroundStyle(warning ? T.p.error : T.p.secondText)
      .accessibilityIdentifier(key)
  }
}

extension View {
  func wattsDismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
  }
}

struct WattsBillGraphic: View {
  var split: BillSplit
  var currency: String
  var strings: DomainStrings?
  var showRows: Bool
  /// Home shows the estimate notice under the card, as the board does.
  var noticeInside = true
  var select: ((Int) -> Void)?

  private var denominator: Double { max(split.explainedKwh, split.billedKwh ?? 0) }
  /// The wire runs down the card when there is a thing or an unexplained share to reach.
  private var wired: Bool { (showRows && !split.slices.isEmpty) || split.unexplainedKwh != nil }

  var body: some View {
    WattsCard {
      HStack(alignment: .firstTextBaseline, spacing: T.space.cozy) {
        // The meter in a copper ring, where the wire starts.
        SymbolIcon(T.meterIcon, scale: T.iconSize.chip).foregroundStyle(T.p.accentText)
          .frame(width: T.wireMeter, height: T.wireMeter)
          .overlay { Circle().strokeBorder(T.copper, lineWidth: T.stroke.edge) }
          .anchorPreference(key: WireAnchors.self, value: .bounds) { [.meter: $0] }
          .wireProbe("wire.meter")
          .frame(width: T.wireWidth)
        if let strings, let line = splitLine(split, strings: strings) {
          Text(line).font(T.row).foregroundStyle(split.state == .over ? T.p.error : T.p.text)
        } else if split.billedKwh == nil {
          Text(S.t("day_kwh", ["kwh": WattsFormat.number(split.explainedKwh)])).font(T.row)
        }
      }
      if denominator > 0 { bar.padding(.leading, T.wireWidth + T.space.cozy) }
      if noticeInside && split.billedKwh != nil {
        WattsMessage(key: "estimate_notice").padding(.leading, wired ? T.wireWidth + T.gap : T.space.none)
      }
      if showRows && !split.slices.isEmpty {
        VStack(alignment: .leading, spacing: T.space.none) {
          ForEach(Array(split.slices.enumerated()), id: \.offset) { index, slice in
            HStack(spacing: T.gap) {
              WattsRow(title: slice.name, detail: detail(slice), action: select.map { open in { open(index) } })
              Spacer(minLength: T.space.none)
            }
            .frame(minHeight: T.size.listRow)
            .padding(.leading, T.wireWidth + T.gap)
            .overlay(alignment: .leading) {
              WattsWire(fraction: denominator > 0 ? slice.kwh / denominator : 0)
                .frame(width: T.wireWidth)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
            .anchorPreference(key: WireAnchors.self, value: .bounds) { [.thing(index): $0] }
          }
        }
      }
      if let unexplained = split.unexplainedKwh {
        HStack(spacing: T.gap) {
          Text(S.t("unexplained")).font(T.row)
          Spacer()
          Text(S.t("energy_kwh", ["kwh": WattsFormat.number(unexplained)])).font(T.bodyBold).monospacedDigit()
        }
        .frame(minHeight: T.size.touch)
        .padding(.leading, T.wireWidth + T.gap)
        .overlay(alignment: .leading) {
          WattsWire(fraction: 0, dashed: true).frame(width: T.wireWidth).accessibilityHidden(true)
        }
        .anchorPreference(key: WireAnchors.self, value: .bounds) { [.unexplained: $0] }
      }
    }
    .overlayPreferenceValue(WireAnchors.self) { anchors in
      if wired { GeometryReader { proxy in trunk(anchors, proxy) } }
    }
    if !noticeInside && split.billedKwh != nil { WattsMessage(key: "estimate_notice") }
  }

  /// One trunk from the bottom of the meter ring: copper down to the last thing, then dashed on to Unexplained. Each
  /// row draws only its branch, so the wire has no gap between the meter, the things and the unexplained share.
  @ViewBuilder private func trunk(_ anchors: [WireAnchors.Point: Anchor<CGRect>], _ proxy: GeometryProxy) -> some View {
    if let meter = anchors[.meter].map({ proxy[$0] }) {
      let things = showRows ? split.slices.indices.compactMap { anchors[.thing($0)].map { proxy[$0].midY } } : []
      let copperEnd = things.last ?? meter.maxY
      let end = anchors[.unexplained].map { proxy[$0].midY } ?? copperEnd
      let x = meter.midX
      ZStack {
        Path { path in
          path.move(to: CGPoint(x: x, y: meter.maxY))
          path.addLine(to: CGPoint(x: x, y: copperEnd))
        }
        .stroke(T.copper, lineWidth: T.wireTrunk)
        Path { path in
          path.move(to: CGPoint(x: x, y: copperEnd))
          path.addLine(to: CGPoint(x: x, y: end))
        }
        .stroke(T.unexplained, style: StrokeStyle(lineWidth: T.wireTrunk, dash: T.stroke.dash))
        Color.clear
          .frame(width: T.wireTrunk, height: max(end - meter.maxY, 0))
          .wireProbe("wire.trunk")
          .padding(.leading, x - T.wireTrunk / 2)
          .padding(.top, meter.maxY)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      .accessibilityHidden(!WireProbe.on)
      .allowsHitTesting(false)
    }
  }

  private var bar: some View {
    GeometryReader { geometry in
      HStack(spacing: T.space.none) {
        ForEach(Array(split.slices.enumerated()), id: \.offset) { index, slice in
          Rectangle().fill(T.sliceColors[index % T.sliceColors.count])
            .frame(width: geometry.size.width * slice.kwh / denominator)
        }
        if let unexplained = split.unexplainedKwh {
          WattsHatch().frame(width: geometry.size.width * unexplained / denominator)
        }
      }
    }
    .frame(height: T.barHeight)
    .clipShape(Capsule())
    .accessibilityHidden(true)
  }

  private func detail(_ slice: BillSlice) -> String {
    guard let strings else {
      return S.t("energy_kwh", ["kwh": WattsFormat.number(slice.kwh)])
    }
    return sliceLine(split, slice, currency: currency, strings: strings)
  }
}

/// The unexplained share: diagonal stripes in the line colour, so pattern and colour both say it.
struct WattsHatch: View {
  var body: some View {
    Canvas { context, size in
      var stripes = Path()
      var x = -size.height
      while x < size.width {
        stripes.move(to: CGPoint(x: x, y: size.height))
        stripes.addLine(to: CGPoint(x: x + size.height, y: 0))
        x += T.hatchGap
      }
      context.stroke(stripes, with: .color(T.unexplained), lineWidth: T.stroke.edge)
    }
    .overlay { Capsule().strokeBorder(T.unexplained, lineWidth: T.stroke.hairline) }
  }
}

/// Where the trunk starts, passes and ends, read from the card's rows.
struct WireAnchors: PreferenceKey {
  enum Point: Hashable { case meter, thing(Int), unexplained }
  static let defaultValue: [Point: Anchor<CGRect>] = [:]
  static func reduce(value: inout [Point: Anchor<CGRect>], nextValue: () -> [Point: Anchor<CGRect>]) {
    value.merge(nextValue()) { $1 }
  }
}

/// `-wireProbe` (debug builds) shows the wire's parts to UI tests. Without it they stay hidden from VoiceOver.
enum WireProbe {
  #if DEBUG
  static let on = ProcessInfo.processInfo.arguments.contains("-wireProbe")
  #else
  static let on = false
  #endif
}

extension View {
  @ViewBuilder func wireProbe(_ id: String) -> some View {
    if WireProbe.on {
      self.overlay { Color.clear.contentShape(Rectangle()).accessibilityElement().accessibilityLabel(id).accessibilityIdentifier(id) }
    } else {
      self
    }
  }
}

/// A row's branch off the trunk, thicker for a bigger share. The trunk itself is drawn once for the whole card.
private struct WattsWire: View {
  var fraction: Double
  var dashed = false

  var body: some View {
    Canvas { context, size in
      let x = T.wireWidth / 2
      let middle = size.height / 2
      let dash: [CGFloat] = dashed ? T.stroke.dash : []
      var branch = Path()
      branch.move(to: CGPoint(x: x, y: middle))
      branch.addLine(to: CGPoint(x: size.width, y: middle))
      let thickness = dashed ? T.wireTrunk : T.wireTrunk + (T.wireMax - T.wireTrunk) * fraction
      context.stroke(branch, with: .color(dashed ? T.unexplained : T.copper),
                     style: StrokeStyle(lineWidth: thickness, lineCap: dashed ? .butt : .round, dash: dash))
    }
  }
}

struct WattsTypicalCitation: View {
  let source: TypicalSource
  let quote: String

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      Text(source.name)
      if let url = URL(string: source.url) {
        Link(source.url, destination: url)
          .accessibilityIdentifier("typical.citation.url")
      }
      if let readDate = try? formatBillDate(periodEnd: source.readDate) {
        Text(readDate)
      }
      Text(quote)
    }
    .font(T.small)
    .foregroundStyle(T.p.secondText)
  }
}

/// Side by side at normal text sizes; one under the other at the accessibility sizes, so no word breaks.
struct WattsButtonRow<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var textSize
  @ViewBuilder var content: () -> Content

  var body: some View {
    let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: T.gap)) : AnyLayout(HStackLayout(spacing: T.gap))
    layout { content() }
  }
}

struct WattsReadModelCard: View {
  let notice: String
  let id: String
  var held = false
  let type: () -> Void

  var body: some View {
    WattsCard {
      Text(S.t(notice)).font(T.bodyBold).accessibilityIdentifier("\(id).model-not-ready")
      WattsAction(key: "gate.type_it", id: "\(id).model-type", held: held, action: type)
    }
  }
}

extension AppModel {
  func wattsReadNotice(_ feature: WattsFeature, text: String = "") -> String? {
    guard gateState != .ready else { return nil }
    let canReadInCloud: Bool
    switch feature {
    case .label, .hours: canReadInCloud = online && wattsCloudBlock(text) == nil
    case .labelPhoto, .meter: canReadInCloud = wattsCanUsePhoto
    case .bill: canReadInCloud = false
    default: return nil
    }
    return canReadInCloud ? nil : "gate.not_ready"
  }
}
