package com.huntercoles.pokerpayout.tools.di

import com.huntercoles.pokerpayout.tools.presentation.AboutSection
import com.huntercoles.pokerpayout.tools.presentation.ToolsNavigationFactory
import com.huntercoles.pokerpayout.core.navigation.NavigationFactory
import dagger.Binds
import dagger.BindsOptionalOf
import dagger.Module
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import dagger.multibindings.IntoSet

@Module
@InstallIn(SingletonComponent::class)
abstract class ToolsFeatureModule {

    @Binds
    @IntoSet
    abstract fun bindToolsNavigationFactory(factory: ToolsNavigationFactory): NavigationFactory

    /** An edition of the app may bind one; the F-Droid and GitHub app doesn't. */
    @BindsOptionalOf
    abstract fun aboutSection(): AboutSection
}
