package com.huntercoles.pokerpayout.tools.presentation

import android.content.Context
import androidx.annotation.StringRes
import androidx.compose.ui.graphics.vector.ImageVector
import com.huntercoles.pokerpayout.core.navigation.NavigationDestination

/**
 * A last group of rows on the Tools tab, about the app itself, that an edition of the app can add by
 * binding one (`ToolsFeatureModule` declares it optional). The Google Play edition (`:app-play`) links
 * its privacy policy and its licences there; the F-Droid and GitHub app binds none and shows none.
 */
class AboutSection(@StringRes val title: Int, val rows: List<AboutRow>)

/** One row of an [AboutSection]. [open] is the tap: it starts something outside the app, or opens a screen of it. */
class AboutRow(
    val icon: ImageVector,
    @StringRes val title: Int,
    @StringRes val description: Int,
    val open: (context: Context, openScreen: (NavigationDestination) -> Unit) -> Unit,
)
