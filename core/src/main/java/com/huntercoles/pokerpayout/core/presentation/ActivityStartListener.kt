package com.huntercoles.pokerpayout.core.presentation

import androidx.activity.ComponentActivity

/** Told when the app's activity is created, whichever tab it comes back to. */
fun interface ActivityStartListener {
    fun onActivityCreated(activity: ComponentActivity)
}
