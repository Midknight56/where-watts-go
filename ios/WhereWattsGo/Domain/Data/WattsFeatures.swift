import Foundation
import HybridKit
import WhereWattsGoLogic
#if DEBUG
import HybridKitTesting
#endif

nonisolated enum WattsFeature: String, CaseIterable, Sendable {
  case labelPhoto = "f1_label_text"
  case label = "f2_label"
  case hours = "f3_hours"
  case bill = "f4_bill"
  case meter = "f5_meter"
  case rates = "f6_rates"
  case cuts = "f7_cuts"
  case note = "f8_note"

  /// The id is the answer schema's name; only the label photo prompt keeps its own file name.
  var prompt: String { self == .labelPhoto ? "f1_label_photo" : rawValue }
  var schema: String { "\(rawValue).schema.json" }
  var title: String { S.t("up.feature_\(rawValue)") }

  var mode: InferenceMode {
    switch self {
    case .labelPhoto, .meter, .rates: .onlyInCloud
    case .label, .hours: .preferOnDevice
    case .bill: .onlyOnDevice
    case .cuts, .note: .preferInCloud
    }
  }

  /// What the device model gets in place of the schema: one example input and its answer. A small on device model
  /// given the raw schema text can echo the schema back instead of answering (Pixel probe, 25 Nov). Cloud only
  /// features have none. Each answer fits the feature's schema (DeviceExampleTests).
  var deviceExample: (input: String, answer: String)? {
    switch self {
    case .labelPhoto, .meter, .rates: nil
    case .label:
      ("Label: Heater rated 1,500 W 120 V",
       #"{"watts":{"value":1500,"quote":"1,500 W"},"volts":{"value":120,"quote":"120 V"},"amps":null,"kwh_per_year":null}"#)
    case .hours:
      ("Line: Fan for 8 hours\nThing names: [\"Fan\"]",
       #"{"items":[{"thing_name":"Fan","hours_per_day":8}]}"#)
    case .bill:
      ("Bill: From 2026-10-01 To 2026-10-31 Use 400 kWh Total $150.00",
       #"{"period_start":{"value":"2026-10-01","quote":"From 2026-10-01"},"period_end":{"value":"2026-10-31","quote":"To 2026-10-31"},"kwh_billed":{"value":400,"quote":"Use 400 kWh"},"total_amount":{"value":150,"quote":"Total $150.00"},"fixed_charges":null,"reading_kind":null,"prev_reading":null,"curr_reading":null}"#)
    case .cuts:
      (#"Thing names: ["Fan"]"#,
       #"{"cuts":[{"thing_name":"Fan","text":"At {{HOURS}} hours a day instead of {{HOURS_NOW}}, save about {{SAVE_KWH}} kWh and {{SAVE_MONEY}}."}]}"#)
    case .note:
      ("Kind of case: estimated",
       #"{"subject":"Please check my bill dated {{BILL_DATE}}","body":"Hello, my account is {{ACCOUNT}}. My readings:\n{{READINGS_TABLE}}\nThanks, {{NAME}}"}"#)
    }
  }
}

nonisolated enum WattsPhotoPurpose: Sendable {
  case label, meter
  var feature: WattsFeature { self == .label ? .labelPhoto : .meter }
}

nonisolated struct WattsLabelPhotoAnswer: Decodable, Sendable { let text: String }
nonisolated struct WattsMeterPhotoAnswer: Decodable, Sendable { let digits: String }
nonisolated struct WattsHoursAnswer: Decodable, Sendable { let items: [HoursItem] }
nonisolated struct WattsRatesAnswer: Decodable, Sendable { let cards: [RateCard] }
nonisolated struct WattsCutsAnswer: Decodable, Sendable { let cuts: [CutText] }
nonisolated struct WattsModelAnswer<Value: Sendable>: Sendable {
  let value: Value
  let side: WattsThing.Side

  @MainActor var chip: SourceChip.Side { SourceChip.Side(side) }
}

extension AppModel {
  var wattsCanUsePhoto: Bool {
    let key = "iphone_photo_cloud"
    let enabled = config.string(key) == nil || config.bool(key)
    return enabled && online && wattsCloudBlock("") == nil
  }

  func wattsCloudBlock(_ text: String) -> String? {
    if wattsPrivateDataHits(text) { return S.t("up.personal") }
    return cloudBlock(text: text)
  }

  func readWattsPhoto<Value: Decodable & Sendable>(_ type: Value.Type, purpose: WattsPhotoPurpose,
                                                 bytes: Data) async -> Result<WattsModelAnswer<Value>, HybridError> {
    guard !bytes.isEmpty, wattsCanUsePhoto else { return .failure(HybridError(.badRequest)) }
    let files = [FilePart(mimeType: "image/jpeg", data: bytes)]
    return switch purpose {
    case .label: await wattsAnswer(Self.wattsSpec(.labelPhoto), type, files: files)
    case .meter: await wattsAnswer(Self.wattsSpec(.meter), type, files: files)
    }
  }

  func readWattsLabel(_ text: String) async -> WattsModelAnswer<LabelCheck>? {
    guard let domain = wattsRules.domain else { return nil }
    let result = await wattsAnswer(Self.wattsSpec(.label), LabelAnswer.self, vars: cloudLabelTextBody(text))
    guard let answer = try? result.get() else { return nil }
    return WattsModelAnswer(value: checkLabel(text: text, answer: answer.value, limits: domain.wattLimits), side: answer.side)
  }

  func readWattsHours(_ line: String, things: [WattsThing]) async -> WattsModelAnswer<HoursMatch>? {
    let names = things.map(\.name)
    let result = await wattsAnswer(Self.wattsSpec(.hours), WattsHoursAnswer.self,
                                   vars: ["line": line, "thing_names": WattsJSON.text(names) ?? "[]"])
    guard let answer = try? result.get() else { return nil }
    return WattsModelAnswer(value: matchHours(answer.value.items, names: names), side: answer.side)
  }

  func readWattsBill(_ text: String) async -> WattsModelAnswer<BillCheck>? {
    let result = await wattsAnswer(Self.wattsSpec(.bill), BillAnswer.self, vars: ["text": text])
    guard let answer = try? result.get() else { return nil }
    return WattsModelAnswer(value: checkBill(text: text, answer: answer.value), side: answer.side)
  }

  func wordWattsCuts(_ names: [String]) async -> WattsModelAnswer<WattsCutsAnswer>? {
    let body = cloudCutsBody(thingNames: names)
    let result = await wattsAnswer(Self.wattsSpec(.cuts), WattsCutsAnswer.self,
                                   vars: ["thing_names": WattsJSON.text(body.thingNames) ?? "[]"])
    return try? result.get()
  }

  func wordWattsNote(_ kind: NoteCase) async -> WattsModelAnswer<NoteText>? {
    let result = await wattsAnswer(Self.wattsSpec(.note), NoteText.self, vars: cloudNoteBody(kind: kind))
    return try? result.get()
  }

  /// The exact text a feature sends: its prompt filled with the values, then its answer schema for the cloud, or one
  /// example and its answer for the device (no schema text, see `deviceExample`).
  func wattsPrompt(_ feature: WattsFeature, vars: [String: String], onDevice: Bool = false) -> String? {
    guard let schema = guards[feature.schema],
          let template = try? String(contentsOf: shared.appending(path: "prompts/\(feature.prompt).txt"), encoding: .utf8) else {
      return nil
    }
    let filled = Sentences.fill(template, vars)
    if onDevice, let example = feature.deviceExample {
      return filled + "\n\nAnswer with JSON only, in the same shape as this example. Take no values from it.\n"  // words-ok: model instruction, never on screen
        + "Example input: \(example.input)\nExample answer: \(example.answer)"
    }
    return filled + "\n\n" + schema.schema.serialized()
  }

  /// One feature's spec with no cloud models yet. Callers write `wattsSpec(.cuts)` so the wiring gate sees the feature.
  nonisolated static func wattsSpec(_ feature: WattsFeature) -> FeatureSpec {
    FeatureSpec(id: feature.rawValue, mode: feature.mode, cloudModels: [],
                deviceAnswerTokens: 768, deviceAfterCloud: feature.mode != .preferInCloud)
  }

  func wattsAnswer<Value: Decodable & Sendable>(_ spec: FeatureSpec, _ type: Value.Type,
                                                vars: [String: String] = [:], files: [FilePart] = [],
                                                model: String? = nil, approved: Bool = false) async -> Result<WattsModelAnswer<Value>, HybridError> {
    guard !accountSwitching, !deletingData, let feature = WattsFeature(rawValue: spec.id),
          let schema = guards[feature.schema], let prompt = wattsPrompt(feature, vars: vars) else {
      return .failure(HybridError(.badRequest))
    }
    let canSend = feature.mode != .onlyOnDevice && wattsCloudBlock(vars.values.joined(separator: "\n")) == nil
    let models = canSend ? model.map { [$0] } ?? config.modelList(ModelLists.lightKey) : []
    var spec = spec
    spec.cloudModels = models
    if case let .success(route) = ai.router.plan(spec), let name = route.cloudModel {
      let shown = files.isEmpty ? prompt : S.t("up.exact_picture")
      let request = SendRequest(feature: feature.rawValue, title: feature.title, modelName: name, text: shown, files: files)
      // A queued job was asked before it was queued: it only logs the send, once. Not now keeps the work on the phone:
      // no cloud models, so the router uses the device or the caller's fallback.
      let yes = approved ? alreadyLogged(request) || recordSend(request)
        : await askBeforeCloud(request, hasFiles: !files.isEmpty)
      // Not now on a photo: the device cannot read pictures, so the screen just leaves the fields to type.
      if !yes && !files.isEmpty { return .failure(HybridError(.forbidden, WattsAsk.notNow)) }
      if !yes { spec.cloudModels = [] }
    }
    if case let .success(route) = ai.router.plan(spec) {
      #if DEBUG
      if ai.autoScript, let fake = ai.backend as? FakeBackend {
        let answer = WattsDebug.answer(feature, vars: vars)
        fake.push(.answer(answer, source: route.startsOnDevice ? .onDevice : .inCloud))
      }
      #endif
    }

    // The plan after the cloud step: a device start gets the example prompt, a cloud start keeps the schema.
    var sent = prompt
    if case let .success(route) = ai.router.plan(spec), route.startsOnDevice, files.isEmpty {
      sent = wattsPrompt(feature, vars: vars, onDevice: true) ?? prompt
    }
    let result = await ai.router.run(spec, prompt: sent, files: files) { text in
      guard let data = WattsJSON.answerData(text), let payload = try? JSONValue(data: data),
            schema.validate(payload).isEmpty, (try? JSONDecoder().decode(type, from: data)) != nil else {
        return .reject(reason: "schema", rule: "Return a JSON object matching the provided schema.")
      }
      return .pass
    }
    await refreshLedger()
    switch result {
    case let .answer(answer):
      guard let data = WattsJSON.answerData(answer.value), let value = try? JSONDecoder().decode(type, from: data) else {
        return .failure(HybridError(.badOutput))
      }
      let side: WattsThing.Side = !answer.sourceReported ? .none : (answer.source == .onDevice ? .device : .cloud)
      return .success(WattsModelAnswer(value: value, side: side))
    case let .failed(kind, details):
      return .failure(HybridError(kind, details))
    }
  }
}

nonisolated enum WattsJSON {
  static func text(_ value: some Encodable) -> String? {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) }
  }

  static func answerData(_ value: String) -> Data? {
    let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.hasPrefix("{"), text.hasSuffix("}") { return Data(text.utf8) }
    if text.hasPrefix("```"), text.hasSuffix("```"), let first = text.firstIndex(of: "\n") {
      return Data(text[text.index(after: first)..<text.index(text.endIndex, offsetBy: -3)].utf8)
    }
    return nil
  }
}
