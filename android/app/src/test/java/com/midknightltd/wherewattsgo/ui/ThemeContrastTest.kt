package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import com.midknightltd.hybridkit.a11y.Contrast
import kotlin.test.Test
import kotlin.test.assertEquals

class ThemeContrastTest {
    private fun ratio(a: Color, b: Color): Double = Contrast.ratio(a.toArgb(), b.toArgb())

    private fun pair(name: String, text: Color, background: Color) = Contrast.Pair(name, text.toArgb(), background.toArgb())

    private fun pairs(p: Palette): List<Contrast.Pair> = listOf(
        pair("text on background", p.text, p.background),
        pair("text on surface", p.text, p.surface),
        pair("text on raised", p.text, p.raised),
        pair("secondText on background", p.secondText, p.background),
        pair("secondText on surface", p.secondText, p.surface),
        pair("secondOnRaised on raised", p.secondOnRaised, p.raised),
        pair("mainText on main", p.mainText, p.main),
        pair("deviceChipText on deviceChip", p.deviceChipText, p.deviceChip),
        pair("cloudChipText on cloudChip", p.cloudChipText, p.cloudChip),
        pair("waitingText on waiting", p.waitingText, p.waiting),
        pair("error on background", p.error, p.background),
        pair("error on surface", p.error, p.surface),
        pair("errorOnRaised on raised", p.errorOnRaised, p.raised),
        pair("main on background", p.main, p.background),
        pair("main on surface", p.main, p.surface),
    )

    @Test fun t36EveryTextAndBackgroundPairIs45OrMoreAndAFailingPairIsNamed() {
        assertEquals(emptyList(), Contrast.faults(pairs(Palette.default)))
    }

    @Test fun theDefaultUsesTheShellColors() {
        assertEquals(0xff1f3a5f.toInt(), Palette.default.main.toArgb())
        assertEquals(0xfff6f4ef.toInt(), Palette.default.background.toArgb())
        assertEquals(0xffe07a3f.toInt(), Palette.default.accent.toArgb())
    }
}
