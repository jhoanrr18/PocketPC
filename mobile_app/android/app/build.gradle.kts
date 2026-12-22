import java.security.KeyStore
import java.security.MessageDigest

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingDir = file(System.getProperty("user.home") + "/.pocketpc-signing")
val releaseStore = signingDir.resolve("release.jks")
val releasePassword = signingDir.resolve("password.txt").takeIf { it.isFile }?.readText()?.trim()

android {
    namespace = "com.example.pocket_pc_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Keep the installed package identity and Android 7.0 support.
        applicationId = "com.example.pocket_pc_mobile"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = releaseStore
            storePassword = releasePassword
            keyAlias = "pocketpc"
            keyPassword = releasePassword
            storeType = "JKS"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

tasks.register("verifyReleaseIdentity") {
    doLast {
        check(releaseStore.isFile && !releasePassword.isNullOrEmpty()) {
            "Faltan release.jks o password.txt en ~/.pocketpc-signing"
        }
        val store = KeyStore.getInstance("JKS")
        releaseStore.inputStream().use { store.load(it, releasePassword!!.toCharArray()) }
        val digest = MessageDigest.getInstance("SHA-256")
        val fingerprint = digest.digest(store.getCertificate("pocketpc").encoded)
            .joinToString("") { "%02X".format(it) }
        check(fingerprint == "F421612C6622D98212F879D9B9E8F3EE29E1E9129397BB1C43E34892C3085A30") {
            "La firma no coincide con el certificado de Pocket PC."
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn("verifyReleaseIdentity")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
