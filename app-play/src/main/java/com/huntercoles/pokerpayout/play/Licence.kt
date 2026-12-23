package com.huntercoles.pokerpayout.play

import android.content.res.AssetManager
import androidx.annotation.StringRes
import com.huntercoles.pokerpayout.R

/** Something the app is made of, with the licence it comes under, whose text is the asset [file]. */
enum class Licence(@StringRes val title: Int, @StringRes val note: Int, val file: String) {
    App(R.string.play_licences_app, R.string.play_licences_app_note, "licenses/MIT-PokerPayout.txt"),
    Font(R.string.play_licences_font, R.string.play_licences_font_note, "licenses/OFL-BarlowCondensed.txt"),
    Libraries(R.string.play_licences_libraries, R.string.play_licences_libraries_note, "licenses/Apache-2.0.txt"),
}

/** A licence's text as paragraphs. Reads a file, so call it off the main thread. */
fun AssetManager.licenceParagraphs(licence: Licence): List<String> =
    open(licence.file).bufferedReader().use { paragraphs(it.readText()) }

/**
 * Licence files are wrapped at about 80 characters, which breaks badly on a phone. This joins each
 * paragraph's lines again (a blank line ends a paragraph) and leaves out rules drawn with dashes. The
 * words stay as they are.
 */
internal fun paragraphs(text: String): List<String> = text
    .lines()
    .map { it.trim() }
    .map { line -> if (line.all { it == '-' }) "" else line }
    .joinToString("\n")
    .split(Regex("\n{2,}"))
    .map { it.trim().replace('\n', ' ') }
    .filter { it.isNotEmpty() }
