package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive

private fun writingWords(key: String): List<String> =
    Shared.json("rules/writing-words.json").getValue(key).jsonArray.map { it.jsonPrimitive.content }

private val cutStart by lazy { writingWords("cut").joinToString(" ").replaceFirstChar { it.uppercase() } + " " }
private val noteWords by lazy { writingWords("note").toSet() }
private val numberWords by lazy { writingWords("numbers").toSet() }
private val nameWord = Regex("""[\p{L}\p{M}\p{N}]+""")
private val nameForm by lazy { Regex(Shared.json("rules/writing-words.json").getValue("cut_name_pattern").jsonPrimitive.content) }
private val noteCharacters = Regex("[a-z ?.]+")
private fun nameWords(name: String) = nameWord.findAll(name.lowercase()).map { it.value }.toList()

internal fun checkCutTip(name: String, text: String, names: List<String>): Boolean {
    val first = names.firstOrNull() ?: return false
    if (name != first || text != "$cutStart$first.") return false
    val words = nameWords(first)
    if (!nameForm.matches(first) || text.split(' ').size > 12 || words.any { it in numberWords }) return false
    val mentioned = " the ${words.joinToString(" ")} "
    return names.drop(1).none { " ${nameWords(it).joinToString(" ")} " in mentioned }
}

internal fun checkNoteRequest(body: String, kind: String): Boolean {
    if (!body.startsWith("Could you please ") || !noteCharacters.matches(body.drop(1)) ||
        !(body.endsWith('?') || body.endsWith('.'))) return false
    val words = body.dropLast(1).lowercase().split(' ')
    val topic = if (kind == "estimated") listOf("estimate", "estimated") else listOf("reading", "readings")
    return words.size <= 25 && words.all { it in noteWords } && topic.any { it in words }
}
