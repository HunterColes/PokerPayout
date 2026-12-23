package com.huntercoles.pokerpayout.play

import com.huntercoles.pokerpayout.core.navigation.NavTab
import com.huntercoles.pokerpayout.core.testing.DeviceMatrix
import com.huntercoles.pokerpayout.core.testing.InAppShell
import com.huntercoles.pokerpayout.core.testing.LayoutAssertions
import com.huntercoles.pokerpayout.core.testing.ScreenConfig
import com.huntercoles.pokerpayout.core.testing.ScreenTestRule
import com.huntercoles.pokerpayout.core.testing.forEachScrollPosition
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.annotation.GraphicsMode

/**
 * The licences screen inside the app's shell on every cell of the device matrix: each heading and the
 * start of its text fits, with nothing clipped and 48 dp targets. No goldens: it is plain text.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class LicencesScreenTest(private val config: ScreenConfig) {
    @get:Rule
    val screen = ScreenTestRule(config)

    @Test
    fun theTextFits() {
        val assets = screen.compose.activity.assets
        val texts = Licence.entries.associateWith { assets.licenceParagraphs(it).take(PARAGRAPHS) }
        screen.compose.setContent { InAppShell(NavTab.Tools) { LicencesContent(texts = texts, onBack = {}) } }
        val where = "licences on ${config.id}"
        LayoutAssertions.assertTextFits(screen.compose, where)
        LayoutAssertions.assertTouchTargets(screen.compose, where, strict = true)
        screen.compose.forEachScrollPosition { position ->
            LayoutAssertions.assertVisibleTextUnclipped(screen.compose, "$where, $position")
        }
    }

    companion object {
        /** Of each licence: enough to judge the layout, without scrolling all of them on 24 screens. */
        private const val PARAGRAPHS = 4

        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun configs(): List<Array<Any>> = DeviceMatrix.parameters(DeviceMatrix.all)
    }
}
