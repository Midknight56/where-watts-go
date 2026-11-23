import Foundation
import HybridKit
import WhereWattsGoLogic

nonisolated struct WattsRateSchedule: Codable, Sendable {
  let text: String
  let source: String
}

extension AppModel {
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
      guard let result = WattsJSON.text(verified) else { throw HybridError(.badOutput) }
      return result
    }
  }

  func wattsRatesInputBlock(_ text: String) -> String? {
    if wattsPrivateDataHits(text) { return S.t("up.personal") }
    return online ? wattsCloudBlock(text) : nil
  }

  /// Queues a schedule read. nil: the person pressed Not now on the send sheet, so nothing was queued.
  func queueWattsRates(_ schedule: WattsRateSchedule) async -> Bool? {
    let kind = WattsFeature.rates.rawValue
    guard wattsMayWrite(), wattsRatesInputBlock(schedule.text) == nil, let payload = WattsJSON.text(schedule),
          let prompt = wattsPrompt(.rates, vars: cloudRateBody(schedule: schedule.text)) else { return false }
    let request = SendRequest(feature: kind, title: WattsFeature.rates.title,
                              modelName: config.modelList(ModelLists.lightKey).first ?? "", text: prompt)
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
          let payload = job.result,
          let cards = try? JSONDecoder().decode([RateCard].self, from: Data(payload.utf8)),
          let source = try? JSONDecoder().decode(WattsRateSchedule.self, from: Data(job.payload.utf8)) else { return }
    var changes: [(kind: String, id: String, value: any Encodable)] = []
    for card in cards {
      let id = cardId(source: source.source, topic: card.topic, quote: card.quote)
      let record = WattsRate(id: id, topic: card.topic, quote: card.quote, sourceName: source.source)
      changes.append(("card", id, record))
    }
    changes.append(("applied_job", job.id, AppliedJob(id: job.id)))
    commit(changes)
  }
}
