package com.midknightltd.wherewattsgo.debug

import android.app.Activity
import com.midknightltd.wherewattsgo.data.Core
import kotlinx.coroutines.CoroutineScope

/** A release build has no test world. */
object DebugHook {
    @Suppress("UNUSED_PARAMETER")
    fun core(activity: Activity, scope: CoroutineScope): Core? = null
}
