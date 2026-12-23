package com.huntercoles.pokerpayout.play

import android.content.Context
import android.content.Intent
import android.net.Uri
import com.huntercoles.pokerpayout.R
import com.huntercoles.pokerpayout.core.design.icons.PokerIcons
import com.huntercoles.pokerpayout.core.navigation.NavigationDestination
import com.huntercoles.pokerpayout.core.navigation.NavigationFactory
import com.huntercoles.pokerpayout.tools.presentation.AboutRow
import com.huntercoles.pokerpayout.tools.presentation.AboutSection
import dagger.Binds
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import dagger.multibindings.IntoSet
import timber.log.Timber

/** What the Google Play edition adds to the app: the About rows on the Tools tab, and the licences screen. */
@Module
@InstallIn(SingletonComponent::class)
abstract class PlayAboutModule {

    @Binds
    @IntoSet
    abstract fun bindLicencesNavigationFactory(factory: LicencesNavigationFactory): NavigationFactory

    companion object {
        @Provides
        fun aboutSection(): AboutSection = playAboutSection
    }
}

/** The privacy policy, in the browser (the app has no internet permission), and the licences, in the app. */
internal val playAboutSection = AboutSection(
    title = R.string.play_about_heading,
    rows = listOf(
        AboutRow(
            icon = PokerIcons.Lock,
            title = R.string.play_privacy_title,
            description = R.string.play_privacy_description,
            open = { context, _ -> openPrivacyPolicy(context) },
        ),
        AboutRow(
            icon = PokerIcons.Info,
            title = R.string.play_licences_title,
            description = R.string.play_licences_description,
            open = { _, openScreen -> openScreen(NavigationDestination.Licences) },
        ),
    ),
)

private fun openPrivacyPolicy(context: Context) {
    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(context.getString(R.string.play_privacy_url)))
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    // A phone with no browser: nothing to open, and the row shows the address
    runCatching { context.startActivity(intent) }.onFailure { Timber.w(it, "No app opens web pages") }
}
