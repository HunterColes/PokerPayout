package com.huntercoles.pokerpayout.tournament.presentation.payouts

import java.util.Locale
import kotlin.math.floor
import kotlin.math.roundToInt

private const val TENTHS = 10
private const val SMALL_SHARE_TENTHS = 100
private const val ALL_TENTHS = 1_000

/**
 * The places' shares as the table words them ("29", "4.5"), for display only: whole percentages, one
 * decimal under 10%. When those don't add up to 100 (50, 29, 22), every share is shown to the tenth,
 * rounded by largest remainder so they do (33.4, 33.3, 33.3).
 */
internal fun shownShares(percents: List<Double>): List<String> {
    val usual = percents.map { percent ->
        val tenths = (percent * TENTHS).roundToInt()
        if (tenths < SMALL_SHARE_TENTHS) tenths else percent.roundToInt() * TENTHS
    }
    val tenths = if (usual.sum() == ALL_TENTHS) usual else largestRemainder(percents.map { it * TENTHS }, ALL_TENTHS)
    return tenths.map { String.format(Locale.US, "%.1f", it / TENTHS.toDouble()).removeSuffix(".0") }
}

/** [exact] rounded down, then the largest remainders (the higher place on a tie) rounded up to [total]. */
private fun largestRemainder(exact: List<Double>, total: Int): List<Int> {
    val floors = exact.map { floor(it).toInt() }
    val short = (total - floors.sum()).coerceIn(0, exact.size)
    val up = exact.indices.sortedByDescending { exact[it] - floors[it] }.take(short).toSet()
    return floors.mapIndexed { index, value -> if (index in up) value + 1 else value }
}
