package com.huntercoles.pokerpayout.play

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.huntercoles.pokerpayout.R
import com.huntercoles.pokerpayout.core.design.PokerColors
import com.huntercoles.pokerpayout.core.design.PokerDimens
import com.huntercoles.pokerpayout.core.design.components.PokerTopBar
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The licences screen with its texts, read from the assets when it opens. */
@Composable
fun LicencesRoute(onBack: () -> Unit) {
    val assets = LocalContext.current.assets
    val texts by produceState(emptyMap<Licence, List<String>>(), assets) {
        value = withContext(Dispatchers.IO) { Licence.entries.associateWith(assets::licenceParagraphs) }
    }
    LicencesContent(texts = texts, onBack = onBack)
}

/** Every [Licence] with its whole text, one under the other. [texts] is empty while they are read. */
@Composable
fun LicencesContent(texts: Map<Licence, List<String>>, onBack: () -> Unit, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxSize().background(PokerColors.PokerBlack)) {
        PokerTopBar(title = stringResource(R.string.play_licences_title), onBack = onBack)
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(
                start = PokerDimens.Gutter,
                end = PokerDimens.Gutter,
                top = 4.dp,
                bottom = PokerDimens.Gutter,
            ),
            verticalArrangement = Arrangement.spacedBy(PokerDimens.SpacingMedium),
        ) {
            texts.forEach { (licence, paragraphs) ->
                item { LicenceHeading(licence) }
                items(paragraphs) { paragraph ->
                    Text(text = paragraph, style = MaterialTheme.typography.bodySmall, color = PokerColors.Chalk)
                }
            }
        }
    }
}

/** What the licence is for, as a heading for TalkBack, and one line about it. */
@Composable
private fun LicenceHeading(licence: Licence) {
    Column(
        modifier = Modifier.padding(top = PokerDimens.SpacingMedium),
        verticalArrangement = Arrangement.spacedBy(PokerDimens.SpacingSmall),
    ) {
        Text(
            text = stringResource(licence.title),
            style = MaterialTheme.typography.titleMedium,
            color = PokerColors.PokerGold,
            modifier = Modifier.semantics { heading() },
        )
        Text(text = stringResource(licence.note), style = MaterialTheme.typography.bodyMedium, color = PokerColors.CardWhite)
    }
}
