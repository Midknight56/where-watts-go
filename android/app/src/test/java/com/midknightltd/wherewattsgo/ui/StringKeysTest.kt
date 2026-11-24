package com.midknightltd.wherewattsgo.ui

import com.midknightltd.wherewattsgo.logic.Shared
import com.midknightltd.wherewattsgo.logic.TestShared
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

class StringKeysTest {
    @Test
    fun everyScreenKeyIsInTheSharedTables() {
        TestShared.install()
        val words = Shared.joinedTable("tables/strings.en.json", "tables/strings.domain.en.json", "string key")
        val ui = File("src/main/java/com/midknightltd/wherewattsgo/ui")
        val call = Regex("""\bS\(\s*"([^"$]+)"""")
        val missing = ui.walkTopDown().filter { it.extension == "kt" }.flatMap { f ->
            f.readLines().withIndex().flatMap { (n, line) ->
                call.findAll(line).map { it.groupValues[1] }.filterNot(words::containsKey).map { "${f.name}:${n + 1} $it" }.toList()
            }
        }.toList()
        assertEquals("screen keys missing from the shared tables", emptyList<String>(), missing)
    }

    @Test
    fun theTabNamesComeFromTheSharedTable() {
        TestShared.install()
        val typed = Regex("""^\s*\w+\(("[^".]+")\)""", RegexOption.MULTILINE).findAll(File("src/main/java/com/midknightltd/wherewattsgo/ui/Nav.kt").readText())
            .map { it.value.trim() }.toList()
        assertEquals("tab words typed in Nav.kt", emptyList<String>(), typed)
        // Four tabs, as on web and iPhone: Home and More are chrome words, Bills and Meter are the app's own words.
        assertEquals(listOf(S("tab.home"), D("bills_title"), D("meter_tab"), S("tab.more")), MainTab.entries.map { it.title })
    }
}
