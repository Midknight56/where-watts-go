package com.midknightltd.wherewattsgo.ui

import com.midknightltd.wherewattsgo.data.Core
import com.midknightltd.wherewattsgo.data.WorkspaceRecord
import com.midknightltd.wherewattsgo.logic.TestShared
import kotlin.test.assertTrue

object Seed {
    fun workspace(core: Core, name: String = "Phone workspace") {
        val fields = TestShared.workspaceFields()
        assertTrue(core.save({ current ->
            check(current.record == null) { "The workspace seed requires an empty store" }
            val time = core.now()
            val record = WorkspaceRecord(core.newId(), name = name, createdAt = time, updatedAt = time, domainFields = fields)
            current.copy(record = record, tourDone = true)
        }, "workspace"))
    }
}
