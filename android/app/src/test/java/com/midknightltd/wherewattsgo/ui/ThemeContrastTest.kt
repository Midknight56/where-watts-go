package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import com.midknightltd.hybridkit.a11y.Contrast
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

class ThemeContrastTest {
    private fun pair(name: String, text: Color, background: Color, large: Boolean = false) =
        Contrast.Pair(name, text.toArgb(), background.toArgb(), large)

    private fun pairs(p: Palette): List<Contrast.Pair> = listOf(
        pair("text on background", p.text, p.background),
        pair("text on surface", p.text, p.surface),
        pair("text on raised", p.text, p.raised),
        pair("secondText on background", p.secondText, p.background),
        pair("secondText on surface", p.secondText, p.surface),
        pair("secondText on raised", p.secondText, p.raised),
        pair("secondOnRaised on raised", p.secondOnRaised, p.raised),
        pair("mainText on main", p.mainText, p.main),
        pair("deviceChipText on deviceChip", p.deviceChipText, p.deviceChip),
        pair("cloudChipText on cloudChip", p.cloudChipText, p.cloudChip),
        pair("waitingText on waiting", p.waitingText, p.waiting),
        pair("error on background", p.error, p.background),
        pair("error on surface", p.error, p.surface),
        pair("error on raised", p.error, p.raised),
        pair("errorOnRaised on raised", p.errorOnRaised, p.raised),
        pair("error chip text on error", p.background, p.error),
        pair("error banner text on error", p.surface, p.error),
        pair("accent on background", p.accent, p.background, large = true),
        pair("line on background", p.line, p.background, large = true),
        pair("line on surface", p.line, p.surface, large = true),
        pair("line on raised", p.line, p.raised, large = true),
        pair("focus on background", p.focus, p.background, large = true),
        pair("focus on surface", p.focus, p.surface, large = true),
        pair("focus on raised", p.focus, p.raised, large = true),
        pair("focus on waiting", p.focus, p.waiting, large = true),
        pair("device chip edge on device", p.line, p.deviceChip, large = true),
        pair("cloud chip edge on cloud", p.line, p.cloudChip, large = true),
        pair("waiting chip edge on waiting", p.line, p.waiting, large = true),
    )

    @Test fun everyTextAndUiPairMeetsItsContrastFloor() {
        for (palette in listOfNotNull(Palette.default, GeneratedTheme.dark)) {
            assertEquals(emptyList(), Contrast.faults(pairs(palette)), "${palette.name} dark=${palette.dark}")
        }
    }

    @Test fun poorTextContrastNamesThePair() {
        val poor = Palette.default.copy(text = Color(0xFF999999), background = Color.White)
        assertTrue(Contrast.faults(pairs(poor)).any { it.startsWith("text on background:") && it.endsWith("needs 4.5") })
    }

    @Test fun theDefaultUsesTheShellColors() {
        val shared = File(System.getProperty("shared.dir"))
        val theme = shared.resolve("tables/theme.json").takeIf(File::exists)
            ?: shared.resolve("../web/kit/shell-theme.json")
        val table = kotlinx.serialization.json.Json.parseToJsonElement(
            theme.readText(),
        ).jsonObject
        val name = table.getValue("default").jsonPrimitive.content
        val light = table.getValue("palettes").jsonObject.getValue(name).jsonObject.getValue("light").jsonObject
        val palette = Palette.default
        assertEquals(name, palette.name)
        for ((role, color) in mapOf("main" to palette.main, "background" to palette.background, "accent" to palette.accent)) {
            val expected = light.getValue(role).jsonPrimitive.content.removePrefix("#").toLong(16)
            assertEquals((0xff000000L or expected).toInt(), color.toArgb(), role)
        }
    }

    @Test fun noRawColoursInUiSources() {
        val literals = Regex("""\b0x[0-9a-fA-F]{6,8}\b|\bColor\.(?:Black|White|Red|Green|Blue|Yellow|Cyan|Magenta|Gray|DarkGray|LightGray)\b|\bColor\(\s*\d""")
        val faults = File("src/main/java/com/midknightltd/wherewattsgo/ui").walkTopDown()
            .filter { it.isFile && it.extension == "kt" }
            .flatMap { file -> file.readLines().mapIndexedNotNull { index, line ->
                if (literals.containsMatchIn(line)) "${file.name}:${index + 1}: ${line.trim()}" else null
            } }.toList()
        assertEquals(emptyList(), faults)
    }
}
