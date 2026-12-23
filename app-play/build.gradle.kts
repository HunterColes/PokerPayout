import org.gradle.api.GradleException

// Poker Payout for Google Play: the paid edition. It is the same app as :app, built from the same
// sources (the manifest, the launcher icon, the themes and MainApplication come from app/src/main),
// with its own application ID and, in src/main here, what a paid store copy needs: a footer that
// doesn't say "free", a link to the privacy policy and a licences screen.
//
// :app stays the one F-Droid and GitHub publish. Nothing here may change what it builds: F-Droid
// builds :app alone and compares it byte for byte. See store/google-play/README.md and scripts/release/play.sh.
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.detekt)
    alias(libs.plugins.hilt)
    alias(libs.plugins.junit)
    alias(libs.plugins.kotlin)
    alias(libs.plugins.kotlin.compose.compiler)
    alias(libs.plugins.ksp)
    alias(libs.plugins.ktlint)
}

// One version and package for both editions, written only in app/build.gradle.kts (where F-Droid reads them).
val appBuildFile = providers.fileContents(rootProject.layout.projectDirectory.file("app/build.gradle.kts")).asText
fun fromApp(pattern: String): String =
    Regex(pattern, RegexOption.MULTILINE).find(appBuildFile.get())?.groupValues?.get(1)
        ?: throw GradleException("app/build.gradle.kts has nothing matching $pattern")

android {
    compileSdk = 36
    // The shared sources use :app's R and BuildConfig package. Read, not written here: F-Droid's update
    // check looks for that name in every module's build file, and would take this one for the app.
    namespace = fromApp("""^\s*namespace = "([^"]+)"""")

    defaultConfig {
        // Permanent once the first release is published on Google Play.
        applicationId = "ca.fatline.pokerpayout"
        minSdk = 26
        targetSdk = 36
        versionCode = fromApp("""^\s*versionCode = (\d+)""").toInt()
        versionName = fromApp("""^\s*versionName = "([^"]+)"""")
        resourceConfigurations += listOf("en") // as :app
    }

    sourceSets {
        getByName("main") {
            manifest.srcFile("../app/src/main/AndroidManifest.xml")
            java.srcDir("../app/src/main/java")
            res.srcDir("../app/src/main/res")
        }
    }

    buildFeatures {
        buildConfig = true
        compose = true
    }

    lint {
        // Nothing to excuse in this module, so no baseline (the root build script sets one for each)
        baseline = null
        checkReleaseBuilds = false
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "../app/proguard-rules.pro")
            // No signing config on purpose: the bundle comes out unsigned, and whoever holds the
            // upload key signs it (scripts/release/play.sh --sign asks for the password).
            signingConfig = null
        }
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlin {
        jvmToolchain(21)
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

configurations {
    all {
        exclude(group = "androidx.profileinstaller", module = "profileinstaller") // as :app
    }
}

dependencies {
    implementation(project(":core"))
    implementation(project(":tournament-feature"))
    implementation(project(":bank-feature"))
    implementation(project(":tools-feature"))

    implementation(platform(libs.compose.bom))
    implementation(libs.compose.material3)
    implementation(libs.hilt)
    implementation(libs.kotlin.coroutines)
    implementation(libs.navigation)
    implementation(libs.timber)

    testImplementation(libs.bundles.common.test)
    testImplementation(testFixtures(project(":core"))) // device matrix and layout checks
    debugImplementation(libs.debug.compose.manifest)

    ksp(libs.hilt.compiler)
}
