package com.midknightltd.wherewattsgo.ui

import com.midknightltd.wherewattsgo.logic.TestShared
import java.io.File
import kotlin.test.*

class WattsStringKeysTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun domainScreenKeysAreInTheTables() {
        val directory = File(TestShared.dir.canonicalFile.parentFile, "android/app/src/main/java/com/midknightltd/wherewattsgo/ui")
        val expected = listOf("Setup", "Home", "Thing", "Hours", "Bills", "Split", "Cuts", "Meter", "BillCheck", "Note", "Rates")
        val calls = Regex("""\b[SD]\("([^"]+)"(?=[,)])""")
        val source = expected.map { File(directory, "Screens$it.kt") } +
            listOf("Camera.kt", "WattsFields.kt", "Nav.kt").map { File(directory, it) }
        assertTrue(source.all { it.isFile }, source.filterNot { it.isFile }.joinToString())
        val keys = source.flatMap { file -> calls.findAll(file.readText()).map { it.groupValues[1] }.toList() }
        assertTrue("bill_on_device" in keys && "estimate_notice" in keys)
        val conditionalKeys = listOf(
            "thing_add_title", "thing_title", "label_no_model", "no_model_label", "check_label",
            "label_value_refused", "required_fields", "bill_period_check", "bill_reading_order",
            "no_model_bill", "bill_kwh_mismatch", "cut_undone", "mark_done", "verify_photo",
            "meter_lower", "meter_type", "check_reading", "bill_estimated", "bill_read", "bill_unknown",
            "rates_queued", "rate_no_cards", "rate_failed", "rate_file_error", "cloud_actions",
            "read_schedule", "queue_schedule",
        )
        for (key in keys + wattsDynamicKeys + conditionalKeys) assertNotEquals(key, S(key), key)
    }

    @Test fun typedWordsGate() {
        val repo = requireNotNull(TestShared.dir.canonicalFile.parentFile)
        val gate = File(repo.parentFile, "hybrid-kit/android/tools/typed_words.py")
        val run = ProcessBuilder("python", gate.absolutePath, repo.absolutePath).redirectErrorStream(true).start()
        val output = run.inputStream.bufferedReader().readText()
        assertEquals(0, run.waitFor(), output)
    }
}
