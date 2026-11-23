package com.midknightltd.wherewattsgo.logic

import java.util.UUID

fun cardId(source: String, topic: String, quote: String): String =
    UUID.nameUUIDFromBytes("$source\n$topic\n$quote".toByteArray(Charsets.UTF_8)).toString()
