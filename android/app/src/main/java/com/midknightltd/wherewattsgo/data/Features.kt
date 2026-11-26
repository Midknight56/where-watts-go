package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.ai.flatSchemaText
import com.midknightltd.hybridkit.ai.Feature
import com.midknightltd.hybridkit.ai.KitPrompt
import com.midknightltd.hybridkit.ai.RunResult
import com.midknightltd.hybridkit.core.FailureKind
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.core.Side
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.hybridkit.preview.PersonalDataLeak
import com.midknightltd.hybridkit.preview.Attachment
import com.midknightltd.wherewattsgo.logic.*
import com.midknightltd.wherewattsgo.ui.S
import android.graphics.Bitmap
import kotlinx.serialization.json.*

const val F1_LABEL_TEXT = "f1_label_text"
const val F2_LABEL = "f2_label"
const val F3_HOURS = "f3_hours"
const val F4_BILL = "f4_bill"
const val F5_METER = "f5_meter"
const val F6_RATES = "f6_rates"
const val F7_CUTS = "f7_cuts"
const val F8_NOTE = "f8_note"

/** Optional shell extensions. Watts features are registered separately with this Core's config. */
val AppFeatures: List<Feature> = emptyList()

private val featureSchemas = mapOf(
    F1_LABEL_TEXT to "ai/f1_label_text.schema.json",
    F2_LABEL to "ai/f2_label.schema.json",
    F3_HOURS to "ai/f3_hours.schema.json",
    F4_BILL to "ai/f4_bill.schema.json",
    F5_METER to "ai/f5_meter.schema.json",
    F6_RATES to "ai/f6_rates.schema.json",
    F7_CUTS to "ai/f7_cuts.schema.json",
    F8_NOTE to "ai/f8_note.schema.json",
)

internal fun Core.registerWattsFeatures() {
    val models = { config.models("cloud_models_light") }
    val noCloud = { emptyList<String>() }
    // Each phone answer is capped. Temperature stays at its default wherever a cloud model can run (Google's Gemini 3
    // guide); only the phone only bill read is set to 0.
    router.register(Feature(F1_LABEL_TEXT, Mode.PREFER_ON_DEVICE, models,
        deviceAnswerTokens = 200, answerSchema = answerSchema(F1_LABEL_TEXT)))
    router.register(Feature(F2_LABEL, Mode.PREFER_ON_DEVICE, models,
        deviceAnswerTokens = 250, answerSchema = answerSchema(F2_LABEL)))
    router.register(Feature(F3_HOURS, Mode.PREFER_ON_DEVICE, models,
        deviceAnswerTokens = 400, answerSchema = answerSchema(F3_HOURS)))
    router.register(Feature(F4_BILL, Mode.ONLY_ON_DEVICE, noCloud,
        temperature = 0f, deviceAnswerTokens = 500, answerSchema = answerSchema(F4_BILL)))
    router.register(Feature(F5_METER, Mode.PREFER_ON_DEVICE, models,
        deviceAnswerTokens = 100, answerSchema = answerSchema(F5_METER)))
    router.register(Feature(F6_RATES, Mode.ONLY_IN_CLOUD, models, answerSchema = answerSchema(F6_RATES)))
    router.register(Feature(F7_CUTS, Mode.PREFER_IN_CLOUD, models,
        deviceAnswerTokens = 500, answerSchema = answerSchema(F7_CUTS)))
    router.register(Feature(F8_NOTE, Mode.PREFER_IN_CLOUD, models,
        deviceAnswerTokens = 500, answerSchema = answerSchema(F8_NOTE)))
}

/** The prompt file of F1 keeps its first name; every other prompt file is named by its feature id. */
private val promptFiles = mapOf(F1_LABEL_TEXT to "f1_label_photo")

internal val wattsFeatureIds get() = featureSchemas.keys
/**
 * The feature's answer shape. A file that points into another file (a $ref) is flattened, so the cloud gets the whole
 * shape. A file with no pointer goes as written. A pointer with no target must not
 * stop the app from starting: the file then goes as written (CloudConfigTest fails on the app's real files).
 */
private fun answerSchema(feature: String): String {
    val path = featureSchemas.getValue(feature)
    val text = Shared.text("schemas/$path")
    return if ("\"\$ref\"" in text) runCatching { flatSchemaText(path) { Shared.text("schemas/$it") } }.getOrDefault(text) else text
}

data class WattsAnswer(
    val answer: JsonObject? = null,
    val side: Side? = null,
    val failure: FailureKind? = null,
    val deviceTimedOut: Boolean = false,
)

private fun wattsTemplate(feature: String): String = Shared.text("prompts/${promptFiles[feature] ?: feature}.txt")

internal fun wattsPrompt(feature: String, inputs: Map<String, String> = emptyMap(), image: Bitmap? = null, bytes: Int = 0): KitPrompt {
    val template = wattsTemplate(feature)
    val prompt = Regex("""(?<!\{)\{([a-z_]+)\}(?!\})""").replace(template) { inputs[it.groupValues[1]].orEmpty() }
    return KitPrompt(prompt.trim(), image, bytes)
}

private suspend fun Core.readWattsOnDevice(feature: String, prompt: KitPrompt, rule: String? = null): WattsAnswer {
    val example = deviceExamples.getValue(feature)
    val asked = example.prompt(wattsTemplate(feature), prompt)
    val devicePrompt = if (rule == null) asked else KitPrompt(rule + "\n\n" + asked.text, asked.image, asked.imageBytes, asked.pdf)
    // These examples can also be valid requests for the current name or case. Their sentence checks decide.
    val echo = if (feature == F7_CUTS || feature == F8_NOTE) null else example.answer
    val result = decodeWatts(feature, router.text(feature, devicePrompt, Side.DEVICE), echo)
    return result.copy(deviceTimedOut = result.failure == FailureKind.TIMEOUT)
}

internal suspend fun Core.readWattsInCloud(feature: String, prompt: KitPrompt): WattsAnswer {
    if (!canSendWatts(feature, prompt) || !online) return WattsAnswer()
    return decodeWatts(feature, router.text(feature, prompt, Side.CLOUD))
}

internal fun Core.decodeWatts(feature: String, result: RunResult<String>, exampleAnswer: JsonObject? = null): WattsAnswer {
    val schema = featureSchemas.getValue(feature)
    return when (result) {
        is RunResult.Failed -> WattsAnswer(failure = result.failure.kind)
        is RunResult.Ok -> {
            // A fence anywhere and a bare list for a one list shape are read (SchemaGuard.shape); the check still runs.
            val shaped = guard.shape(schema, result.reply.text) as? JsonObject
            val answer = if (result.reply.side == Side.DEVICE) shaped?.let { numbersFromWords(feature, it) } else shaped
            val copiedExample = exampleAnswer != null && result.reply.side == Side.DEVICE && answer == exampleAnswer
            if (answer != null && !copiedExample && guard.check(schema, answer).ok) WattsAnswer(answer, result.reply.side)
            else WattsAnswer(failure = FailureKind.BAD_OUTPUT)
        }
    }
}

/** The fields each phone read holds as numbers: in a fact's value, or in each hours item. */
private val factNumbers = mapOf(
    F2_LABEL to labelFields,
    F4_BILL to listOf("kwh_billed", "total_amount", "fixed_charges", "prev_reading", "curr_reading"),
)

// One number and nothing else: a money sign before it and commas between thousands are all that may go with it.
private val numberInWords = Regex("""\s*[$€£]?\s*(-?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?)\s*""")

/**
 * A phone's model may write a number as words in quotes ("150.00") where the shape wants a number; on a Pixel
 * (25 Nov 2026) that refused a whole bill. Such a value is read as its number. The shape check and every check of the
 * number against the person's own words still run after.
 */
private fun numbersFromWords(feature: String, answer: JsonObject): JsonObject {
    fun JsonObject.reading(key: String): JsonObject {
        val words = (get(key) as? JsonPrimitive)?.takeIf { it.isString } ?: return this
        val number = numberInWords.matchEntire(words.content)?.groupValues?.get(1)?.replace(",", "") ?: return this
        return JsonObject(this + (key to JsonPrimitive(number.toLongOrNull() ?: number.toDouble())))
    }
    if (feature == F3_HOURS) {
        val items = answer["items"] as? JsonArray ?: return answer
        return JsonObject(answer + ("items" to JsonArray(items.map { (it as? JsonObject)?.reading("hours_per_day") ?: it })))
    }
    val fields = factNumbers[feature] ?: return answer
    return JsonObject(answer.mapValues { (key, fact) -> if (key in fields && fact is JsonObject) fact.reading("value") else fact })
}

internal fun Core.canSendWatts(feature: String, prompt: KitPrompt): Boolean {
    if (feature == F4_BILL || !cloudOpen()) return false
    val privateValues = workspace.value.bills.values.flatMap { it.privateValues }
    val keys = Json.parseToJsonElement(Shared.text("tables/device_only.json")).jsonArray
        .map { it.jsonPrimitive.content }.filterNot { it == "image" || it == "picture" }
    return (privateValues + keys).none { prompt.text.contains(it, ignoreCase = true) }
}

internal suspend fun Core.approveWatts(feature: String, prompt: KitPrompt, label: String? = null): Boolean {
    if (!canSendWatts(feature, prompt)) return false
    val attachments = if (prompt.image != null && label != null) listOf(Attachment("image", prompt.imageBytes, label)) else emptyList()
    val payload = Payload(feature, prompt.text, attachments)
    if (prompt.image != null) previewImages[payload] = prompt.image!!
    return try {
        val skip = prompt.image == null && whatGoesUp.canRemember(feature) && feature in consent.textFeatures
        val decision = if (skip) Decision.SEND.also { whatGoesUp.recordSent(payload) }
            else whatGoesUp.ask(payload, alwaysAsk = true)
        decision == Decision.SEND && canSendWatts(feature, prompt)
    } catch (_: PersonalDataLeak) {
        false
    } finally {
        previewImages.remove(payload)
    }
}

private suspend fun Core.preferDevice(feature: String, prompt: KitPrompt, label: String? = null): WattsAnswer {
    val local = readWattsOnDevice(feature, prompt)
    if (local.answer != null || !online || !approveWatts(feature, prompt, label) || !online) return local
    val cloud = readWattsInCloud(feature, prompt)
    return cloud.copy(deviceTimedOut = cloud.answer == null && local.deviceTimedOut)
}

internal suspend fun Core.preferCloud(feature: String, prompt: KitPrompt): WattsAnswer {
    val cloud = if (online && approveWatts(feature, prompt) && online) readWattsInCloud(feature, prompt) else WattsAnswer()
    return if (cloud.answer != null) cloud else readWattsOnDevice(feature, prompt)
}

suspend fun Core.readLabelPhoto(image: Bitmap, bytes: ByteArray): WattsAnswer =
    preferDevice(F1_LABEL_TEXT, wattsPrompt(F1_LABEL_TEXT, image = image, bytes = bytes.size), S("label_photo"))
        .let { it.copy(answer = it.answer?.plainAt("text")) }

/** The line a second try carries: what the first answer broke (web readLabel). */
private const val QUOTE_RULE = "Your last answer broke this rule: each quote is the exact words from the label that hold its number."

internal fun labelReadPrompt(text: String): KitPrompt = wattsPrompt(F2_LABEL, mapOf("text" to text))

suspend fun Core.readLabel(text: String): WattsAnswer {
    val prompt = labelReadPrompt(text)
    fun WattsAnswer.checked() = copy(answer = answer?.let { checkLabel(text, it) })
    val first = preferDevice(F2_LABEL, prompt).checked()
    if ((first.answer?.get("refused") as? JsonArray).isNullOrEmpty()) return first
    // A value whose quote lacks its number is asked for once more, on the side that answered.
    val again = if (first.side == Side.DEVICE) readWattsOnDevice(F2_LABEL, prompt, QUOTE_RULE)
        else readWattsInCloud(F2_LABEL, KitPrompt(QUOTE_RULE + "\n\n" + prompt.text))
    return again.checked().takeIf { it.answer != null } ?: first
}

internal fun hoursReadPrompt(line: String, names: List<String>): KitPrompt =
    wattsPrompt(F3_HOURS, mapOf("line" to line, "thing_names" to JsonArray(names.map(::JsonPrimitive)).toString()))

suspend fun Core.readHours(line: String, names: List<String>): WattsAnswer = preferDevice(F3_HOURS, hoursReadPrompt(line, names)).let {
    it.copy(answer = (it.answer?.get("items") as? JsonArray)?.let { items ->
        val unique = uniqueHours(items.plainEach { item -> item.plainAt("thing_name", change = ::plainName) }, names)
        val said = JsonArray(allDayHours(line, names, unique.items).filterNot { item ->
            (item as? JsonObject)?.word("thing_name")?.lowercase() in unique.conflicts
        })
        // "All night" names no number, so the model's hours for that thing are not offered.
        val guessed = nightGuesses(line, names, said)
        val checked = matchHours(JsonArray(said.filterNot { item -> item in guessed }), names)
        val got = JsonArray(listOf("matched", "pick").flatMap { key -> checked.getValue(key).jsonArray })
        // The named things that got no hours are asked for on the screen.
        val unread = unreadThings(line, names, got, unique.conflicts)
        // A refused guess that no row asks about still brings the line that says to set the hours.
        val unasked = guessed.filterNot { item -> unread.any { it.equals((item as? JsonObject)?.word("thing_name"), true) } }
        JsonObject(checked + ("refused" to JsonArray(checked.getValue("refused").jsonArray + unique.refused + unasked)) +
            ("unread" to JsonArray(unread.map(::JsonPrimitive))))
    })
}

suspend fun Core.readBill(text: String, image: Bitmap? = null, bytes: Int = 0): WattsAnswer =
    readWattsOnDevice(F4_BILL, wattsPrompt(F4_BILL, mapOf("text" to text), image, bytes)).let {
        // Pasted bills have a source to compare against. A photo's quotes are reviewed on screen by the person.
        // A photo's quotes are the model's own words; a pasted bill's quotes must match its text as sent.
        it.copy(answer = it.answer?.let { raw ->
            val answer = if (image == null) raw else JsonObject(raw.mapValues { (_, fact) -> (fact as? JsonObject)?.plainAt("quote") ?: fact })
            val source = if (image == null) text else answer.values.filterIsInstance<JsonObject>()
                .mapNotNull { fact -> fact.word("quote") }.joinToString("\n")
            checkBill(source, answer)
        })
    }

suspend fun Core.readMeter(image: Bitmap, bytes: ByteArray, date: String): WattsAnswer =
    preferDevice(F5_METER, wattsPrompt(F5_METER, image = image, bytes = bytes.size), S("meter_snap")).let {
        val raw = it.answer ?: return@let it
        it.copy(answer = raw.word("digits")?.let { digits ->
            checkMeter(digits, date, workspace.value.latestReading?.reading, raw.word("unit"), it.side == Side.DEVICE)
        })
    }

suspend fun Core.writeNote(kind: String, onDeviceTimeout: () -> Unit = {}): NoteWords {
    val safeKind = if (kind == "estimated") kind else "readings_differ"
    val result = preferCloud(F8_NOTE, wattsPrompt(F8_NOTE, mapOf("kind" to safeKind)))
    if (result.deviceTimedOut) onDeviceTimeout()
    val request = result.answer?.word("body")?.takeIf { checkNoteRequest(it, safeKind) }
    return builtinNote(safeKind, request).copy(side = result.side?.name?.lowercase().takeIf { request != null })
}

const val MODEL_TEST = "model_test"

internal fun Core.registerModelTest() {
    router.register(Feature(MODEL_TEST, Mode.ONLY_ON_DEVICE, { config.models("cloud_models_light") }))
}

fun featureCode(id: String): String = id

fun Core.cloudOpen(): Boolean = config.cloudOn(cloudHelpPasses())

fun Core.grantText(feature: String) {
    savePrivate { private ->
        val consent = private.consent ?: Consent(updatedAt = now())
        private.copy(consent = consent.copy(textFeatures = (consent.textFeatures + feature).distinct(), updatedAt = now()))
    }
}

sealed interface TryOut {
    data class Answer(val text: String, val side: Side, val ms: Long) : TryOut
    data class Error(val kind: FailureKind) : TryOut
}

private fun RunResult<String>.toTryOut(): TryOut = when (this) {
    is RunResult.Ok -> TryOut.Answer(plainText(reply.text), reply.side, reply.ms)
    is RunResult.Failed -> TryOut.Error(failure.kind)
}

suspend fun Core.tryDevice(promptText: String): TryOut =
    router.text(MODEL_TEST, KitPrompt(promptText), Side.DEVICE).toTryOut()

suspend fun Core.tryCloud(promptText: String): TryOut? {
    if (!cloudOpen() || !online) return null
    val decision = try {
        whatGoesUp.ask(Payload(MODEL_TEST, promptText), alwaysAsk = true)
    } catch (_: PersonalDataLeak) {
        return null
    }
    if (decision != Decision.SEND || !cloudOpen() || !online) return null
    return router.text(MODEL_TEST, KitPrompt(promptText), Side.CLOUD).toTryOut()
}

fun Core.modelKeyOf(feature: String): String =
    if ((runCatching { router.feature(feature).cloudTimeoutMs }.getOrNull() ?: 0L) >= 120_000L)
        "cloud_models_heavy"
    else "cloud_models_light"
