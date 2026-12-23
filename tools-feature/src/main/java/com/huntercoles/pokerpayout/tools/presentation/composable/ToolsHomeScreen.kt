package com.huntercoles.pokerpayout.tools.presentation.composable

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Vibrator
import android.provider.Settings
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavOptions
import com.huntercoles.pokerpayout.core.design.PokerColors
import com.huntercoles.pokerpayout.core.design.PokerDimens
import com.huntercoles.pokerpayout.core.design.PokerType
import com.huntercoles.pokerpayout.core.design.components.PokerEyebrow
import com.huntercoles.pokerpayout.core.design.components.PokerTopBar
import com.huntercoles.pokerpayout.core.design.icons.MoneyIcons
import com.huntercoles.pokerpayout.core.design.icons.PokerIcons
import com.huntercoles.pokerpayout.core.navigation.NavigationCommand
import com.huntercoles.pokerpayout.core.navigation.NavigationDestination
import com.huntercoles.pokerpayout.core.navigation.NavigationManager
import com.huntercoles.pokerpayout.core.utils.MoneyFormat
import com.huntercoles.pokerpayout.tools.R
import com.huntercoles.pokerpayout.tools.presentation.AboutSection
import com.huntercoles.pokerpayout.tools.presentation.ToolsHomeIntent
import com.huntercoles.pokerpayout.tools.presentation.ToolsHomeUiState
import com.huntercoles.pokerpayout.tools.presentation.ToolsHomeViewModel

/** One row of the Tools list: where it goes, its icon, its name and what it does. */
private data class Tool(
    val destination: NavigationDestination,
    val icon: ImageVector,
    @StringRes val title: Int,
    @StringRes val description: Int,
)

/** Tools that belong together, under a heading: the night in order, from setting up to going home. */
private data class ToolGroup(@StringRes val title: Int, val tools: List<Tool>)

private val ToolGroups = listOf(
    ToolGroup(
        R.string.tools_group_before,
        listOf(
            Tool(
                NavigationDestination.ChipCalculator,
                PokerIcons.Chip,
                R.string.tools_chips_title,
                R.string.tools_chips_description,
            ),
            Tool(NavigationDestination.SeatDraw, PokerIcons.Seat, R.string.tools_seats_title, R.string.tools_seats_description),
        ),
    ),
    ToolGroup(
        R.string.tools_group_during,
        listOf(
            Tool(
                NavigationDestination.OddsCalculator,
                PokerIcons.Cards,
                R.string.tools_odds_title,
                R.string.tools_odds_description,
            ),
            Tool(
                NavigationDestination.SidePots,
                PokerIcons.SplitPot,
                R.string.tools_side_pots_title,
                R.string.tools_side_pots_description,
            ),
            Tool(NavigationDestination.HandRanks, PokerIcons.List, R.string.tools_ranks_title, R.string.tools_ranks_description),
        ),
    ),
    ToolGroup(
        R.string.tools_group_end,
        listOf(
            Tool(NavigationDestination.DealMaker, PokerIcons.Split, R.string.tools_deal_title, R.string.tools_deal_description),
            Tool(
                NavigationDestination.History,
                PokerIcons.Trophy,
                R.string.tools_history_title,
                R.string.tools_history_description,
            ),
        ),
    ),
)

/**
 * The Tools tab (S7): the tools in the order of a night (before the game, during play, the end of
 * the night), then Sound and music, then the settings (currency and backup), then
 * [AboutSection] if this edition of the app has one, then the app's promise.
 */
@Composable
fun ToolsHomeScreen(
    navigationManager: NavigationManager,
    viewModel: ToolsHomeViewModel = hiltViewModel(),
    about: AboutSection? = null,
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val versionName = remember(context) { appVersionName(context) }
    val canVibrate = remember(context) { context.getSystemService(Vibrator::class.java)?.hasVibrator() == true }
    val notificationsOff = rememberNotificationsOff(context)
    ToolsHomeContent(
        state = state.copy(canVibrate = canVibrate, notificationsOff = notificationsOff, currency = MoneyFormat.current),
        onIntent = viewModel::acceptIntent,
        onOpenTool = { destination ->
            navigationManager.navigate(object : NavigationCommand {
                override val destination = destination
                override val configuration: NavOptions = NavOptions.Builder().setLaunchSingleTop(true).build()
            })
        },
        versionName = versionName,
        onAllowNotifications = { openNotificationSettings(context) },
        about = about,
    )
}

/** Stateless S7, for the app and for screenshot tests. */
@Suppress("LongParameterList") // state, intents, tool links, version, modifier, notification settings, About
@Composable
fun ToolsHomeContent(
    state: ToolsHomeUiState,
    onIntent: (ToolsHomeIntent) -> Unit,
    onOpenTool: (NavigationDestination) -> Unit,
    versionName: String,
    modifier: Modifier = Modifier,
    onAllowNotifications: () -> Unit = {},
    about: AboutSection? = null,
) {
    Column(modifier = modifier.fillMaxSize()) {
        PokerTopBar(title = stringResource(R.string.tools_title), subtitle = stringResource(R.string.tools_subtitle))
        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(start = PokerDimens.Gutter, end = PokerDimens.Gutter, top = 4.dp, bottom = PokerDimens.Gutter),
            verticalArrangement = Arrangement.spacedBy(PokerDimens.SpacingMedium),
        ) {
            ToolGroups.forEachIndexed { index, group ->
                GroupHeading(stringResource(group.title), first = index == 0)
                group.tools.forEach { tool ->
                    ToolRow(
                        icon = tool.icon,
                        title = stringResource(tool.title),
                        description = stringResource(tool.description),
                        onClick = { onOpenTool(tool.destination) },
                    )
                }
            }
            GroupHeading(stringResource(R.string.tools_group_sound))
            SoundSection(state = state, onIntent = onIntent, onAllowNotifications = onAllowNotifications, onOpen = onOpenTool)
            GroupHeading(stringResource(R.string.tools_group_settings))
            // PP-114: the money symbol, with what it is set to ("Euro · 1.234,50 €")
            ToolRow(
                icon = MoneyIcons.Cash,
                title = stringResource(R.string.tools_currency_title),
                description = stringResource(
                    R.string.tools_currency_line,
                    stringResource(currencyName(state.currency)),
                    state.currency.format(CURRENCY_ROW_SAMPLE_CENTS, alwaysCents = true),
                ),
                onClick = { onOpenTool(NavigationDestination.Currency) },
            )
            ToolRow(
                icon = PokerIcons.Save,
                title = stringResource(R.string.tools_backup_title),
                description = stringResource(R.string.tools_backup_description),
                onClick = { onOpenTool(NavigationDestination.Backup) },
            )
            if (about != null) AboutRows(about, onOpenTool)
            Text(
                text = stringResource(R.string.tools_footer, versionName),
                style = MaterialTheme.typography.bodySmall,
                color = PokerColors.Chalk,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = PokerDimens.SpacingMedium, vertical = PokerDimens.SpacingSmall),
            )
        }
    }
}

/** The rows this edition of the app adds ([AboutSection]). */
@Composable
private fun AboutRows(about: AboutSection, onOpenTool: (NavigationDestination) -> Unit) {
    val context = LocalContext.current
    GroupHeading(stringResource(about.title))
    about.rows.forEach { row ->
        ToolRow(
            icon = row.icon,
            title = stringResource(row.title),
            description = stringResource(row.description),
            onClick = { row.open(context, onOpenTool) },
        )
    }
}

/** A group's heading in Barlow caps, a heading for TalkBack; more room above it than between rows, but the first. */
@Composable
private fun GroupHeading(text: String, first: Boolean = false) {
    PokerEyebrow(
        text = text,
        modifier = Modifier
            .padding(start = 4.dp, top = if (first) 4.dp else GroupGap)
            .semantics { heading() },
    )
}

/** A tool: icon tile, name and what it's for, and a chevron. The whole row is one button. */
@Composable
private fun ToolRow(icon: ImageVector, title: String, description: String, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = ToolRowMinHeight)
            .clip(RoundedCornerShape(PokerDimens.CornerCard))
            .background(PokerColors.FeltGreen)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(PokerDimens.SpacingMedium),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(PokerDimens.SpacingMedium),
    ) {
        Box(
            modifier = Modifier
                .size(PokerDimens.MinTouch)
                .background(PokerColors.DarkGreen, RoundedCornerShape(PokerDimens.CornerControl)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = PokerColors.PokerGold)
        }
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(text = title, style = ToolTitle, color = PokerColors.CardWhite)
            Text(text = description, style = MaterialTheme.typography.bodyMedium, color = PokerColors.Chalk)
        }
        Icon(PokerIcons.ChevronRight, contentDescription = null, tint = PokerColors.Chalk)
    }
}

/**
 * PP-081: whether the app's notifications are off (on Android 13 and up, also when the permission
 * was never given), checked again each time the screen comes back, as after a trip to the settings.
 */
@Composable
private fun rememberNotificationsOff(context: Context): Boolean {
    var off by remember(context) { mutableStateOf(notificationsOff(context)) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, context) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) off = notificationsOff(context)
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    return off
}

private fun notificationsOff(context: Context): Boolean =
    context.getSystemService(NotificationManager::class.java)?.areNotificationsEnabled() == false

/** The app's own notification settings, where they can be turned back on. */
private fun openNotificationSettings(context: Context) {
    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    runCatching { context.startActivity(intent) }
}

/** The installed version, for the footer ("v1.3.0"); empty if the system won't say. */
private fun appVersionName(context: Context): String = runCatching {
    val packages = context.packageManager
    val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
        packages.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0))
    } else {
        @Suppress("DEPRECATION")
        packages.getPackageInfo(context.packageName, 0)
    }
    info.versionName
}.getOrNull().orEmpty()

private val ToolRowMinHeight = 76.dp

/** Above a group's heading, on top of the gap between rows. */
private val GroupGap = 8.dp

/** The Currency row's sample: 1,234.50 as the picked currency writes it. */
private const val CURRENCY_ROW_SAMPLE_CENTS = 123_450L

/** Tool names and section titles: Barlow, as in the mockup's tool rows. */
internal val ToolTitle = PokerType.Title.copy(fontSize = 21.sp, lineHeight = 24.sp)
