import java.io.File
import java.security.KeyStore
import java.security.cert.X509Certificate
import java.util.Base64
import java.util.Properties
import javax.naming.ldap.LdapName
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    // AGP 9 compiles Kotlin itself; apply Flutter after the Android plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

// flutter_secure_storage 11 compiles against 37. Google Play's 2026 phone target is 36.
val compileApi = 37
val playTargetApi = 36

val dartDefines: Map<String, String> = (findProperty("dart-defines") as? String)
    ?.split(",")
    ?.filter { it.isNotBlank() }
    ?.mapNotNull { encoded ->
        val decoded = try {
            String(Base64.getDecoder().decode(encoded), Charsets.UTF_8)
        } catch (_: IllegalArgumentException) {
            encoded
        }
        val separator = decoded.indexOf('=')
        if (separator > 0) {
            decoded.substring(0, separator) to decoded.substring(separator + 1)
        } else {
            null
        }
    }
    ?.toMap()
    ?: emptyMap()

val appLinkHost: String = (
    dartDefines["APP_LINK_HOST"]
        ?: providers.gradleProperty("APP_LINK_HOST").orNull
        ?: providers.environmentVariable("APP_LINK_HOST").orNull
    )
    ?.trim()
    ?.lowercase()
    ?.takeIf {
        it.isNotEmpty() &&
            Regex("^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$").matches(it)
    }
    ?: "app-link.invalid"

val signingFile = rootProject.file(providers.environmentVariable("FUTUREMINT_ANDROID_SIGNING_FILE")
    .getOrElse("key.properties"))
val releaseSigning = Properties().apply {
    if (signingFile.isFile) signingFile.inputStream().use(::load)
}
val signingFields = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
val releaseKeystore = releaseSigning.getProperty("storeFile")?.takeIf { it.isNotBlank() }
    ?.let { path -> File(path).let { if (it.isAbsolute) it else signingFile.parentFile.resolve(it) } }

android {
    namespace = "tw.futuremint.futuremint_app"
    compileSdk = compileApi
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = providers.gradleProperty("futuremintApplicationId")
            .getOrElse("tw.futuremint.futuremint_app")
        minSdk = flutter.minSdkVersion
        targetSdk = playTargetApi
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLinkHost"] = appLinkHost
    }

    signingConfigs {
        create("release") {
            storeFile = releaseKeystore
            storePassword = releaseSigning.getProperty("storePassword")
            keyAlias = releaseSigning.getProperty("keyAlias")
            keyPassword = releaseSigning.getProperty("keyPassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

val verifyReleaseSigning = tasks.register("verifyReleaseSigning") {
    doLast {
        check(compileApi >= playTargetApi && playTargetApi >= 36) {
            "Google Play releases require Android compileSdk and targetSdk 36 or higher."
        }
        check(signingFile.isFile) {
            "Missing android/key.properties. Copy key.properties.example and configure the Google Play upload key."
        }
        val missing = signingFields.filter { releaseSigning.getProperty(it).isNullOrBlank() }
        check(missing.isEmpty()) { "Missing android/key.properties entries: ${missing.joinToString()}." }
        check(releaseKeystore?.isFile == true) { "The upload keystore configured by storeFile could not be found." }
        val alias = releaseSigning.getProperty("keyAlias")
        check(!alias.equals("androiddebugkey", ignoreCase = true)) {
            "Android debug signing is forbidden for release. Configure a Google Play upload key."
        }
        val certificate = try {
            val keys = KeyStore.getInstance(releaseKeystore, releaseSigning.getProperty("storePassword").toCharArray())
            keys.getCertificate(alias) as? X509Certificate
        } catch (_: Exception) {
            throw GradleException("Cannot read the upload keystore. Verify storeFile and storePassword in android/key.properties.")
        } ?: throw GradleException("The upload-key certificate for keyAlias was not found in the keystore.")
        val debugSubject = LdapName(certificate.subjectX500Principal.name).rdns.any {
            it.type.equals("CN", ignoreCase = true) && it.value.toString().equals("Android Debug", ignoreCase = true)
        }
        check(!debugSubject) { "The upload certificate is an Android debug certificate." }
    }
}
tasks.matching { it.name in setOf("preReleaseBuild", "validateSigningRelease") }.configureEach {
    dependsOn(verifyReleaseSigning)
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.core:core:1.13.1")
    testImplementation("junit:junit:4.13.2")
}
