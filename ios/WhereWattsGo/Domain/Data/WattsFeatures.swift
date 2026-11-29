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
  var deviceSchema: String { self == .meter ? "f5_meter_device.schema.json" : schema }
  var title: String { Self.title(for: rawValue) }

  static func title(for id: String) -> String {
    S.table.table["up.feature_\(id)"] ?? S.t("up.feature_task")
  }
  var deviceSalvage: Bool { self == .label || self == .hours || self == .bill }

  var mode: InferenceMode {
    switch self {
    case .labelPhoto, .meter, .rates: .onlyInCloud
    case .label, .hours: .preferOnDevice
    case .bill: .onlyOnDevice
    case .cuts, .note: .preferInCloud
    }
  }
}

nonisolated enum WattsPhotoPurpose: Sendable {
  case label, meter
  var feature: WattsFeature { self == .label ? .labelPhoto : .meter }
}

nonisolated struct WattsLabelPhotoAnswer: Decodable, Sendable { let text: String }
nonisolated struct WattsHoursAnswer: Decodable, Sendable { let items: [HoursItem] }

/// A read line: the hours checked against the things, and the things it names that got no hours.
nonisolated struct WattsHoursRead: Sendable {
  let match: HoursMatch
  let unread: [String]
}
nonisolated struct WattsRatesAnswer: Decodable, Sendable { let cards: [RateCard] }
nonisolated struct WattsCutsAnswer: Decodable, Sendable { let cuts: [CutText] }
nonisolated struct WattsModelAnswer<Value: Sendable>: Sendable {
  let value: Value
  let side: WattsThing.Side
  var onDevice = false
  var leftOut: [LeftOut]? = nil
  /// Refused label fields whose number is nowhere in the label: the model made them up, so they stay blank quietly.
  var madeUp: [String] = []

  @MainActor var chip: SourceChip.Side { SourceChip.Side(side) }
}

extension AppModel {
  func wattsCredentialWait(for features: WattsFeature...) -> String? {
    guard credentialWaits.values.contains(where: { features.contains($0) }) else { return nil }
    return linker?.currentUID == nil ? S.t("wait.sign_in") : S.t("wait.cloud_pending")
  }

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
    let omissions = WattsDeviceAnswer.nonblankLabelOmissions(answer.leftOut ?? [])
    let checked = checkLabel(text: text, answer: answer.value, limits: domain.wattLimits,
                             omittedFields: WattsDeviceAnswer.omittedFields(omissions),
                             nullValueQuotes: WattsDeviceAnswer.omittedLabelQuotes(omissions))
    let read: [String: Double] = ["watts": answer.value.watts?.value, "volts": answer.value.volts?.value,
                                  "amps": answer.value.amps?.value, "kwh_per_year": answer.value.kwhPerYear?.value]
      .compactMapValues { $0 }
    let madeUp = checked.refused.filter { key in
      read[key].map { !WattsDeviceAnswer.labelShowsNumber(text, $0, watts: key == "watts") } ?? false
    }
    return WattsModelAnswer(value: checked, side: answer.side, madeUp: madeUp)
  }

  func readWattsHours(_ line: String, things: [WattsThing]) async -> WattsModelAnswer<WattsHoursRead>? {
    let names = things.map(\.name)
    let result = await wattsAnswer(Self.wattsSpec(.hours), WattsHoursAnswer.self,
                                   vars: wattsHoursVars(line, names: names))
    guard let answer = try? result.get() else { return nil }
    let deviceRules = answer.onDevice ? wattsRules.deviceReads : nil
    guard !answer.onDevice || deviceRules != nil else { return nil }
    // "All day" is 24 hours whatever the model read; "all night" names no number, so its hours are not offered.
    var items = answer.leftOut == nil ? answer.value.items : answer.value.items.map {
      HoursItem(thingName: plainHoursName($0.thingName), hoursPerDay: $0.hoursPerDay)
    }
    var leftOut = answer.leftOut
    if let deviceRules, let omissions = leftOut {
      leftOut = recoverHours(&items, from: omissions, line: line, names: names, rules: deviceRules)
    }
    let unique = uniqueHours(items, names: names)
    let said = allDayHours(line: line, names: names, items: unique.items)
      .filter { !unique.conflicts.contains($0.thingName.lowercased()) }
    let deviceGuesses = deviceRules.map { deviceHoursGuesses(line: line, names: names, items: said, rules: $0) } ?? []
    let night = nightGuesses(line: line, names: names, items: said)
    let guessed = said.filter { night.contains($0) || deviceGuesses.contains($0) }
    let checked = matchHours(said.filter { !guessed.contains($0) }, names: names)
    // The named things that got no hours are asked for on the screen.
    var unread = unreadThings(line: line, names: names, items: checked.matched + checked.pick, conflicts: unique.conflicts)
    let unasked = guessed.filter { item in !unread.contains { $0.lowercased() == item.thingName.lowercased() } }
    let match = HoursMatch(matched: checked.matched, pick: checked.pick, refused: checked.refused + unique.refused + unasked)
    var missing = deviceGuesses.map(\.thingName)
    if let leftOut {
      let fromSource = allDayHours(line: line, names: names, items: [])
      missing += omittedHoursNames(leftOut, saidAllDay: fromSource) + match.refused.map(\.thingName)
    }
    for name in missing where !name.isEmpty && !unread.contains(where: { $0.lowercased() == name.lowercased() }) {
      unread.append(name)
    }
    return WattsModelAnswer(value: WattsHoursRead(match: match, unread: unread), side: answer.side)
  }

  func wattsHoursVars(_ line: String, names: [String]) -> [String: String] {
    ["line": line, "thing_names": WattsJSON.text(names) ?? "[]"]
  }

  func readWattsBill(_ text: String) async -> WattsModelAnswer<BillCheck>? {
    let result = await wattsAnswer(Self.wattsSpec(.bill), BillAnswer.self, vars: ["text": text])
    guard let answer = try? result.get() else { return nil }
    let deviceRules = answer.onDevice ? wattsRules.deviceReads : nil
    guard !answer.onDevice || deviceRules != nil else { return nil }
    var value = answer.value
    let leftOut = answer.leftOut.map { WattsDeviceAnswer.recoverBillNumbers(&value, from: $0) }
    let omissions = WattsDeviceAnswer.omittedFields(leftOut ?? [])
    let checked = checkBill(text: text, answer: value, deviceRules: deviceRules, omittedFields: omissions)
    return WattsModelAnswer(value: checked, side: answer.side, leftOut: leftOut)
  }

  func wordWattsCuts(_ names: [String]) async -> Result<WattsModelAnswer<CutText>, HybridError> {
    guard let first = names.first, let words = wattsRules.writingWords else { return .failure(HybridError(.badRequest)) }
    let body = cloudCutsBody(thingNames: names)
    let result = await wattsAnswer(Self.wattsSpec(.cuts), WattsCutsAnswer.self,
                                   vars: ["thing_names": WattsJSON.text(body.thingNames) ?? "[]"])
    return result.flatMap { answer in
      let candidates = answer.onDevice ? answer.value.cuts.filter { $0.thingName.utf8.elementsEqual(first.utf8) }
        : answer.value.cuts
      guard candidates.count == 1, let tip = candidates.first, checkCutTip(tip, names: names, words: words) else {
        return .failure(HybridError(.badOutput))
      }
      return .success(WattsModelAnswer(value: tip, side: answer.side))
    }
  }

  func wordWattsNote(_ kind: NoteCase, onDeviceTimeout: (() -> Void)? = nil) async -> WattsModelAnswer<String>? {
    guard let words = wattsRules.writingWords else { return nil }
    let result = await wattsAnswer(Self.wattsSpec(.note), NoteText.self, vars: cloudNoteBody(kind: kind),
                                   onDeviceTimeout: onDeviceTimeout)
    guard let answer = try? result.get(), checkNoteRequest(answer.value.body, kind: kind, words: words) else { return nil }
    return WattsModelAnswer(value: answer.value.body, side: answer.side)
  }

  /// What the device model gets in place of the schema: one example input and its answer
  /// (shared/prompts/device_examples.json). A small on device model given the raw schema text can echo the schema
  /// back instead of answering (Pixel probe, 25 Nov). The meter example also shows the separate serial.
  func deviceExample(_ feature: WattsFeature) -> (input: String, example: String)? {
    if feature == .meter {
      return ("Display: 0739581 kWh. Serial: 537492.", #"{"digits":"0739581","unit":"kWh","meter_number":"537492"}"#)
    }
    guard let data = try? Data(contentsOf: shared.appending(path: "prompts/device_examples.json")),
          let all = try? JSONValue(data: data), let entry = all[feature.rawValue],
          let input = entry["input"]?.stringValue, let answer = entry["answer"] else { return nil }
    return (input, answer.serialized())
  }

  /// The exact text a feature sends: its prompt filled with the values, then its answer schema for the cloud, or one
  /// example and its answer for the device (no schema text, see `deviceExample`).
  func wattsPrompt(_ feature: WattsFeature, vars: [String: String], onDevice: Bool = false) -> String? {
    let deviceMeter = onDevice && feature == .meter
    let promptName = deviceMeter ? "f5_meter_device" : feature.prompt
    guard let schema = guards[onDevice ? feature.deviceSchema : feature.schema],
          let template = try? String(contentsOf: shared.appending(path: "prompts/\(promptName).txt"), encoding: .utf8) else {
      return nil
    }
    var values = vars
    if deviceMeter {
      guard let rules = wattsRules.meterPhoto else { return nil }
      values["max_device_digits"] = String(rules.maxDeviceDigits)
    }
    let filled = Sentences.fill(template, values)
    if onDevice, let example = deviceExample(feature) {
      return filled + "\n\nAnswer with JSON only, in the same shape as this example. Take no values from it.\n"  // words-ok: model instruction, never on screen
        + "Example input: \(example.input)\nExample answer: \(example.example)"
    }
    return filled + "\n\n" + schema.schema.serialized()
  }

  /// One feature's spec with no cloud models yet. Callers write `wattsSpec(.cuts)` so the wiring gate sees the feature.
  nonisolated static func wattsSpec(_ feature: WattsFeature) -> FeatureSpec {
    FeatureSpec(id: feature.rawValue, mode: feature.mode,
                allowedModes: feature.mode == .preferInCloud ? [.preferInCloud, .onlyOnDevice] : nil,
                deviceAnswerTokens: 768, deviceAfterCloud: feature.mode != .preferInCloud,
                deviceSalvage: feature.deviceSalvage)
  }

  func wattsAnswer<Value: Decodable & Sendable>(_ spec: FeatureSpec, _ type: Value.Type,
                                                vars: [String: String] = [:], files: [FilePart] = [],
                                                model: String? = nil, approved: Bool = false,
                                                onDeviceTimeout: (() -> Void)? = nil) async -> Result<WattsModelAnswer<Value>, HybridError> {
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
        : await askBeforeCloud(request)
      // Not now on a photo: the device cannot read pictures, so the screen just leaves the fields to type.
      if !yes && !files.isEmpty { return .failure(HybridError(.forbidden, WattsAsk.notNow)) }
      if !yes { spec.cloudModels = [] }
    }
    if feature.mode == .preferInCloud, !online || spec.cloudModels.isEmpty {
      spec.mode = .onlyOnDevice
    }
    let route = try? ai.router.plan(spec).get()
    #if DEBUG
    if let route, ai.autoScript, let fake = ai.backend as? FakeBackend {
      let answer = WattsDebug.answer(feature, vars: vars)
      fake.push(.answer(answer, source: route.startsOnDevice ? .onDevice : .inCloud))
    }
    #endif

    // The plan after the cloud step: a device start gets the example prompt, a cloud start keeps the schema.
    let onDevice = spec.mode == .onlyOnDevice || route?.startsOnDevice == true
    let sent = onDevice ? wattsPrompt(feature, vars: vars, onDevice: true) ?? prompt : prompt
    let deviceSchema = guards[feature.deviceSchema]
    let decode: @Sendable (String, AnswerSource) -> Value? = { text, source in
      let onDevice = source == .onDevice
      guard let answerSchema = onDevice ? deviceSchema : schema else { return nil }
      return WattsAnswerDecoder.decode(type, text: text, validate: answerSchema.isValid(json:))
    }
    let runID = UUID()
    let result: Result<WattsModelAnswer<Value>, HybridError> = await AIService.$showCredentialWait.withValue({
      self.credentialWaits[runID] = feature
    }) {
      defer { if credentialWaits[runID] != nil { credentialWaits.removeValue(forKey: runID) } }
      if spec.deviceSalvage {
        let reader = WattsDeviceAnswer.deviceReader(feature: feature.rawValue, billText: vars["text"] ?? "")
        let result = await ai.router.runChecked(spec, prompt: sent, schema: schema, files: files, retype: reader) { json in
          // The field checks still use the person's source after decoding, so good facts survive a refused field.
          guard WattsDeviceAnswer.decode(type, json: json) != nil else {
            return .reject(reason: "schema", rule: "Return a JSON object matching the provided schema.")
          }
          return .pass
        }
        return Self.wattsModelAnswer(result) { json, _ in WattsDeviceAnswer.decode(type, json: json) }
      }
      let result = await ai.router.run(spec, prompt: sent, files: files, checkWithSource: { text, source in
        guard decode(text, source) != nil else {
          return .reject(reason: "schema", rule: "Return a JSON object matching the provided schema.")
        }
        return .pass
      })
      return Self.wattsModelAnswer(result, decode: decode)
    }
    await refreshLedger()
    if case let .failure(error) = result, onDevice, error.kind == .timeout { onDeviceTimeout?() }
    return result
  }

  private nonisolated static func wattsModelAnswer<Raw, Value: Sendable>(
    _ result: RunOutcome<Raw>, decode: (Raw, AnswerSource) -> Value?
  ) -> Result<WattsModelAnswer<Value>, HybridError> {
    switch result {
    case let .answer(answer):
      guard let value = decode(answer.value, answer.source) else {
        return .failure(HybridError(.badOutput))
      }
      let side: WattsThing.Side = !answer.sourceReported ? .none : (answer.source == .onDevice ? .device : .cloud)
      return .success(WattsModelAnswer(value: value, side: side, onDevice: answer.source == .onDevice,
                                       leftOut: answer.leftOut))
    case let .failed(kind, details):
      return .failure(HybridError(kind, details))
    }
  }
}

private nonisolated func plainHoursName(_ name: String) -> String {
  let plain = plainAnswer(name).trimmingCharacters(in: .whitespacesAndNewlines)
  return plain.hasPrefix("•") ? String(plain.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines) : plain
}

/// Restore source-checked minutes and number words in the original order of the answer.
private nonisolated func recoverHours(
  _ items: inout [HoursItem], from omissions: [LeftOut], line: String, names: [String], rules: DeviceReadRules
) -> [LeftOut] {
  let mentioned = names.map(plainHoursName) + items.map(\.thingName) + omissions.compactMap {
    omittedHoursIndex($0.path) == nil ? nil : $0.raw["thing_name"]?.stringValue.map(plainHoursName)
  }
  var stillMissing = 0
  return omissions.filter { omission in
    guard let index = omittedHoursIndex(omission.path) else { return true }
    let name = plainHoursName(omission.raw["thing_name"]?.stringValue ?? "")
    let position = index - stillMissing
    guard !name.isEmpty, let words = omission.raw["hours_per_day"]?.stringValue, (0...items.count).contains(position),
          let hours = readWrittenHours(words, line: line, name: name, names: mentioned, rules: rules) else {
      stillMissing += 1
      return true
    }
    items.insert(HoursItem(thingName: name, hoursPerDay: hours), at: position)
    return false
  }
}

private nonisolated func omittedHoursIndex(_ path: String) -> Int? {
  path.wholeMatch(of: #//items/([0-9]+)/#).flatMap { Int($0.1) }
}

private nonisolated func omittedHoursNames(_ omissions: [LeftOut], saidAllDay: [HoursItem]) -> [String] {
  omissions.compactMap { entry in
    guard let index = omittedHoursIndex(entry.path) else { return nil }
    let name = plainHoursName(entry.raw["thing_name"]?.stringValue ?? "")
    if let words = entry.raw["hours_per_day"]?.stringValue,
       isAllDayWords(words), saidAllDay.contains(where: { $0.thingName.lowercased() == name.lowercased() }) {
      return nil
    }
    return name.isEmpty ? "#\(index + 1)" : name
  }
}

nonisolated enum WattsJSON {
  static func text(_ value: some Encodable) -> String? {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) }
  }
}
