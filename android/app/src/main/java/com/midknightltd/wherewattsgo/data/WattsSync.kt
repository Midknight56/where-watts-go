package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.base.SignInState
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.serialization.json.*

internal val wattsCollections = listOf("things", "bills", "readings", "cards")
internal fun Workspace.wattsPayload(key: String): JsonObject? {
    val id = key.substringAfter('/')
    return when (key.substringBefore('/')) {
        "things" -> things[id]?.payload()
        "bills" -> bills[id]?.payload()
        "readings" -> readings[id]?.payload()
        "cards" -> cards[id]?.payload()
        else -> null
    }
}

internal fun Workspace.wattsRevision(key: String): Int? {
    val id = key.substringAfter('/')
    return when (key.substringBefore('/')) {
        "things" -> things[id]?.revision
        "bills" -> bills[id]?.revision
        "readings" -> readings[id]?.revision
        "cards" -> cards[id]?.revision
        else -> null
    }
}

internal fun cloudWattsShape(kind: String, payload: JsonObject): CloudShape.Result {
    val schema = when (kind) {
        "things" -> "thing.schema.json"
        "bills" -> "bill.schema.json"
        "readings" -> "reading.schema.json"
        "cards" -> "card.schema.json"
        else -> return CloudShape.Result.Bad(listOf(kind))
    }
    val privateKeys = Json.parseToJsonElement(Shared.text("tables/device_only.json")).jsonArray.map { it.jsonPrimitive.content }
    val data = JsonObject(payload - privateKeys.toSet())
    val result = com.midknightltd.hybridkit.guard.SchemaGuard { Shared.text("schemas/$it") }.check(schema, data)
    return if (result.ok) CloudShape.Result.Ok(data)
        else CloudShape.Result.Bad(result.errors.map { "${it.path}: ${it.message}" })
}

internal suspend fun Core.fetchWattsRows(uid: String, record: WorkspaceRecord): Map<String, JsonObject>? {
    val root = "users/$uid/workspaces/${record.id}"
    val rows = mutableMapOf<String, JsonObject>()
    for (collection in wattsCollections) {
        val ids = env.account.listIds("$root/$collection") ?: return null
        for (id in ids) {
            val key = "$collection/$id"
            val row = env.account.read("$root/$key") ?: return null
            if (row.word("id") != id || (cloudWattsShape(collection, row) as? CloudShape.Result.Ok)?.data != row) continue
            if (collection == "bills" && (row["split"] != JsonNull ||
                    periodDays(row.word("period_start").orEmpty(), row.word("period_end").orEmpty()) == null)) continue
            rows[key] = row
        }
    }
    return rows
}

internal fun Workspace.mergeWattsRows(rows: Map<String, JsonObject>): Workspace {
    val things = things.toMutableMap()
    val bills = bills.toMutableMap()
    val readings = readings.toMutableMap()
    val cards = cards.toMutableMap()
    for ((key, row) in rows) {
        if (key in unsynced || row == wattsPayload(key)) continue
        val id = key.substringAfter('/')
        val revision = (wattsRevision(key) ?: 0) + 1
        when (key.substringBefore('/')) {
            "things" -> things[id] = ThingRecord.from(row).copy(revision = revision, photoLocalId = things[id]?.photoLocalId)
            "bills" -> {
                val remote = BillRecord.from(row)
                val local = bills[id]
                bills[id] = if (local == null) remote else local.copy(
                    start = remote.start, end = remote.end, kwh = remote.kwh, cents = remote.cents,
                    fixed = remote.fixed, kind = remote.kind, previous = remote.previous, current = remote.current,
                    quotes = local.quotes + remote.quotes, revision = revision,
                )
            }
            "readings" -> readings[id] = ReadingRecord.from(row).copy(revision = revision, photoLocalId = readings[id]?.photoLocalId)
            "cards" -> cards[id] = CardRecord.from(row).copy(revision = revision)
        }
    }
    return copy(things = things, bills = bills, readings = readings, cards = cards)
}

suspend fun Core.pullWattsWorkspace(id: String): Boolean = withAccountChange {
    if (!online) return@withAccountChange false
    val uid = (env.account.state.value as? SignInState.SignedIn)?.uid ?: return@withAccountChange false
    val root = env.account.read("users/$uid/workspaces/$id")?.let(::decodeWorkspaceRecord) ?: return@withAccountChange false
    val rows = fetchWattsRows(uid, root) ?: return@withAccountChange false
    save({ local ->
        if (local.record != null && (local.record.id != id || local.ownerUid != uid)) null
        else local.copy(record = local.record ?: root, ownerUid = uid, tourDone = true).mergeWattsRows(rows)
    })
}

