package com.huntercoles.pokerpayout.tournament.presentation

import androidx.activity.ComponentActivity
import androidx.lifecycle.ViewModelProvider
import com.huntercoles.pokerpayout.core.presentation.ActivityStartListener
import dagger.Binds
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import dagger.multibindings.IntoSet
import javax.inject.Inject

/**
 * Makes the activity's clock as soon as the activity exists. After a process death the app can come
 * back on another tab, and a champion recorded in the Bank there must still pause the clock.
 */
class ClockAtStart @Inject constructor() : ActivityStartListener {
    override fun onActivityCreated(activity: ComponentActivity) {
        ViewModelProvider(activity)[TimerViewModel::class.java]
    }
}

@Module
@InstallIn(SingletonComponent::class)
internal interface ClockAtStartModule {
    @Binds
    @IntoSet
    fun clockAtStart(listener: ClockAtStart): ActivityStartListener
}
