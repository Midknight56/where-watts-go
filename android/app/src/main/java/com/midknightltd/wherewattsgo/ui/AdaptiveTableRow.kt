package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer

private val tableWords = Regex("""\S+""")
/** The pieces a line may break between: after a space or after a hyphen. */
private val tableParts = Regex("""[^\s-]+-?""")

@Composable
internal fun AdaptiveTableRow(
    label: String,
    value: String,
    valueStyle: TextStyle = AppType.body,
    valueColor: Color = AppTheme.pal.text,
    numeric: Boolean = false,
    stackedValueLabel: String? = null,
) {
    val labelStyle = AppType.bodyBold
    val labelColor = AppTheme.pal.text
    val measure = rememberTextMeasurer()
    val density = LocalDensity.current
    fun width(text: String, style: TextStyle) = measure.measure(text, style, softWrap = false).size.width
    fun wordWidth(text: String, style: TextStyle) = tableWords.findAll(text).maxOfOrNull { width(it.value, style) } ?: 0
    fun partWidth(text: String, style: TextStyle) = tableParts.findAll(text).maxOfOrNull { width(it.value, style) } ?: 0

    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val labelWidth = if (numeric) wordWidth(label, labelStyle) else width(label, labelStyle)
        val valueWidth = if (numeric) width(value, valueStyle) else wordWidth(value, valueStyle)
        val gap = with(density) { Tokens.gap.roundToPx() }
        if (labelWidth + gap + valueWidth <= constraints.maxWidth) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                Text(label, Modifier.then(if (numeric) Modifier.weight(1f) else Modifier), color = labelColor, style = labelStyle)
                Text(value, Modifier.then(if (numeric) Modifier else Modifier.weight(1f)), color = valueColor, style = valueStyle, softWrap = !numeric)
            }
        } else {
            val first = if (stackedValueLabel == null) "$label:" else label
            val second = if (stackedValueLabel == null) value else "$stackedValueLabel: $value"
            val available = constraints.maxWidth
            Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                Text(first, wholePartScroll(partWidth(first, labelStyle), available), color = labelColor, style = labelStyle)
                Text(breakable(second), wholePartScroll(partWidth(second, valueStyle), available).asWritten(second), color = valueColor, style = valueStyle)
            }
        }
    }
}

/**
 * A break opportunity (a zero width space) after each hyphen, so a long name breaks there and never inside a piece
 * ("lit / e"). Only the drawn text has it: what is read stays as written (asWritten).
 */
private fun breakable(words: String) = words.replace("-", "-\u200B")

/** A name like a model's wraps after its hyphens; only a piece wider than the screen scrolls sideways. */
@Composable
private fun wholePartScroll(partWidth: Int, available: Int): Modifier =
    if (partWidth <= available) Modifier else Modifier.horizontalScroll(rememberScrollState())
