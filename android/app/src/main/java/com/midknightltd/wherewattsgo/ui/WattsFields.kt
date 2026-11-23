package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.text.input.KeyboardType
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

@Composable
internal fun WattsText(text: String, bold: Boolean = false) {
    Text(text = text, style = if (bold) Type.bodyBold else Type.body, color = Tokens.p.text)
}

@Composable
internal fun WattsField(label: String, value: String, change: (String) -> Unit, hint: String = "", numeric: Boolean = false) {
    HintField(label, value, change, hint, keyboardOptions = KeyboardOptions(
        keyboardType = if (numeric) KeyboardType.Decimal else KeyboardType.Text,
    ))
}

internal fun shownDate(date: String, year: Boolean = false): String = runCatching {
    LocalDate.parse(date.take(10)).format(DateTimeFormatter.ofPattern(if (year) "MMM d, uuuu" else "MMM d", Locale.US))
}.getOrDefault(date)

internal fun shownPeriod(start: String, end: String): String {
    val year = start.take(4) != end.take(4)
    return D("period", "start" to shownDate(start, year), "end" to shownDate(end, year))
}
