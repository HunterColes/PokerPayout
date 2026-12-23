package com.huntercoles.pokerpayout.play

import android.app.Application
import android.content.Intent
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.huntercoles.pokerpayout.core.design.PokerTheme
import com.huntercoles.pokerpayout.core.navigation.NavigationDestination
import com.huntercoles.pokerpayout.tools.presentation.ToolsHomeUiState
import com.huntercoles.pokerpayout.tools.presentation.composable.ToolsHomeContent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.File

/** What sets the Google Play edition apart: its footer, the About rows and the licences it carries. */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "en-rUS-w360dp-h780dp-port-xhdpi", application = Application::class)
class PlayEditionTest {
    @get:Rule
    val compose = createComposeRule()

    private val app = RuntimeEnvironment.getApplication()
    private val opened = mutableListOf<NavigationDestination>()

    private fun showTools() = compose.setContent {
        PokerTheme(reducedMotion = true) {
            ToolsHomeContent(
                state = ToolsHomeUiState(),
                onIntent = {},
                onOpenTool = { opened += it },
                versionName = "1.4.28",
                about = playAboutSection,
            )
        }
    }

    @Test
    fun theFooterDoesNotSayTheAppIsFree() {
        showTools()
        compose.onNodeWithText("No ads, no accounts, no tracking", substring = true).performScrollTo().assertIsDisplayed()
        compose.onNodeWithText("v1.4.28", substring = true).assertExists()
        compose.onNodeWithText("free", substring = true, ignoreCase = true).assertDoesNotExist()
    }

    @Test
    fun thePrivacyRowOpensThePolicyInTheBrowser() {
        showTools()
        compose.onNodeWithText("Privacy policy").performScrollTo().performClick()
        val intent = shadowOf(app).nextStartedActivity
        assertEquals(Intent.ACTION_VIEW, intent.action)
        assertEquals("https://fatline.ca/apps/poker-payout/privacy", intent.dataString)
        compose.onNodeWithText("fatline.ca/apps/poker-payout/privacy", substring = true).assertExists()
        assertTrue(opened.isEmpty())
    }

    @Test
    fun theLicencesRowOpensTheLicences() {
        showTools()
        compose.onNodeWithText("Licences").performScrollTo().performClick()
        assertEquals(listOf<NavigationDestination>(NavigationDestination.Licences), opened)
    }

    @Test
    fun theMitNoticeIsTheRepositorysOwn() {
        assertEquals(File("../LICENSE.md").readText().trim(), asset(Licence.App).trim())
        val notice = app.assets.licenceParagraphs(Licence.App)
        assertEquals("MIT License", notice.first())
        assertEquals("Copyright (c) 2025 Hunter Coles, Joshua Glenn", notice[1])
    }

    @Test
    fun everyLicenceIsShownWhole() {
        Licence.entries.forEach { licence ->
            val words = asset(licence).split(Regex("\\s+")).filterNot { word -> word.all { it == '-' } }
            val shown = app.assets.licenceParagraphs(licence).flatMap { it.split(Regex("\\s+")) }
            assertEquals(licence.name, words, shown.filterNot { word -> word.all { it == '-' } })
        }
    }

    /** Google Play takes no links to payments outside its own billing, and donation links are such. */
    @Test
    fun nothingHereAsksForDonations() {
        val sources = listOf("app-play", "app", "core", "tools-feature", "bank-feature", "tournament-feature")
        val links = "donat|liberapay|ko-?fi|buymeacoffee|patreon|paypal|bitcoin|github\\.com/sponsors"
        val asking = Regex(links, RegexOption.IGNORE_CASE)
        val found = sources.flatMap { module ->
            File("../$module/src/main").walkTopDown()
                .filter { it.extension in setOf("kt", "xml") && asking.containsMatchIn(it.readText()) }
        }
        assertEquals(emptyList<File>(), found)
    }

    private fun asset(licence: Licence): String = app.assets.open(licence.file).bufferedReader().use { it.readText() }
}
