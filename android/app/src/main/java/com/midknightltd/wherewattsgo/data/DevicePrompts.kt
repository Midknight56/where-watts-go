package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.wherewattsgo.logic.Shared
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject

// Find the first input label in the shared template, before any person's text is substituted.
private val inputLabel = Regex("""\s+([A-Z][a-z ]*:) \{[a-z_]+\}""")

internal class DeviceExample(answerJson: String, private val input: String? = null, private val fields: String? = null) {
    val answer = Json.parseToJsonElement(answerJson).jsonObject

    fun prompt(template: String, original: KitPrompt): KitPrompt {
        val label = inputLabel.find(template.trimStart())
        val inputStart = label?.range?.first ?: original.text.length
        val actualInput = original.text.substring(inputStart).trimStart()
        val text = buildString {
            appendLine(original.text.substring(0, inputStart))
            fields?.let { appendLine(it) }
            appendLine("Answer with one JSON object and nothing else.")
            input?.let { appendLine("Example input: $it") }
            appendLine("Example answer: $answer")
            if (original.image != null) appendLine("Read the attached picture. Your answer must come from that picture.")
            if (original.image == null || actualInput != label?.groupValues?.get(1)) append(actualInput)
        }.trimEnd()
        return KitPrompt(text, original.image, original.imageBytes, original.pdf)
    }
}

// An example shows every field with the shape it takes. On a Pixel (25 Nov 2026) a field the example did not show
// came back as words in quotes, which the shape refuses; a field it showed came back as a number.
internal val deviceExamples by lazy { mapOf(
    F1_LABEL_TEXT to DeviceExample("""{"text":"Kestrel QX-73 137 W"}"""),
    F2_LABEL to DeviceExample(
        """{"watts":{"value":137,"quote":"137 W"},"volts":{"value":119,"quote":"119 V"},"amps":{"value":1.15,"quote":"1.15 A"},"kwh_per_year":{"value":263,"quote":"263 kWh per year"}}""",
        input = "Label: Kestrel QX-73 137 W 119 V 1.15 A 263 kWh per year",
        fields = "Use watts, volts, amps and kwh_per_year. For each field give a number in value and the exact words in quote, or use null if missing.",
    ),
    F3_HOURS to DeviceExample(
        """{"items":[{"thing_name":"Jade kiln","hours_per_day":1.75}]}""",
        input = "Line: I use the jade kiln 1.75 hours a day. Thing names: [\"Jade kiln\"]",
    ),
    F4_BILL to DeviceExample(
        """{"period_start":{"value":"2025-02-03","quote":"From 2025-02-03"},"period_end":{"value":"2025-03-05","quote":"To 2025-03-05"},"kwh_billed":{"value":289,"quote":"Energy used 289 kWh"},"total_amount":{"value":83.42,"quote":"Total 83.42"},"fixed_charges":{"value":12.6,"quote":"Fixed charge 12.60"},"reading_kind":{"value":"estimated","quote":"Estimated"},"prev_reading":{"value":41730,"quote":"Previous reading 41730"},"curr_reading":{"value":42019,"quote":"Present reading 42019"}}""",
        input = "Bill: From 2025-02-03 To 2025-03-05 Previous reading 41730 Present reading 42019 Estimated Energy used 289 kWh Fixed charge 12.60 Total 83.42",
        fields = "Use null for a missing field.",
    ),
    F5_METER to DeviceExample(
        """{"digits":"0739581","unit":"kWh","meter_number":"537492"}""",
    ),
    F7_CUTS to DeviceExample(
        """{"cuts":[{"thing_name":"Jade kiln","text":"Start with the Jade kiln."}]}""",
        input = "Thing names: [\"Jade kiln\"]",
    ),
    F8_NOTE to DeviceExample(
        """{"subject":"Bill check","body":"Could you please check why my meter readings do not match the bill?"}""",
        input = "Kind of case: readings_differ",
    ),
) }

internal fun deviceMeterPrompt(example: DeviceExample, original: KitPrompt): KitPrompt {
    val maxDigits = Shared.json("rules/meter-photo.json").getValue("max_device_digits").toString()
    val template = Shared.text("prompts/f5_meter_device.txt").trim().replace("{max_device_digits}", maxDigits)
    return example.prompt(template, KitPrompt(template, original.image, original.imageBytes, original.pdf))
}
