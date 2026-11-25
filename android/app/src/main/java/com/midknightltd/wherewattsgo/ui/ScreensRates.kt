package com.midknightltd.wherewattsgo.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import com.midknightltd.hybridkit.queue.JobStatus
import com.midknightltd.wherewattsgo.data.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private const val MAX_SCHEDULE_BYTES = 128 * 1024

@Composable
internal fun RatesScreen(core: Core, nav: NavState) {
    val ws by core.workspace.collectAsState()
    val online by core.env.signal.online.collectAsState()
    val jobs by core.env.jobStore.observe().collectAsState(initial = emptyList())
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var schedule by rememberSaveable { mutableStateOf("") }
    var paste by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var noticeKey by remember { mutableStateOf<String?>(null) }
    val pending = jobs.lastOrNull { it.kind == F6_RATES && it.target == ws.record?.id }
    val staged = if (pending != null && !pending.approved && pending.status == JobStatus.WAITING)
        pending.payload?.let { runCatching { StoreJson.decodeFromString(RateRequest.serializer(), it) }.getOrNull() }
    else null

    fun submit(text: String, source: String) {
        scope.launch {
            busy = true
            try {
                noticeKey = when (core.queueRates(text, source)) {
                    RateRequestState.QUEUED -> "rates_queued"
                    RateRequestState.CARDS -> null
                    RateRequestState.EMPTY -> "rate_no_cards"
                    RateRequestState.FAILED -> "rate_failed"
                    RateRequestState.CLOSED -> "cloud_actions"
                }
            } finally { busy = false }
        }
    }

    val file = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) scope.launch {
            val text = withContext(Dispatchers.IO) {
                runCatching {
                    context.contentResolver.openInputStream(uri)?.use { input ->
                        val buffer = java.io.ByteArrayOutputStream()
                        val chunk = ByteArray(4096)
                        while (buffer.size() <= MAX_SCHEDULE_BYTES) {
                            val count = input.read(chunk)
                            if (count < 0) break
                            buffer.write(chunk, 0, count)
                        }
                        if (buffer.size() <= MAX_SCHEDULE_BYTES) buffer.toString(Charsets.UTF_8.name()) else null
                    }
                }.getOrNull()
            }
            if (text.isNullOrBlank() || '\uFFFD' in text || '\u0000' in text) noticeKey = "rate_file_error"
            else {
                schedule = text
                paste = true
            }
        }
    }

    ScreenFrame(D("rates_title"), onBack = { nav.back() }) {
        if (ws.cards.isEmpty()) WattsText(D("rates_empty"))
        SectionTitle(D("rates_add"))
        WattsText(D("rate_public"))
        PillButton(D("rates_paste"), primary = false, enabled = !busy, onClick = { paste = true })
        PillButton(D("rates_file"), primary = false, enabled = !busy, onClick = { file.launch(arrayOf("text/*")) })
        if (paste) {
            WattsField(D("rates_paste"), schedule, { schedule = it })
            PillButton(D(if (online) "read_schedule" else "queue_schedule"), primary = true,
                enabled = !busy && schedule.isNotBlank(), onClick = { submit(schedule, D("rate_source")) })
        }
        if (staged != null && online) PillButton(D("read_schedule"), primary = true, enabled = !busy,
            onClick = { submit(staged.schedule, staged.source) })
        if (busy) WattsText(S("common.reading"))
        val status = when (pending?.status) {
            // With signal, a sent job waits for the cloud (a busy or slow model), not for signal.
            JobStatus.WAITING, JobStatus.WAITING_QUOTA -> if (online && pending.approved) "rates_waiting_cloud" else "rates_queued"
            JobStatus.DONE -> "rate_no_cards".takeIf { pending.result == "0" }
            JobStatus.FAILED, JobStatus.BLOCKED -> "rate_failed"
            else -> null
        }
        (noticeKey?.takeUnless { it == "rates_queued" } ?: status ?: noticeKey?.takeIf { pending == null })?.let { WattsText(D(it)) }
        for (card in ws.cards.values) {
            CardBox {
                androidx.compose.foundation.layout.Column {
                    WattsText(D(rateTopicWords.getValue(card.topic)), bold = true)
                    ws.cardSides[card.id]?.let { SourceChip(it) }
                    WattsText(card.quote)
                    WattsText(card.sourceName)
                }
            }
        }
    }
}
