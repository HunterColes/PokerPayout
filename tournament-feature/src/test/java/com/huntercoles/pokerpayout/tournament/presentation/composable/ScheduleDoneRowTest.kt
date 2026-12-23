package com.huntercoles.pokerpayout.tournament.presentation.composable

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.lifecycle.ViewModelStore
import com.huntercoles.pokerpayout.core.design.PokerTheme
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** The schedule's row of what has been played, with only one level behind it. */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class ScheduleDoneRowTest {

    @get:Rule
    val compose = createComposeRule()

    private val store = ViewModelStore()

    @Before
    fun setUp() = Dispatchers.setMain(UnconfinedTestDispatcher())

    @After
    fun tearDown() {
        store.clear()
        Dispatchers.resetMain()
    }

    @Test
    fun `one played level shows its blinds once`() {
        val state = TournamentFixture(store).level(number = 2, secondsLeft = 60)
        compose.setContent { PokerTheme(reducedMotion = true) { ScheduleCard(state) } }

        compose.onAllNodesWithText("L1", useUnmergedTree = true).assertCountEquals(1)
        compose.onAllNodesWithText("→", substring = true, useUnmergedTree = true).assertCountEquals(0)
    }
}
