package com.midknightltd.wherewattsgo.logic

import kotlinx.serialization.json.jsonPrimitive

internal fun deviceReadPattern(key: String) =
    Regex(Shared.json("rules/device-reads.json").getValue(key).jsonPrimitive.content, RegexOption.IGNORE_CASE)
