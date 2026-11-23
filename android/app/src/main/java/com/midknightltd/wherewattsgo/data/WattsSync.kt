package com.midknightltd.wherewattsgo.data

import com.midknightltd.hybridkit.base.SignInState
import com.midknightltd.wherewattsgo.logic.*
import kotlinx.serialization.json.*

internal val wattsDerivedFields = DerivedFields { key, record, rows ->
    val bill = BillUse.from(record)
    if (!key.startsWith("bills/") || periodDays(bill.start, bill.end) == null) {
        record
    } else {
        val things = rows.asSequence()
            .filter { (path, _) -> path.startsWith("things/") && path.count { it == '/' } == 1 }
            .map { (_, row) -> ThingRecord.from(row) }
            .sortedWith(compareBy({ it.at }, { it.id }))
            .map { it.use }
            .toList()
        JsonObject(record + ("split" to splitBill(things, bill).toRecord()))
    }
}

private fun BillSplit.toRecord() = buildJsonObject {
    put("state", state)
    put("explained_kwh", jsonNumber(explained))
    put("billed_kwh", jsonNumber(billed))
    put("unexplained_kwh", jsonNumber(unexplained))
    put("message_key", if (state == "over") JsonPrimitive("split_over") else JsonNull)
    putJsonArray("slices") {
        for (slice in slices) add(buildJsonObject {
            put("name", slice.name)
            put("kwh", jsonNumber(slice.kwh))
            put("cost", slice.cost?.let { cost ->
                buildJsonObject {
                    put("total_cents", cost.cents)
                    put("kwh", jsonNumber(cost.kwh))
                    put("share_kwh", jsonNumber(cost.share))
                }
            } ?: JsonNull)
        })
    }
}

private fun JsonObject.withPhoto(id: String?) =
    if (id == null) this else JsonObject(this + ("photo_local_id" to JsonPrimitive(id)))

private fun Workspace.wattsRow(key: String): JsonObject? {
    val id = key.substringAfter('/')
    return when (key.substringBefore('/')) {
        "things" -> things[id]?.let { it.payload().withPhoto(it.photoLocalId) }
        "bills" -> bills[id]?.let { it.payload().withPhoto(it.photoLocalId) }
        "readings" -> readings[id]?.let { it.payload().withPhoto(it.photoLocalId) }
        "cards" -> cards[id]?.payload()
        else -> null
    }
}

internal fun Workspace.withLegacyWattsRows(): Workspace {
    if (domainRecords.isNotEmpty()) return this
    val keys = things.keys.map { "things/$it" } + bills.keys.map { "bills/$it" } +
        readings.keys.map { "readings/$it" } + cards.keys.map { "cards/$it" }
    return if (keys.isEmpty()) this else copy(domainRecords = keys.associateWith { wattsRow(it)!! })
}

internal fun Workspace.withWattsWrites(previous: Workspace, dirty: Array<out String>): Workspace {
    if (dirty.isEmpty()) return this
    val rows = domainRecords.toMutableMap()
    for (key in dirty) {
        val before = previous.wattsRow(key)
        val after = wattsRow(key)
        if (before == after) continue
        if (after == null) rows.remove(key) else rows[key] = after
    }
    return if (rows == domainRecords) this else copy(domainRecords = rows)
}

internal fun Workspace.withWattsPull(previous: Map<String, JsonObject>, keys: Collection<String>): Workspace {
    val changed = keys.filter { domainRecords[it]?.minus("split") != previous[it]?.minus("split") }
    if (changed.isEmpty()) return this
    val things = things.toMutableMap()
    val bills = bills.toMutableMap()
    val readings = readings.toMutableMap()
    val cards = cards.toMutableMap()
    for (key in changed) {
        if (key.count { it == '/' } != 1) continue
        val id = key.substringAfter('/')
        val row = domainRecords[key]
        when (key.substringBefore('/')) {
            "things" -> if (row == null) things.remove(id) else if ("at" in row) {
                things[id] = ThingRecord.from(row).copy(revision = (things[id]?.revision ?: 0) + 1)
            }
            "bills" -> if (row == null) bills.remove(id) else {
                val remote = BillRecord.from(row)
                if (periodDays(remote.start, remote.end) == null) continue
                val local = bills[id]
                bills[id] = if (local == null) remote else remote.copy(
                    quotes = local.quotes + remote.quotes, revision = local.revision + 1, source = local.source,
                    accountNumber = local.accountNumber, customerName = local.customerName,
                    serviceAddress = local.serviceAddress, billText = local.billText, photoLocalId = local.photoLocalId,
                )
            }
            "readings" -> if (row == null) readings.remove(id) else {
                readings[id] = ReadingRecord.from(row).copy(revision = (readings[id]?.revision ?: 0) + 1)
            }
            "cards" -> if (row == null) cards.remove(id) else {
                cards[id] = CardRecord.from(row).copy(revision = (cards[id]?.revision ?: 0) + 1)
            }
        }
    }
    return copy(things = things, bills = bills, readings = readings, cards = cards)
}

suspend fun Core.pullWattsWorkspace(id: String): Boolean = withAccountChange {
    if (!online) return@withAccountChange false
    val uid = (env.account.state.value as? SignInState.SignedIn)?.uid ?: return@withAccountChange false
    val path = "users/$uid/workspaces/$id"
    val root = env.account.read(path)?.let(::decodeWorkspaceRecord) ?: return@withAccountChange false
    val rows = env.account.readDomainChildren(path) ?: return@withAccountChange false
    save({ local ->
        if (local.record != null && (local.record.id != id || local.ownerUid != uid)) return@save null
        val incoming = rows.filterKeys { it !in local.unsynced }
        val merged = local.domainRecords + incoming
        val filled = fillDomainRows(incoming, local.domainRecords, merged)
        local.copy(record = local.record ?: root, ownerUid = uid, tourDone = true, domainRecords = merged + filled)
            .withWattsPull(local.domainRecords, filled.keys)
    })
}
