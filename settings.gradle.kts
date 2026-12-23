@file:Suppress("UnstableApiUsage")

include(":app")
include(":app-play") // the paid Google Play edition; F-Droid and GitHub publish :app
include(":tournament-feature")
include(":bank-feature")
include(":tools-feature")
include(":core")

pluginManagement {
    repositories {
        gradlePluginPortal()
        google()
        mavenCentral()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

buildCache {
    local {
        isEnabled = true
        directory = File(rootDir, "build-cache")
    }
}
