package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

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
    val focus: Color,
    val shade: Color,
) {
    companion object {
        val default: Palette get() = GeneratedTheme.light
    }
}

private val LocalPalette = staticCompositionLocalOf { Palette.default }

@Composable
internal fun ProvideAppPalette(content: @Composable () -> Unit) {
    val palette = if (isSystemInDarkTheme()) GeneratedTheme.dark ?: Palette.default else Palette.default
    CompositionLocalProvider(LocalPalette provides palette, content = content)
}

object Tokens {
    val p: Palette @Composable get() = LocalPalette.current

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
    val pal: Palette @Composable get() = Tokens.p
}

typealias AppType = Type

val Palette.success: Color get() = deviceChip
val Palette.warning: Color get() = waiting
