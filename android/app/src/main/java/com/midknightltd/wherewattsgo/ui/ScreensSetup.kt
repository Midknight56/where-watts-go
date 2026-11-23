package com.midknightltd.wherewattsgo.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.midknightltd.wherewattsgo.data.Core
import com.midknightltd.wherewattsgo.data.createWorkspace
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import com.midknightltd.wherewattsgo.logic.Shared

@Composable
fun SetupScreen(core: Core, nav: NavState) {
    var name by rememberSaveable { mutableStateOf("") }
    var currency by rememberSaveable { mutableStateOf("USD") }
    var currenciesOpen by remember { mutableStateOf(false) }
    val currencies = remember {
        Shared.json("tables/currencies.json").getValue("listed").jsonArray.map { java.util.Currency.getInstance(it.jsonPrimitive.content) }
    }
    var failed by rememberSaveable { mutableStateOf(false) }
    val clean = name.trim()
    ScreenFrame(title = S("setup.title")) {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            HintField(label = S("setup.name"), value = name, onValueChange = { name = it; failed = false }, placeholder = S.nameHint())
            SectionTitle(D("setup_money"))
            ActionButton(currency, primary = false, onClick = { currenciesOpen = true })
            if (currenciesOpen) ThemedDialog(
                onDismissRequest = { currenciesOpen = false },
                title = { SectionTitle(D("setup_money")) },
                confirmButton = { QuietButton(S("common.cancel"), onClick = { currenciesOpen = false }) },
                text = {
                    LazyColumn(modifier = Modifier.heightIn(max = 300.dp), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                        items(currencies, key = { it.currencyCode }) { choice ->
                            val words = choice.currencyCode + " " + choice.getDisplayName(java.util.Locale.US)
                            ActionButton(words, primary = false, onClick = {
                                currency = choice.currencyCode
                                currenciesOpen = false
                                failed = false
                            })
                        }
                    }
                },
            )
            if (failed) ErrorLine(S("setup.save_failed"))
            ActionButton(
                text = S("setup.start"),
                primary = true,
                enabled = clean.codePointCount(0, clean.length) in 1..60,
                onClick = {
                    val code = currency.trim().uppercase(java.util.Locale.ROOT)
                    val valid = code.length == 3 && runCatching { java.util.Currency.getInstance(code) }.isSuccess
                    if (valid && (core.createWorkspace(clean, buildJsonObject { put("currency", code) }) ||
                            core.workspace.value.record != null)) {
                        nav.replace(Screen.Main(MainTab.Home))
                    } else failed = true
                },
            )
        }
    }
}
