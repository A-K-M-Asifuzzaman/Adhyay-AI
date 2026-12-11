import java.util.Base64
import java.util.Properties

val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

// Phase E-03: the academic-demo build is selected by the same switch the Dart code reads,
// --dart-define=ADHYAY_BUILD=academic-demo (Flutter passes dart-defines to Gradle base64-encoded).
// It gets its own application ID and label, and a network policy that permits cleartext to the
// device's loopback only (the demo backend is tunnelled with `adb reverse`). Every other build
// keeps the normal HTTPS-only policy.
val dartDefines: Map<String, String> = run {
    val out = mutableMapOf<String, String>()
    for (item in (findProperty("dart-defines") as String? ?: "").split(",")) {
        if (item.isBlank()) continue
        val decoded = String(Base64.getDecoder().decode(item))
        val eq = decoded.indexOf('=')
        if (eq > 0) out[decoded.substring(0, eq)] = decoded.substring(eq + 1)
    }
    out
}
val academicDemo = dartDefines["ADHYAY_BUILD"] == "academic-demo"

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "bd.adhyay.adhyay"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = if (academicDemo) "bd.adhyay.adhyay.academicdemo" else "bd.adhyay.adhyay"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName + if (academicDemo) "-academic-demo" else ""
        manifestPlaceholders["appLabel"] = if (academicDemo) "Adhyay Academic Demo" else "Adhyay"
        manifestPlaceholders["networkSecurityConfig"] =
            if (academicDemo) "@xml/network_academic_demo" else "@xml/network_production"
    }

    // Release signing comes only from android/key.properties (git-ignored, owner-held key).
    // Without it a release build fails, unless -PadhyayTestSigning=true explicitly asks for a
    // debug-signed TEST build, which must never be described as production-signed.
    signingConfigs {
        if (keyProps.isNotEmpty()) {
            create("release") {
                keyAlias = keyProps.getProperty("keyAlias")
                // The password may be left out of key.properties: scripts/release/build-academic-demo.sh
                // supplies it from the macOS Keychain for one build (ADHYAY_SIGNING_PASSWORD).
                keyPassword = keyProps.getProperty("keyPassword") ?: System.getenv("ADHYAY_SIGNING_PASSWORD")
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword") ?: System.getenv("ADHYAY_SIGNING_PASSWORD")
            }
        }
    }

    buildTypes {
        debug {
            // Unchanged debug behaviour: cleartext to the local development server.
            manifestPlaceholders["networkSecurityConfig"] = "@xml/network_debug"
        }
        release {
            signingConfig = when {
                keyProps.isNotEmpty() -> signingConfigs.getByName("release")
                project.hasProperty("adhyayTestSigning") -> signingConfigs.getByName("debug")
                else -> null
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// Fail loudly instead of emitting an unsigned "app-release.apk" that cannot be installed.
gradle.taskGraph.whenReady {
    val release = allTasks.any { it.project == project && it.name.contains("Release") }
    if (release && keyProps.isEmpty() && !project.hasProperty("adhyayTestSigning")) {
        throw GradleException(
            "No release key: create android/key.properties (see docs/release/android.md), " +
                "or pass -PadhyayTestSigning=true for a debug-signed TEST build."
        )
    }
}
