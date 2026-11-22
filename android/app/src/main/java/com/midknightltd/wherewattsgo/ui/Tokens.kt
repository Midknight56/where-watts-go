package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

/**
 * The three palettes of SPEC 11b, no grey anywhere.
 * Palette A, High Water, is the default.
 */
data class Palette(
    val name: String,
    val dark: Boolean,
    val background: Color,
    val surface: Color,
    val raised: Color,
    val text: Color,
    val secondText: Color,
    val secondOnRaised: Color,
    val line: Color,
    val main: Color,
    val mainText: Color,
    val deviceChip: Color,
    val deviceChipText: Color,
    val cloudChip: Color,
    val cloudChipText: Color,
    val waiting: Color,
    val waitingText: Color,
    val error: Color,
    val errorOnRaised: Color,
    val accent: Color,
) {
    companion object {
        val default = Palette(
            name = "Shell",
            dark = false,
            background = Color(0xFFF6F4EF),
            surface = Color(0xFFFFFFFF),
            raised = Color(0xFFF1E8DC),
            text = Color(0xFF172D47),
            secondText = Color(0xFF45536A),
            secondOnRaised = Color(0xFF45536A),
            line = Color(0xFFA0AFC1),
            main = Color(0xFF1F3A5F),
            mainText = Color(0xFFFFFFFF),
            deviceChip = Color(0xFFD4E8DF),
            deviceChipText = Color(0xFF1F493B),
            cloudChip = Color(0xFFD9E7FB),
            cloudChipText = Color(0xFF1F3A5F),
            waiting = Color(0xFFFAE7CD),
            waitingText = Color(0xFF5A3315),
            error = Color(0xFF972B2B),
            errorOnRaised = Color(0xFF972B2B),
            accent = Color(0xFFE07A3F),
        )
    }
}

object Tokens {
    val p = Palette.default

    val inner = 8.dp
    val edge = 16.dp
    val gap = 12.dp
    val touch = 48.dp
    val buttonHeight = 52.dp
    val chipHeight = 28.dp
    val corner = 14.dp
    val outline = 2.dp
    val hairline = 1.dp
}

object AppTheme {
    val pal: Palette get() = Tokens.p
}

typealias AppType = Type

val Palette.success: Color get() = deviceChip
val Palette.warning: Color get() = waiting
