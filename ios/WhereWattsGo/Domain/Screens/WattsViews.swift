import SwiftUI
import WhereWattsGoLogic

struct WattsPage<Content: View>: View {
  let title: String
  let id: String
  var close: (() -> Void)?
  @ViewBuilder var content: () -> Content

  var body: some View {
    VStack(spacing: T.space.none) {
      HStack {
        Text(title).font(T.title).accessibilityAddTraits(.isHeader).accessibilityIdentifier("\(id).title")
        Spacer()
        if let close {
          Button(S.t("common.back"), action: close).buttonStyle(QuietButtonStyle()).accessibilityIdentifier("\(id).back")
        }
      }
      .padding(.horizontal, T.edge)
      .frame(minHeight: T.size.titleRow)
      ScrollView {
        VStack(alignment: .leading, spacing: T.gap, content: content)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, T.edge)
          .padding(.bottom, T.edge)
      }
      .scrollDismissesKeyboard(.interactively)
    }
    .foregroundStyle(T.p.text)
    .background(T.p.background)
  }
}

struct WattsCard<Content: View>: View {
  @ViewBuilder var content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: T.gap, content: content)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(T.edge)
      .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.card))
      .overlay {
        RoundedRectangle(cornerRadius: T.radius.card).strokeBorder(T.p.line, lineWidth: T.stroke.hairline)
          .allowsHitTesting(false)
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
      Text(S.t(key)).font(T.smallBold).foregroundStyle(T.p.secondText)
      TextField(S.t(key), text: $text, prompt: (hintText ?? (hint.isEmpty ? nil : S.t(hint))).map { Text($0) })
        .font(T.body)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .keyboardType(keyboard)
        .accessibilityIdentifier(id)
        .padding(.horizontal, T.gap)
        .frame(minHeight: T.size.touch)
        .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.field))
        .overlay {
          RoundedRectangle(cornerRadius: T.radius.field)
            .strokeBorder(error == nil ? T.p.line : T.p.error, lineWidth: error == nil ? T.stroke.hairline : T.stroke.edge)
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
      Text(S.t(key)).font(T.smallBold).foregroundStyle(T.p.secondText)
      TextEditor(text: $text)
        .font(T.body)
        .autocorrectionDisabled()
        .accessibilityLabel(S.t(key))
        .accessibilityIdentifier(id)
        .scrollContentBackground(.hidden)
        .frame(minHeight: T.wattsEditor)
        .padding(T.pad)
        .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.field))
        .overlay { RoundedRectangle(cornerRadius: T.radius.field).strokeBorder(T.p.line).allowsHitTesting(false) }
    }
  }
}

struct WattsAction: View {
  var key: String
  var id: String
  var style: SandbagKind = .second
  var held = false
  var action: () -> Void

  var body: some View {
    Button(S.t(key), action: action)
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
          Image(systemName: T.wattsDisclosure).font(T.glyph.disclosure).accessibilityHidden(true)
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
  var select: ((Int) -> Void)?

  private var denominator: Double { max(split.explainedKwh, split.billedKwh ?? 0) }

  var body: some View {
    WattsCard {
      if let strings, let line = splitLine(split, strings: strings) {
        Text(line).font(T.title).foregroundStyle(split.state == .over ? T.p.error : T.p.text)
      } else if split.billedKwh == nil {
        Text(S.t("day_kwh", ["kwh": WattsFormat.number(split.explainedKwh)])).font(T.title)
      }
      if denominator > 0 { bar }
      if split.billedKwh != nil { WattsMessage(key: "estimate_notice") }
      if showRows && !split.slices.isEmpty {
        VStack(alignment: .leading, spacing: T.space.none) {
          Image(systemName: T.meterIcon)
            .font(T.glyph.rowIcon).foregroundStyle(T.p.main)
            .frame(width: T.wireWidth, height: T.size.iconColumn)
            .accessibilityHidden(true)
          ForEach(Array(split.slices.enumerated()), id: \.offset) { index, slice in
            HStack(spacing: T.gap) {
              WattsRow(title: slice.name, detail: detail(slice), action: select.map { open in { open(index) } })
              Spacer(minLength: T.space.none)
            }
            .frame(minHeight: T.size.listRow)
            .padding(.leading, T.wireWidth + T.gap)
            .overlay(alignment: .leading) {
              WattsWire(fraction: denominator > 0 ? slice.kwh / denominator : 0, last: index == split.slices.count - 1)
                .frame(width: T.wireWidth)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
          }
        }
      }
      if let unexplained = split.unexplainedKwh {
        HStack {
          Circle().fill(T.unexplained).frame(width: T.space.menu, height: T.space.menu)
            .accessibilityHidden(true)
          Text(S.t("unexplained")).font(T.bodyBold)
          Spacer()
          Text(S.t("energy_kwh", ["kwh": WattsFormat.number(unexplained)])).font(T.moneySmall)
        }
      }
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
          Rectangle().fill(T.unexplained).frame(width: geometry.size.width * unexplained / denominator)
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

private struct WattsWire: View {
  var fraction: Double
  var last: Bool

  var body: some View {
    Canvas { context, size in
      let x = T.wireWidth / 2
      let middle = size.height / 2
      var trunk = Path()
      trunk.move(to: CGPoint(x: x, y: 0))
      trunk.addLine(to: CGPoint(x: x, y: last ? middle : size.height))
      context.stroke(trunk, with: .color(T.copper), lineWidth: T.stroke.edge)
      var branch = Path()
      branch.move(to: CGPoint(x: x, y: middle))
      branch.addLine(to: CGPoint(x: size.width, y: middle))
      let thickness = T.stroke.hairline + T.wireMax * fraction
      context.stroke(branch, with: .color(T.copper), style: StrokeStyle(lineWidth: thickness, lineCap: .round))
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
