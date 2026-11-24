package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.midknightltd.wherewattsgo.logic.BillSplit

// The look of the 24 Nov 2026 board "Where Watts Go": the one sentence answer, the meter card with a bar and a wire
// down to each thing, the facts of a thing along a wire, and notices and reading cards. The app owns this file; the
// kit's Frame.kt and Components.kt stay as they are.

private val cardShape = RoundedCornerShape(18.dp)

/** The first money amount in a sentence, so it can be shown in copper words (the words stay the same). */
private val moneyPattern = Regex("""(\p{Sc}\s?\d[\d.,]*|\d[\d.,]*\s?\p{Sc})""")

@Composable
internal fun Statement(text: String, modifier: Modifier = Modifier) {
    val m = moneyPattern.find(text)
    val styled = buildAnnotatedString {
        if (m == null) append(text) else {
            append(text.substring(0, m.range.first))
            withStyle(SpanStyle(color = Tokens.p.accentText)) { append(m.value) }
            append(text.substring(m.range.last + 1))
        }
    }
    Text(styled, style = Type.title.copy(fontSize = 24.sp, lineHeight = 29.sp, fontWeight = FontWeight.Bold), color = Tokens.p.text, modifier = modifier)
}

/** A card with the hairline edge of the board. */
@Composable
internal fun BoardCard(modifier: Modifier = Modifier, padding: androidx.compose.foundation.layout.PaddingValues = androidx.compose.foundation.layout.PaddingValues(horizontal = Tokens.edge, vertical = 4.dp), content: @Composable () -> Unit) {
    Box(
        modifier = modifier.fillMaxWidth().clip(cardShape).background(Tokens.p.surface).border(BorderStroke(Tokens.hairline, Tokens.p.hair), cardShape).padding(padding),
    ) { content() }
}

/** The colours of the bar and the dots on the wire, one per thing. */
@Composable
private fun sliceColors(): List<Color> = listOf(Tokens.p.accent, Tokens.p.ok, Tokens.p.focus, Tokens.p.waitingText)

/** A thing on the wire: its name, its energy and cost, and where a tap goes (null where the card only reads). */
internal class MeterRow(val name: String, val sub: String?, val onClick: (() -> Unit)? = null)

/**
 * The meter card: the line from the meter, the bar (the unexplained share hatched), then a wire down to each thing.
 * A row with no onClick only reads.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun MeterCard(split: BillSplit, line: String?, rows: List<MeterRow>) {
    val extra = split.unexplained
    val extent = split.explained + (extra ?: 0.0)
    if (line == null && split.slices.isEmpty() && extra == null) return
    val colors = sliceColors()
    BoardCard(padding = androidx.compose.foundation.layout.PaddingValues(start = Tokens.edge, end = Tokens.edge, top = 12.dp, bottom = 4.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (line != null) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top) {
                    AppIcon("electric_meter", tint = Tokens.p.accent, size = 26.sp)
                    Text(line, style = Type.bodyBold, color = Tokens.p.text)
                }
            }
            if (extent > 0) {
                val rest = Tokens.p.line
                Canvas(Modifier.padding(start = 36.dp).fillMaxWidth().height(12.dp).clip(RoundedCornerShape(6.dp)).clearAndSetSemantics { }) {
                    var x = 0f
                    split.slices.forEachIndexed { i, s ->
                        val w = (size.width * (s.kwh / extent)).toFloat()
                        drawRect(colors[i % colors.size], Offset(x, 0f), androidx.compose.ui.geometry.Size(w, size.height)); x += w
                    }
                    if (extra != null && extra > 0) {
                        var hx = x - size.height
                        while (hx < size.width) {
                            drawLine(rest, Offset(hx, size.height), Offset(hx + size.height, 0f), 2.dp.toPx())
                            hx += 7.dp.toPx()
                        }
                    }
                    drawRoundRect(rest, cornerRadius = CornerRadius(6.dp.toPx()), style = Stroke(1.5.dp.toPx()))
                }
            }
            Column(Modifier.padding(start = 10.dp)) {
                rows.forEachIndexed { i, row -> WireRow(row.name, row.sub, colors[i % colors.size], onClick = row.onClick) }
                if (extra != null) {
                    WireRow(D("unexplained"), null, Tokens.p.line, dashed = true, value = D("energy_kwh", "kwh" to com.midknightltd.wherewattsgo.logic.wattsNumber(extra)), topHair = split.slices.isNotEmpty())
                }
            }
        }
    }
}

@Composable
private fun WireRow(name: String, sub: String?, color: Color, dashed: Boolean = false, value: String? = null, topHair: Boolean = false, onClick: (() -> Unit)? = null) {
    val wire = if (dashed) Tokens.p.line else Tokens.p.accent
    val hair = Tokens.p.hair
    // The wire is drawn behind the row (no intrinsic height: a FlowRow inside cannot answer it).
    Column(
        Modifier.fillMaxWidth().drawBehind {
            val x = 1.5.dp.toPx()
            drawLine(wire, Offset(x, 0f), Offset(x, size.height), 3.dp.toPx(),
                pathEffect = if (dashed) PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx())) else null)
            if (topHair) drawLine(hair, Offset(14.dp.toPx(), 0f), Offset(size.width, 0f), 1.dp.toPx())
        }.padding(start = 16.dp)
    ) {
        ListRow(name = name, sub = sub, value = value, onClick = onClick)
    }
}

/** A notice with a lead icon: the wait colours, or the raised plain look. */
@Composable
internal fun Notice(text: String, icon: String = "info", plain: Boolean = false) {
    val fill = if (plain) Tokens.p.raised else Tokens.p.waiting
    val ink = if (plain) Tokens.p.text else Tokens.p.waitingText
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(fill).padding(horizontal = 12.dp, vertical = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top,
    ) {
        AppIcon(icon, tint = ink)
        Text(text, style = Type.bodyBold, color = ink)
    }
}

/** The facts of one thing, read top to bottom along the wire. The cost of a month is the big last fact. */
internal class Fact(val label: String, val value: String, val sub: String? = null, val big: Boolean = false)

@Composable
internal fun FactCard(facts: List<Fact>) {
    BoardCard(padding = androidx.compose.foundation.layout.PaddingValues(horizontal = Tokens.edge, vertical = 4.dp)) {
        Column {
            facts.forEachIndexed { i, f ->
                if (i > 0) Box(Modifier.fillMaxWidth().height(Tokens.hairline).background(Tokens.p.hair))
                val accent = Tokens.p.accent
                val surface = Tokens.p.surface
                Row(
                    Modifier.fillMaxWidth().semantics(mergeDescendants = true) { }.drawBehind {
                        drawLine(accent, Offset(6.dp.toPx(), 0f), Offset(6.dp.toPx(), size.height), 3.dp.toPx())
                        val y = 10.dp.toPx() + 24.dp.toPx()
                        if (f.big) drawCircle(accent, 8.dp.toPx(), Offset(6.dp.toPx(), y))
                        else {
                            drawCircle(surface, 4.5.dp.toPx(), Offset(6.dp.toPx(), y))
                            drawCircle(accent, 4.5.dp.toPx(), Offset(6.dp.toPx(), y), style = Stroke(2.5.dp.toPx()))
                        }
                    }.padding(start = 22.dp),
                ) {
                    Column(Modifier.weight(1f).padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(f.label, style = Type.smallBold, color = Tokens.p.secondText)
                        Text(f.value, style = if (f.big) Type.title.copy(fontSize = 40.sp, lineHeight = 42.sp, fontWeight = FontWeight.ExtraBold) else Type.bodyBold.copy(fontSize = 18.sp),
                            color = if (f.big) Tokens.p.accentText else Tokens.p.text)
                        if (f.sub != null) Text(f.sub, style = Type.small, color = Tokens.p.secondText)
                    }
                }
            }
        }
    }
}

/** A reading card: where the numbers come from (the bill or the meter). The meter's has the copper edge. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ReadingCards(cards: List<ReadingCardData>) {
    FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
        cards.forEach { c ->
            Column(
                Modifier.widthIn(min = 140.dp).weight(1f, fill = true).clip(RoundedCornerShape(14.dp)).background(Tokens.p.surface)
                    .border(BorderStroke(if (c.meter) 2.dp else 1.5.dp, if (c.meter) Tokens.p.accent else Tokens.p.hair), RoundedCornerShape(14.dp))
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    AppIcon(c.icon, tint = if (c.meter) Tokens.p.accentText else Tokens.p.secondText, size = 18.sp)
                    Text(c.title, style = Type.smallBold, color = if (c.meter) Tokens.p.accentText else Tokens.p.secondText)
                }
                c.rows.forEach { Text(it, style = Type.bodyBold.copy(fontSize = 18.sp), color = Tokens.p.text) }
            }
        }
    }
}

internal class ReadingCardData(val title: String, val icon: String, val rows: List<String>, val meter: Boolean = false)

/** A section title with its icon in a raised circle (the cut list cards). */
@Composable
internal fun CardHead(text: String, icon: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(34.dp).clip(CircleShape).background(Tokens.p.raised), contentAlignment = Alignment.Center) {
            AppIcon(icon, tint = Tokens.p.accentText)
        }
        Text(text, style = Type.title.copy(fontSize = 24.sp, lineHeight = 28.sp, fontWeight = FontWeight.ExtraBold), color = Tokens.p.text, modifier = Modifier.semantics { heading() })
    }
}
