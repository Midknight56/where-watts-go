package com.midknightltd.wherewattsgo.ui

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.font.FontWeight
import com.midknightltd.wherewattsgo.logic.TestShared
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

// Section labels read as the board draws them ("Use a lower watt option": the row font, bold, 18, in the text colour,
// sentence case). They were small grey capitals.
@RunWith(RobolectricTestRunner::class)
class LabelCaseTest {
    @get:Rule val rule = createComposeRule()

    @Test fun aSectionLabelIsInSentenceCaseInTheRowFont() {
        TestShared.install()
        rule.setContent { SectionTitle("Use a lower watt option") }
        val out = mutableListOf<TextLayoutResult>()
        rule.onNodeWithText("Use a lower watt option", useUnmergedTree = true).fetchSemanticsNode()
            .config[SemanticsActions.GetTextLayoutResult].action?.invoke(out)
        val layout = out.single()
        assertEquals("Use a lower watt option", layout.layoutInput.text.text)
        assertEquals(18f, layout.layoutInput.style.fontSize.value, 0.01f)
        assertEquals(FontWeight.Bold, layout.layoutInput.style.fontWeight)
    }
}
