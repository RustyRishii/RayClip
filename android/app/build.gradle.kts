plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

fun quoteBuildConfig(value: String): String =
    "\"${value.replace("\\", "\\\\").replace("\"", "\\\"")}\""

val posthogProjectToken = providers.gradleProperty("POSTHOG_PROJECT_TOKEN").orNull
    ?: providers.environmentVariable("POSTHOG_PROJECT_TOKEN").orNull
    ?: ""
val posthogHost = providers.gradleProperty("POSTHOG_HOST").orNull
    ?: providers.environmentVariable("POSTHOG_HOST").orNull
    ?: "https://us.i.posthog.com"

android {
    namespace = "com.rayclip.app"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.rayclip.app"
        minSdk = 26
        targetSdk = 36
        versionCode = 10
        versionName = "0.3.2"
        buildConfigField("String", "POSTHOG_PROJECT_TOKEN", quoteBuildConfig(posthogProjectToken))
        buildConfigField("String", "POSTHOG_HOST", quoteBuildConfig(posthogHost))
    }

    buildFeatures {
        buildConfig = true
        viewBinding = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
        }
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("com.google.android.material:material:1.12.0")
    implementation("androidx.constraintlayout:constraintlayout:2.1.4")
    implementation("androidx.lifecycle:lifecycle-service:2.8.7")
    implementation("androidx.security:security-crypto:1.1.0-alpha06")
    implementation("androidx.viewpager2:viewpager2:1.1.0")
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
    implementation("com.google.zxing:core:3.5.3")
    implementation("com.posthog:posthog-android:3.61.1")
}
