import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("com.google.gms.google-services")
}

fun quoteBuildConfig(value: String): String =
    "\"${value.replace("\\", "\\\\").replace("\"", "\\\"")}\""

val posthogProjectToken = providers.gradleProperty("POSTHOG_PROJECT_TOKEN").orNull
    ?: providers.environmentVariable("POSTHOG_PROJECT_TOKEN").orNull
    ?: ""
val posthogHost = providers.gradleProperty("POSTHOG_HOST").orNull
    ?: providers.environmentVariable("POSTHOG_HOST").orNull
    ?: "https://us.i.posthog.com"

// ---- Release signing ----
// Read from android/keystore.properties (git-ignored; see keystore.properties.example),
// falling back to RAYCLIP_* environment variables (handy for CI). If anything is
// missing, release builds still work but come out unsigned.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("keystore.properties")
    if (file.isFile) file.inputStream().use { load(it) }
}

fun signingValue(key: String, env: String): String? =
    keystoreProperties.getProperty(key)?.trim()?.takeIf { it.isNotEmpty() }
        ?: providers.environmentVariable(env).orNull?.trim()?.takeIf { it.isNotEmpty() }

val releaseStoreFile = signingValue("storeFile", "RAYCLIP_KEYSTORE_FILE")
val releaseStorePassword = signingValue("storePassword", "RAYCLIP_KEYSTORE_PASSWORD")
val releaseKeyAlias = signingValue("keyAlias", "RAYCLIP_KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "RAYCLIP_KEY_PASSWORD")
val hasReleaseSigning = listOf(
    releaseStoreFile, releaseStorePassword, releaseKeyAlias, releaseKeyPassword,
).all { it != null }

if (!hasReleaseSigning &&
    gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }
) {
    logger.warn(
        "WARNING: Release signing not configured — output will be UNSIGNED. " +
            "Copy android/keystore.properties.example to android/keystore.properties and fill it in."
    )
}

android {
    namespace = "com.rayclip.app"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.rayclip.app"
        minSdk = 26
        targetSdk = 36
        versionCode = 14
        versionName = "0.3.6"
        manifestPlaceholders["appLabel"] = "@string/app_name"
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

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                // Relative paths resolve from android/; absolute paths are used as-is.
                storeFile = rootProject.file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            if (hasReleaseSigning) signingConfig = signingConfigs.getByName("release")
        }
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
            manifestPlaceholders["appLabel"] = "Rayclip Debug"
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
    implementation("androidx.recyclerview:recyclerview:1.3.2")
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
    implementation("com.google.zxing:core:3.5.3")
    implementation("com.posthog:posthog-android:3.61.1")
    implementation(platform("com.google.firebase:firebase-bom:35.3.0"))
    implementation("com.google.firebase:firebase-config")
    implementation("io.coil-kt:coil:2.7.0")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}
