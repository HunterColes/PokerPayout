package com.huntercoles.pokerpayout.tournament.presentation.payouts

import org.junit.Assert.assertEquals
import org.junit.Test

/** The shares as the payout table words them. */
class PayoutSharesTest {

    @Test
    fun wholePercentagesThatAddUpStayWhole() {
        assertEquals(listOf("50", "30", "20"), shownShares(listOf(50.0, 30.0, 20.0)))
        assertEquals(listOf("56", "33", "11"), shownShares(listOf(55.6, 33.3, 11.1)))
    }

    @Test
    fun aSmallShareKeepsItsTenth() {
        assertEquals(listOf("60", "31", "4.5", "4.5"), shownShares(listOf(60.0, 31.0, 4.5, 4.5)))
    }

    @Test
    fun otherwiseEveryShareGoesToTheTenthAndTheyAddTo100() {
        assertEquals(listOf("33.4", "33.3", "33.3"), shownShares(List(3) { 100.0 / 3 }))
        assertEquals(listOf("49.5", "28.8", "21.7"), shownShares(listOf(49.5, 28.8, 21.7)))
    }
}
