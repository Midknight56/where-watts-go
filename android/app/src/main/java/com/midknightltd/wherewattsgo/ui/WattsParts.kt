package com.midknightltd.wherewattsgo.ui

import androidx.compose.runtime.setValue
import androidx.compose.runtime.getValue
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.foundation.clickable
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
        WireContent(name, sub, value, onClick)
    }
}

/**
 * One row on the wire: the kit's ListRow without its side padding (the card has its own), so a long name has the whole
 * width of the card at the largest text. The value drops under the name when there is no room.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WireContent(name: String, sub: String?, value: String?, onClick: (() -> Unit)?) {
    // 6 dp above and below each row: the tap areas of two rows sit 12 dp apart.
    Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 56.dp)
                .then(if (onClick != null) Modifier.semantics(mergeDescendants = true) { role = androidx.compose.ui.semantics.Role.Button }.clickable(onClick = onClick) else Modifier)
                // 8 each side: text is 8 inside a control (the card already has the screen's 16).
                .padding(horizontal = if (onClick != null) 8.dp else 0.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Tokens.gap),
        ) {
            FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.SpaceBetween, itemVerticalAlignment = Alignment.CenterVertically) {
                Column {
                    // A name whose longest word is wider than the row ("conditioner" at 320 dp, 200%) steps down until
                    // no line ends inside a word, as the kit's list row does.
                    var step by androidx.compose.runtime.remember(name) { androidx.compose.runtime.mutableFloatStateOf(1f) }
                    Text(name, style = Type.bodyBold.copy(fontSize = 18.sp * step), color = Tokens.p.text, onTextLayout = { layout ->
                        val text = layout.layoutInput.text.text
                        val broken = (0 until layout.lineCount - 1).any { line ->
                            val end = layout.getLineEnd(line, visibleEnd = false)
                            end in 1 until text.length && !text[end - 1].isWhitespace() && !text[end].isWhitespace()
                        }
                        if (broken && step > 0.5f) step *= 0.95f
                    })
                    if (sub != null) Text(sub, style = Type.small, color = Tokens.p.secondText)
                }
                if (value != null) Text(value, style = Type.body, color = Tokens.p.secondText)
            }
            if (onClick != null) AppIcon("chevron_right", tint = Tokens.p.secondText)
        }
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

// ---------- Buttons and the tab bar, as the board draws them ----------

/**
 * A button as the board draws it: a full pill, no drop shadow. The main one is filled, the others have a line edge, and
 * an off one is dashed on the raised fill. Same arguments as the kit's ActionButton; [fit] makes it only as wide as its
 * words (the kit button is always full width).
 */
@Composable
internal fun PillButton(
    text: String,
    primary: Boolean,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: String? = null,
    fit: Boolean = false,
    onClick: () -> Unit,
) = PillButton(text, onClick, modifier, if (primary) ActionKind.Main else ActionKind.Second, enabled, icon, fit)

@Composable
internal fun PillButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    kind: ActionKind = ActionKind.Main,
    enabled: Boolean = true,
    icon: String? = null,
    fit: Boolean = false,
) {
    val look = buttonLook(kind, enabled, Tokens.p)
    val shape = RoundedCornerShape(50)
    Box(
        modifier = (if (fit) modifier else modifier.fillMaxWidth())
            .heightIn(min = Tokens.buttonHeight)
            .semantics { role = androidx.compose.ui.semantics.Role.Button }
            .clip(shape)
            .background(look.fill)
            .then(when {
                look.dashed -> Modifier.dashedEdge(look.edge, Tokens.buttonHeight / 2)
                kind == ActionKind.Main -> Modifier
                else -> Modifier.border(2.dp, look.edge, shape)
            })
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = Tokens.inner * 2, vertical = Tokens.inner),
        contentAlignment = Alignment.Center,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (icon != null) AppIcon(icon, tint = look.ink)
            Text(text, style = Type.button, color = look.ink, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
    }
}

/** The tab bar: icon over label; the active tab has the copper line on top and its icon filled, with no tile. */
@Composable
internal fun WattsBottomBar(current: MainTab, onSelect: (MainTab) -> Unit, modifier: Modifier = Modifier) {
    // Above 1.3 times text the labels draw at full size and the four tabs sit in two rows of two (kit 51d88c6). Up to
    // there they share one row, and a label grows no more than 1.1 times.
    val scale = androidx.compose.ui.platform.LocalDensity.current.fontScale
    val largeText = scale > 1.3f
    val tabsPerRow = if (largeText) 2 else MainTab.entries.size
    val label = Type.smallBold.let { if (largeText) it else it.copy(fontSize = it.fontSize * (minOf(scale, 1.1f) / scale)) }
    val accent = Tokens.p.accent
    Column(modifier = modifier.fillMaxWidth().background(Tokens.p.surface)) {
        Box(Modifier.fillMaxWidth().height(Tokens.hairline).background(Tokens.p.hair))
        Column(
            modifier = Modifier.fillMaxWidth().padding(horizontal = Tokens.edge),
            verticalArrangement = Arrangement.spacedBy(Tokens.gap),
        ) {
            MainTab.entries.chunked(tabsPerRow).forEach { row ->
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    row.forEach { tab ->
                        val on = current == tab
                        Column(
                            modifier = Modifier
                                .weight(1f)
                                .heightIn(min = 64.dp)
                                .drawBehind { if (on) drawRect(accent, size = androidx.compose.ui.geometry.Size(size.width, 3.dp.toPx())) }
                                .semantics(mergeDescendants = true) { role = androidx.compose.ui.semantics.Role.Tab; selected = on }
                                .clickable { onSelect(tab) }
                                .padding(horizontal = Tokens.inner, vertical = 8.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center,
                        ) {
                            AppIcon(tab.icon, tint = if (on) Tokens.p.text else Tokens.p.secondText, fill = on)
                            Text(
                                text = tab.title,
                                modifier = Modifier.fillMaxWidth(),
                                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                                style = label.copy(fontWeight = if (on) FontWeight.ExtraBold else FontWeight.SemiBold),
                                color = if (on) Tokens.p.text else Tokens.p.secondText,
                            )
                        }
                    }
                }
            }
        }
    }
}
