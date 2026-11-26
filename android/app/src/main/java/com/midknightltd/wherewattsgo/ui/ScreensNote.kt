package com.midknightltd.wherewattsgo.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import com.midknightltd.wherewattsgo.data.*
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.coroutines.launch

internal fun shareWatts(context: Context, subject: String, body: String) {
    val intent = Intent(Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(Intent.EXTRA_SUBJECT, subject)
        putExtra(Intent.EXTRA_TEXT, body)
    }
    context.startActivity(Intent.createChooser(intent, subject))
}

@Composable
internal fun NoteScreen(core: Core, nav: NavState, id: String, kind: String) {
    val ws by core.workspace.collectAsState()
    val bill = ws.bills[id]
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var name by rememberSaveable(id) { mutableStateOf(bill?.customerName.orEmpty()) }
    var account by rememberSaveable(id) { mutableStateOf(bill?.accountNumber.orEmpty()) }
    var template by remember(id, kind) { mutableStateOf(builtinNote(kind)) }
    var manual by rememberSaveable(id, kind) { mutableStateOf(false) }
    var typedSubject by rememberSaveable(id, kind) { mutableStateOf<String?>(null) }
    var typedBody by rememberSaveable(id, kind) { mutableStateOf<String?>(null) }
    var deviceTimedOut by remember(id, kind) { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var copied by remember { mutableStateOf(false) }
    val readings = ws.readings.values.sortedBy { it.at }.joinToString("\n") {
        D("meter_compare", "date" to shownDate(it.at, year = true), "reading" to wattsNumber(it.value))
    }
    val values = mapOf("NAME" to name.trim(), "ACCOUNT" to account.trim(), "READINGS_TABLE" to readings,
        "BILL_DATE" to bill?.end?.let { shownDate(it, year = true) }.orEmpty())
    val filled = fillNote(template.subject, template.body, values)
    val subject = if (manual) typedSubject ?: filled.word("subject") ?: template.subject else filled.word("subject")
    val body = if (manual) typedBody ?: filled.word("body") ?: "" else filled.word("body")
    val canExport = !subject.isNullOrBlank() && !body.isNullOrBlank()
    ScreenFrame(D("note_title"), onBack = { nav.back() }) {
        WattsField(D("note_name"), name, { name = it; copied = false })
        WattsField(D("note_account"), account, { account = it; copied = false })
        if (readings.isNotBlank()) {
            SectionTitle(D("note_readings"))
            WattsText(readings)
        }
        PillButton(D("write"), primary = true, enabled = !busy, onClick = {
            scope.launch {
                busy = true
                deviceTimedOut = false
                try {
                    val proposed = core.writeNote(kind) { deviceTimedOut = true; manual = true }
                    val markers = values.keys.associateWith { "x" }
                    template = if (fillNote(proposed.subject, proposed.body, markers).word("body") != null) proposed
                        else builtinNote(kind)
                    if (template.side != null) {
                        manual = false
                        typedSubject = null
                        typedBody = null
                    }
                    copied = false
                } finally { busy = false }
            }
        })
        if (busy) WattsText(D("writing"))
        if (deviceTimedOut) WattsText(D("device_read_timeout"))
        if (manual) {
            WattsField(D("note_subject_label"), subject.orEmpty(), { typedSubject = it; copied = false })
            WattsField(D("note_body_label"), body.orEmpty(), { typedBody = it; copied = false })
        } else if (subject != null && body != null) {
            SectionTitle(D("note_subject_label"))
            WattsText(subject)
            template.side?.let { SourceChip(it) }
            SectionTitle(D("note_body_label"))
            WattsText(body)
        } else WattsText(D("note_fill_missing"))
        if (copied) WattsText(D("note_copied"))
        PillButton(D("copy"), primary = false, enabled = canExport && !busy, onClick = {
            if (subject != null && body != null) {
                context.getSystemService(ClipboardManager::class.java)
                    .setPrimaryClip(ClipData.newPlainText(subject, "$subject\n\n$body"))
                copied = true
                core.telemetry.log("note_export", mapOf("action" to "copy"))
            }
        })
        PillButton(D("share"), primary = false, enabled = canExport && !busy, onClick = {
            if (subject != null && body != null) {
                shareWatts(context, subject, body)
                core.telemetry.log("note_export", mapOf("action" to "share"))
            }
        })
    }
}
