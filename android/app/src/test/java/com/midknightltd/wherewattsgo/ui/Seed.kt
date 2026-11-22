package com.midknightltd.wherewattsgo.ui

import com.midknightltd.wherewattsgo.data.Core
import com.midknightltd.wherewattsgo.data.createWorkspace
import kotlin.test.assertTrue

object Seed {
    fun workspace(core: Core, name: String = "Phone workspace") {
        assertTrue(core.createWorkspace(name))
    }
}
