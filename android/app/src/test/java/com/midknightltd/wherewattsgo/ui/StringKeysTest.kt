package com.midknightltd.wherewattsgo.ui

import com.midknightltd.wherewattsgo.logic.TestShared
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

class StringKeysTest {
    @Test
    fun everyScreenKeyIsInTheSharedTables() {
        val words = Json.parseToJsonElement(File(TestShared.dir, "tables/strings.en.json").readText()).jsonObject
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
        assertEquals(listOf("tab.home", "tab.more").map { S(it) }, MainTab.entries.map { it.title })
    }
}
