package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.text
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.Modifier
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.Composable
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

object Faces {
    var words: FontFamily = FontFamily.SansSerif
        private set
    var mono: FontFamily = FontFamily.Monospace
        private set
}

object Type {
    val hero @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.Bold, fontSize = 40.sp, lineHeight = 46.sp, color = Tokens.p.text)
    val title @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.Bold, fontSize = 22.sp, lineHeight = 28.sp, color = Tokens.p.text)
    val heading @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.Bold, fontSize = 18.sp, lineHeight = 24.sp, color = Tokens.p.text)
    val body @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.Normal, fontSize = 17.sp, lineHeight = 24.sp, color = Tokens.p.text)
    val bodyBold @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, lineHeight = 24.sp, color = Tokens.p.text)
    val small @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.Normal, fontSize = 14.sp, lineHeight = 20.sp, color = Tokens.p.secondText)
    val smallBold @Composable get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, lineHeight = 20.sp, color = Tokens.p.secondText)
    val button get() = TextStyle(fontFamily = Faces.words, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, lineHeight = 22.sp)
    val money @Composable get() = TextStyle(fontFamily = Faces.mono, fontWeight = FontWeight.Medium, fontSize = 17.sp, lineHeight = 22.sp, color = Tokens.p.text)
    val moneyLarge @Composable get() = TextStyle(fontFamily = Faces.mono, fontWeight = FontWeight.Bold, fontSize = 24.sp, lineHeight = 30.sp, color = Tokens.p.text)
}

/** The app's look from its boards: Tokens values, given through LocalLook so a test can try the other look. */
data class Look(val capitals: Boolean = Tokens.capitals, val raisedButtons: Boolean = Tokens.raisedButtons)

val LocalLook = staticCompositionLocalOf { Look() }

/** The words as drawn: in capitals when the look says so. */
@Composable
fun shown(words: String): String = if (LocalLook.current.capitals) words.uppercase() else words

/**
 * Only the drawn letters change: what a screen reader and a test read stays as the words are written. Put this on a
 * Text that draws `shown(words)`.
 */
fun Modifier.asWritten(words: String, asHeading: Boolean = false): Modifier = semantics {
    text = AnnotatedString(words)
    if (asHeading) heading()
}
