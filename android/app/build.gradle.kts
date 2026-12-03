plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
}

/**
 * Reads a configuration value from the Gradle properties so the same build can
 * point to a local Aspire host (`localhost` works because the emulator tunnels its
 * localhost to the dev machine, see scripts/emulator-tunnel.sh)
 * or to a deployed instance.
 */
fun config(
    key: String,
    fallback: String,
): String = (project.findProperty(key) as String?)?.takeIf { it.isNotBlank() } ?: fallback

val applicationIdValue = "com.bearmoni.Afina"

android {
    namespace = "com.bearmoni.afina"
    compileSdk = 37

    defaultConfig {
        applicationId = applicationIdValue
        minSdk = 26
        targetSdk = 37
        versionCode = 1
        versionName = "1.0"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

        buildConfigField("String", "API_BASE_URL", "\"${config("afina.apiBaseUrl", "http://localhost:5455")}\"")
        buildConfigField("String", "KEYCLOAK_URL", "\"${config("afina.keycloakUrl", "http://localhost:8080")}\"")
        buildConfigField("String", "KEYCLOAK_REALM", "\"${config("afina.keycloakRealm", "afinapp")}\"")
        buildConfigField("String", "KEYCLOAK_CLIENT_ID", "\"${config("afina.keycloakClientId", "webfrontend")}\"")
        buildConfigField("String", "KEYCLOAK_CLIENT_SECRET", "\"${config("afina.keycloakClientSecret", "")}\"")
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            isMinifyEnabled = false
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    androidResources {
        // English is the source language, Russian ships alongside it
        localeFilters += listOf("en", "ru")
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    packaging {
        // pdfbox-android bundles the licence of Apache PDFBox, which every
        // dependency of the app ships as well
        resources.excludes +=
            listOf(
                "/META-INF/{AL2.0,LGPL2.1}",
                "META-INF/DEPENDENCIES",
                "META-INF/LICENSE",
                "META-INF/LICENSE.txt",
                "META-INF/NOTICE",
                "META-INF/NOTICE.txt",
                "META-INF/INDEX.LIST",
            )
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
        unitTests.isReturnDefaultValues = true
    }
}

// AGP 9 compiles Kotlin itself (built-in Kotlin); the bytecode target follows
// android.compileOptions.targetCompatibility, so no kotlin-kapt/kotlinOptions.

ksp {
    arg("room.schemaLocation", "$projectDir/schemas")
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.navigation.compose)

    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons.extended)
    debugImplementation(libs.androidx.compose.ui.tooling)

    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.android)

    implementation(libs.androidx.room.runtime)
    implementation(libs.androidx.room.ktx)
    ksp(libs.androidx.room.compiler)

    implementation(libs.okhttp)

    // reads a bank statement (PDF) for the import of the Settings tab
    implementation(libs.pdfbox)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp.mockwebserver)
    testImplementation(libs.robolectric)
    testImplementation(libs.androidx.test.core)
    testImplementation(libs.androidx.room.runtime)
    testImplementation(libs.kotlinx.coroutines.android)
}