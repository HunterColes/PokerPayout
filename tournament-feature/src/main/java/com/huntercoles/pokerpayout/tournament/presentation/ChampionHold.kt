package com.huntercoles.pokerpayout.tournament.presentation

import com.huntercoles.pokerpayout.core.preferences.ChampionPause
import com.huntercoles.pokerpayout.core.preferences.TimerPreferences

/** What [ChampionHold] asks of the clock. */
internal enum class ChampionMove { PAUSE, RESUME }

/**
 * A champion pauses the running clock, and taking the last knockout back runs it again. Only the change
 * counts, so a host who presses Play afterwards is left alone. What was seen is saved, so a process
 * death changes neither.
 */
internal class ChampionHold(private val preferences: TimerPreferences) {

    /** A look at the table: a [champion] or not, the clock [running], knockouts [out] of [players]. */
    fun look(champion: Boolean, running: Boolean, out: Int, players: Int): ChampionMove? {
        if (champion == preferences.getHadChampion()) return null
        preferences.setHadChampion(champion)
        val pause = preferences.getChampionPause()
        release()
        return when {
            champion && running -> {
                preferences.setChampionPause(ChampionPause(out, players))
                ChampionMove.PAUSE
            }
            // Only a knockout taken back: not a Bank reset (none left) or a changed player count
            !champion && pause != null && out in 1 until pause.out && players == pause.players -> ChampionMove.RESUME
            else -> null
        }
    }

    /** The host took the clock over: an Undo no longer changes it. */
    fun release() = preferences.setChampionPause(null)
}
