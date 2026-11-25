package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.core.FailureKind
import com.midknightltd.hybridkit.core.KitFailure
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.queue.HandlerResult
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*

@Serializable
internal data class RateRequest(val schedule: String, val source: String, val workspaceId: String)

enum class RateRequestState { QUEUED, CARDS, EMPTY, FAILED, CLOSED }

suspend fun Core.queueRates(schedule: String, source: String): RateRequestState {
    val workspaceId = workspace.value.record?.id ?: return RateRequestState.FAILED
    if (schedule.isBlank() || source.isBlank()) return RateRequestState.FAILED
    if (!cloudOpen()) return RateRequestState.CLOSED
    val request = RateRequest(schedule, source, workspaceId)
    val prompt = wattsPrompt(F6_RATES, mapOf("schedule" to schedule))
    if (!approveWatts(F6_RATES, prompt)) return RateRequestState.CLOSED

    if (workspace.value.record?.id != workspaceId) return RateRequestState.FAILED
    if (online) {
        val result = readWattsInCloud(F6_RATES, prompt)
        val count = saveRateAnswer(request, result) ?: return RateRequestState.FAILED
        return if (count == 0) RateRequestState.EMPTY else RateRequestState.CARDS
    }
    queue.enqueue(F6_RATES, payload = StoreJson.encodeToString(RateRequest.serializer(), request),
        target = workspaceId, id = newId(), approved = true)
    telemetry.log("rates_read", mapOf("count" to 0, "outcome" to "queued"))
    return RateRequestState.QUEUED
}

private fun Core.saveRateAnswer(request: RateRequest, result: WattsAnswer): Int? {
    val cards = result.answer?.get("cards") as? JsonArray ?: return null
    val checked = checkRateCards(request.schedule, cards)
    if (!saveRateCards(checked, request.source, request.workspaceId, result.side?.name?.lowercase())) return null
    telemetry.log("rates_read", mapOf("count" to checked.size, "outcome" to if (checked.isEmpty()) "empty" else "cards"))
    return checked.size
}

internal fun Core.registerRates() {
    // Clean up jobs saved by older builds before a new request can reuse their queue entries.
    env.scope.launch(start = CoroutineStart.UNDISPATCHED) {
        for (job in env.jobStore.all()) {
            if (job.kind == F6_RATES && !job.approved) env.jobStore.remove(job.id)
        }
    }
    queue.register(F6_RATES) { job, _ ->
        val request = job.payload?.let { raw -> runCatching { StoreJson.decodeFromString(RateRequest.serializer(), raw) }.getOrNull() }
        if (!job.approved || request == null || request.workspaceId != workspace.value.record?.id)
            return@register HandlerResult.Fail("check_failed")
        val prompt = wattsPrompt(F6_RATES, mapOf("schedule" to request.schedule))
        if (!canSendWatts(F6_RATES, prompt)) return@register HandlerResult.Retry(KitFailure(FailureKind.CLOUD_OFF))
        val result = decodeWatts(F6_RATES, router.text(F6_RATES, prompt, Side.CLOUD))
        val count = saveRateAnswer(request, result)
            ?: return@register HandlerResult.Retry(KitFailure(result.failure ?: FailureKind.BAD_OUTPUT))
        HandlerResult.Done(count.toString())
    }
}
