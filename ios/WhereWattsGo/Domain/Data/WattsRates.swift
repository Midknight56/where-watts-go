import Foundation
import HybridKit
import WhereWattsGoLogic

nonisolated struct WattsRateSchedule: Codable, Sendable {
  let text: String
  let source: String
}

private nonisolated struct WattsRateResult: Codable, Sendable {
  let cards: [WattsRate]
  let side: WattsThing.Side
}

extension AppModel {
  var wattsRateSides: [String: SourceChip.Side] {
    var sides: [String: SourceChip.Side] = [:]
    for job in jobs where job.kind == WattsFeature.rates.rawValue && job.status == .done {
      guard let payload = job.result,
            let result = try? JSONDecoder().decode(WattsRateResult.self, from: Data(payload.utf8)) else { continue }
      for card in result.cards where sides[card.id] == nil {
        sides[card.id] = SourceChip.Side(result.side)
      }
    }
    return sides
  }

  func registerWattsRates() async {
    let kind = WattsFeature.rates.rawValue
    await registerJob(kind: kind) { [weak self] job, model in
      guard let self,
            let source = try? JSONDecoder().decode(WattsRateSchedule.self, from: Data(job.payload.utf8)),
            await self.wattsCloudBlock(source.text) == nil,
            let domain = await self.wattsRules.domain else { throw HybridError(.cloudOff) }
      let answer = try await self.wattsAnswer(Self.wattsSpec(.rates), WattsRatesAnswer.self,
                                             vars: cloudRateBody(schedule: source.text), model: model,
                                             approved: job.approved == true).get()
      let verified = checkRateCards(schedule: source.text, cards: answer.value.cards, topics: domain.rateTopics)
      let cards = Self.wattsRateRecords(verified, sourceName: source.source)
      guard let result = WattsJSON.text(WattsRateResult(cards: cards, side: answer.side)) else { throw HybridError(.badOutput) }
      return result
    }
  }

  func wattsRatesInputBlock(_ text: String) -> String? {
    if wattsPrivateDataHits(text) { return S.t("up.personal") }
    return online ? wattsCloudBlock(text) : nil
  }

  func rateSendRequest(_ schedule: WattsRateSchedule, modelIndex: Int = 0) -> SendRequest? {
    guard let prompt = wattsPrompt(.rates, vars: cloudRateBody(schedule: schedule.text)) else { return nil }
    let models = config.modelList(ModelLists.heavyKey)
    let model = models.isEmpty ? "" : models[min(modelIndex, models.count - 1)]
    return SendRequest(feature: WattsFeature.rates.rawValue, title: WattsFeature.rates.title,
                       modelName: model, text: prompt)
  }

  /// Queues a schedule read. nil: the person pressed Not now on the send sheet, so nothing was queued.
  func queueRates(_ schedule: WattsRateSchedule) async -> Bool? {
    let kind = WattsFeature.rates.rawValue
    guard wattsMayWrite(), wattsRatesInputBlock(schedule.text) == nil, let payload = WattsJSON.text(schedule),
          let request = rateSendRequest(schedule) else { return false }
    guard await askBeforeQueue(request) else { return nil }
    do {
      await registerWattsRates()
      try await enqueue(kind: kind, feature: kind, payload: payload)
      await runQueue()
      return true
    } catch {
      return false
    }
  }

  func applyWattsRateJob(_ job: CloudJob) {
    guard wattsMayWrite(), store.records["applied_job/\(job.id)"] == nil,
          let payload = job.result else { return }
    let decoder = JSONDecoder()
    let data = Data(payload.utf8)
    let cards: [WattsRate]
    if let result = try? decoder.decode(WattsRateResult.self, from: data) {
      cards = result.cards
    } else {
      guard let legacy = try? decoder.decode([RateCard].self, from: data),
            let source = try? decoder.decode(WattsRateSchedule.self, from: Data(job.payload.utf8)) else { return }
      cards = Self.wattsRateRecords(legacy, sourceName: source.source)
    }
    var changes: [(kind: String, id: String, value: any Encodable)] = []
    for card in cards {
      changes.append(("cards", card.id, card))
    }
    changes.append(("applied_job", job.id, AppliedJob(id: job.id)))
    commit(changes)
  }

  private nonisolated static func wattsRateRecords(_ cards: [RateCard], sourceName: String) -> [WattsRate] {
    cards.map { card in
      let id = cardId(source: sourceName, topic: card.topic, quote: card.quote)
      return WattsRate(id: id, topic: card.topic, quote: card.quote, sourceName: sourceName)
    }
  }
}
