package com.huntercoles.pokerpayout.play

import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import com.huntercoles.pokerpayout.core.navigation.NavigationDestination
import com.huntercoles.pokerpayout.core.navigation.NavigationFactory
import com.huntercoles.pokerpayout.core.navigation.NavigationManager
import javax.inject.Inject

class LicencesNavigationFactory @Inject constructor(
    private val navigationManager: NavigationManager,
) : NavigationFactory {

    override fun create(builder: NavGraphBuilder) {
        builder.composable<NavigationDestination.Licences> {
            LicencesRoute(onBack = navigationManager::navigateBack)
        }
    }
}
